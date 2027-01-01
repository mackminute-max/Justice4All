#!/bin/sh
# Builds export/Dade84_<version>.html. Needs Godot 4.7.2 with its export templates, and Python 3.
# The version is config/version in project.godot: 0.<case>.<build>. Raise it with every build that goes out.
set -e
cd "$(dirname "$0")/.."
version=$(sed -n 's/^config\/version="\(.*\)"/\1/p' project.godot)
mkdir -p export/web
godot --headless --path . --import
godot --headless --path . --export-release Web export/web/index.html
python3 tools/pack_html.py export/web "export/Dade84_$version.html"
