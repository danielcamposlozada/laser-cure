import Foundation

/// Lectura y escritura de bloques Sony ARW2 comprimidos (16 bytes = 16 píxeles del mismo color).
/// Traducción directa de quitar_manchas/arw2.py; decodifica igual que LibRaw.
public struct ARWInfo {
    public let offset: Int
    public let width: Int
    public let height: Int
    public let model: String
    public let curve: [Int]   // 0x10000 entradas
}

public enum ARWError: LocalizedError {
    case notTIFF, notCompressedSony, truncated
    public var errorDescription: String? {
        switch self {
        case .notTIFF: return L("Not an ARW file", "No es un archivo ARW")
        case .notCompressedSony: return L("Not a compressed Sony ARW", "No es un ARW comprimido de Sony")
        case .truncated: return L("Incomplete file", "Archivo incompleto")
        }
    }
}

extension Data {
    @inline(__always) func u16(_ o: Int) -> Int { Int(self[startIndex + o]) | Int(self[startIndex + o + 1]) << 8 }
    @inline(__always) func u32(_ o: Int) -> Int { u16(o) | u16(o + 2) << 16 }
}

public enum ARW {
    public static func parse(_ d: Data) throws -> ARWInfo {
        guard d.count > 8, d[d.startIndex] == 0x49, d[d.startIndex + 1] == 0x49,
              d[d.startIndex + 2] == 0x2A, d[d.startIndex + 3] == 0 else { throw ARWError.notTIFF }
        var seen = Set<Int>()
        var curvePts: [Int]? = nil
        var model = ""
        var raws: [(comp: Int, w: Int, h: Int, off: Int)] = []

        func vals(_ typ: Int, _ cnt: Int, _ val: Int, _ voff: Int) -> [Int] {
            let sz: Int; switch typ { case 1, 7: sz = 1; case 3: sz = 2; default: sz = 4 }
            let src = sz * cnt <= 4 ? voff : val
            guard src >= 0, src + sz * cnt <= d.count else { return [] }
            return (0..<cnt).map { i in
                switch sz { case 1: return Int(d[d.startIndex + src + i]); case 2: return d.u16(src + 2 * i); default: return d.u32(src + 4 * i) }
            }
        }
        func walk(_ start: Int) {
            var off = start
            while off != 0, !seen.contains(off), off + 2 <= d.count {
                seen.insert(off)
                let n = d.u16(off)
                guard off + 2 + 12 * n + 4 <= d.count else { return }
                var e: [Int: (Int, Int, Int, Int)] = [:]
                for i in 0..<n {
                    let b = off + 2 + 12 * i
                    e[d.u16(b)] = (d.u16(b + 2), d.u32(b + 4), d.u32(b + 8), b + 8)
                }
                let nxt = d.u32(off + 2 + 12 * n)
                if let s = e[0x14A] { for so in vals(s.0, s.1, s.2, s.3) { walk(so) } }
                if let m = e[0x110], model.isEmpty {
                    let src = m.1 <= 4 ? m.3 : m.2
                    if src + m.1 <= d.count {
                        let bytes = d[(d.startIndex + src)..<(d.startIndex + src + m.1)].prefix { $0 != 0 }
                        model = String(decoding: bytes, as: UTF8.self).trimmingCharacters(in: .whitespaces)
                    }
                }
                if let c = e[0x7010] { curvePts = vals(c.0, c.1, c.2, c.3) }
                if let c = e[0x103], let so = e[0x111], let w = e[0x100], let h = e[0x101] {
                    raws.append((vals(c.0, c.1, c.2, c.3).first ?? 0, vals(w.0, w.1, w.2, w.3).first ?? 0,
                                 vals(h.0, h.1, h.2, h.3).first ?? 0, vals(so.0, so.1, so.2, so.3).first ?? 0))
                }
                off = nxt
            }
        }
        walk(d.u32(4))
        guard let r = raws.filter({ $0.comp == 32767 }).max(by: { $0.w * $0.h < $1.w * $1.h }) else {
            throw ARWError.notCompressedSony
        }
        guard r.off + r.w * r.h <= d.count else { throw ARWError.truncated }
        return ARWInfo(offset: r.off, width: r.w, height: r.h, model: model, curve: makeCurve(curvePts))
    }

    static func makeCurve(_ pts: [Int]?) -> [Int] {
        var curve = Array(0..<0x10000)
        var sc = [0, 0, 0, 0, 0, 4095]
        if let p = pts, p.count >= 4 { for c in 0..<4 { sc[c + 1] = (p[c] >> 2) & 0xFFF } }
        for i in 0..<5 where sc[i] + 1 <= sc[i + 1] {
            for j in (sc[i] + 1)...sc[i + 1] { curve[j] = curve[j - 1] + (1 << i) }
        }
        return curve
    }

    /// Decodifica un bloque de 16 bytes -> 16 códigos de 11 bits.
    public static func decodeBlock(_ b: UnsafePointer<UInt8>) -> [Int] {
        var lo: UInt64 = 0, hi: UInt64 = 0
        for i in 0..<8 { lo |= UInt64(b[i]) << (8 * UInt64(i)); hi |= UInt64(b[8 + i]) << (8 * UInt64(i)) }
        func bit(_ p: Int) -> Int { let q = min(p, 127); return Int(q < 64 ? (lo >> UInt64(q)) & 1 : (hi >> UInt64(q - 64)) & 1) }
        func field(_ s: Int, _ n: Int) -> Int { var v = 0; for k in 0..<n { v |= bit(s + k) << k }; return v }
        let mx = field(0, 11), mn = field(11, 11), imax = field(22, 4), imin = field(26, 4)
        var sh = 0; while sh < 4 && (0x80 << sh) <= mx - mn { sh += 1 }
        var out = [Int](repeating: 0, count: 16); var pos = 30
        for i in 0..<16 {
            if i == imax { out[i] = mx }
            else if i == imin { out[i] = mn }
            else { out[i] = min((field(pos, 7) << sh) + mn, 0x7FF); pos += 7 }
        }
        return out
    }

    /// Codifica 16 códigos de 11 bits -> 16 bytes (igual que arw2.encode_block).
    public static func encodeBlock(_ v0: [Int]) -> [UInt8] {
        let v = v0.map { min(max($0, 0), 0x7FF) }
        var mx = v.max()!, mn = v.min()!
        let imax = v.firstIndex(of: mx)!; var imin = v.firstIndex(of: mn)!
        if imin == imax { imin = (imax + 1) % 16; mn = v[imax]; mx = v[imax] }
        var sh = 0; while sh < 4 && (0x80 << sh) <= mx - mn { sh += 1 }
        var lo: UInt64 = UInt64(mx) | UInt64(mn) << 11 | UInt64(imax) << 22 | UInt64(imin) << 26
        var hi: UInt64 = 0; var pos = 30
        for (i, x) in v.enumerated() where i != imax && i != imin {
            let d = UInt64(max(0, min((x - mn + ((1 << sh) >> 1)) >> sh, 0x7F)))
            if pos + 7 <= 64 { lo |= d << UInt64(pos) }
            else if pos >= 64 { hi |= d << UInt64(pos - 64) }
            else { lo |= d << UInt64(pos); hi |= d >> UInt64(64 - pos) }
            pos += 7
        }
        return (0..<8).map { UInt8((lo >> (8 * UInt64($0))) & 0xFF) } + (0..<8).map { UInt8((hi >> (8 * UInt64($0))) & 0xFF) }
    }
}
