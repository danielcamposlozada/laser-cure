# Contributing

Thanks for helping! A few guidelines:

- **Bugs:** open an issue with the bug template. Say which camera, which macOS version, and what you saw. Please don't attach personal photos; a grey wall or sky shot is perfect.
- **Ideas:** open an issue with the feature template before writing a large change.
- **Code:** keep changes small and in the style of the surrounding code. The Swift engine (`app-mac/Sources/LaserCoreKit`) and the Python engine (`quitar_manchas/`) must stay **byte-identical**. If you change one, change the other, and compare their output on the same file:

  ```bash
  cd app-mac && swift build -c release --product lasercure-cli && cd ..
  ./app-mac/.build/release/lasercure-cli --mapas mapas --crudo damaged.ARW swift.ARW
  python3 -c "from quitar_manchas import corregir; import sys; b=open('damaged.ARW','rb').read(); o,_=corregir.corregir_bytes(b, corregir.cargar_mapa('ILCE-6300')); print(o==open('swift.ARW','rb').read())"
  ```

- **Maps:** a defect map only fits the camera it was measured on. Share yours as a reference if you like, but it won't help other copies of the same model.
