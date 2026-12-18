<div align="center">
  <img src=".github/assets/icon.png" width="128" alt="Laser Cure icon">
  <h1>Laser Cure</h1>
  <p><b>Removes the pink and red spots a laser burned into your Sony sensor, inside the original RAW file.</b></p>
  <a href="https://github.com/danielcamposlozada/laser-cure/releases/latest"><img src="https://img.shields.io/github/v/release/danielcamposlozada/laser-cure?style=flat-square&color=e8231a&labelColor=141413" alt="Latest release"></a>
  <img src="https://img.shields.io/badge/platform-macOS-blue?style=flat-square&color=e8231a&labelColor=141413" alt="Platform: macOS">
  <img src="https://img.shields.io/badge/requires-macOS%2014%2B-orange?style=flat-square&color=e8231a&labelColor=141413" alt="Requires macOS 14+">
  <img src="https://img.shields.io/badge/no%20AI-just%20math-8a2be2?style=flat-square&color=e8231a&labelColor=141413" alt="No AI">
  <a href="LICENSE"><img src="https://img.shields.io/github/license/danielcamposlozada/laser-cure?style=flat-square&color=e8231a&labelColor=141413" alt="License: MIT"></a>
  <br>
  <sub>by <a href="https://noamdan.com">noamdan.com</a></sub> &nbsp;·&nbsp; <sub><a href="README.es.md">Leer en español</a></sub>
  <br><br>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset=".github/assets/hero-dark.png">
    <img src=".github/assets/hero-light.png" width="900" alt="Laser Cure window: list of corrected photos with a before and after preview of the damaged sensor area">
  </picture>
</div>

## Why Laser Cure?

- A laser beam at a concert or club can burn a line of dots into a camera sensor. From then on, **every photo** shows the same pink spots in the same place.
- Sony's built-in **pixel mapping does not fix them**. Those pixels read zero in the dark, like healthy ones, so the camera never flags them.
- Retouching each photo by hand is slow, and healing brushes paint over real detail.
- Laser Cure fixes a whole shoot in seconds and **keeps the file a genuine ARW**, so Capture One, Lightroom and Photos work exactly as before.

## Features

### One drag, whole shoot
- Drop `.ARW` files or entire folders on the window or the Dock icon. Subfolders are included.
- About **5 photos per second** on Apple Silicon, with a progress bar and a cancel button.
- Click any photo to compare **before and after** on the damaged area at 100%.

### Safe with your files
- **Fixes the RAW itself.** It re-encodes only the damaged 16-pixel blocks, under 0.5% of the file. Every other byte stays identical.
- **Keeps your originals** in an `Originals (with spots)` folder next to each photo. You can turn this off.
- **Never fixes a photo twice.** It tags corrected files and also checks whether the spots are still there.
- **Skips** photos from other cameras and unsupported files.

### English and Spanish
- The app follows your Mac's language.

### Real correction, no AI
- The laser burned the **color filter** of those photosites, so they now collect light of every color and read 1.5 to 4 times too bright.
- Laser Cure **measures the excess in each photo and each spot** against the healthy area around it, then removes it. The detail under the spot comes back instead of being painted over.
- Only blown-out pixels are filled in from their healthy neighbors of the same color.

## Gallery

#### Example: CC0 photo with the damage pattern applied
![Water tower photo: the damaged area is marked on the full photo, with a before crop full of pink dots and a clean after crop](.github/assets/before-after-tower.jpg)

<sub>Photo: Sony a6300 sample from <a href="https://raw.pixls.us">raw.pixls.us</a> (CC0). The damage was <b>simulated</b> with the real defect map of the author's camera, then removed by Laser Cure.</sub>

#### Real damage: grey wall shot with the damaged camera
![Real laser damage on a grey wall before and after correction, 100% crop](.github/assets/real-damage-wall.jpg)

#### Real damage, in the app
![Laser Cure comparing before and after on the real grey wall shot](.github/assets/real-damage-app.png)

## Installation

### Download
1. Download **`LaserCure.dmg`** from the [latest release](https://github.com/danielcamposlozada/laser-cure/releases/latest).
2. Open it and drag **Laser Cure** to **Applications**.

### First launch
The app is not notarized by Apple, so macOS blocks it the first time:

1. Right-click **Laser Cure** in Applications → **Open** → **Open**.
2. If that option doesn't appear: open **System Settings → Privacy & Security** and click **Open Anyway**.

## Usage

1. Open Laser Cure.
2. Drop photos or folders on the window, or click **Choose photos or folder…**.
3. Wait for the green checkmarks. Click a photo to see the before and after.
4. In Capture One, regenerate the preview if it still shows the spots.

| Icon | Meaning |
|---|---|
| ✅ green | Corrected |
| ☑️ grey | Already corrected earlier |
| ➖ orange | Skipped (another camera or an unsupported file) |
| ⚠️ red | Error (the file couldn't be read or written) |

## Your camera is different?

The defect map ships for **one Sony a6300 (ILCE-6300)**: it's the author's camera. Laser damage is unique to each sensor, so another camera needs its own map. Build one from 30 to 60 of your **uncorrected** ARW photos. Varied scenes work best, and plain backgrounds help a lot:

```bash
pip3 install numpy scipy
python3 -m quitar_manchas.calibrar /path/to/photos
python3 herramientas/exportar_mapa.py <MODEL> "$HOME/Library/Application Support/Laser Cure/mapas/<MODEL>.lcmap"
```

`<MODEL>` is the camera model the first command prints, for example `ILCE-6000`. Laser Cure picks up maps from that folder automatically. Pull requests with maps are welcome only as a reference: they don't apply to anyone else's camera.

## Requirements

- macOS 14 Sonoma or later (it uses SwiftUI APIs from macOS 14).
- Apple Silicon or Intel.
- **Compressed** Sony ARW files, which most Sony bodies record by default: a6000, a6300, a6500, a7 II/III and others. Uncompressed and lossless ARW aren't supported yet.

## FAQ

**Does it repair the sensor?**
No. The sensor stays damaged: Laser Cure repairs the photos. New photos from that camera are fixed the same way, in seconds.

**Which cameras does it work with?**
Sony cameras that record compressed ARW. Each camera needs its own defect map (see above); the one included is for the author's a6300. Canon, Nikon, Fujifilm and other brands use other RAW formats and aren't supported yet.

**Does it change my photos' colors or sharpness?**
No. Only the damaged photosites and their 16-pixel blocks are rewritten. The rest of the file is byte-for-byte identical.

**Can I undo it?**
Yes, as long as **Keep originals** is on: your untouched files are in `Originals (with spots)`.

**Does it fix JPEGs?**
Not yet. It works on the RAW data, before demosaicing, which is where the defect can be measured exactly.

**Will it fix my dead or hot pixels?**
Only if they're in your camera's map. Laser Cure targets laser damage. For classic hot pixels, try your camera's pixel mapping first.

**Is it in my language?**
The app is in English and Spanish. It follows the language of your Mac.

**Why not just use a healing brush?**
A healing brush clones nearby texture over the spot. Laser Cure removes the extra light and keeps what the sensor actually recorded under the spot.

## Building from source

```bash
git clone https://github.com/danielcamposlozada/laser-cure.git
cd laser-cure/app-mac
./build.sh          # → dist/Laser Cure.app and dist/LaserCure.dmg
```

It needs Xcode 15 or later (Swift 5.10+). The Python reference engine in `quitar_manchas/` needs `numpy` and `scipy`. The Swift and Python engines produce **identical bytes**, verified file by file.

| Folder | Contents |
|---|---|
| `app-mac/` | The macOS app (Swift / SwiftUI) and its test CLI |
| `quitar_manchas/` | Python reference engine: calibration and command-line correction |
| `herramientas/` | Map export and damage simulation for demos |
| `mapas/` | Defect maps per camera |

## Contributing

Bug reports and ideas are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md).

## Credits

- Sample photos: [raw.pixls.us](https://raw.pixls.us), CC0.
- The ARW2 compressed format is documented by [LibRaw](https://github.com/LibRaw/LibRaw) (`sony_arw2_load_raw`). [KARWY-SR](https://aggregate.org/DIT/KARWY-SR/) by Hank Dietz showed that ARW blocks can be rewritten in place.

## License

[MIT](LICENSE) © Daniel Campos
