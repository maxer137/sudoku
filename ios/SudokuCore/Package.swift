// swift-tools-version: 6.0
import PackageDescription

// ../build-core.sh creates everything that this refers to.
let package = Package(
    name: "SudokuCore",
    platforms: [.iOS("26.0")],
    products: [.library(name: "SudokuCore", targets: ["SudokuCore"])],
    targets: [
        .target(name: "SudokuCore", dependencies: ["sudoku_coreFFI"]),
        .binaryTarget(name: "sudoku_coreFFI", path: "sudoku_coreFFI.xcframework"),
    ],
    // what the generated code is made for
    swiftLanguageModes: [.v5]
)
