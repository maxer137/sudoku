use crate::board::{House, Pos};
use crate::check::{CheckResult, Problem, Symptom};
use crate::hint::{Hint, HintResult};
use crate::steps::Technique;

/// Advice that gets more specific with each of its steps, which are shown one at a time.
#[derive(Debug, Clone, PartialEq, Eq, uniffi::Record)]
pub struct Guidance {
    /// There is at least one.
    pub steps: Vec<GuidanceStep>,
    /// The technique this is about, if any, which the player can look up.
    pub technique: Option<Technique>,
    /// Whether this is a hint of which the player may say they already know it.
    pub can_skip: bool,
    /// Whether checking for mistakes is what to do next.
    pub suggests_check: bool,
}

/// One piece of advice, with the part of the board it's about.
#[derive(Debug, Clone, PartialEq, Eq, uniffi::Record)]
pub struct GuidanceStep {
    pub message: Message,
    pub areas: Vec<Area>,
}

#[derive(Debug, Clone, PartialEq, Eq, uniffi::Record)]
pub struct Area {
    /// For those who can't see it.
    pub place: Place,
    /// These form a rectangle.
    pub cells: Vec<Pos>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, uniffi::Enum)]
pub enum Place {
    House { house: House },
    Cell { pos: Pos },
}

/// What a step says. The apps put it in words, preferably only a few.
#[derive(Debug, Clone, Copy, PartialEq, Eq, uniffi::Enum)]
pub enum Message {
    /// The name of the technique to use.
    Use {
        technique: Technique,
    },
    LookHere,
    /// Where in this house does the digit go?
    WhereDoesItGo {
        digit: i32,
    },
    /// Where in this house can the digit still go?
    WhereCanItGo {
        digit: i32,
    },
    /// So where in this other house can the digit not go?
    WhereCanItNotGo,
    /// Which digit fits in this cell?
    WhatFitsHere,
    /// Which two digits fit in these two cells?
    WhatFitsTheseTwo,
    NoHint,
    /// The board has to be right before there can be hints.
    FixMistakeFirst,

    NoMistakes,
    CannotCheck,
    HasMistake,
    /// The digit is more than once in this house.
    Repeated {
        digit: i32,
    },
    /// There is no place left for the digit in this house, or there won't be later on.
    NoPlace {
        digit: i32,
        is_visible: bool,
    },
    /// No digit fits in this cell, or none will later on.
    NothingFits {
        is_visible: bool,
    },
    MistakeInThisBox,
    ThisIsWrong,
}

impl Message {
    fn everywhere(self) -> GuidanceStep {
        GuidanceStep { message: self, areas: Vec::new() }
    }

    fn at_houses(self, houses: &[House]) -> GuidanceStep {
        let area = |house: &House| Area {
            place: Place::House { house: *house },
            cells: house.cells().map(Pos::of).to_vec(),
        };
        GuidanceStep { message: self, areas: houses.iter().map(area).collect() }
    }

    fn at_cells(self, cells: &[Pos]) -> GuidanceStep {
        let area = |pos: &Pos| Area { place: Place::Cell { pos: *pos }, cells: vec![*pos] };
        GuidanceStep { message: self, areas: cells.iter().map(area).collect() }
    }
}

impl From<Vec<GuidanceStep>> for Guidance {
    fn from(steps: Vec<GuidanceStep>) -> Self {
        Self { steps, technique: None, can_skip: false, suggests_check: false }
    }
}

impl From<&HintResult> for Guidance {
    fn from(result: &HintResult) -> Self {
        match result {
            HintResult::Found(hint) => Self {
                steps: hint_steps(hint),
                technique: Some(hint.technique),
                can_skip: !hint.places_digit(),
                suggests_check: false,
            },
            HintResult::HasMistakes => {
                Self { suggests_check: true, ..vec![Message::FixMistakeFirst.everywhere()].into() }
            }
            HintResult::Unavailable => vec![Message::NoHint.everywhere()].into(),
        }
    }
}

/// Narrows down where to look, then what for.
fn hint_steps(hint: &Hint) -> Vec<GuidanceStep> {
    let technique = hint.technique;
    let digit = hint.digits.first().copied().unwrap_or_default();
    let (first, second) = hint.houses.split_at(1);
    let mut steps = vec![Message::Use { technique }.everywhere()];
    match technique {
        Technique::HiddenSingle => steps.extend([
            Message::LookHere.at_houses(first),
            Message::WhereDoesItGo { digit }.at_houses(first),
        ]),
        Technique::NakedSingle => steps.extend([
            Message::LookHere.at_houses(first),
            Message::WhatFitsHere.at_cells(&hint.cells),
        ]),
        Technique::LockedCandidates => steps.extend([
            Message::LookHere.at_houses(first),
            Message::WhereCanItGo { digit }.at_houses(first),
            Message::WhereCanItNotGo.at_houses(second),
        ]),
        Technique::NakedPair => steps.extend([
            Message::LookHere.at_houses(first),
            Message::WhatFitsTheseTwo.at_cells(&hint.cells),
        ]),
        Technique::XWing => steps.extend([
            Message::LookHere.at_houses(&hint.houses),
            Message::WhereCanItGo { digit }.at_houses(&hint.houses),
        ]),
    }
    steps
}

impl From<CheckResult> for Guidance {
    fn from(result: CheckResult) -> Self {
        match result {
            CheckResult::Correct => vec![Message::NoMistakes.everywhere()].into(),
            CheckResult::Unavailable => vec![Message::CannotCheck.everywhere()].into(),
            CheckResult::Mistake { symptom, pos } => {
                let mut steps = vec![Message::HasMistake.everywhere()];
                steps.extend(symptom.map(symptom_step));
                let its_box = pos.cell().map(House::box_of);
                steps.push(Message::MistakeInThisBox.at_houses(its_box.as_slice()));
                steps.push(Message::ThisIsWrong.at_cells(&[pos]));
                steps.into()
            }
        }
    }
}

fn symptom_step(Symptom { problem, is_visible }: Symptom) -> GuidanceStep {
    match problem {
        Problem::Repeated { house, digit } => {
            Message::Repeated { digit: digit.into() }.at_houses(&[house])
        }
        Problem::NoPlace { house, digit } => {
            Message::NoPlace { digit: digit.into(), is_visible }.at_houses(&[house])
        }
        Problem::NoDigit { cell } => Message::NothingFits { is_visible }.at_cells(&[Pos::of(cell)]),
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::board::HouseKind;
    use crate::board::tests::pos;

    fn messages(guidance: &Guidance) -> Vec<Message> {
        guidance.steps.iter().map(|step| step.message).collect()
    }

    #[test]
    fn locked_candidates_go_from_one_house_to_the_other() {
        let (its_box, row) = (House::box_of(0), House::new(HouseKind::Row, 1));
        let hint = Hint {
            technique: Technique::LockedCandidates,
            houses: vec![its_box, row],
            cells: vec![pos(1, 0), pos(1, 2)],
            digits: vec![7],
        };
        let guidance = Guidance::from(&HintResult::Found(hint));
        assert_eq!(
            messages(&guidance),
            [
                Message::Use { technique: Technique::LockedCandidates },
                Message::LookHere,
                Message::WhereCanItGo { digit: 7 },
                Message::WhereCanItNotGo,
            ]
        );
        assert_eq!(guidance.steps[0].areas, []);
        assert_eq!(guidance.steps[2].areas[0].place, Place::House { house: its_box });
        let expected: Vec<_> = (0..9).map(|col| pos(1, col)).collect();
        assert_eq!(guidance.steps[3].areas[0].cells, expected);
        assert!(guidance.can_skip && !guidance.suggests_check);
    }

    #[test]
    fn hints_that_place_a_digit_cannot_be_skipped() {
        let hint = Hint {
            technique: Technique::NakedSingle,
            houses: vec![House::box_of(0)],
            cells: vec![pos(1, 1)],
            digits: Vec::new(),
        };
        let guidance = Guidance::from(&HintResult::Found(hint));
        assert!(!guidance.can_skip);
        assert_eq!(guidance.steps[2].areas[0].place, Place::Cell { pos: pos(1, 1) });
    }

    #[test]
    fn a_mistake_is_narrowed_down() {
        let problem = Problem::NoPlace { house: House::box_of(0), digit: 3 };
        let symptom = Some(Symptom { problem, is_visible: false });
        let guidance = Guidance::from(CheckResult::Mistake { symptom, pos: pos(4, 4) });
        assert_eq!(
            messages(&guidance),
            [
                Message::HasMistake,
                Message::NoPlace { digit: 3, is_visible: false },
                Message::MistakeInThisBox,
                Message::ThisIsWrong,
            ]
        );
        assert_eq!(guidance.steps[2].areas[0].place, Place::House { house: House::box_of(40) });
    }

    #[test]
    fn mistakes_come_before_hints() {
        assert!(Guidance::from(&HintResult::HasMistakes).suggests_check);
        assert!(!Guidance::from(&HintResult::Unavailable).suggests_check);
    }
}
