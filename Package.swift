// swift-tools-version: 6.4
// SPDX-License-Identifier: Apache-2.0
import PackageDescription

// Swift-Color-Graphics is the colour specimen engine (swatches, palettes, colour tables, role boards, theme matrices).
// Colour identity and conversion come from Swift-Color. Like every engine it sits above Swift-DiagramKit:
//
//   Swift-Fonts → Swift-Typography ─┐
//                 Swift-Color ──────┴→ Swift-DesignTokens → Swift-DiagramKit → engines → Swift-Diagrams
//
// Targets (Design/Architecture.md §4):
//   ColorGraphicsCore  typed declarations, strict JSON decoding, sRGB codec, role resolution (CG01)
//   ColorGraphics      projections into a passive scene with measured labels (CG02)
//   ColorGraphicsSVG   deterministic SVG of a scene
//   color-graphics-render  command line renderer for requests and the specimen catalogue
let package = Package(
    name: "Swift-Color-Graphics",
    platforms: [.macOS(.v15), .iOS(.v18)],
    products: [
        .library(name: "ColorGraphicsCore", targets: ["ColorGraphicsCore"]),
        .library(name: "ColorGraphics", targets: ["ColorGraphics"]),
        .library(name: "ColorGraphicsSVG", targets: ["ColorGraphicsSVG"]),
        .executable(name: "color-graphics-render", targets: ["ColorGraphicsRender"]),
    ],
    dependencies: [
        .package(url: "https://github.com/ThorFuchs/Swift-Color.git", from: "0.1.1"),
    ],
    targets: [
        .target(name: "ColorGraphicsCore", dependencies: [
            .product(name: "ColorKit", package: "Swift-Color"),
        ], resources: [.copy("Resources/css-named-color.json")]),
        .target(name: "ColorGraphics", dependencies: ["ColorGraphicsCore"]),
        .target(name: "ColorGraphicsSVG", dependencies: ["ColorGraphics"]),
        .executableTarget(name: "ColorGraphicsRender", dependencies: ["ColorGraphicsCore", "ColorGraphics", "ColorGraphicsSVG"]),
        .testTarget(name: "ColorGraphicsTests", dependencies: [
            "ColorGraphicsCore", "ColorGraphics", "ColorGraphicsSVG",
            .product(name: "ColorKit", package: "Swift-Color"),
        ], exclude: ["Golden"]),
    ],
    swiftLanguageModes: [.v6]
)
