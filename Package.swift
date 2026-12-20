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
//   ColorGraphicsPDF   vector PDF of a scene with CoreGraphics (Apple platforms) (CG05)
//   ColorGraphicsDiagrams  the Swift-DiagramKit engine, language `color` (CG05)
//   color-graphics-render  command line renderer for requests and the specimen catalogue
let package = Package(
    name: "Swift-Color-Graphics",
    platforms: [.macOS(.v15), .iOS(.v18)],
    products: [
        .library(name: "ColorGraphicsCore", targets: ["ColorGraphicsCore"]),
        .library(name: "ColorGraphics", targets: ["ColorGraphics"]),
        .library(name: "ColorGraphicsSVG", targets: ["ColorGraphicsSVG"]),
        .library(name: "ColorGraphicsPDF", targets: ["ColorGraphicsPDF"]),
        .library(name: "ColorGraphicsDiagrams", targets: ["ColorGraphicsDiagrams"]),
        .executable(name: "color-graphics-render", targets: ["ColorGraphicsRender"]),
    ],
    dependencies: [
        .package(url: "https://github.com/ThorFuchs/Swift-Color.git", from: "0.1.1"),
        // 0.3.x like Swift-Diagram-Engine and the other engines (0.4 does not resolve next to Plot/Composition yet).
        .package(url: "https://github.com/ThorFuchs/Swift-DiagramKit.git", .upToNextMinor(from: "0.3.1")),
    ],
    targets: [
        .target(name: "ColorGraphicsCore", dependencies: [
            .product(name: "ColorKit", package: "Swift-Color"),
        ], resources: [.copy("Resources/css-named-color.json")]),
        .target(name: "ColorGraphics", dependencies: ["ColorGraphicsCore"]),
        .target(name: "ColorGraphicsSVG", dependencies: ["ColorGraphics"]),
        .target(name: "ColorGraphicsPDF", dependencies: ["ColorGraphics"]),
        .target(name: "ColorGraphicsDiagrams", dependencies: [
            "ColorGraphicsCore", "ColorGraphics", "ColorGraphicsSVG", "ColorGraphicsPDF",
            .product(name: "DiagramKit", package: "Swift-DiagramKit"),
        ]),
        .executableTarget(name: "ColorGraphicsRender", dependencies: ["ColorGraphicsCore", "ColorGraphics", "ColorGraphicsSVG"]),
        .testTarget(name: "ColorGraphicsTests", dependencies: [
            "ColorGraphicsCore", "ColorGraphics", "ColorGraphicsSVG",
            .product(name: "ColorKit", package: "Swift-Color"),
        ], exclude: ["Golden"]),
        .testTarget(name: "ColorGraphicsDiagramsTests", dependencies: [
            "ColorGraphicsDiagrams", "ColorGraphicsCore", "ColorGraphicsPDF",
            .product(name: "DiagramKit", package: "Swift-DiagramKit"),
        ]),
    ],
    swiftLanguageModes: [.v6]
)
