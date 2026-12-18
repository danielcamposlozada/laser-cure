import Foundation

// MARK: - Mapa de manchas (.lcmap)

public struct SpotWindow {
    public let y0, y1, x0, x1: Int
    public var h: Int { y1 - y0 }
    public var w: Int { x1 - x0 }
    let mask: [Bool], label: [UInt8], healthy: [Bool], gain: [Double]
    let nLabels: Int
}

public struct SpotMap {
    public let model: String
    public let height: Int, width: Int
    public let windows: [SpotWindow]

    public init(url: URL) throws {
        let d = try Data(contentsOf: url)
        guard d.count > 16, String(decoding: d.prefix(4), as: UTF8.self) == "LCM1" else {
            throw NSError(domain: "LaserCure", code: 1, userInfo: [NSLocalizedDescriptionKey: L("Invalid map", "Mapa inválido")])
        }
        var p = 4
        func u32() -> Int { defer { p += 4 }; return d.u32(p) }
        func i32() -> Int { Int(Int32(bitPattern: UInt32(u32()))) }
        height = u32(); width = u32()
        let ml = u32(); model = String(decoding: d[(d.startIndex + p)..<(d.startIndex + p + ml)], as: UTF8.self); p += ml
        let n = u32()
        var ws: [SpotWindow] = []
        for _ in 0..<n {
            let y0 = i32(), y1 = i32(), x0 = i32(), x1 = i32()
            let c = (y1 - y0) * (x1 - x0)
            let base = d.startIndex + p
            let mask = (0..<c).map { d[base + $0] != 0 }
            let label = (0..<c).map { d[base + c + $0] }
            let healthy = (0..<c).map { d[base + 2 * c + $0] != 0 }
            var gain = [Double](repeating: 1, count: c)
            d.withUnsafeBytes { raw in
                for i in 0..<c {
                    gain[i] = Double(Float(bitPattern: raw.loadUnaligned(fromByteOffset: p + 3 * c + 4 * i, as: UInt32.self).littleEndian))
                }
            }
            p += 3 * c + 4 * c
            ws.append(SpotWindow(y0: y0, y1: y1, x0: x0, x1: x1, mask: mask, label: label, healthy: healthy,
                                 gain: gain, nLabels: Int(label.max() ?? 0)))
        }
        windows = ws
    }
}

// MARK: - Utilidades numéricas (iguales a scipy/numpy)

/// Plano 2D de doubles.
struct Plane {
    var h: Int, w: Int, v: [Double]
    init(h: Int, w: Int, fill: Double = 0) { self.h = h; self.w = w; v = [Double](repeating: fill, count: h * w) }
    subscript(y: Int, x: Int) -> Double { get { v[y * w + x] } set { v[y * w + x] = newValue } }
    static func * (a: Plane, b: Plane) -> Plane { var r = a; for i in r.v.indices { r.v[i] *= b.v[i] }; return r }
}

/// scipy.ndimage.gaussian_filter(mode='reflect', truncate=4.0)
func gaussian(_ p: Plane, _ sigma: Double) -> Plane {
    let r = Int(4.0 * sigma + 0.5)
    var k = (-r...r).map { exp(-0.5 * Double($0 * $0) / (sigma * sigma)) }
    let s = k.reduce(0, +); k = k.map { $0 / s }
    func refl(_ i: Int, _ n: Int) -> Int {
        var j = i; let period = 2 * n
        j = ((j % period) + period) % period
        return j < n ? j : period - j - 1
    }
    var tmp = Plane(h: p.h, w: p.w)
    for y in 0..<p.h { for x in 0..<p.w {
        var acc = 0.0
        for t in -r...r { acc += k[t + r] * p.v[y * p.w + refl(x + t, p.w)] }
        tmp.v[y * p.w + x] = acc
    } }
    var out = Plane(h: p.h, w: p.w)
    for y in 0..<p.h { for x in 0..<p.w {
        var acc = 0.0
        for t in -r...r { acc += k[t + r] * tmp.v[refl(y + t, p.h) * p.w + x] }
        out.v[y * p.w + x] = acc
    } }
    return out
}

func median(_ a: [Double]) -> Double {
    let s = a.sorted(); let n = s.count
    return n % 2 == 1 ? s[n / 2] : (s[n / 2 - 1] + s[n / 2]) / 2
}

// MARK: - Motor de corrección

public enum Outcome: Equatable {
    case fixed, alreadyFixed, skipped(String), failed(String)
    public var label: String {
        switch self {
        case .fixed: return L("Fixed", "Corregida")
        case .alreadyFixed: return L("Already fixed", "Ya estaba corregida")
        case .skipped(let m): return L("Skipped: \(m)", "Salteada: \(m)")
        case .failed(let m): return "Error: \(m)"
        }
    }
}

public final class Engine {
    static let black = 512.0, white = 16383.0
    public static let originalsFolder = L("Originals (with spots)", "Originales (con manchas)")
    /// Both names, so folders made in either language are skipped and found.
    public static let originalsFolderNames = ["Originales (con manchas)", "Originals (with spots)"]
    static let xattrName = "com.quitarmanchas.corregido"

    private var maps: [String: SpotMap?] = [:]
    private let mapDirs: [URL]

    public init(mapDirs: [URL]) { self.mapDirs = mapDirs }

    func map(for model: String) -> SpotMap? {
        if let m = maps[model] { return m }
        var found: SpotMap? = nil
        for dir in mapDirs {
            let u = dir.appendingPathComponent("\(model).lcmap")
            if FileManager.default.fileExists(atPath: u.path), let m = try? SpotMap(url: u) { found = m; break }
        }
        maps[model] = found
        return found
    }

    public var knownModels: [String] {
        mapDirs.flatMap { (try? FileManager.default.contentsOfDirectory(atPath: $0.path)) ?? [] }
            .filter { $0.hasSuffix(".lcmap") }.map { String($0.dropLast(6)) }
    }

    /// Lee los códigos de 11 bits de una ventana.
    static func readWindow(_ d: Data, _ r: ARWInfo, _ wdw: SpotWindow) -> [Int] {
        var codes = [Int](repeating: 0, count: wdw.h * wdw.w)
        d.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
            let base = raw.bindMemory(to: UInt8.self).baseAddress!
            for row in wdw.y0..<wdw.y1 {
                let rowOff = r.offset + row * r.width + wdw.x0
                for k in 0..<(wdw.w / 16) {
                    let dec = ARW.decodeBlock(base + rowOff + 16 * k)
                    let g = k / 2, par = k % 2
                    for i in 0..<16 { codes[(row - wdw.y0) * wdw.w + g * 32 + par + 2 * i] = dec[i] }
                }
            }
        }
        return codes
    }

    /// Divide la ventana en sus 4 planos de color (como lin[dy::2, dx::2]).
    static func planes<T>(_ a: [T], _ h: Int, _ w: Int, _ body: (Int, Int, Int, Int) -> Void) {
        for dy in 0..<2 { for dx in 0..<2 { body(dy, dx, (h - dy + 1) / 2, (w - dx + 1) / 2) } }
    }

    static func sub(_ a: [Double], _ w: Int, _ dy: Int, _ dx: Int, _ ph: Int, _ pw: Int) -> Plane {
        var p = Plane(h: ph, w: pw)
        for y in 0..<ph { for x in 0..<pw { p.v[y * pw + x] = a[(dy + 2 * y) * w + dx + 2 * x] } }
        return p
    }

    static func adjustExcess(_ p: [Double], _ g: [Double], _ target: [Double]) -> Double {
        let meta = median(target)
        func med(_ s: Double) -> Double { median(zip(p, g).map { $0 / (1 + ($1 - 1) * s) }) }
        var lo = 0.2, hi = 2.5
        if med(hi) > meta { return hi }
        if med(lo) < meta { return lo }
        for _ in 0..<25 { let s = (lo + hi) / 2; if med(s) > meta { lo = s } else { hi = s } }
        return (lo + hi) / 2
    }

    /// ¿Siguen las manchas fuertes ahí? (evita corregir dos veces)
    public func hasSpots(_ d: Data, _ r: ARWInfo, _ m: SpotMap) -> Bool {
        var ratios: [Double] = []
        for wdw in m.windows where wdw.gain.contains(where: { $0 > 2.5 }) {
            let lin = Engine.readWindow(d, r, wdw).map { Double(r.curve[$0 << 1]) - Engine.black }
            Engine.planes(lin, wdw.h, wdw.w) { dy, dx, ph, pw in
                let p = Engine.sub(lin, wdw.w, dy, dx, ph, pw)
                var ok = Plane(h: ph, w: pw), strong = [Bool](repeating: false, count: ph * pw)
                for y in 0..<ph { for x in 0..<pw {
                    let i = (dy + 2 * y) * wdw.w + dx + 2 * x
                    ok.v[y * pw + x] = wdw.mask[i] ? 0 : 1
                    strong[y * pw + x] = wdw.mask[i] && wdw.gain[i] > 2.5
                } }
                let num = gaussian(p * ok, 4), den = gaussian(ok, 4)
                for i in 0..<(ph * pw) where strong[i] {
                    let bg = num.v[i] / max(den.v[i], 1e-3)
                    if bg > 60 && p.v[i] + Engine.black < Engine.white * 0.95 { ratios.append(p.v[i] / bg) }
                }
            }
        }
        if ratios.count < 30 { return true }
        return median(ratios) > 1.6
    }

    /// Devuelve el archivo corregido (solo cambian los bloques afectados).
    public func correct(_ d: Data, _ r: ARWInfo, _ m: SpotMap) -> Data {
        var out = d
        let curve = r.curve
        let codesCurve = (0..<0x800).map { curve[$0 << 1] }
        func inv(_ v: Double) -> Int {
            // searchsorted 'left' + elegir el más cercano (empate -> el menor), como numpy
            var lo = 0, hi = codesCurve.count
            while lo < hi { let mid = (lo + hi) / 2; if Double(codesCurve[mid]) < v { lo = mid + 1 } else { hi = mid } }
            let i = min(max(lo, 1), 0x7FF)
            let a = Double(codesCurve[i - 1]), b = Double(codesCurve[i])
            return abs(v - a) <= abs(b - v) ? i - 1 : i
        }
        let maxLin = Double(curve[0xFFF])
        for wdw in m.windows {
            let codes = Engine.readWindow(d, r, wdw)
            let lin = codes.map { Double(curve[$0 << 1]) - Engine.black }
            var nuevo = lin
            Engine.planes(lin, wdw.h, wdw.w) { dy, dx, ph, pw in
                let p = Engine.sub(lin, wdw.w, dy, dx, ph, pw)
                let n = ph * pw
                var ok = Plane(h: ph, w: pw), sn = Plane(h: ph, w: pw)
                var mm = [Bool](repeating: false, count: n), gg = [Double](repeating: 1, count: n), lb = [UInt8](repeating: 0, count: n)
                var idx = [Int](repeating: 0, count: n)
                for y in 0..<ph { for x in 0..<pw {
                    let i = (dy + 2 * y) * wdw.w + dx + 2 * x, j = y * pw + x
                    idx[j] = i; mm[j] = wdw.mask[i]; gg[j] = max(wdw.gain[i], 1)
                    ok.v[j] = wdw.mask[i] ? 0 : 1; sn.v[j] = wdw.healthy[i] ? 1 : 0; lb[j] = wdw.label[i]
                } }
                guard mm.contains(true) else { return }
                let vn = gaussian(p * ok, 2.5), vd = gaussian(ok, 2.5)
                let en = gaussian(p * sn, 4), ed = gaussian(sn, 4)
                var entorno = [Double](repeating: 0, count: n)
                for j in 0..<n { entorno[j] = en.v[j] / max(ed.v[j], 1e-3) }
                var escala = [Double](repeating: 1, count: n)
                if wdw.nLabels > 0 {
                    for b in 1...wdw.nLabels {
                        var fp: [Double] = [], fg: [Double] = [], fe: [Double] = []
                        var sel: [Int] = []
                        for j in 0..<n where mm[j] && Int(lb[j]) == b {
                            sel.append(j)
                            if gg[j] > 1.5 && p.v[j] + Engine.black < Engine.white * 0.95 && entorno[j] > 20 {
                                fp.append(p.v[j]); fg.append(gg[j]); fe.append(entorno[j])
                            }
                        }
                        if fp.count >= 4 {
                            let s = Engine.adjustExcess(fp, fg, fe)
                            for j in sel { escala[j] = s }
                        }
                    }
                }
                let w5 = gaussian(sn, 5), m5 = gaussian(p * sn, 5), q5 = gaussian(p * p * sn, 5)
                for j in 0..<n where mm[j] {
                    var res = p.v[j] / (1 + (gg[j] - 1) * escala[j])
                    if p.v[j] + Engine.black >= Engine.white * 0.97 { res = vn.v[j] / max(vd.v[j], 1e-3) }
                    if w5.v[j] > 0.05 {
                        let media = m5.v[j] / max(w5.v[j], 1e-3)
                        let desv = sqrt(max(q5.v[j] / max(w5.v[j], 1e-3) - media * media, 0))
                        res = min(max(res, media - 2.5 * desv), media + 2.5 * desv)
                    }
                    nuevo[idx[j]] = res
                }
            }
            var nc = codes
            var touched = Set<Int>()   // fila * 1000 + grupo * 2 + paridad
            for i in 0..<(wdw.h * wdw.w) where wdw.mask[i] {
                nc[i] = inv(min(max(nuevo[i] + Engine.black, 0), maxLin))
                let yy = i / wdw.w, xx = i % wdw.w
                touched.insert(yy * 1000 + (xx / 32) * 2 + (xx & 1))
            }
            out.withUnsafeMutableBytes { (raw: UnsafeMutableRawBufferPointer) in
                let base = raw.bindMemory(to: UInt8.self).baseAddress!
                for t in touched {
                    let yy = t / 1000, g = (t % 1000) / 2, par = t % 2
                    let vals = (0..<16).map { nc[yy * wdw.w + g * 32 + par + 2 * $0] }
                    let off = r.offset + (wdw.y0 + yy) * r.width + wdw.x0 + g * 32 + par * 16
                    let enc = ARW.encodeBlock(vals)
                    for k in 0..<16 { base[off + k] = enc[k] }
                }
            }
        }
        return out
    }

    // MARK: archivos

    static func isMarked(_ url: URL) -> Bool {
        getxattr(url.path, xattrName, nil, 0, 0, 0) >= 0
    }
    static func mark(_ url: URL) {
        let v: [UInt8] = [0x31]
        _ = setxattr(url.path, xattrName, v, 1, 0, 0)
    }

    public func process(_ url: URL, keepOriginal: Bool) -> Outcome {
        if Engine.isMarked(url) { return .alreadyFixed }
        guard let d = try? Data(contentsOf: url) else { return .failed(L("couldn't read the file", "no se pudo leer")) }
        let r: ARWInfo
        do { r = try ARW.parse(d) } catch { return .skipped(error.localizedDescription) }
        guard let m = map(for: r.model) else { return .skipped(L("no map for camera \(r.model)", "no hay mapa para la cámara \(r.model)")) }
        guard m.height == r.height, m.width == r.width else { return .skipped(L("sensor size doesn't match the map", "tamaño de sensor distinto al del mapa")) }
        if !hasSpots(d, r, m) { Engine.mark(url); return .alreadyFixed }
        let fixed = correct(d, r, m)
        let fm = FileManager.default
        do {
            if keepOriginal {
                let dir = url.deletingLastPathComponent().appendingPathComponent(Engine.originalsFolder)
                try fm.createDirectory(at: dir, withIntermediateDirectories: true)
                let dest = dir.appendingPathComponent(url.lastPathComponent)
                if !fm.fileExists(atPath: dest.path) { try fm.copyItem(at: url, to: dest) }
            }
            let attrs = try? fm.attributesOfItem(atPath: url.path)
            let tmp = url.deletingLastPathComponent().appendingPathComponent("." + url.lastPathComponent + ".lasercure-tmp")
            try fixed.write(to: tmp)
            if let attrs = attrs {
                try? fm.setAttributes([.modificationDate: attrs[.modificationDate] as Any,
                                       .posixPermissions: attrs[.posixPermissions] as Any], ofItemAtPath: tmp.path)
            }
            _ = try fm.replaceItemAt(url, withItemAt: tmp)
            Engine.mark(url)
            return .fixed
        } catch {
            return .failed(error.localizedDescription)
        }
    }

    /// Junta todos los .ARW de archivos y carpetas (recursivo, sin la carpeta de originales).
    public static func collect(_ urls: [URL]) -> [URL] {
        var out: [URL] = []
        let fm = FileManager.default
        for u in urls {
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: u.path, isDirectory: &isDir) else { continue }
            if isDir.boolValue {
                guard let en = fm.enumerator(at: u, includingPropertiesForKeys: [.isDirectoryKey],
                                             options: [.skipsHiddenFiles]) else { continue }
                for case let f as URL in en {
                    if Engine.originalsFolderNames.contains(f.lastPathComponent) { en.skipDescendants(); continue }
                    if f.pathExtension.lowercased() == "arw" { out.append(f) }
                }
            } else if u.pathExtension.lowercased() == "arw" {
                out.append(u)
            }
        }
        return out.sorted { $0.path < $1.path }
    }
}
