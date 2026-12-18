#!/bin/bash
# Instalador de Quitar Manchas Sony: doble clic y listo.
set -e
cd "$(dirname "$0")"
DEST="$HOME/Library/Application Support/QuitarManchasSony"
echo "📦 Instalando en: $DEST"
mkdir -p "$DEST"
rm -rf "$DEST/quitar_manchas"
cp -R quitar_manchas "$DEST/"
mkdir -p "$DEST/mapas" && cp -R mapas/. "$DEST/mapas/"
if ! command -v python3 >/dev/null || ! python3 -c 'import venv' 2>/dev/null; then
  echo "⚠️  Falta Python 3. Se abrirá el instalador de Apple (Herramientas de línea de comandos)."
  xcode-select --install || true
  echo "Cuando termine, volvé a abrir instalar.command."; read -r -p "Enter para salir"; exit 1
fi
[ -x "$DEST/venv/bin/python" ] || python3 -m venv "$DEST/venv"
"$DEST/venv/bin/python" -m pip install -q --upgrade pip >/dev/null 2>&1 || true
"$DEST/venv/bin/python" -m pip install -q numpy scipy
APP="$HOME/Desktop/Quitar Manchas Sony.app"
rm -rf "$APP"
osacompile -o "$APP" app/QuitarManchas.applescript
[ -f app/icono.icns ] && cp app/icono.icns "$APP/Contents/Resources/droplet.icns"
touch "$APP"
echo ""
echo "✅ Listo. En tu Escritorio está «Quitar Manchas Sony»."
echo "   Arrastrá encima fotos .ARW o carpetas enteras."
read -r -p "Enter para cerrar"
