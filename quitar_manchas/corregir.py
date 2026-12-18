"""Quita las manchas rojas/rosadas (daño de láser en el sensor) de archivos Sony ARW.

Cómo funciona (sin IA):
  * El mapa (mapas/<modelo>.npz) dice qué fotositos están dañados y cuánta luz de más
    captan (ganancia 1.3x a 4x). Se aprendió de fotos reales de la misma cámara.
  * Cada fotosito dañado se DIVIDE por su ganancia: se recupera el detalle real que
    hay debajo de la mancha en vez de inventarlo. Solo si quedó quemado (saturado)
    se rellena con los vecinos sanos del mismo color.
  * Se reescriben solo los bloques comprimidos afectados dentro del mismo ARW.
    El resto del archivo queda idéntico byte a byte: sigue siendo un ARW original
    para Capture One, Lightroom, Fotos, etc.
"""
import os, sys, glob, shutil, subprocess
import numpy as np
from scipy.ndimage import gaussian_filter, binary_dilation, label, find_objects

try:
    from . import arw2
except ImportError:  # ejecutado como script suelto
    sys.path.insert(0, os.path.dirname(__file__)); import arw2

BLACK, WHITE = 512, 16383
MARCA = 'com.quitarmanchas.corregido'
CARPETA_ORIGINALES = 'Originales (con manchas)'
AQUI = os.path.dirname(os.path.abspath(__file__))
MAPAS = os.path.join(os.path.dirname(AQUI), 'mapas')


def cargar_mapa(modelo):
    ruta = os.path.join(MAPAS, f'{modelo}.npz')
    if not os.path.exists(ruta):
        return None
    m = np.load(ruta)
    h, w = int(m['h']), int(m['w'])
    mask = np.zeros((h, w), bool); gain = np.ones((h, w), np.float32)
    mask[m['ys'], m['xs']] = True; gain[m['ys'], m['xs']] = m['g']
    return dict(mask=mask, gain=gain, w=w, h=h)


def _ventanas(mask):
    lab, _ = label(binary_dilation(mask, iterations=1))
    return find_objects(lab)


def _leer_ventana(buf, r, y0, y1, x0, x1):
    codes = np.zeros((y1 - y0, x1 - x0), np.int64)
    for row in range(y0, y1):
        base = r['off'] + row * r['w'] + x0
        blk = np.frombuffer(buf, np.uint8, count=(x1 - x0), offset=base).reshape(-1, 16)
        dec = arw2.decode_blocks(blk)
        for k in range(len(blk)):
            g, par = divmod(k, 2)
            codes[row - y0, g * 32 + par: g * 32 + 32: 2] = dec[k]
    return codes


def _limites(s, r):
    y0, y1 = max(s[0].start - 16, 0), min(s[0].stop + 16, r['h'])
    x0 = max((s[1].start - 16) // 32 * 32, 0)
    x1 = min(((s[1].stop + 16) // 32 + 1) * 32, r['w'])
    return y0, y1, x0, x1


def tiene_manchas(buf, r, mapa):
    """Mide si las manchas fuertes siguen ahí (evita corregir dos veces)."""
    fuertes = mapa['gain'] > 2.5
    if not fuertes.any():
        return True
    curve = r['curve']; ratios = []
    for s in _ventanas(fuertes):
        y0, y1, x0, x1 = _limites(s, r)
        lin = curve[_leer_ventana(buf, r, y0, y1, x0, x1) << 1].astype(float) - BLACK
        m = mapa['mask'][y0:y1, x0:x1]; f = fuertes[y0:y1, x0:x1]
        for dy in (0, 1):
            for dx in (0, 1):
                p = lin[dy::2, dx::2]; ok = (~m[dy::2, dx::2]).astype(float)
                bg = gaussian_filter(p * ok, 4) / np.maximum(gaussian_filter(ok, 4), 1e-3)
                sel = f[dy::2, dx::2] & (bg > 60) & (p + BLACK < WHITE * 0.95)
                ratios.extend((p[sel] / bg[sel]).tolist())
    if len(ratios) < 30:
        return True  # foto muy oscura: no se puede medir; el límite por vecinos evita daños
    return float(np.median(ratios)) > 1.6


def _ajustar_exceso(p, g, objetivo, lo=0.2, hi=2.5):
    """Busca s tal que la mediana de p/(1+(g-1)s) coincida con la del entorno sano."""
    meta = np.median(objetivo)
    if np.median(p / (1 + (g - 1) * hi)) > meta:
        return hi
    if np.median(p / (1 + (g - 1) * lo)) < meta:
        return lo
    for _ in range(25):
        s = (lo + hi) / 2
        if np.median(p / (1 + (g - 1) * s)) > meta:
            lo = s
        else:
            hi = s
    return (lo + hi) / 2


def corregir_bytes(buf, mapa, r=None):
    r = r or arw2.find_raw(buf)
    curve = r['curve']; inv = arw2.inverse_curve(curve)
    out = bytearray(buf); bloques = 0
    for s in _ventanas(mapa['mask']):
        y0, y1, x0, x1 = _limites(s, r)
        codes = _leer_ventana(buf, r, y0, y1, x0, x1)
        lin = curve[codes << 1].astype(np.float64) - BLACK
        m = mapa['mask'][y0:y1, x0:x1]; gw = mapa['gain'][y0:y1, x0:x1]
        manchas, n_manchas = label(binary_dilation(m, iterations=2))
        sanos = ~binary_dilation(m, iterations=4)
        nuevo = lin.copy()
        for dy in (0, 1):
            for dx in (0, 1):
                p = lin[dy::2, dx::2]; mm = m[dy::2, dx::2]; gg = np.maximum(gw[dy::2, dx::2], 1.0)
                ok = (~mm).astype(float)
                vecinos = gaussian_filter(p * ok, 2.5) / np.maximum(gaussian_filter(ok, 2.5), 1e-3)
                # El exceso de luz depende del color de la escena (el láser quemó el
                # filtro de color): se ajusta la intensidad en cada foto y cada mancha,
                # comparando con el entorno sano. La forma la da el mapa.
                sn = sanos[dy::2, dx::2].astype(float)
                entorno = gaussian_filter(p * sn, 4) / np.maximum(gaussian_filter(sn, 4), 1e-3)
                escala = np.ones_like(p)
                lb = manchas[dy::2, dx::2]
                for b in range(1, n_manchas + 1):
                    sel = mm & (lb == b)
                    fuerte = sel & (gg > 1.5) & (p + BLACK < WHITE * 0.95) & (entorno > 20)
                    if fuerte.sum() >= 4:
                        escala[sel] = _ajustar_exceso(p[fuerte], gg[fuerte], entorno[fuerte])
                res = p / (1 + (gg - 1) * escala)
                res = np.where(p + BLACK >= WHITE * 0.97, vecinos, res)
                # límite final: promedio ± 2.5 desvíos de los vecinos sanos del mismo color
                w_ = gaussian_filter(sn, 5)
                media = gaussian_filter(p * sn, 5) / np.maximum(w_, 1e-3)
                desv = np.sqrt(np.maximum(gaussian_filter(p * p * sn, 5) / np.maximum(w_, 1e-3) - media ** 2, 0))
                hay = w_ > 0.05
                res = np.where(hay, np.clip(res, media - 2.5 * desv, media + 2.5 * desv), res)
                q = nuevo[dy::2, dx::2]; q[mm] = res[mm]
        nc = codes.copy()
        nc[m] = inv(np.clip(nuevo[m] + BLACK, 0, curve[0xfff]))
        tocados = {(yy, xx // 32, xx & 1) for yy, xx in zip(*np.nonzero(m))}
        for yy, g, par in tocados:
            vals = nc[yy, g * 32 + par: g * 32 + 32: 2]
            off = r['off'] + (y0 + yy) * r['w'] + x0 + g * 32 + par * 16
            out[off:off + 16] = arw2.encode_block(list(vals)); bloques += 1
    return bytes(out), bloques


def _marcado(ruta):
    try:
        return subprocess.run(['xattr', '-p', MARCA, ruta], capture_output=True).returncode == 0
    except FileNotFoundError:
        return False


def _marcar(ruta):
    try:
        subprocess.run(['xattr', '-w', MARCA, '1', ruta], capture_output=True)
    except FileNotFoundError:
        pass


def corregir_archivo(ruta, guardar_original=True, mapas={}):
    if _marcado(ruta):
        return 'ya estaba corregida'
    with open(ruta, 'rb') as f:
        buf = f.read()
    try:
        r = arw2.find_raw(buf)
    except ValueError as e:
        return f'saltada: {e}'
    if r['model'] not in mapas:
        mapas[r['model']] = cargar_mapa(r['model'])
    mapa = mapas[r['model']]
    if mapa is None:
        return f'saltada: no hay mapa para la cámara {r["model"]}'
    if (mapa['h'], mapa['w']) != (r['h'], r['w']):
        return 'saltada: tamaño de sensor distinto al del mapa'
    if not tiene_manchas(buf, r, mapa):
        _marcar(ruta)
        return 'ya estaba corregida'
    nuevo, _ = corregir_bytes(buf, mapa, r)
    if guardar_original:
        dir_orig = os.path.join(os.path.dirname(ruta), CARPETA_ORIGINALES)
        os.makedirs(dir_orig, exist_ok=True)
        destino = os.path.join(dir_orig, os.path.basename(ruta))
        if not os.path.exists(destino):
            shutil.copy2(ruta, destino)
    tmp = ruta + '.tmp-quitarmanchas'
    with open(tmp, 'wb') as f:
        f.write(nuevo)
    shutil.copystat(ruta, tmp)
    os.replace(tmp, ruta)
    _marcar(ruta)
    return 'corregida'


def juntar_arw(rutas):
    for p in rutas:
        if os.path.isdir(p):
            for root, dirs, files in os.walk(p):
                dirs[:] = [d for d in dirs if d != CARPETA_ORIGINALES and not d.startswith('.')]
                for fn in sorted(files):
                    if fn.lower().endswith('.arw') and not fn.startswith('.'):
                        yield os.path.join(root, fn)
        elif p.lower().endswith('.arw'):
            yield p


def main(argv=None):
    import argparse
    ap = argparse.ArgumentParser(description='Quita las manchas de láser de fotos Sony ARW (in-place).')
    ap.add_argument('rutas', nargs='+', help='archivos .ARW o carpetas')
    ap.add_argument('--sin-copia', action='store_true',
                    help=f'no guardar el original en "{CARPETA_ORIGINALES}"')
    ap.add_argument('--listar', action='store_true', help='solo listar los ARW encontrados (lo usa la app)')
    a = ap.parse_args(argv)
    archivos = list(juntar_arw(a.rutas))
    if a.listar:
        print('\n'.join(archivos)); return 0
    cuenta = {}
    for i, f in enumerate(archivos, 1):
        try:
            res = corregir_archivo(f, guardar_original=not a.sin_copia)
        except Exception as e:  # un archivo raro no frena al resto
            res = f'error: {e}'
        clave = res.split(':')[0]
        cuenta[clave] = cuenta.get(clave, 0) + 1
        print(f'[{i}/{len(archivos)}] {os.path.basename(f)}: {res}', flush=True)
    resumen = ', '.join(f'{v} {k}' for k, v in cuenta.items()) or 'no encontré archivos ARW'
    print('RESUMEN:', resumen)
    return 0


if __name__ == '__main__':
    sys.exit(main())
