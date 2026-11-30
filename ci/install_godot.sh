#!/usr/bin/env bash
# Installs Godot (Linux, headless-capable) as `godot` on the PATH, for GitHub Actions.
# Usage: ci/install_godot.sh <version> [--templates]
#   --templates  also install the export templates (skipped if already cached)
set -euo pipefail

VERSION="$1"
BASE="https://github.com/godotengine/godot-builds/releases/download/${VERSION}-stable"
BIN_DIR="$HOME/.local/bin"
TEMPLATES_DIR="$HOME/.local/share/godot/export_templates/${VERSION}.stable"

mkdir -p "$BIN_DIR"
curl -fsSL -o /tmp/godot.zip "$BASE/Godot_v${VERSION}-stable_linux.x86_64.zip"
unzip -q -o /tmp/godot.zip -d /tmp/godot
mv "/tmp/godot/Godot_v${VERSION}-stable_linux.x86_64" "$BIN_DIR/godot"
chmod +x "$BIN_DIR/godot"
echo "$BIN_DIR" >> "$GITHUB_PATH"
"$BIN_DIR/godot" --version

if [[ "${2:-}" == "--templates" ]]; then
  if [[ -f "$TEMPLATES_DIR/version.txt" ]]; then
    echo "Export templates already installed (cache hit)."
  else
    curl -fsSL -o /tmp/templates.tpz "$BASE/Godot_v${VERSION}-stable_export_templates.tpz"
    mkdir -p "$TEMPLATES_DIR"
    unzip -q /tmp/templates.tpz -d /tmp/templates
    mv /tmp/templates/templates/* "$TEMPLATES_DIR/"
    rm -rf /tmp/templates /tmp/templates.tpz
    echo "Installed export templates: $(cat "$TEMPLATES_DIR/version.txt")"
  fi
fi
