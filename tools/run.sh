#!/bin/sh
set -eu
PROJECT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
if [ -n "${GODOT_BIN:-}" ]; then
    exec "$GODOT_BIN" --path "$PROJECT_DIR" "$@"
elif command -v godot >/dev/null 2>&1; then
    exec godot --path "$PROJECT_DIR" "$@"
elif [ -x "$PROJECT_DIR/.tools/bin/godot" ]; then
    exec "$PROJECT_DIR/.tools/bin/godot" --path "$PROJECT_DIR" "$@"
else
    echo "Godot 4.7.2 missing: set GODOT_BIN to the official executable." >&2
    exit 1
fi
