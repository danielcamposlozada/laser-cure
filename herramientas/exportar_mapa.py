"""Convierte mapas/<MODELO>.npz al formato binario .lcmap que usa la app Laser Cure.

Formato (little-endian):
  'LCM1' | u32 alto | u32 ancho | u32 len(modelo) | modelo utf8 | u32 n_ventanas
  por ventana: i32 y0,y1,x0,x1 | u8 mask[h*w] | u8 mancha[h*w] | u8 sano[h*w] | f32 ganancia[h*w]
Las ventanas, etiquetas y zonas sanas se calculan exactamente como en quitar_manchas.corregir.
"""
import sys, os, struct, numpy as np
from scipy.ndimage import binary_dilation, label
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from quitar_manchas import corregir

def exportar(modelo, salida):
    mp = corregir.cargar_mapa(modelo)
    r = dict(h=mp['h'], w=mp['w'])
    out = [b'LCM1', struct.pack('<III', mp['h'], mp['w'], len(modelo)), modelo.encode()]
    wins = corregir._ventanas(mp['mask'])
    out.append(struct.pack('<I', len(wins)))
    for s in wins:
        y0, y1, x0, x1 = corregir._limites(s, r)
        m = mp['mask'][y0:y1, x0:x1]; g = mp['gain'][y0:y1, x0:x1].astype('<f4')
        lab, _ = label(binary_dilation(m, iterations=2))
        sano = ~binary_dilation(m, iterations=4)
        assert lab.max() < 256
        out += [struct.pack('<iiii', y0, y1, x0, x1), m.astype(np.uint8).tobytes(),
                lab.astype(np.uint8).tobytes(), sano.astype(np.uint8).tobytes(), g.tobytes()]
    open(salida, 'wb').write(b''.join(out))
    print(salida, len(wins), 'ventanas', os.path.getsize(salida), 'bytes')

if __name__ == '__main__':
    exportar(sys.argv[1], sys.argv[2])
