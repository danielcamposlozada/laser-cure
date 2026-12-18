"""Aprende el mapa de manchas de una cámara a partir de sus propias fotos ARW.

Uso:  python -m quitar_manchas.calibrar CARPETA_CON_FOTOS [--max 60]

Cuantas más fotos variadas (y SIN corregir), mejor. 30–60 alcanzan. Sirven las de
cielo, paredes o fondos lisos, pero cualquier foto suma: se usa la mediana.
Guarda mapas/<MODELO>.npz.
"""
import os, sys, glob, argparse, random
import numpy as np
from scipy.ndimage import gaussian_filter, binary_dilation, label, find_objects

try:
    from . import arw2
except ImportError:
    sys.path.insert(0, os.path.dirname(__file__)); import arw2

BLACK, WHITE = 512, 16383


def _ratio_global(raw):
    a = raw.astype(np.float32) - BLACK
    ratio = np.ones_like(a); valid = np.zeros(a.shape, bool)
    for dy in (0, 1):
        for dx in (0, 1):
            p = a[dy::2, dx::2]
            bg = gaussian_filter(p, 4)
            ok = (p < bg * 1.25) & (p > bg * 0.8)
            w = gaussian_filter(ok.astype(np.float32), 6)
            bg2 = gaussian_filter(p * ok, 6) / np.maximum(w, 1e-3)
            ratio[dy::2, dx::2] = p / np.maximum(bg2, 1)
            valid[dy::2, dx::2] = (bg2 > 150) & (bg2 < (WHITE - BLACK) * 0.4) & (w > 0.3)
    return ratio, valid


def calibrar(archivos, log=print):
    # Paso 1: detectar fotositos que dan de más en la mayoría de las fotos
    hits = seen = None; modelo = None; shape = None
    for i, f in enumerate(archivos, 1):
        buf = open(f, 'rb').read(); r = arw2.find_raw(buf)
        modelo = modelo or r['model']
        raw = arw2.decode(buf, r); shape = raw.shape
        R, V = _ratio_global(raw)
        if hits is None:
            hits = np.zeros(R.shape, np.uint16); seen = np.zeros(R.shape, np.uint16)
        hits += (R > 1.3) & V; seen += V
        log(f'[detección {i}/{len(archivos)}] {os.path.basename(f)}')
    frac = hits / np.maximum(seen, 1)
    semilla = (frac > 0.6) & (seen >= max(5, len(archivos) // 5))
    log(f'Fotositos sospechosos: {int(semilla.sum())}')

    # Paso 2: medir la ganancia de cada fotosito con un anillo de vecinos sanos
    region = binary_dilation(semilla, iterations=6)
    excl = binary_dilation(semilla, iterations=10)
    lab, _ = label(region); wins = []
    H, W = shape
    for s in find_objects(lab):
        y0 = max(s[0].start - 40, 0) // 2 * 2; y1 = min(s[0].stop + 40, H)
        x0 = max(s[1].start - 40, 0) // 32 * 32; x1 = min((s[1].stop + 40) // 32 * 32 + 32, W)
        wins.append((y0, y1, x0, x1))
    pilas = [[] for _ in wins]
    for i, f in enumerate(archivos, 1):
        buf = open(f, 'rb').read(); r = arw2.find_raw(buf)
        raw = arw2.decode(buf, r).astype(np.float32) - BLACK
        for wi, (y0, y1, x0, x1) in enumerate(wins):
            a = raw[y0:y1, x0:x1]; ex = excl[y0:y1, x0:x1]
            R = np.full(a.shape, np.nan, np.float32)
            for dy in (0, 1):
                for dx in (0, 1):
                    p = a[dy::2, dx::2]; ok = (~ex[dy::2, dx::2]).astype(np.float32)
                    bg = gaussian_filter(p * ok, 5) / np.maximum(gaussian_filter(ok, 5), 1e-3)
                    bueno = (bg > 120) & (bg < (WHITE - BLACK) * 0.3) & (p < (WHITE - BLACK) * 0.95)
                    R[dy::2, dx::2] = np.where(bueno, p / np.maximum(bg, 1), np.nan)
            anillo = R[(~ex) & ~np.isnan(R)]
            if anillo.size and np.nanstd(anillo) < 0.12:  # entorno liso: medición confiable
                pilas[wi].append(R)
        log(f'[medición {i}/{len(archivos)}] {os.path.basename(f)}')
    ys, xs, gs = [], [], []
    for wi, (y0, y1, x0, x1) in enumerate(wins):
        if len(pilas[wi]) < 5:
            log(f'  mancha en {y0},{x0}: pocas fotos lisas ({len(pilas[wi])}), se omite')
            continue
        g = np.nanmedian(np.stack(pilas[wi]), axis=0); g = np.where(np.isnan(g), 1, g)
        sig = region[y0:y1, x0:x1] & (np.abs(g - 1) > 0.04)
        yy, xx = np.nonzero(sig)
        ys.append(yy + y0); xs.append(xx + x0); gs.append(g[sig])
    ys = np.concatenate(ys) if ys else np.zeros(0, int)
    xs = np.concatenate(xs) if xs else np.zeros(0, int)
    gs = np.concatenate(gs).astype(np.float32) if gs else np.zeros(0, np.float32)
    log(f'Mapa: {len(wins)} manchas, {len(ys)} fotositos corregibles')
    return modelo, H, W, ys, xs, gs


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('carpeta'); ap.add_argument('--max', type=int, default=60)
    ap.add_argument('--salida', help='ruta del .npz (por defecto mapas/<MODELO>.npz)')
    a = ap.parse_args(argv)
    fs = sorted(glob.glob(os.path.join(a.carpeta, '**', '*.[Aa][Rr][Ww]'), recursive=True))
    fs = [f for f in fs if 'Originales (con manchas)' not in f]
    random.seed(1); random.shuffle(fs); fs = fs[:a.max]
    if len(fs) < 10:
        sys.exit('Necesito al menos 10 fotos ARW sin corregir.')
    modelo, H, W, ys, xs, gs = calibrar(fs)
    salida = a.salida or os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'mapas', f'{modelo}.npz')
    os.makedirs(os.path.dirname(salida), exist_ok=True)
    np.savez_compressed(salida, ys=ys.astype(np.int32), xs=xs.astype(np.int32), g=gs, h=H, w=W, modelo=modelo)
    print('Guardado', salida)


if __name__ == '__main__':
    main()
