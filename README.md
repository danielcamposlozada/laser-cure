# Quitar Manchas Sony

Quita automáticamente las **manchas rojas/rosadas** que deja un **sensor dañado por láser** en las fotos RAW (`.ARW`) de cámaras Sony. Sin IA y sin inventar contenido: arrastrás las fotos sobre un ícono y listo.

![Antes y después](docs/antes-despues.jpg)

## Uso (Mac)

1. Descargá el repo (botón verde **Code → Download ZIP**) y descomprimilo.
2. Clic derecho en **`instalar.command`** → **Abrir** (la primera vez macOS pide confirmar).
3. Aparece **«Quitar Manchas Sony»** en tu Escritorio.
4. **Arrastrá encima fotos `.ARW` o carpetas enteras**, incluidas las subcarpetas. También podés abrirla con doble clic y elegir una carpeta.

Qué hace con tus archivos:

- **Corrige el mismo archivo ARW.** El nombre y la ubicación no cambian, así que Capture One, Lightroom y Fotos lo siguen viendo igual. En Capture One quizás tengas que regenerar la vista previa.
- **Guarda el original** en una carpeta `Originales (con manchas)` al lado de cada foto. Cuando estés conforme, podés borrarla.
- **No corrige dos veces.** Marca los archivos ya corregidos y, además, mide si las manchas siguen ahí.
- Si una foto es de **otra cámara**, la saltea.

## Cómo funciona

Un láser de show o de un medidor puede quemar el **filtro de color** de algunos fotositos del sensor. Desde ese momento esos píxeles reciben luz de todos los colores y leen de 1.5 a 4 veces más de lo normal. Las manchas aparecen siempre en el mismo lugar, en fotos verticales y horizontales. El mapeo de píxeles de la cámara no las detecta, porque en oscuridad esos píxeles dan cero, igual que los sanos.

1. **Mapa de la cámara** (`mapas/ILCE-6300.npz`). Se aprendió de unas 40 fotos reales: indica qué fotositos están dañados y cuánto exceso de luz tiene cada uno.
2. **Corrección adaptativa.** El exceso depende del color de la luz, porque el filtro está quemado. Por eso, en cada foto y en cada mancha, se mide la intensidad del exceso contra el entorno sano y se divide. Así se **recupera el detalle real** que hay debajo de la mancha. Solo los píxeles quemados en blanco se completan con los vecinos del mismo color.
3. **Reescritura dentro del ARW.** El formato comprimido de Sony guarda 16 píxeles cada 16 bytes. Se re-codifican solo los bloques afectados, unos 7000, que son menos del 0.5% del archivo. **El resto del archivo queda idéntico byte por byte.**

Velocidad: alrededor de 1.5 segundos por foto.

## ¿Otra cámara Sony con manchas?

El mapa es propio de cada cámara. Para generar el tuyo, usá 30 a 60 fotos ARW **sin corregir**: cuanto más variadas, mejor. Las de fondos lisos ayudan mucho.

```bash
~/Library/Application\ Support/QuitarManchasSony/venv/bin/python -m quitar_manchas.calibrar /carpeta/con/fotos
```

El mapa se guarda en `mapas/<MODELO>.npz`. Hoy solo admite ARW comprimidos, el modo por defecto de la mayoría de las Sony: a6000, a6300, a6500, a7 II/III, entre otras.

## Línea de comandos

```bash
python -m quitar_manchas.corregir FOTOS_O_CARPETAS...   # corrige (guarda originales)
python -m quitar_manchas.corregir --sin-copia ...       # sin copia de seguridad
```

Requiere Python 3 con `numpy` y `scipy`; el instalador los prepara.

## Límites conocidos

- Si una mancha queda justo sobre un borde muy contrastado, puede dejar un rastro tenue que solo se ve ampliando al 200%.
- No corrige los JPG que genera la cámara, solo los RAW.
- Si el daño crece (por ejemplo, con otro impacto de láser), recalibrá.

## Licencia

MIT
