#!/bin/bash
# Draws sample notes to dist/render/*.png, without a window and without any permission.
set -euo pipefail
cd "$(dirname "$0")/.."
rm -rf dist/render
mkdir -p dist/render
scripts/swift.sh build --product StickyRender
"$(scripts/swift.sh build --show-bin-path)/StickyRender" dist/render
