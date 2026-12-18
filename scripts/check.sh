#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="$PATH:$HOME/.cargo/bin"
lune run tests/run
selene src
mkdir -p build
rojo build -o build/HideAnEgg.rbxlx
