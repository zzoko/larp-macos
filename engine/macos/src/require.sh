# shellcheck shell=bash
# Sourced by setup.sh and macos/run.sh: the Macs this setup supports. Stops with a reason on any other;
# LARP_SKIP_CHECKS=1 turns each stop into a warning (for deliberate testing elsewhere).
#   Apple Silicon M3 or newer   hardware ray tracing (the game's lighting), mesh shaders, the tested GPU family
#   macOS 27 or newer           the D3DMetal, Rosetta and MetalFX behaviour the patches were made against
#   the game at 1.0.2.1         larp_require_game, below
LARP_MIN_CHIP=3
LARP_MIN_MACOS=27

larp_require() {
  local problems=() chip gen os
  if [ "$(sysctl -n hw.optional.arm64 2>/dev/null || true)" != 1 ]; then
    problems+=("this is not an Apple Silicon Mac (D3DMetal runs on Apple Silicon only)")
  else
    chip="$(sysctl -n machdep.cpu.brand_string 2>/dev/null || true)"
    gen="$(printf '%s' "$chip" | sed -n 's/^Apple M\([0-9][0-9]*\).*/\1/p')"
    if [ -z "$gen" ]; then
      problems+=("the chip \"$chip\" is not one this recognises (Apple M3 or newer is needed)")
    elif [ "$gen" -lt "$LARP_MIN_CHIP" ]; then
      problems+=("$chip: Apple M$LARP_MIN_CHIP or newer is needed (hardware ray tracing)")
    fi
  fi
  os="$(sw_vers -productVersion 2>/dev/null || echo 0)"
  if [ "${os%%.*}" -lt "$LARP_MIN_MACOS" ]; then
    problems+=("macOS $os: macOS $LARP_MIN_MACOS or newer is needed")
  fi
  [ ${#problems[@]} -eq 0 ] && return 0
  local p
  for p in "${problems[@]}"; do printf 'not supported: %s\n' "$p" >&2; done
  if [ "${LARP_SKIP_CHECKS:-0}" = 1 ]; then
    printf 'LARP_SKIP_CHECKS=1: going on anyway, untested\n' >&2
    return 0
  fi
  printf '(LARP_SKIP_CHECKS=1 goes on anyway, untested)\n' >&2
  return 1
}

LARP_TESTED_CROSSOVER="27.0.0.41428"
LARP_TESTED_D3DMETAL="4.0b4"
LARP_MIN_D3DMETAL=4
LARP_MIN_CROSSOVER="27.0.0.41428"   # CrossOver Preview's build: the tested one, the latest when this was made

larp_version_at_least() {
  local IFS=. i a b
  local -a x=($1) y=($2)
  for ((i = 0; i < ${#x[@]} || i < ${#y[@]}; i++)); do
    a=$((10#${x[i]:-0})) b=$((10#${y[i]:-0}))
    ((a > b)) && return 0
    ((a < b)) && return 1
  done
  return 0
}

larp_require_crossover() {
  local app="$1" cx="$1/Contents/SharedSupport/CrossOver" plist ver d3dm
  [ -x "$cx/bin/wine" ] || { printf 'not supported: no CrossOver at %s (CrossOver Preview with Game Porting Toolkit 4; CX_APP names another)\n' "$app" >&2; return 1; }
  ver="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$app/Contents/Info.plist" 2>/dev/null || echo '?')"
  plist="$cx/lib/apple_gptk/external/D3DMetal.framework/Versions/A/Resources/Info.plist"
  d3dm=""
  [ -f "$plist" ] && d3dm="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$plist" 2>/dev/null || true)"
  local major; major="$(printf '%s' "$d3dm" | sed -n 's/^\([0-9][0-9]*\).*/\1/p')"
  larp_d3dmetal="$cx/lib/apple_gptk/wine/x86_64-windows"
  printf 'crossover: %s, D3DMetal %s\n' "$ver" "${d3dm:-not found}"
  if ! printf '%s' "$ver" | grep -q -E '^[0-9]+(\.[0-9]+)*$' || ! larp_version_at_least "$ver" "$LARP_MIN_CROSSOVER"; then
    printf 'not supported: CrossOver %s at %s; CrossOver Preview %s or newer is needed\n' "$ver" "$app" "$LARP_MIN_CROSSOVER" >&2
    if [ "${LARP_SKIP_CHECKS:-0}" != 1 ]; then printf '(LARP_SKIP_CHECKS=1 goes on anyway, untested)\n' >&2; return 1; fi
    printf 'LARP_SKIP_CHECKS=1: going on anyway, untested\n' >&2
  fi
  if [ -z "$major" ] || [ "$major" -lt "$LARP_MIN_D3DMETAL" ]; then
    printf 'not supported: D3DMetal %s in %s; %s or newer is needed (Game Porting Toolkit 4)\n' "${d3dm:-missing}" "$app" "$LARP_MIN_D3DMETAL" >&2
    if [ "${LARP_SKIP_CHECKS:-0}" = 1 ]; then printf 'LARP_SKIP_CHECKS=1: going on anyway, untested\n' >&2; return 0; fi
    printf '(LARP_SKIP_CHECKS=1 goes on anyway, untested)\n' >&2
    return 1
  fi
  if [ "$ver" != "$LARP_TESTED_CROSSOVER" ] || [ "$d3dm" != "$LARP_TESTED_D3DMETAL" ]; then
    printf 'notice: tested with CrossOver %s and D3DMetal %s; this one is untested\n' "$LARP_TESTED_CROSSOVER" "$LARP_TESTED_D3DMETAL"
  fi
  return 0
}

LARP_GAME_ID="RockstarGamesInc.28872443D20A7"
LARP_GAME_VERSION="1.0.2.1"

larp_require_game() {
  local dir="$1" f id="" name="" ver="" problem=""
  for f in MicrosoftGame.Config MicrosoftGame.config appxmanifest.xml AppxManifest.xml; do
    [ -f "$dir/$f" ] || continue
    id="$(tr '\r\n\t' '   ' < "$dir/$f" 2>/dev/null | grep -o '<Identity [^>]*>' | head -n1 || true)"
    [ -n "$id" ] && break
  done
  name="$(printf '%s' "$id" | sed -n 's/.*[ ]Name="\([^"]*\)".*/\1/p')"
  ver="$(printf '%s' "$id" | sed -n 's/.*[ ]Version="\([^"]*\)".*/\1/p')"
  if [ -z "$id" ]; then
    problem="no MicrosoftGame.Config with the game's identity in $dir"
  elif [ "$name" != "$LARP_GAME_ID" ]; then
    problem="$dir holds ${name:-an unnamed package}, not this game ($LARP_GAME_ID)"
  elif [ "$ver" != "$LARP_GAME_VERSION" ]; then
    problem="game version ${ver:-unknown} in $dir; this setup is made for $LARP_GAME_VERSION (its patches, shaders and larp's per-build fixes)"
  fi
  if [ -z "$problem" ]; then printf 'game: version %s\n' "$ver"; return 0; fi
  printf 'not supported: %s\n' "$problem" >&2
  if [ "${LARP_SKIP_CHECKS:-0}" = 1 ]; then printf 'LARP_SKIP_CHECKS=1: going on anyway, untested\n' >&2; return 0; fi
  printf '(LARP_SKIP_CHECKS=1 goes on anyway, untested)\n' >&2
  return 1
}

larp_macos_triple() {  # this macOS as version.bin names it: 27.3 is air64-apple-macosx27.3.0
  local v; v="$(sw_vers -productVersion 2>/dev/null || true)"
  case "$v" in *.*.*) ;; *.*) v="$v.0" ;; ?*) v="$v.0.0" ;; esac
  printf 'air64-apple-macosx%s' "$v"
}
larp_d3dm_uuid() {  # $1: the CrossOver app; its D3DMetal's x86-64 UUID (32 lower-case hex digits), or nothing
  local fw="$1/Contents/SharedSupport/CrossOver/lib/apple_gptk/external/D3DMetal.framework/Versions/A/D3DMetal" dev d u
  [ -f "$fw" ] || return 0
  dev="$(xcode-select -p 2>/dev/null || true)"
  for d in "${dev:-/nonexistent}/usr/bin/dwarfdump" "${dev:-/nonexistent}/Toolchains/XcodeDefault.xctoolchain/usr/bin/dwarfdump" \
           /Library/Developer/CommandLineTools/usr/bin/dwarfdump; do
    [ -x "$d" ] || continue
    u="$("$d" --uuid --arch x86_64 "$fw" 2>/dev/null | awk 'NR == 1 { print $2 }' | tr -d '-' | tr 'A-F' 'a-f' || true)"
    if [ ${#u} -eq 32 ]; then printf '%s' "$u"; return 0; fi
  done
  return 0
}
larp_d3dm_judge() {  # $1: a slot's version.bin, $2: D3DMetal's UUID or nothing; prints current, macOS or D3DMetal
  local hex
  if ! grep -a -q -F 'air64-apple-macosx' "$1" 2>/dev/null; then echo current; return 0; fi
  if ! grep -a -q -F "$(larp_macos_triple)" "$1" 2>/dev/null; then echo macOS; return 0; fi
  hex="$(xxd -p "$1" 2>/dev/null | tr -d '\n' || true)"
  if [ -n "${2:-}" ] && [[ "$hex" != *"$2"* ]]; then echo D3DMetal; return 0; fi
  echo current
}
larp_d3dm_newest() {  # $1: a cache folder; its newest slot's version.bin (the one last written), or nothing
  ls -t "$1"/shaders.cache/*/version.bin 2>/dev/null | head -n1 || true
}
