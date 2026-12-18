<div align="center">
  <img src=".github/assets/icon.png" width="128" alt="Ícono de Laser Cure">
  <h1>Laser Cure</h1>
  <p><b>Quita las manchas rosadas y rojas que un láser dejó en el sensor de tu Sony, dentro del mismo archivo RAW.</b></p>
  <a href="https://github.com/danielcamposlozada/laser-cure/releases/latest"><img src="https://img.shields.io/github/v/release/danielcamposlozada/laser-cure?style=flat-square&color=e8231a&labelColor=141413" alt="Última versión"></a>
  <img src="https://img.shields.io/badge/platform-macOS-blue?style=flat-square&color=e8231a&labelColor=141413" alt="Plataforma: macOS">
  <img src="https://img.shields.io/badge/requires-macOS%2014%2B-orange?style=flat-square&color=e8231a&labelColor=141413" alt="Requiere macOS 14+">
  <img src="https://img.shields.io/badge/sin%20IA-solo%20matem%C3%A1tica-8a2be2?style=flat-square&color=e8231a&labelColor=141413" alt="Sin IA">
  <a href="LICENSE"><img src="https://img.shields.io/github/license/danielcamposlozada/laser-cure?style=flat-square&color=e8231a&labelColor=141413" alt="Licencia MIT"></a>
  <br>
  <sub>por <a href="https://noamdan.com">noamdan.com</a></sub> &nbsp;·&nbsp; <sub><a href="README.md">Read in English</a></sub>
  <br><br>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset=".github/assets/hero-dark-es.png">
    <img src=".github/assets/hero-light-es.png" width="900" alt="Ventana de Laser Cure con la lista de fotos corregidas y el antes y después de la zona dañada">
  </picture>
</div>

## ¿Por qué Laser Cure?

- El láser de un show o un boliche puede quemar una línea de puntos en el sensor. Desde ese momento, **todas las fotos** tienen las mismas manchas rosadas en el mismo lugar.
- El **mapeo de píxeles de Sony no las arregla**: en oscuridad esos píxeles dan cero, igual que los sanos, así que la cámara no los detecta.
- Retocar foto por foto lleva horas, y el pincel corrector tapa el detalle real.
- Laser Cure corrige una sesión entera en segundos y **el archivo sigue siendo un ARW original**: Capture One, Lightroom y Fotos lo ven igual que antes.

## Funciones

### Un arrastre, toda la sesión
- Arrastrá archivos `.ARW` o carpetas enteras a la ventana o al ícono del Dock; también revisa las subcarpetas.
- Procesa unas **5 fotos por segundo** en Apple Silicon, con barra de progreso y botón para cancelar.
- Tocá una foto para comparar **el antes y el después** de la zona dañada al 100%.

### Cuida tus archivos
- **Corrige el RAW mismo.** Re-codifica solo los bloques de 16 píxeles dañados, menos del 0.5% del archivo; el resto queda idéntico byte por byte.
- **Guarda los originales** en una carpeta `Originales (con manchas)` al lado de cada foto. Se puede desactivar.
- **No corrige dos veces.** Marca las fotos corregidas y además verifica si las manchas siguen ahí.
- **Saltea** fotos de otras cámaras y archivos no compatibles.

### En español y en inglés
- La app usa el idioma de tu Mac.

### Corrección real, sin IA
- El láser quemó el **filtro de color** de esos fotositos: ahora reciben luz de todos los colores y leen de 1.5 a 4 veces de más.
- Laser Cure **mide el exceso en cada foto y en cada mancha** comparándolo con el entorno sano, y lo descuenta. Así vuelve el detalle que hay debajo, en vez de taparlo.
- Solo los píxeles quemados en blanco se completan con sus vecinos sanos del mismo color.

## Galería

#### Ejemplo: foto CC0 con el patrón de daño aplicado
![Foto de una torre de agua con la zona dañada marcada: el antes con puntos rosados y el después limpio](.github/assets/before-after-tower.jpg)

<sub>Foto: muestra de Sony a6300 de <a href="https://raw.pixls.us">raw.pixls.us</a> (CC0). El daño se <b>simuló</b> con el mapa real de la cámara del autor y después lo quitó Laser Cure.</sub>

#### Daño real: toma de una pared gris con la cámara dañada
![Daño de láser real en una pared gris, antes y después, recorte al 100%](.github/assets/real-damage-wall.jpg)

#### Daño real, en la app
![Laser Cure comparando el antes y el después de la pared gris](.github/assets/real-damage-app.png)

## Instalación

### Descarga
1. Bajá **`LaserCure.dmg`** de la [última versión](https://github.com/danielcamposlozada/laser-cure/releases/latest).
2. Abrilo y arrastrá **Laser Cure** a **Aplicaciones**.

### Primera apertura
La app no está notarizada por Apple, así que macOS la bloquea la primera vez:

1. Clic derecho sobre **Laser Cure** en Aplicaciones → **Abrir** → **Abrir**.
2. Si no aparece esa opción: **Ajustes del Sistema → Privacidad y seguridad → Abrir igualmente**.

## Uso

1. Abrí Laser Cure.
2. Arrastrá fotos o carpetas a la ventana, o tocá **Elegir fotos o carpeta…**.
3. Esperá los tildes verdes. Tocá una foto para ver el antes y el después.
4. En Capture One, si todavía ves las manchas, regenerá la vista previa.

| Ícono | Significa |
|---|---|
| ✅ verde | Corregida |
| ☑️ gris | Ya estaba corregida |
| ➖ naranja | Salteada (otra cámara o archivo no compatible) |
| ⚠️ rojo | Error (no se pudo leer o escribir) |

## ¿Tu cámara es otra?

El mapa incluido es de **una Sony a6300 (ILCE-6300)**, la cámara del autor. El daño de láser es único de cada sensor, así que otra cámara necesita su propio mapa. Se arma con 30 a 60 fotos ARW tuyas **sin corregir**; conviene que sean variadas, y las de fondos lisos ayudan mucho:

```bash
pip3 install numpy scipy
python3 -m quitar_manchas.calibrar /carpeta/con/fotos
python3 herramientas/exportar_mapa.py <MODELO> "$HOME/Library/Application Support/Laser Cure/mapas/<MODELO>.lcmap"
```

`<MODELO>` es el modelo que muestra el primer comando, por ejemplo `ILCE-6000`. Laser Cure usa automáticamente los mapas que encuentra en esa carpeta.

## Requisitos

- macOS 14 Sonoma o posterior.
- Apple Silicon o Intel.
- ARW **comprimidos** de Sony, el modo por defecto de la mayoría de los modelos: a6000, a6300, a6500, a7 II/III y otros. Los ARW sin compresión o lossless todavía no son compatibles.

## Preguntas frecuentes

**¿Repara el sensor?**
No. El sensor sigue dañado: Laser Cure repara las fotos. Las fotos nuevas de esa cámara se corrigen igual, en segundos.

**¿Con qué cámaras funciona?**
Con cámaras Sony que graban ARW comprimido. Cada cámara necesita su propio mapa (ver arriba); el incluido es el de la a6300 del autor. Canon, Nikon, Fujifilm y otras marcas usan otros formatos RAW y todavía no son compatibles.

**¿Cambia los colores o la nitidez?**
No. Solo se reescriben los fotositos dañados y sus bloques de 16 píxeles; el resto del archivo queda idéntico.

**¿Se puede deshacer?**
Sí, con «Guardar originales» activado: tus archivos intactos quedan en `Originales (con manchas)`.

**¿Corrige JPG?**
Todavía no. Trabaja sobre los datos RAW, antes del revelado, que es donde el defecto se puede medir con exactitud.

**¿Está en mi idioma?**
La app está en español y en inglés, según el idioma de tu Mac. Con la Mac en inglés, los originales se guardan en `Originals (with spots)`.

**¿Arregla píxeles muertos o calientes?**
Solo si están en el mapa de tu cámara. Laser Cure apunta al daño de láser; para píxeles calientes clásicos probá primero el mapeo de píxeles de la cámara.

## Compilar desde el código

```bash
git clone https://github.com/danielcamposlozada/laser-cure.git
cd laser-cure/app-mac
./build.sh          # → dist/Laser Cure.app y dist/LaserCure.dmg
```

Requiere Xcode 15 o posterior (Swift 5.10+). El motor de referencia en Python (`quitar_manchas/`) necesita `numpy` y `scipy`. Los motores en Swift y en Python generan **los mismos bytes**, verificado archivo por archivo.

## Contribuir

Reportes de errores e ideas son bienvenidos. Mirá [CONTRIBUTING.md](CONTRIBUTING.md).

## Créditos

- Fotos de ejemplo: [raw.pixls.us](https://raw.pixls.us), CC0.
- El formato ARW2 comprimido está documentado por [LibRaw](https://github.com/LibRaw/LibRaw) (`sony_arw2_load_raw`). [KARWY-SR](https://aggregate.org/DIT/KARWY-SR/), de Hank Dietz, mostró que los bloques ARW se pueden reescribir en el lugar.

## Licencia

[MIT](LICENSE) © Daniel Campos
