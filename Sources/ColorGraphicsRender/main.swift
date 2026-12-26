// SPDX-License-Identifier: Apache-2.0
import ColorGraphics
import ColorGraphicsCore
import ColorGraphicsSVG
import Foundation

// color-graphics-render
//   --catalog <specimens.json> --out <dir> [--specimen <id>]   render every admitted specimen
//   --context <context.json> --request <request.json> [--out <file.svg>] [--bind css-named-color]
//   --context <context.json> --export-dtcg <tokens.json> [--bind css-named-color]
//   --plain draws the plain finish, --notes adds the small print of a refined one, --dark takes a dark sheet
// Diagnostics go to standard error; the exit status is 1 if anything failed.

let usage = """
usage: color-graphics-render --catalog <specimens.json> --out <dir> [--specimen <id>] [--plain] [--notes] [--dark]
       color-graphics-render --context <context.json> --request <request.json> [--out <file.svg>] [--bind css-named-color]
       color-graphics-render --context <context.json> --export-dtcg <tokens.json> [--bind css-named-color]
"""

var options: [String: String] = [:]
var arguments = CommandLine.arguments.dropFirst()
while let flag = arguments.popFirst() {
    if ["--plain", "--notes", "--dark"].contains(flag) { options[String(flag.dropFirst(2))] = ""; continue }
    guard flag.hasPrefix("--"), let value = arguments.popFirst() else {
        FileHandle.standardError.write(Data((usage + "\n").utf8))
        exit(2)
    }
    options[String(flag.dropFirst(2))] = value
}

func read(_ path: String) -> Data {
    guard let data = FileManager.default.contents(atPath: path) else {
        FileHandle.standardError.write(Data("cannot read \(path)\n".utf8))
        exit(2)
    }
    return data
}

func report(_ prefix: String, _ diagnostics: [ColorDiagnostic]) {
    for d in diagnostics { FileHandle.standardError.write(Data("\(prefix): \(d)\n".utf8)) }
}

let finish = options["plain"] == nil ? ColorFinish.refined : .plain
let notes: Bool? = options["notes"] == nil ? nil : true
let sheet: SheetColors? = options["dark"] == nil ? nil : finish == .refined ? .refinedDark : .styled(background: "#1C1C1E", ink: "#F5F5F7", finish: .plain)

var failed = false
do {
    if let catalogPath = options["catalog"], let outDir = options["out"] {
        let catalog = try ColorSpecimenCatalog.decode(read(catalogPath))
        try FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)
        var rendered = 0, planned = 0
        for specimen in catalog.specimens where options["specimen"] == nil || options["specimen"] == specimen.id {
            do {
                let request = try ColorRequest.decode(specimen.request)
                let scene = try ColorGraphicsEngine.scene(for: request, in: catalog.context, sheet: sheet, finish: finish, showsNotes: notes)
                let svg = try SVGRenderer(idPrefix: "cg-").render(scene)
                try Data(svg.utf8).write(to: URL(fileURLWithPath: outDir).appendingPathComponent("\(specimen.id).svg"))
                report(specimen.id, scene.diagnostics.filter { $0.severity != .note })
                rendered += 1
            } catch let error as ColorGraphicsError where error.code == .plannedProfile {
                planned += 1
            } catch let error as ColorGraphicsError {
                report(specimen.id, error.diagnostics)
                failed = true
            }
        }
        print("rendered \(rendered) specimens, \(planned) belong to later waves")
    } else if let contextPath = options["context"], options["export-dtcg"] != nil || options["request"] != nil {
        var context = try ColorContext.decode(JSONValue.parse(read(contextPath)), ignoring: ["schemaVersion", "status", "note", "specimens"])
        switch options["bind"] {
        case nil: break
        case "css-named-color": context = try context.binding([ColorCatalog.cssNamedColors()])
        case let other?:
            FileHandle.standardError.write(Data("unknown catalogue \(other); built in: css-named-color\n".utf8))
            exit(2)
        }
        if let out = options["export-dtcg"] {
            let (document, notes) = try DTCG.export(context)
            report("export", notes)
            try Data((document.serialized() + "\n").utf8).write(to: URL(fileURLWithPath: out))
            exit(0)
        }
        let requestPath = options["request"]!
        let request = try ColorRequest.decode(read(requestPath))
        let scene = try ColorGraphicsEngine.scene(for: request, in: context, sheet: sheet, finish: finish, showsNotes: notes)
        report("request", scene.diagnostics)
        let svg = try SVGRenderer().render(scene)
        if let out = options["out"] {
            try Data(svg.utf8).write(to: URL(fileURLWithPath: out))
        } else {
            print(svg, terminator: "")
        }
    } else {
        FileHandle.standardError.write(Data((usage + "\n").utf8))
        exit(2)
    }
} catch let error as ColorGraphicsError {
    report("error", error.diagnostics)
    failed = true
} catch {
    FileHandle.standardError.write(Data("error: \(error)\n".utf8))
    failed = true
}
exit(failed ? 1 : 0)
