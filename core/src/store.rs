use std::collections::HashMap;
use std::sync::{Arc, Mutex, MutexGuard};

use serde::de::DeserializeOwned;
use serde::{Deserialize, Serialize};

use crate::board::Board;
use crate::game::Game;
use crate::puzzle::{Difficulty, daily_seed};
use crate::settings::Settings;
use crate::storage::{Storage, StorageError};

const GAME_FILE: &str = "game.json";
const SETTINGS_FILE: &str = "settings.json";

/// Keeps the current game and the settings, also after the app is closed.
#[derive(uniffi::Object)]
pub struct Store {
    storage: Arc<dyn Storage>,
    state: Mutex<State>,
}

#[derive(Default)]
struct State {
    game: Option<Arc<Game>>,
    today: Today,
    settings: Settings,
}

#[derive(Serialize, Deserialize)]
struct GameFile {
    game: Option<SavedGame>,
    #[serde(default)]
    today: Today,
}

#[derive(Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
struct SavedGame {
    difficulty: Difficulty,
    seed: String,
    /// See [`Board::encode`].
    board: String,
    elapsed_ms: i64,
}

/// How many puzzles the player started today, so that the next one is different.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
struct Today {
    /// Like 20261231.
    date: String,
    started: HashMap<Difficulty, u32>,
}

impl SavedGame {
    fn new(game: &Game, now_ms: i64) -> Self {
        Self {
            difficulty: game.difficulty(),
            seed: game.seed(),
            board: game.board().encode(),
            elapsed_ms: game.elapsed_ms(now_ms),
        }
    }

    fn resume(self) -> Option<Game> {
        let board = Board::decode(&self.board)?;
        Some(Game::resume(self.difficulty, self.seed, board, self.elapsed_ms))
    }
}

/// The game and daily counters that an older version of the app kept.
fn game_from_old(values: &HashMap<String, String>) -> GameFile {
    // Android used EASY, iOS easy.
    let difficulties =
        [("easy", Difficulty::Easy), ("medium", Difficulty::Medium), ("hard", Difficulty::Hard)];
    let game = || {
        let name = values.get("difficulty")?;
        let is_it = |(other, _): &&(&str, _)| name.eq_ignore_ascii_case(other);
        Some(SavedGame {
            difficulty: difficulties.iter().find(is_it)?.1,
            seed: values.get("seed")?.clone(),
            board: values.get("grid")?.clone(),
            elapsed_ms: values.get("elapsed_ms").and_then(|ms| ms.parse().ok()).unwrap_or(0),
        })
    };
    let started = difficulties.iter().filter_map(|(name, difficulty)| {
        let count = values
            .get(&format!("count_{name}"))
            .or_else(|| values.get(&format!("count_{}", name.to_ascii_uppercase())))?;
        Some((*difficulty, count.parse().ok()?))
    });
    let date = values.get("date").cloned().unwrap_or_default();
    GameFile { game: game(), today: Today { date, started: started.collect() } }
}

impl Store {
    fn state(&self) -> MutexGuard<'_, State> {
        self.state.lock().expect("nothing panics while changing the store")
    }

    /// Returns nothing if there is no such file or it can't be read. The player can't do anything
    /// about that, except start over.
    fn read<T: DeserializeOwned>(&self, name: &str) -> Option<T> {
        let contents = self.storage.read(name.to_owned()).ok().flatten()?;
        serde_json::from_slice(&contents).ok()
    }

    fn write(&self, name: &str, contents: &impl Serialize) -> Result<(), StorageError> {
        let json = serde_json::to_vec(contents)
            .map_err(|error| StorageError::Failed { reason: error.to_string() })?;
        self.storage.write(name.to_owned(), json)
    }

    /// Takes the state, so that only one thread at a time writes the file.
    fn write_game(&self, state: &State, now_ms: i64) -> Result<(), StorageError> {
        let game = state.game.as_ref().map(|game| SavedGame::new(game, now_ms));
        self.write(GAME_FILE, &GameFile { game, today: state.today.clone() })
    }
}

impl State {
    fn use_file(&mut self, file: GameFile) {
        self.game = file.game.and_then(SavedGame::resume).map(Arc::new);
        self.today = file.today;
    }
}

#[uniffi::export]
impl Store {
    /// Reads what was stored before.
    #[uniffi::constructor]
    pub fn new(storage: Arc<dyn Storage>) -> Self {
        let store = Self { storage, state: Mutex::default() };
        {
            let mut state = store.state();
            state.settings = store.read(SETTINGS_FILE).unwrap_or_default();
            if let Some(file) = store.read(GAME_FILE) {
                state.use_file(file);
            }
        }
        store
    }

    /// Takes over what versions of the apps without this core kept in the preferences of the
    /// platform: all of those by name, with their values as text. Others are ignored.
    ///
    /// Only does something the first time. After that there are newer files.
    pub fn import_old(&self, values: HashMap<String, String>) -> Result<(), StorageError> {
        let mut state = self.state();
        if self.storage.read(SETTINGS_FILE.to_owned())?.is_none()
            && let Some(settings) = Settings::from_old(&values)
        {
            self.write(SETTINGS_FILE, &settings)?;
            state.settings = settings;
        }
        if self.storage.read(GAME_FILE.to_owned())?.is_none() {
            let file = game_from_old(&values);
            if file.game.is_some() || !file.today.started.is_empty() {
                state.use_file(file);
                self.write_game(&state, 0)?;
            }
        }
        Ok(())
    }

    /// The puzzle that the player started last, which may be solved.
    pub fn game(&self) -> Option<Arc<Game>> {
        self.state().game.clone()
    }

    /// Starts the next puzzle of the day, which replaces the current game. This can take a moment.
    ///
    /// `today` is a date like 20261231. Everyone gets the same puzzles on the same day.
    pub fn new_game(&self, difficulty: Difficulty, today: String) -> Arc<Game> {
        let index = {
            let state = self.state();
            let started = state.today.started.get(&difficulty).copied();
            started.filter(|_| state.today.date == today).unwrap_or(0)
        };
        // Meanwhile, others can use the store.
        let game = Arc::new(Game::generate(difficulty, daily_seed(&today, difficulty, index)));

        let mut state = self.state();
        if state.today.date != today {
            state.today = Today { date: today, started: HashMap::new() };
        }
        state.today.started.insert(difficulty, index + 1);
        state.game = Some(game.clone());
        // It can be played either way, and saving is tried again after every move.
        _ = self.write_game(&state, 0);
        game
    }

    /// Stores the current game, for which `now_ms` has the same meaning as in [`Game`].
    pub fn save_game(&self, now_ms: i64) -> Result<(), StorageError> {
        let state = self.state();
        self.write_game(&state, now_ms)
    }

    pub fn settings(&self) -> Settings {
        self.state().settings.clone()
    }

    pub fn save_settings(&self, settings: Settings) -> Result<(), StorageError> {
        let mut state = self.state();
        state.settings = settings;
        self.write(SETTINGS_FILE, &state.settings)
    }
}

#[cfg(test)]
mod tests {
    use std::fs;

    use tempfile::TempDir;

    use super::*;
    use crate::board::Cell;
    use crate::board::tests::pos;
    use crate::storage::open_directory;

    const TODAY: &str = "20261223";

    fn open(directory: &TempDir) -> Store {
        let path = directory.path().to_str().unwrap().to_owned();
        Store::new(open_directory(path).unwrap())
    }

    fn old(values: &[(&str, &str)]) -> HashMap<String, String> {
        values.iter().map(|(name, value)| ((*name).to_owned(), (*value).to_owned())).collect()
    }

    /// A given 5, a filled in 9 and a few notes.
    fn old_board() -> String {
        format!("g5,f9,n137{}", ",.".repeat(78))
    }

    fn assert_is_old_game(store: &Store) {
        let game = store.game().unwrap();
        assert_eq!(game.difficulty(), Difficulty::Medium);
        assert_eq!(game.seed(), "2202612231");
        assert_eq!(game.board().encode(), old_board());
        assert_eq!(game.elapsed_ms(0), 83_500);
    }

    #[test]
    fn everything_is_remembered() {
        let directory = tempfile::tempdir().unwrap();
        let store = open(&directory);
        assert!(store.game().is_none());
        assert_eq!(store.settings(), Settings::default());

        let game = store.new_game(Difficulty::Easy, TODAY.to_owned());
        let empty = game.view().cells.iter().position(|cell| *cell == Cell::Empty).unwrap();
        game.set_active(true, 1_000);
        game.fill(crate::Pos::of(empty), 1, 2_000);
        store.save_game(5_000).unwrap();
        let settings = Settings { show_timer: false, ..Settings::default() };
        store.save_settings(settings.clone()).unwrap();

        let store = open(&directory);
        let resumed = store.game().unwrap();
        assert_eq!(resumed.view().cells, game.view().cells);
        assert_eq!((resumed.seed(), resumed.difficulty()), (game.seed(), Difficulty::Easy));
        assert_eq!(resumed.elapsed_ms(0), 4_000);
        assert_eq!(store.settings(), settings);
    }

    #[test]
    fn every_game_of_the_day_is_different() {
        let directory = tempfile::tempdir().unwrap();
        let start = |difficulty, today: &str| {
            open(&directory).new_game(difficulty, today.to_owned()).seed()
        };
        assert_eq!(start(Difficulty::Easy, TODAY), "120261223");
        assert_eq!(start(Difficulty::Easy, TODAY), "1202612231");
        assert_eq!(start(Difficulty::Medium, TODAY), "220261223");
        assert_eq!(start(Difficulty::Easy, TODAY), "1202612232");
        assert_eq!(start(Difficulty::Medium, "20261224"), "220261224");
        assert_eq!(start(Difficulty::Easy, "20261224"), "120261224");
    }

    #[test]
    fn everything_is_imported_from_older_versions() {
        for names in
            [["MEDIUM", "count_EASY", "count_MEDIUM"], ["medium", "count_easy", "count_medium"]]
        {
            let directory = tempfile::tempdir().unwrap();
            let store = open(&directory);
            let [difficulty, count_easy, count_medium] = names;
            let values = old(&[
                ("difficulty", difficulty),
                ("seed", "2202612231"),
                ("grid", &old_board()),
                ("elapsed_ms", "83500"),
                ("date", TODAY),
                (count_easy, "1"),
                (count_medium, "2"),
                // Android gives the first kind of text, iOS the second.
                ("show_timer", "false"),
                ("number_pad_on_left", "1"),
                ("AppleLanguages", "(nl)"),
            ]);
            store.import_old(values).unwrap();

            for store in [store, open(&directory)] {
                assert_is_old_game(&store);
                let expected =
                    Settings { show_timer: false, number_pad_on_left: true, ..Settings::default() };
                assert_eq!(store.settings(), expected);
            }
            let store = open(&directory);
            assert_eq!(store.new_game(Difficulty::Medium, TODAY.to_owned()).seed(), "2202612232");
            assert_eq!(store.new_game(Difficulty::Easy, TODAY.to_owned()).seed(), "1202612231");
            assert_eq!(store.new_game(Difficulty::Hard, TODAY.to_owned()).seed(), "320261223");
        }
    }

    #[test]
    fn importing_does_not_replace_anything_newer() {
        let directory = tempfile::tempdir().unwrap();
        let store = open(&directory);
        let game = store.new_game(Difficulty::Easy, TODAY.to_owned());
        store.save_settings(Settings::default()).unwrap();
        let values = old(&[
            ("difficulty", "MEDIUM"),
            ("seed", "2202612231"),
            ("grid", &old_board()),
            ("show_timer", "false"),
        ]);
        store.import_old(values).unwrap();
        assert_eq!(store.game().unwrap().seed(), game.seed());
        assert_eq!(open(&directory).game().unwrap().seed(), game.seed());
        assert_eq!(open(&directory).settings(), Settings::default());
    }

    #[test]
    fn a_broken_old_game_does_not_lose_the_rest() {
        let directory = tempfile::tempdir().unwrap();
        let store = open(&directory);
        let values = old(&[
            ("difficulty", "EASY"),
            ("seed", "1"),
            ("grid", "broken"),
            ("date", TODAY),
            ("count_EASY", "3"),
            ("show_conflicts", "false"),
        ]);
        store.import_old(values).unwrap();
        assert!(store.game().is_none());
        assert!(!store.settings().show_conflicts);
        assert_eq!(store.new_game(Difficulty::Easy, TODAY.to_owned()).seed(), "1202612233");
    }

    #[test]
    fn a_new_installation_has_nothing_to_import() {
        let directory = tempfile::tempdir().unwrap();
        let store = open(&directory);
        store.import_old(HashMap::new()).unwrap();
        assert!(store.game().is_none());
        assert_eq!(fs::read_dir(directory.path()).unwrap().count(), 0);
    }

    #[test]
    fn broken_files_do_not_keep_the_player_from_starting_over() {
        let directory = tempfile::tempdir().unwrap();
        for name in [GAME_FILE, SETTINGS_FILE] {
            fs::write(directory.path().join(name), "{broken").unwrap();
        }
        let store = open(&directory);
        assert!(store.game().is_none());
        assert_eq!(store.settings(), Settings::default());
        store.new_game(Difficulty::Easy, TODAY.to_owned());
        assert!(open(&directory).game().is_some());
    }

    #[test]
    fn saved_games_look_like_this() {
        // Later versions have to be able to read these.
        let directory = tempfile::tempdir().unwrap();
        let game = format!(
            r#"{{"game":{{"difficulty":"medium","seed":"2202612231","board":"{}","elapsedMs":83500}},
                "today":{{"date":"{TODAY}","started":{{"medium":2}}}}}}"#,
            old_board()
        );
        fs::write(directory.path().join(GAME_FILE), game).unwrap();
        let settings = r#"{"showTimer":false}"#;
        fs::write(directory.path().join(SETTINGS_FILE), settings).unwrap();

        let store = open(&directory);
        assert_is_old_game(&store);
        assert_eq!(store.settings(), Settings { show_timer: false, ..Settings::default() });
        assert_eq!(store.game().unwrap().view().cells[0], Cell::Given { digit: 5 });
        assert_eq!(store.game().unwrap().erase(pos(0, 0), 0), crate::MoveResult::Nothing);
        assert_eq!(store.new_game(Difficulty::Medium, TODAY.to_owned()).seed(), "2202612232");
    }
}
