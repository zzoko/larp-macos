#!/bin/bash
# Guided setup of larp-macos on a Mac. Double-click Setup.command, or run ./setup.sh in Terminal.
# Run it again any time: it keeps what is already set up and asks only about what is missing.
#
#   ./setup.sh [--game <folder>] [--console s|x] [--import <old larp folder>] [--build] [--yes]
#     --game <folder>    the folder that holds game_scarlett_master.exe (the game at version 1.0.2.1)
#     --import <folder>  copy saves, settings (and, if asked, caches) from an existing larp folder
#     --build            rebuild all programs from source (larp/ + macos/patches/), not only missing ones
#     --console s|x      the console the game sees: Series S (the default) or Series X (more demanding)
#     --yes              no questions: take each default (for scripts)
#
# It never writes to the game's folder, and an --import only copies (the old folder is left as it is).
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
cd "$here"
. macos/src/require.sh
CX_BOTTLE="${CX_BOTTLE:-CNF Larp}"
game=""; import=""; build=0; yes=0; console=""
while [ $# -gt 0 ]; do
  case "$1" in
    --game) game="${2:-}"; shift ;;
    --import) import="${2:-}"; shift ;;
    --build) build=1 ;;
    --yes|-y) yes=1 ;;
    --console) console="${2:-}"; shift ;;
    -h|--help) sed -n '2,14p' "$0"; exit 0 ;;
    *) echo "setup: unknown option $1 (see --help)" >&2; exit 2 ;;
  esac
  shift
done
[ -t 0 ] || yes=1

if [ -t 1 ]; then B=$'\033[1m'; G=$'\033[32m'; Y=$'\033[33m'; R=$'\033[31m'; D=$'\033[2m'; N=$'\033[0m'; else B=; G=; Y=; R=; D=; N=; fi
step=0; steps=7
title() { step=$((step + 1)); printf '\n%s[%d/%d] %s%s\n' "$B" "$step" "$steps" "$1" "$N"; }
ok()    { printf '  %s✓%s %s\n' "$G" "$N" "$*"; }
note()  { printf '  %s!%s %s\n' "$Y" "$N" "$*"; }
info()  { printf '  %s%s%s\n' "$D" "$*" "$N"; }
stop()  { printf '\n  %s✗ %s%s\n\n' "$R" "$*" "$N" >&2; exit 1; }
# ask "question" y|n: true for yes; without a terminal or with --yes, the default
ask() {
  local q="$1" def="$2" a hint="[Y/n]"; [ "$def" = n ] && hint="[y/N]"
  if [ $yes = 1 ]; then [ "$def" = y ]; return; fi
  read -r -p "  $q $hint " a || a=""
  case "$a" in [Yy]*) return 0 ;; [Nn]*) return 1 ;; *) [ "$def" = y ] ;; esac
}
# read a path, with drag-and-drop's quotes, escapes and trailing slash taken off
ask_path() {
  local p; read -r -p "  $1 " p || p=""
  p="${p%"${p##*[![:space:]]}"}"; p="${p%/}"; p="${p#\'}"; p="${p%\'}"; p="${p#\"}"; p="${p%\"}"; p="${p//\\ / }"
  printf '%s' "$p"
}

printf '%slarp-macos setup%s\n' "$B" "$N"
info "GTA VI's Xbox Series files on this Mac: your game files + larp (larp/) + the macOS layer (macos/)."
info "Nothing is written to the game's folder. Each step can be run again; finished ones are kept."

if pgrep -f 'larp-mac\.exe run' >/dev/null; then stop "the game is running: quit it first (the bottle cannot be set up while it runs)"; fi

# ---- 1. This Mac ------------------------------------------------------------------------------------------
title "This Mac"
chip="$(sysctl -n machdep.cpu.brand_string 2>/dev/null || echo '?')"
ram=$(( $(sysctl -n hw.memsize) / 1073741824 ))
os="$(sw_vers -productVersion)"
info "$chip, ${ram} GB memory, macOS $os"
larp_require || stop "this Mac is not supported (Apple M3 or newer and macOS 27 or newer are needed)"
ok "chip and macOS supported"
if ! arch -x86_64 /usr/bin/true 2>/dev/null; then
  note "Rosetta 2 (it runs the game's Intel code) is not installed"
  if ask "Install Rosetta 2 now?" y; then softwareupdate --install-rosetta --agree-to-license; else stop "Rosetta 2 is needed"; fi
fi
ok "Rosetta 2"
# python3 for the first launch (the Rosetta store list) and the game's icon: Homebrew's, or Apple's once its
# Command Line Tools are installed (without them /usr/bin/python3 only opens an install dialog).
py="$(command -v python3 2>/dev/null || true)"
if [ -z "$py" ] || { [ "$py" = /usr/bin/python3 ] && ! xcode-select -p >/dev/null 2>&1; } || ! python3 -I -c "" >/dev/null 2>&1; then
  note "python3 is missing: the first launch needs it (Apple's Command Line Tools have it)"
  if ask "Open Apple's installer for the Command Line Tools now?" y; then
    xcode-select --install >/dev/null 2>&1 || true
    stop "finish Apple's installer, then run setup again"
  fi
  stop "python3 is needed: xcode-select --install"
fi
ok "python3 ($py)"
if [ "$ram" -lt 24 ]; then note "${ram} GB is below the 24 GB this was tested with: expect heavy swapping and stutter"
elif [ "$ram" -lt 48 ]; then ok "${ram} GB memory (fine for the Series S profile; the Series X profile wants 48 GB)"
else ok "${ram} GB memory (enough for the Series X profile too: macos/run.sh -SeriesX)"; fi
info "the GPU-side memory budget follows it at each launch (30%: $(( ram * 1024 * 3 / 10 )) MB)"

# ---- 2. CrossOver -----------------------------------------------------------------------------------------
title "CrossOver"
CX_APP="${CX_APP:-}"
if [ -z "$CX_APP" ] && [ -s crossover-app.txt ]; then CX_APP="$(head -n1 crossover-app.txt)"; fi
if [ -z "$CX_APP" ]; then
  for app in "/Applications/CrossOver Preview.app" "$HOME/Applications/CrossOver Preview.app" /Applications/CrossOver*.app "$HOME"/Applications/CrossOver*.app; do
    [ -d "$app" ] || continue
    if larp_require_crossover "$app" >/dev/null 2>&1; then CX_APP="$app"; break; fi
    info "$(basename "$app"): $(larp_require_crossover "$app" 2>&1 | grep -m1 'not supported' | sed 's/^not supported: //' || true)"
  done
fi
if [ -z "$CX_APP" ]; then
  stop "no supported CrossOver found. Needed: CrossOver Preview $LARP_MIN_CROSSOVER or newer (with D3DMetal 4), from codeweavers.com; then run setup again"
fi
larp_require_crossover "$CX_APP" > /tmp/larp-setup-cx.$$ 2>&1 || { sed 's/^/  /' /tmp/larp-setup-cx.$$; rm -f /tmp/larp-setup-cx.$$; stop "CrossOver at $CX_APP is not supported"; }
sed 's/^/  /' /tmp/larp-setup-cx.$$; rm -f /tmp/larp-setup-cx.$$
ok "using $CX_APP"
if [ "$CX_APP" != "/Applications/CrossOver Preview.app" ]; then printf '%s\n' "$CX_APP" > crossover-app.txt; else rm -f crossover-app.txt; fi
cx="$CX_APP/Contents/SharedSupport/CrossOver"

# ---- 3. The game folder -----------------------------------------------------------------------------------
title "The game's folder"
if [ -z "$game" ] && [ -s game-dir.txt ]; then game="$(head -n1 game-dir.txt | tr -d '\r')"; fi
# A folder is taken when it holds game_scarlett_master.exe and its MicrosoftGame.Config says version
# 1.0.2.1 (macos/src/require.sh; LARP_SKIP_CHECKS=1 takes another version, untested).
gamemsg=""
game_ok() { [ -f "$game/game_scarlett_master.exe" ] && gamemsg="$(larp_require_game "$game" 2>&1)"; }
if [ -n "$game" ] && game_ok; then
  info "set: $game"
  if [ $yes = 0 ] && ! ask "Keep this folder?" y; then game=""; fi
fi
while [ -z "$game" ] || ! game_ok; do
  if [ -n "$game" ] && [ ! -f "$game/game_scarlett_master.exe" ]; then note "no game_scarlett_master.exe in $game"
  elif [ -n "$game" ]; then printf '%s\n' "$gamemsg" | sed 's/^/  /'; fi
  [ $yes = 1 ] && stop "no supported game folder: give it with --game <folder>"
  info "the Xbox Series files' folder: the one with game_scarlett_master.exe (version $LARP_GAME_VERSION)"
  game="$(ask_path "Drag the folder here (or type its path), then Return:")"
done
printf '%s\n' "$game" > game-dir.txt
ok "game: $game"
printf '%s\n' "$gamemsg" | sed 's/^/  /'
info "kept read-only: larp runs in a sandbox that cannot write there"

# ---- 4. The console the game sees ------------------------------------------------------------------------
title "The console the game sees"
case "$console" in s|S|series-s) console=series-s ;; x|X|series-x) console=series-x ;; "") ;; *) stop "--console is s or x, not $console" ;; esac
if [ -z "$console" ] && [ -s console.txt ]; then console="$(head -n1 console.txt)"; fi
info "Series S (the default) runs fastest here. Series X raises the game's picture target and its settings,"
info "and is more demanding: more CPU work per frame and more memory (48 GB recommended; this Mac has ${ram} GB)."
[ "$ram" -lt 48 ] && info "On this Mac Series X is not recommended: it would swap and stutter."
if [ $yes = 0 ]; then
  cur="${console:-series-s}"; def=S; [ "$cur" = series-x ] && def=X
  read -r -p "  Series S or Series X? [$( [ $def = S ] && echo 'S/x' || echo 's/X' )] " a || a=""
  case "$a" in [Xx]*) console=series-x ;; [Ss]*) console=series-s ;; *) console="$cur" ;; esac
fi
console="${console:-series-s}"
printf '%s\n' "$console" > console.txt
if [ "$console" = series-x ]; then ok "Series X (more demanding; macos/run.sh -SeriesS plays one launch as Series S)"
else ok "Series S (macos/run.sh -SeriesX plays one launch as Series X)"; fi

# ---- 5. Saves and caches ----------------------------------------------------------------------------------
title "Saves and settings"
if [ -d data ] && [ -n "$(ls -A data 2>/dev/null)" ]; then
  ok "this folder already has saves and settings (data/); kept"
else
  if [ -z "$import" ] && [ $yes = 0 ] && ask "Copy saves and settings from an existing larp folder?" n; then
    import="$(ask_path "Drag that larp folder here (the one with data/), then Return:")"
  fi
  if [ -n "$import" ]; then
    [ -d "$import/data" ] || stop "no data/ in $import"
    mkdir -p data && rsync -a "$import/data/" data/
    ok "saves and settings copied from $import (the original stays as it was)"
    if [ -d "$import/cache" ]; then
      size="$(du -sh "$import/cache" 2>/dev/null | cut -f1 | tr -d " ")"
      info "its caches ($size) skip the long first shader compile, on this same Mac model only"
      if ask "Copy its caches too?" y; then mkdir -p cache && rsync -a "$import/cache/" cache/ && ok "caches copied"; fi
    fi
  else
    ok "starting fresh: the game makes its saves in data/, larp's F10 menu its settings there"
  fi
fi

# ---- 6. The CrossOver bottle ------------------------------------------------------------------------------
title "The CrossOver bottle"
bottles="$HOME/Library/Application Support/CrossOver/Bottles"
if [ -d "$bottles/$CX_BOTTLE" ]; then
  ok "bottle \"$CX_BOTTLE\" exists"
else
  info "a bottle is CrossOver's Windows environment; this one holds no game files"
  ask "Create the bottle \"$CX_BOTTLE\" (Windows 10, 64-bit)?" y || stop "the game runs in this bottle"
  "$cx/bin/cxbottle" --bottle "$CX_BOTTLE" --create --template win10_64 --description "larp-macos" >/dev/null
  ok "bottle \"$CX_BOTTLE\" created"
fi
sys32="$bottles/$CX_BOTTLE/drive_c/windows/system32"
for dll in nvngx.dll nvapi64.dll; do
  if [ ! -f "$sys32/$dll" ] && [ -f "$larp_d3dmetal/$dll" ]; then mkdir -p "$sys32" && cp "$larp_d3dmetal/$dll" "$sys32/"; fi
done
ok "DLSS → MetalFX hook in the bottle (D3DMetal's nvngx, nvapi64)"

# ---- 7. The programs --------------------------------------------------------------------------------------
title "The macOS layer's programs"
want_larp=0; want_mask=0; want_shaders=0
if [ $build = 1 ] || [ ! -f macos/larp-mac.exe ]; then want_larp=1; fi
if [ $build = 1 ] || [ ! -f macos/maskfix.dll ] || [ ! -f macos/maskfix-run.exe ]; then want_mask=1; fi
if [ $build = 1 ] || [ ! -d macos/shader-replace ]; then want_shaders=1; fi
if [ $want_larp = 0 ] && [ $want_mask = 0 ] && [ $want_shaders = 0 ]; then
  ok "prebuilt larp-mac.exe, maskfix and replacement shaders are in place"
  info "./setup.sh --build rebuilds them from larp/ and macos/patches/ (needs the build tools)"
else
  tc="$(sed -n 's/^channel *= *"\(.*\)"/\1/p' larp/rust-toolchain.toml | head -n1)"
  formulae=()
  if [ $want_larp = 1 ] || [ $want_mask = 1 ]; then
    for f in mingw-w64 llvm lld; do brew list --versions "$f" >/dev/null 2>&1 || formulae+=("$f"); done
  fi
  if [ $want_larp = 1 ] && ! command -v rustup >/dev/null; then formulae+=(rustup); fi
  if [ ${#formulae[@]} -gt 0 ]; then
    command -v brew >/dev/null || stop "building needs Homebrew (brew.sh), then: brew install ${formulae[*]}"
    note "building needs: ${formulae[*]} (Homebrew)"
    ask "Install them now?" y || stop "build tools missing: brew install ${formulae[*]}"
    brew install "${formulae[@]}"
  fi
  if [ $want_larp = 1 ]; then
    sysroot="$(rustup run "$tc" rustc --print sysroot 2>/dev/null || true)"
    if [ -z "$sysroot" ] || [ ! -d "$sysroot/lib/rustlib/x86_64-pc-windows-gnullvm" ]; then
      note "building needs Rust $tc with its Windows target"
      ask "Install them with rustup now?" y || stop "rustup toolchain install $tc && rustup target add x86_64-pc-windows-gnullvm --toolchain $tc"
      rustup toolchain install "$tc" --profile minimal
      rustup target add x86_64-pc-windows-gnullvm --toolchain "$tc"
    fi
  fi
  if [ $want_mask = 1 ]; then info "building maskfix"; bash macos/src/build.sh; ok "maskfix built"; fi
  if [ $want_larp = 1 ]; then
    info "building larp-mac.exe: larp/ with macos/patches/ (several minutes)"
    LARP_SRC="$here/larp" zsh macos/src/build-larp.sh > macos/build-larp.log 2>&1 || { tail -20 macos/build-larp.log; stop "larp did not build (macos/build-larp.log)"; }
    ok "larp-mac.exe built"
  fi
  if [ $want_shaders = 1 ]; then
    info "building the replacement shaders for D3DMetal's view heap"
    LARP_SRC="$here/larp" CX_APP="$CX_APP" CX_BOTTLE="$CX_BOTTLE" zsh macos/src/build-replacements.sh || stop "the replacement shaders did not build"
    ok "replacement shaders built"
  fi
fi
chmod +x macos/Play.command macos/run.sh Setup.command 2>/dev/null || true

# ---- Done -------------------------------------------------------------------------------------------------
printf '\n%sReady.%s Play: double-click macos/Play.command (or run macos/run.sh).\n' "$B" "$N"
info "the first launch translates and compiles every shader: 15+ minutes at the title screen, once per Mac"
if [ -f "$game/xbs_logo_480.png" ]; then info "the running game shows the game's own icon (made from its xbs_logo_480.png at launch)"; fi
info "in the game: F10 larp's settings menu, F9 its performance panel; full screen (Alt+Enter or the green button) keeps the picture's shape with black bars"
if [ $yes = 0 ] && ask "Start the game now?" n; then exec bash macos/run.sh; fi
