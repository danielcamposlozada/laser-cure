"""Aplica el daño de láser de un mapa a un ARW sano (para demos y pruebas).

Uso: python herramientas/simular_dano.py ENTRADA.ARW SALIDA.ARW [MODELO_MAPA]
Multiplica cada fotosito del mapa por su ganancia medida (como lo hace el sensor dañado)
y reescribe solo esos bloques. El resultado se marca en el nombre como simulado.
"""
import sys, os, numpy as np
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from quitar_manchas import arw2, corregir

def simular(src, dst, modelo='ILCE-6300'):
    buf = open(src, 'rb').read(); r = arw2.find_raw(buf)
    mp = corregir.cargar_mapa(modelo); curve = r['curve']; inv = arw2.inverse_curve(curve)
    out = bytearray(buf)
    for s in corregir._ventanas(mp['mask']):
        y0, y1, x0, x1 = corregir._limites(s, r)
        codes = corregir._leer_ventana(buf, r, y0, y1, x0, x1)
        lin = curve[codes << 1].astype(float) - corregir.BLACK
        m = mp['mask'][y0:y1, x0:x1]; g = mp['gain'][y0:y1, x0:x1]
        nc = codes.copy()
        nc[m] = inv(np.clip(lin[m] * np.maximum(g[m], 1) + corregir.BLACK, 0, curve[0xfff]))
        for yy, xx in {(a, b // 32 * 32 + (b & 1)) for a, b in zip(*np.nonzero(m))}:
            vals = nc[yy, xx: xx + 32 - (xx & 1): 2][:16]
            off = r['off'] + (y0 + yy) * r['w'] + x0 + (xx // 32) * 32 + (xx & 1) * 16
            out[off:off + 16] = arw2.encode_block(list(vals))
    open(dst, 'wb').write(bytes(out))

if __name__ == '__main__':
    simular(*sys.argv[1:])
