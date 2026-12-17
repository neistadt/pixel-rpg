#!/usr/bin/env bash
# Installs Godot (headless-capable editor binary) to ~/godot/godot. Idempotent.
# Usage: scripts/setup_godot.sh [--templates]
#   --templates  also install the export templates (~1 GB; needed for APK/web export).
# Override the version with GODOT_VERSION (default 4.8).
set -euo pipefail

GODOT_VERSION="${GODOT_VERSION:-4.8}"
base="https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}-stable"
bin_dir="$HOME/godot"
templates_dir="$HOME/.local/share/godot/export_templates/${GODOT_VERSION}.stable"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

if [ ! -x "$bin_dir/godot" ]; then
  echo "Installing Godot ${GODOT_VERSION} to $bin_dir/godot"
  mkdir -p "$bin_dir"
  curl -fsSL -o "$tmp/godot.zip" "$base/Godot_v${GODOT_VERSION}-stable_linux.x86_64.zip"
  unzip -q "$tmp/godot.zip" -d "$tmp"
  mv "$tmp/Godot_v${GODOT_VERSION}-stable_linux.x86_64" "$bin_dir/godot"
  chmod +x "$bin_dir/godot"
fi

if [ "${1:-}" = "--templates" ] && [ ! -f "$templates_dir/version.txt" ]; then
  echo "Installing export templates to $templates_dir"
  mkdir -p "$templates_dir"
  curl -fsSL -o "$tmp/templates.tpz" "$base/Godot_v${GODOT_VERSION}-stable_export_templates.tpz"
  unzip -q "$tmp/templates.tpz" -d "$tmp"
  mv "$tmp"/templates/* "$templates_dir/"
fi

"$bin_dir/godot" --version
