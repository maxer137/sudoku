#!/usr/bin/env bash
# Compiles the core for iOS and generates the Swift code to use it with, both
# in SudokuCore. Run this on a Mac before opening the project for the first
# time, and again after every change to the core.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

die() { echo "error: $*" >&2; exit 1; }

[ "$(uname)" = Darwin ] || die "this needs Xcode, so it only works on a Mac"
command -v cargo > /dev/null || die "install Rust first, see https://rustup.rs"
xcrun --sdk iphoneos --show-sdk-path > /dev/null || die "install Xcode first"

# Devices, and the simulator of a Mac with Apple silicon.
targets=(aarch64-apple-ios aarch64-apple-ios-sim)
rustup target add "${targets[@]}"

# The same as in the Xcode project.
IPHONEOS_DEPLOYMENT_TARGET=$(sed -nE 's/.*IPHONEOS_DEPLOYMENT_TARGET = ([0-9.]+);.*/\1/p' \
    ios/Sudoku.xcodeproj/project.pbxproj | sort -u | head -n 1)
export IPHONEOS_DEPLOYMENT_TARGET
[ -n "$IPHONEOS_DEPLOYMENT_TARGET" ] || die "could not read the deployment target"

for target in "${targets[@]}"; do
    cargo rustc --release --locked --package sudoku-core --lib --crate-type staticlib --target "$target"
done

generated=target/swift
rm -rf "$generated"
# This only looks at the names in the library, so a build for the Mac will do.
cargo build --locked --package sudoku-core
cargo run --locked --package uniffi-bindgen -- generate \
    --library target/debug/libsudoku_core.dylib --language swift --no-format --out-dir "$generated"

mkdir "$generated/headers"
mv "$generated/sudoku_coreFFI.h" "$generated/headers/"
mv "$generated/sudoku_coreFFI.modulemap" "$generated/headers/module.modulemap"

package=ios/SudokuCore
framework="$package/sudoku_coreFFI.xcframework"
rm -rf "$framework"
arguments=()
for target in "${targets[@]}"; do
    arguments+=(-library "target/$target/release/libsudoku_core.a" -headers "$generated/headers")
done
xcodebuild -create-xcframework "${arguments[@]}" -output "$framework"

mkdir -p "$package/Sources/SudokuCore"
mv "$generated/sudoku_core.swift" "$package/Sources/SudokuCore/"
echo "Done, now open ios/Sudoku.xcodeproj"
