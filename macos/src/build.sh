#!/bin/bash
# Builds maskfix.dll and maskfix-run.exe into macos/ (needs mingw-w64: brew install mingw-w64).
set -euo pipefail
cd "$(dirname "$0")"
x86_64-w64-mingw32-gcc -O2 -Wall -shared -static -o ../maskfix.dll maskfix.c
x86_64-w64-mingw32-gcc -O2 -Wall -municode -static -o ../maskfix-run.exe maskfix-run.c
