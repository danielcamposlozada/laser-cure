"""Lectura/escritura in-place de bloques Sony ARW2 comprimidos (sin dependencias raras)."""
import struct, numpy as np

def _ifd_entries(buf, off, le='<'):
    n = struct.unpack_from(le+'H', buf, off)[0]; ents = {}
    for i in range(n):
        tag, typ, cnt, val = struct.unpack_from(le+'HHII', buf, off+2+12*i)
        ents[tag] = (typ, cnt, val, off+2+12*i+8)
    nxt = struct.unpack_from(le+'I', buf, off+2+12*n)[0]
    return ents, nxt

def _vals(buf, typ, cnt, val, voff):
    size = {1:1,3:2,4:4,7:1}.get(typ, 4)*cnt
    fmt = {1:'B',3:'H',4:'I',7:'B'}.get(typ, 'I')
    src = voff if size <= 4 else val
    return list(struct.unpack_from('<'+fmt*cnt, buf, src))

def find_raw(buf):
    """Devuelve dict con offset, ancho, alto, compresión y curva Sony."""
    if buf[:4] != b'II*\x00':
        raise ValueError('No es un archivo ARW (TIFF little-endian)')
    found = []; curve_pts = None; model = ''
    seen = set()
    def walk(off):
        nonlocal curve_pts, model
        while off and off not in seen and off < len(buf):
            seen.add(off)
            ents, nxt = _ifd_entries(buf, off)
            if 0x14a in ents:  # SubIFDs
                for so in _vals(buf, *ents[0x14a]): walk(so)
            if 0x110 in ents and not model:
                typ, cnt, val, voff = ents[0x110]
                src = voff if cnt <= 4 else val
                model = buf[src:src+cnt].split(b'\0')[0].decode('ascii', 'replace').strip()
            if 0x7010 in ents:
                curve_pts = _vals(buf, *ents[0x7010])
            if 0x103 in ents and 0x111 in ents and 0x100 in ents:
                comp = _vals(buf, *ents[0x103])[0]
                w = _vals(buf, *ents[0x100])[0]; h = _vals(buf, *ents[0x101])[0]
                bps = _vals(buf, *ents[0x102])[0] if 0x102 in ents else 0
                found.append(dict(comp=comp, w=w, h=h, bps=bps,
                                  off=_vals(buf, *ents[0x111])[0],
                                  size=_vals(buf, *ents[0x117])[0] if 0x117 in ents else 0))
            off = nxt
    walk(struct.unpack_from('<I', buf, 4)[0])
    raws = [f for f in found if f['comp'] == 32767]
    if not raws: raise ValueError('No es un ARW comprimido de Sony (compresión 32767)')
    r = max(raws, key=lambda f: f['w']*f['h'])
    r['curve'] = make_curve(curve_pts)
    r['model'] = model
    return r

def make_curve(pts):
    curve = np.arange(0x10000, dtype=np.int64)
    sc = [0, 0, 0, 0, 0, 4095]
    if pts:
        for c in range(4): sc[c+1] = (pts[c] >> 2) & 0xfff
    for i in range(5):
        for j in range(sc[i]+1, sc[i+1]+1):
            curve[j] = curve[j-1] + (1 << i)
    return curve

def decode(buf, r):  # solo para calibrar/pruebas
    """Decodifica el sensor completo -> uint16 (h, w), igual que LibRaw (vectorizado)."""
    w, h = r['w'], r['h']
    data = np.frombuffer(buf, np.uint8, count=w*h, offset=r['off']).reshape(h, w//16, 16)
    pix = decode_blocks(data.reshape(-1, 16)).reshape(h, w//16, 16)
    out = np.empty((h, w), np.uint16)
    curve = r['curve']
    # bloque k de la fila: grupo de 32 columnas g=k//2, paridad k%2
    for k in range(w//16):
        g, par = divmod(k, 2)
        out[:, g*32+par: g*32+32: 2] = curve[pix[:, k, :] << 1]
    return out

def _bits(blocks):
    # blocks: (n,16) uint8 -> (n,128) bits LSB-first
    return np.unpackbits(blocks, axis=1, bitorder='little')

def decode_blocks(blocks):
    b = _bits(blocks).astype(np.int64)
    def field(start, n):
        return (b[:, start:start+n] << np.arange(n)).sum(1)
    mx, mn, imax, imin = field(0, 11), field(11, 11), field(22, 4), field(26, 4)
    diff = mx - mn
    sh = np.zeros_like(mx)
    for s in range(4): sh += (diff >= (0x80 << s))
    out = np.zeros((len(blocks), 16), np.int64)
    bitpos = np.full(len(blocks), 30)
    rows = np.arange(len(blocks))
    for i in range(16):
        is_max = imax == i; is_min = (imin == i) & ~is_max
        other = ~(is_max | is_min)
        idx = bitpos[:, None] + np.arange(7)
        d = (b[rows[:, None], np.minimum(idx, 127)] << np.arange(7)).sum(1)
        v = np.minimum((d << sh) + mn, 0x7ff)
        out[:, i] = np.where(is_max, mx, np.where(is_min, mn, v))
        bitpos = bitpos + other * 7
    return out

def encode_block(vals):
    """vals: 16 códigos de 11 bits -> 16 bytes."""
    vals = [int(min(max(v, 0), 0x7ff)) for v in vals]
    mx, mn = max(vals), min(vals)
    imax = vals.index(mx); imin = vals.index(mn)
    if imin == imax: imin = (imax + 1) % 16; mn = mx = vals[imax]
    sh = 0
    while sh < 4 and (0x80 << sh) <= mx - mn: sh += 1
    acc = mx | (mn << 11) | (imax << 22) | (imin << 26); bit = 30
    for i, v in enumerate(vals):
        if i in (imax, imin): continue
        d = min((v - mn + ((1 << sh) >> 1)) >> sh, 0x7f)
        acc |= d << bit; bit += 7
    return acc.to_bytes(16, 'little')

def inverse_curve(curve):
    """valor lineal 14 bits -> código 11 bits más cercano."""
    codes = curve[np.arange(0x800) << 1]
    def inv(v):
        v = np.asarray(v)
        i = np.clip(np.searchsorted(codes, v), 1, 0x7ff)
        lo, hi = codes[i-1], codes[i]
        return np.where(np.abs(v-lo) <= np.abs(hi-v), i-1, i)
    return inv
