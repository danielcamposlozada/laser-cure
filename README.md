# Laser Cure

App para Mac que quita automáticamente las **manchas rojas/rosadas** que deja un **sensor dañado por láser** en las fotos RAW (`.ARW`) de cámaras Sony. Sin IA y sin inventar contenido: arrastrás las fotos a la ventana y listo.

![Antes y después](docs/antes-despues.jpg)

## Instalar

1. Bajá **`LaserCure.dmg`** de [Releases](../../releases).
2. Abrilo y arrastrá **Laser Cure** a **Aplicaciones**.
3. La primera vez: clic derecho sobre la app → **Abrir** → **Abrir**. La app no está firmada con una cuenta paga de Apple, por eso macOS pide confirmar.

Requiere macOS 14 o posterior.

## Usar

- **Arrastrá fotos `.ARW` o carpetas enteras** a la ventana o al ícono del Dock. También podés usar «Elegir fotos o carpeta…». Las subcarpetas se revisan solas.
- Mientras trabaja muestra la barra de progreso, la lista de fotos y un botón para cancelar.
- Tocá una foto de la lista para ver **el antes y el después** de la zona dañada al 100%.

Qué hace con tus archivos:

- **Corrige el mismo archivo ARW.** El nombre y la ubicación no cambian, así que Capture One, Lightroom y Fotos lo siguen viendo igual. En Capture One quizás tengas que regenerar la vista previa.
- **Guarda el original** en una carpeta `Originales (con manchas)` al lado de cada foto, salvo que apagues «Guardar originales».
- **No corrige dos veces.** Marca los archivos ya corregidos y, además, mide si las manchas siguen ahí.
- Si una foto es de **otra cámara**, la saltea.

Velocidad: unas 5 fotos por segundo.

## Cómo funciona

Un láser de show o de un medidor puede quemar el **filtro de color** de algunos fotositos del sensor. Desde ese momento esos píxeles reciben luz de todos los colores y leen de 1.5 a 4 veces más de lo normal. Las manchas aparecen siempre en el mismo lugar, en fotos verticales y horizontales. El mapeo de píxeles de la cámara no las detecta, porque en oscuridad esos píxeles dan cero, igual que los sanos.

1. **Mapa de la cámara** (`mapas/ILCE-6300.*`). Se aprendió de unas 40 fotos reales: indica qué fotositos están dañados y cuánto exceso de luz tiene cada uno.
2. **Corrección adaptativa.** El exceso depende del color de la luz, porque el filtro está quemado. Por eso, en cada foto y en cada mancha, se mide la intensidad del exceso contra el entorno sano y se descuenta. Así se **recupera el detalle real** que hay debajo de la mancha. Solo los píxeles quemados en blanco se completan con los vecinos del mismo color.
3. **Reescritura dentro del ARW.** El formato comprimido de Sony guarda 16 píxeles cada 16 bytes. Se re-codifican solo los bloques afectados, menos del 0.5% del archivo. **El resto del archivo queda idéntico byte por byte.**

## ¿Otra cámara Sony con manchas?

El mapa es propio de cada cámara. Para generar el tuyo, usá 30 a 60 fotos ARW **sin corregir**: cuanto más variadas, mejor. Las de fondos lisos ayudan mucho. Necesitás Python 3 con `numpy` y `scipy`:

```bash
python3 -m quitar_manchas.calibrar /carpeta/con/fotos            # crea mapas/<MODELO>.npz
python3 herramientas/exportar_mapa.py <MODELO> "$HOME/Library/Application Support/Laser Cure/mapas/<MODELO>.lcmap"
```

La app usa automáticamente los mapas que encuentra en `~/Library/Application Support/Laser Cure/mapas/`. Hoy solo admite ARW comprimidos, el modo por defecto de la mayoría de las Sony: a6000, a6300, a6500, a7 II/III, entre otras.

## Estructura del repo

| Carpeta | Contenido |
|---|---|
| `app-mac/` | La app (Swift/SwiftUI). `./build.sh` genera `dist/Laser Cure.app` y `dist/LaserCure.dmg` |
| `quitar_manchas/` | Motor de referencia en Python: calibración y corrección por línea de comandos |
| `herramientas/` | Conversión del mapa al formato de la app |
| `mapas/` | Mapas por modelo de cámara |

El motor Swift y el de Python dan **exactamente los mismos bytes**: está verificado archivo por archivo.

## Límites conocidos

- Si una mancha queda justo sobre un borde muy contrastado, puede dejar un rastro tenue que solo se ve ampliando al 200%.
- No corrige los JPG que genera la cámara, solo los RAW.
- Si el daño crece (por ejemplo, con otro impacto de láser), recalibrá.

## Licencia

MIT
