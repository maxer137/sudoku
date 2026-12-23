# Sudoku

A Sudoku app for Android and iOS, with three difficulties, notes, hints and a check for mistakes. It works offline and
keeps everything on the device.

## How it is put together

| Directory | What is in it |
| --------- | ------------- |
| `core` | Everything that is the same on every platform, in Rust: the board, solver, puzzle generation, hints, mistake check, timer, saved games and settings |
| `core/uniffi-bindgen` | Generates the code to use the core from other languages, using [UniFFI](https://mozilla.github.io/uniffi-rs/) |
| `android` | The Android app, in Kotlin with Jetpack Compose: the screens, and where to keep files |
| `ios` | The iOS app, in Swift with SwiftUI: the same for iPhones and iPads |

Every platform has a directory of its own, with everything that only that platform needs. An app for another one only
needs its own screens, and possibly its own `Storage`. The core also compiles to WebAssembly.

Texts are part of the apps. The core only says what to tell the player, such as `Message::NoPlace`.

### Things that have to stay the same

- **Puzzles:** the same difficulty and day give the same puzzles on every platform and in every version. The tests in
  `core/src/puzzle.rs` compare them to fixed grids. If those fail, change the code rather than the grids.
- **Saved games and settings:** the core keeps them in `game.json` and `settings.json`, and has to be able to read those
  of older versions. Versions without the core used `SharedPreferences` and `UserDefaults`. The first time that the app
  opens after updating from one of those, `Store::import_old` takes over what is in there.
- **The application id, bundle id and signing key:** devices don't see it as an update otherwise.

## Building

You need [Rust](https://rustup.rs) for every platform. The core can be tested without anything else, from the top
directory:

```
cargo test
cargo check -p sudoku-core --target wasm32-unknown-unknown   # Check that it still works for the web
```

### Android

This needs the targets for Android, and NDK 30.0.16248370 from the SDK Manager of Android Studio:

```
rustup target add aarch64-linux-android armv7-linux-androideabi i686-linux-android x86_64-linux-android
```

Then open the directory `android` in Android Studio and press Run, or use the command line:

```
cd android
./gradlew assembleDebug                # app/build/outputs/apk/debug/app-debug.apk
./gradlew installDebug                 # Install on a connected device
./gradlew connectedDebugAndroidTest    # Test on a connected device. This removes the app from it afterwards!
```

`android/release.sh` publishes a release on GitHub. With `--dry-run` it only builds and signs one.

### iOS

This needs a Mac with Apple silicon and Xcode 26.4 or newer. Compile the core first, and again after every change to it:

```
ios/build-core.sh
```

Then open `ios/Sudoku.xcodeproj` and press Run, or Test.

## License

GPL-3.0-or-later, with an exception for app stores. See [NOTICE](NOTICE) and [LICENSE](LICENSE).

See [COMMIT_GUIDELINES.md](COMMIT_GUIDELINES.md) for how to write commits.
