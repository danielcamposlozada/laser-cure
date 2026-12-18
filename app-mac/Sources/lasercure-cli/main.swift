import Foundation
import LaserCoreKit

// Uso:
//   lasercure-cli --mapas DIR --crudo ENTRADA.ARW SALIDA.ARW   (corrige sin chequeos, para pruebas)
//   lasercure-cli --mapas DIR FOTOS_O_CARPETAS...              (igual que la app)
var args = Array(CommandLine.arguments.dropFirst())
var mapDir = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("mapas")
if let i = args.firstIndex(of: "--mapas") { mapDir = URL(fileURLWithPath: args[i + 1]); args.removeSubrange(i...(i + 1)) }
let engine = Engine(mapDirs: [mapDir])
if args.first == "--crudo", args.count == 3 {
    let d = try Data(contentsOf: URL(fileURLWithPath: args[1]))
    let r = try ARW.parse(d)
    let m = try SpotMap(url: mapDir.appendingPathComponent("\(r.model).lcmap"))
    let t = Date()
    let out = engine.correct(d, r, m)
    print("modelo \(r.model) manchas presentes: \(engine.hasSpots(d, r, m)) tiempo \(String(format: "%.2f", Date().timeIntervalSince(t)))s")
    try out.write(to: URL(fileURLWithPath: args[2]))
} else {
    let files = Engine.collect(args.map { URL(fileURLWithPath: $0) })
    for (i, f) in files.enumerated() {
        print("[\(i + 1)/\(files.count)] \(f.lastPathComponent): \(engine.process(f, keepOriginal: true).label)")
    }
}
