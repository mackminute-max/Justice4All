#!/bin/sh
# Builds export/crime-and-justice.html. Needs Godot 4.7.2 with its export templates, and Python 3.
set -e
cd "$(dirname "$0")/.."
mkdir -p export/web
godot --headless --path . --import
godot --headless --path . --export-release Web export/web/index.html
python3 tools/pack_html.py export/web export/crime-and-justice.html
