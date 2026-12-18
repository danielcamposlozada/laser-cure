# Changelog

All notable changes to this project are documented here. The format follows [Keep a Changelog](https://keepachangelog.com/) and versions follow [Semantic Versioning](https://semver.org/).

## [1.0.1] - 2026-12-18

### Changed
- New icon: a camera viewfinder with the laser's dotted line fading away.
- The disk image links to Applications (was "Aplicaciones").

## [1.0.0] - 2026-12-17

### Added
- Native macOS app (SwiftUI): drop photos or folders on the window or the Dock icon, progress bar, cancel button, and a before/after preview of the damaged area.
- In-place correction of Sony compressed ARW files: only the damaged 16-pixel blocks are re-encoded, and the rest of the file stays byte-identical.
- Adaptive correction: the excess light of each spot is measured in every photo, so the result doesn't depend on the color of the light.
- Originals are kept in `Originales (con manchas)` (optional), and photos are never corrected twice.
- Defect map for the author's Sony a6300 (ILCE-6300).
- Python reference engine with calibration from your own photos (`quitar_manchas.calibrar`), map export, and a damage simulator for demos.
- Universal binary (Apple Silicon + Intel).
- English and Spanish interface, following the Mac's language.
