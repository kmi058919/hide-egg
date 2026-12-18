#!/usr/bin/env bash
set -euo pipefail
# selene must be installed with: cargo install selene --locked --features roblox
cd "$(dirname "$0")/.."
export PATH="$PATH:$HOME/.cargo/bin"
lune run tests/run
selene src
mkdir -p build
rojo build -o build/HideAnEgg.rbxlx
