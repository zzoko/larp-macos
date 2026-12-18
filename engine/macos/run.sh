#!/bin/bash
# larp-macos 2.2: plays the game. Play.app runs it; it runs from Terminal too:
#   engine/macos/run.sh [-SeriesX] [-Intro] [-NoExecute] [-- extra larp run options]
# Each switch below can be set in config/macos.ini (all are listed there, commented out with their
# defaults) or for one launch from Terminal, e.g.  LARP_PRESENT_INTERVAL=0 engine/macos/run.sh
#   name                    default             what it does
#   LARP_SKIP_CHECKS        0                   1: run anyway below Apple M3 / macOS 27 / CrossOver Preview
#   CX_APP                  /Applications/CrossOver Preview.app   the CrossOver to run in
#   CX_BOTTLE               CNF Larp            the bottle
#   CX_GRAPHICS_BACKEND     d3dmetal            Direct3D 12 -> Metal
#   WINEMSYNC               1                   Wine's fast thread synchronisation
#   WINEDEBUG               -all                Wine's own logging off
#   ROSETTA_ADVERTISE_AVX   1                   AVX for the title under Rosetta
#   D3DM_MTL4               0                   1: Metal 4 (works with patch 0011, measured slower)
#   D3DM_ENABLE_METALFX     1                   DLSS upscaling runs on Apple's MetalFX
#   LARP_STOCK              0                   1: the package's bin/larp.exe instead of engine/macos/larp-mac.exe
#   LARP_FRAME_RATE         (menu)              30|40|60 fixes the frame-rate cap (else the F10 menu's)
#   LARP_NETWORK            0                   1: no network block in the sandbox. larp keeps the game offline
#   MASKFIX                 1                   0: no Rosetta store list (patch 0009) and no helper
#   LARP_GAME_ICON          1                   0: the running game shows CrossOver's icon, not the game's logo
#   LARP_INTRO              0                   1: the game's intro plays at launch (-Intro: for one launch); 0: skipped
#   LARP_GAME_MODE          0                   1: macOS's Game Mode forced on while the game runs; needs
#   LARP_PRESENT_INTERVAL   1                   vsync; 0: present at once (choppy when composited)   patch 0014
#   LARP_SCALING            aspect              the 16:9 picture keeps its shape in any window (Alt+Enter
#   LARP_SPATIAL_STREAM     auto                larp's own spatial audio stream for the game on an output
#   LARP_SPATIAL_CAPTURE    (unset)             a file: records what the game's sound writes, and
#   LARP_VIEW_JOIN          0                   the loading-crash fix (memory views never unmapped)  patch 0010
#   LARP_FEED_WATCHDOG      1                   the title's 30 s watchdog fed (slow first frames)    patch 0004
#   LARP_FULL_BARRIER       dispatch            Metal 4 only: barrier after each compute pass        patch 0011
#   LARP_HANDLE_FIX         1                   the frame-stop fix (a handle searched for forever)   patch 0028
#   LARP_QUEUE_RECOVERY     1                   a GPU queue that macOS stopped running replaced by a
#   LARP_GPU_TRAIL          1                   a stall's report names the lists the GPU has not run,
#   LARP_TRAP_FREE          1                   the game's console-only instructions replaced before it
#   LARP_FENCE_WAIT         sleep               with 0025: the game's fence waits sleep 50 us a round
#   LARP_WIDE_COPY          0                   1: larp's reads of game memory in 16-byte moves (with it
#   LARP_SSE4A_FREE         1                   the game's 19 SSE4a insertq replaced before it runs: no
#   LARP_HW_FIRST           1                   larp's stand-ins for the console's hardware ahead of
#   LARP_TITLE_PRIORITY     flat                the game's threads at one priority, time-critical ones
#   LARP_APU_ASYNC          1                   Opus decoded on a thread of its own, as the console's
#   LARP_CARD_BUDGET_MB     30% of RAM          GPU-side memory larp keeps (7,372 MB on 24 GB; 14,745
#   LARP_ALIAS_SHARE        1                   alias-pool copies share memory as on the console
#   LARP_RT_WHOLE           1                   ray-tracing structures in buffers of their own       patch 0003
#   LARP_RT_COMPACT_ROOM    4096                bytes of room in each compacted size the game is given for
#   LARP_CACHE_VERSION      mac1                the cache's name                                     patch 0001
#   LARP_VERTEX_ATTRIBUTES  derived             \
#   LARP_MESH_FOR_METAL     1                    |
#   LARP_NO_DOUBLES         1                    |  what Apple's shader converter and Metal refuse,
#   LARP_PAIRS_WITH_LDS     1                    |  translated another way                           patch 0006
#   LARP_ATOMIC64_OLD_BY_LOAD 1                  |
#   LARP_SAMPLE_GRADIENTS   1                    |
#   LARP_QUAD_READS_WHERE_MADE 1                /
#   LARP_SPLIT_RGB32        1                   3-channel 32-bit buffer views split                  patch 0005
#   LARP_UAV_SIZE_AT_LEVEL0 1                   the blocky-shadow fix                                patch 0008
#   LARP_RAY_LIST_LOOP_LIMIT 32768              ray tracing's ray lists run to their end             patch 0007
#   LARP_RESOLUTION         options.ini's resolution: default (the game's own), or 3840x2160, 2560x1440,
#   LARP_OWNED              options.ini's licenses: the store ids of the add-ons it names (all: both)
#   LARP_MNK_BINDINGS       bindings.ini, where there is one: mouse and keyboard as it binds them
#   MASKFIX_LOG
#   LARP_SUBRENDER_WORKERS  render-recording threads; unset = larp's up to 8 (5 measured slower on an M5 Air)
#   LARP_CORES              thread pinning; macOS allows none
#   LARP_LOG                log filter, e.g. info,larp_hle::modules::gameinput=debug
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
macos="$root/engine/macos"; bin="$root/engine/bin"; config="$root/config"; user="$root/user"

game_dir=""; console=""; crossover_app=""
if [ -f "$config/macos.ini" ]; then
  while IFS= read -r line || [ -n "$line" ]; do
    t="$(printf '%s' "$line" | tr -d '\r' | sed -e 's/[[:space:]];.*$//' -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
    case "$t" in ""|";"*|"#"*) continue ;; *=*) ;; *) echo "config/macos.ini: not key = value: $line" >&2; exit 1 ;; esac
    k="$(printf '%s' "${t%%=*}" | sed 's/[[:space:]]*$//')"
    v="$(printf '%s' "${t#*=}" | sed 's/^[[:space:]]*//')"
    case "$k" in game_dir|crossover_app) v="$(printf '%s' "${line#*=}" | tr -d '\r' | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')" ;; esac
    case "$k" in
      game_dir) game_dir="$v" ;;
      console) console="$(printf '%s' "$v" | tr 'A-Z' 'a-z')" ;;
      crossover_app) crossover_app="$v" ;;
      LARP_*|CX_*|D3DM_*|WINE*|ROSETTA_*|MASKFIX)
        grep -q -E '^[A-Z][A-Z0-9_]*$' <<< "$k" || { echo "config/macos.ini: not a switch: $k" >&2; exit 1; }
        if [ -n "$v" ] && [ -z "${!k+set}" ]; then export "$k=$v"; fi ;;
      *) echo "config/macos.ini: not an option: $line" >&2; exit 1 ;;
    esac
  done < "$config/macos.ini"
fi
CX_APP="${CX_APP:-${crossover_app:-/Applications/CrossOver Preview.app}}"
CX_BOTTLE="${CX_BOTTLE:-CNF Larp}"
wine="$CX_APP/Contents/SharedSupport/CrossOver/bin/wine"

. "$macos/src/require.sh"
larp_require || exit 1
larp_require_crossover "$CX_APP" || exit 1

series_s=1; intro="${LARP_INTRO:-0}"; execute=1; extra=()
case "$intro" in 0|1) ;; *) echo "config/macos.ini: LARP_INTRO is 0 or 1, not $intro" >&2; exit 1 ;; esac
case "$console" in ""|series-s) ;; series-x) series_s=0 ;; *) echo "config/macos.ini: console is series-s or series-x, not $console" >&2; exit 1 ;; esac
while [ $# -gt 0 ]; do
  case "$1" in
    -SeriesS) series_s=1 ;;
    -SeriesX) series_s=0 ;;
    -Intro) intro=1 ;;
    -NoExecute) execute=0 ;;
    --) shift; extra=("$@"); break ;;
    *) echo "unknown option: $1" >&2; exit 2 ;;
  esac
  shift
done

[ -n "$game_dir" ] || { echo "no game folder: set game_dir in $config/macos.ini (Play.app or engine/macos/setup.sh does)" >&2; exit 1; }
title="$game_dir/game_scarlett_master.exe"
[ -f "$title" ] || { echo "no game at $title" >&2; exit 1; }
larp_require_game "$game_dir" || exit 1

frame_rate=; stream_budget=default; resolution=default; licenses=all
if [ -f "$config/options.ini" ]; then
  while IFS= read -r line; do
    t="$(printf '%s' "$line" | tr -d '\r' | sed -e 's/[;#].*$//' -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
    [ -n "$t" ] || continue
    k="$(printf '%s' "${t%%=*}" | tr 'A-Z' 'a-z' | sed 's/[[:space:]]*$//')"
    v="$(printf '%s' "${t#*=}" | tr 'A-Z' 'a-z' | sed 's/^[[:space:]]*//')"
    case "$k" in
      frame_rate) frame_rate="$v" ;;
      stream_budget) stream_budget="$v" ;;
      resolution) resolution="$v" ;;
      licenses) licenses="$v" ;;
      game_dir) ;;
      *) echo "options.ini: not an option: $line" >&2; exit 1 ;;
    esac
  done < "$config/options.ini"
fi
case "$resolution" in
  default|3840x2160|2560x1440|1920x1080|1664x936|1280x720) ;;
  *) echo "options.ini: resolution is default, 3840x2160, 2560x1440, 1920x1080, 1664x936 or 1280x720, not $resolution" >&2
     exit 1 ;;
esac
owned=
case "$licenses" in
  none|"") ;;
  all) owned=9PN4LLBR8RCH,9PLVSSH8849X ;;
  *) for name in $(printf '%s' "$licenses" | tr ',' ' '); do
       case "$name" in
         ultimate) id=9PN4LLBR8RCH ;;
         vcp) id=9PLVSSH8849X ;;
         *) echo "options.ini: licenses is none, all, or ultimate and vcp separated by commas, not $licenses" >&2
            exit 1 ;;
       esac
       owned="${owned:+$owned,}$id"
     done ;;
esac
frame_rate="${LARP_FRAME_RATE:-}"
case "$frame_rate" in ""|30|40|60) ;; *) echo "LARP_FRAME_RATE is 30, 40 or 60, not $frame_rate" >&2; exit 1 ;; esac

winpath() { printf 'Z:%s' "$1" | tr '/' '\\'; }
have_python() {
  local py; py="$(command -v python3 2>/dev/null)" || return 1
  if [ "$py" = /usr/bin/python3 ]; then xcode-select -p >/dev/null 2>&1 || return 1; fi
  python3 -I -c '' >/dev/null 2>&1
}

mkdir -p "$user/cache/pipelines" "$user/data" "$user/logs"
export LARP_CACHE_DIR="$(winpath "$user/cache")"
export LARP_DATA_DIR="$(winpath "$user/data")"
if [ -n "$frame_rate" ]; then export LARP_FRAME_RATE="$frame_rate"; fi
if [ "$resolution" != default ]; then export LARP_RESOLUTION="${LARP_RESOLUTION:-$resolution}"; fi
if [ -n "$owned" ]; then export LARP_OWNED="${LARP_OWNED:-$owned}"; fi
if [ -f "$config/bindings.ini" ]; then export LARP_MNK_BINDINGS="${LARP_MNK_BINDINGS:-$(winpath "$config/bindings.ini")}"; fi
export LARP_DLSS_PATH="$(winpath "$bin/dlss")"
export LARP_FSR_PATH="$(winpath "$bin/fsr")"
export CX_GRAPHICS_BACKEND="${CX_GRAPHICS_BACKEND:-d3dmetal}"
export WINEMSYNC="${WINEMSYNC:-1}"
export ROSETTA_ADVERTISE_AVX="${ROSETTA_ADVERTISE_AVX:-1}"
export D3DM_ENABLE_METALFX="${D3DM_ENABLE_METALFX:-1}"
export LARP_PRESENT_INTERVAL="${LARP_PRESENT_INTERVAL:-1}"
export LARP_SCALING="${LARP_SCALING:-aspect}"
export LARP_SPATIAL_STREAM="${LARP_SPATIAL_STREAM:-auto}"
export D3DM_MTL4="${D3DM_MTL4:-0}"
if [ "$D3DM_MTL4" = 1 ]; then export LARP_FULL_BARRIER="${LARP_FULL_BARRIER:-dispatch}"; fi
export LARP_RT_WHOLE="${LARP_RT_WHOLE:-1}"
export LARP_RT_COMPACT_ROOM="${LARP_RT_COMPACT_ROOM:-4096}"
export WINEDEBUG="${WINEDEBUG:--all}"

exe="$bin/larp.exe"
if [ "${LARP_STOCK:-0}" != 1 ] && [ -f "$macos/larp-mac.exe" ]; then
  exe="$macos/larp-mac.exe"
  export LARP_SDL_PATH="$(winpath "$bin")"
  if [ -d "$macos/shader-replace" ]; then
    export LARP_SHADER_REPLACE="$(winpath "$macos/shader-replace")"
  else
    export LARP_SHADER_REPLACE="$(winpath "$bin/shader-replace")"
  fi
  export LARP_VERTEX_ATTRIBUTES="${LARP_VERTEX_ATTRIBUTES:-derived}"
  export LARP_MESH_FOR_METAL="${LARP_MESH_FOR_METAL:-1}"
  export LARP_NO_DOUBLES="${LARP_NO_DOUBLES:-1}"
  export LARP_PAIRS_WITH_LDS="${LARP_PAIRS_WITH_LDS:-1}"
  export LARP_ATOMIC64_OLD_BY_LOAD="${LARP_ATOMIC64_OLD_BY_LOAD:-1}"
  export LARP_SPLIT_RGB32="${LARP_SPLIT_RGB32:-1}"
  export LARP_SAMPLE_GRADIENTS="${LARP_SAMPLE_GRADIENTS:-1}"
  export LARP_QUAD_READS_WHERE_MADE="${LARP_QUAD_READS_WHERE_MADE:-1}"
  export LARP_VIEW_JOIN="${LARP_VIEW_JOIN:-0}"
  export LARP_RAY_LIST_LOOP_LIMIT="${LARP_RAY_LIST_LOOP_LIMIT:-32768}"
  export LARP_UAV_SIZE_AT_LEVEL0="${LARP_UAV_SIZE_AT_LEVEL0:-1}"
  ram_mb=$(( $(sysctl -n hw.memsize) / 1048576 ))
  export LARP_CARD_BUDGET_MB="${LARP_CARD_BUDGET_MB:-$(( ram_mb * 3 / 10 ))}"
  export LARP_ALIAS_SHARE="${LARP_ALIAS_SHARE:-1}"
  export LARP_TRAP_FREE="${LARP_TRAP_FREE:-1}"
  export LARP_WIDE_COPY="${LARP_WIDE_COPY:-0}"
  export LARP_FEED_WATCHDOG="${LARP_FEED_WATCHDOG:-1}"
  export LARP_CACHE_VERSION="${LARP_CACHE_VERSION:-mac1}"
fi
layer=0; [ "$exe" = "$macos/larp-mac.exe" ] && layer=1
if [ $layer = 1 ]; then
  logo="$game_dir/xbs_logo_480.png"; iconed="$macos/local/larp-mac.exe"
  if [ "${LARP_GAME_ICON:-1}" != 0 ] && [ -f "$logo" ] && have_python; then
    if [ ! -f "$iconed" ] || [ "$iconed" -ot "$exe" ] || [ "$iconed" -ot "$logo" ] \
       || [ "$iconed" -ot "$macos/src/set-icon.py" ]; then
      mkdir -p "$macos/local"
      if python3 -I "$macos/src/set-icon.py" "$exe" "$logo" "$iconed" >/dev/null 2>&1; then
        cp -p "$macos"/lib*.dll "$macos/local/" 2>/dev/null || true   # its C++ runtime beside it
      else
        rm -f "$iconed"; echo "icon: the game's logo could not be added; CrossOver's icon shows"
      fi
    fi
    [ -f "$iconed" ] && exe="$iconed"
  else
    rm -f "$iconed"
  fi
fi
echo "program: $exe"

d3dm_name="$(basename "$exe")"
d3dm_mode="mtl4-${D3DM_MTL4:-0}"
d3dm_live="$(getconf DARWIN_USER_CACHE_DIR)d3dm/$d3dm_name"
d3dm_keep="$user/cache/d3dmetal/$d3dm_name.$d3dm_mode"
d3dm_mark="$user/cache/d3dmetal/$d3dm_name.live-mode"
kb() { if [ -d "$1" ]; then du -sk "$1" | cut -f1; else echo 0; fi; }
d3dm_uuid="$(larp_d3dm_uuid "$CX_APP")"   # this D3DMetal's build, to judge slots by (require.sh); empty: not by it
d3dm_ran="$user/cache/d3dmetal/$d3dm_name.$d3dm_mode.macos"   # the macOS a run last made pipelines on (status.sh)
d3dm_for() {  # $1: a cache folder; what its newest slot was compiled for: current, macOS, D3DMetal; none
  local v; v="$(larp_d3dm_newest "$1")"
  if [ -n "$v" ]; then larp_d3dm_judge "$v" "$d3dm_uuid"; else echo none; fi
}
d3dm_same() {  # $1 holds each slot of the live cache, with the same version.bin
  local v
  for v in "$d3dm_live"/shaders.cache/*/version.bin; do
    [ -f "$v" ] || continue
    cmp -s "$v" "$1/${v#"$d3dm_live"/}" || return 1
  done
  return 0
}
d3dm_prune() {  # each slot of another macOS or D3DMetal, out of the live cache and the copy
  local newest d v
  newest="$(larp_d3dm_newest "$d3dm_live")"
  [ -n "$newest" ] || return 0
  for d in "$d3dm_live" "$d3dm_keep"; do
    for v in "$d"/shaders.cache/*/version.bin; do
      [ -f "$v" ] || continue
      cmp -s "$v" "$newest" && continue
      [ "$(larp_d3dm_judge "$v" "$d3dm_uuid")" = current ] && continue
      rm -rf "$(dirname "$v")" && echo "d3dmetal cache: a slot of another macOS or D3DMetal deleted ($(basename "$(dirname "$v")"), $([ "$d" = "$d3dm_live" ] && echo the live cache || echo the copy))"
    done
  done
  return 0
}
d3dm_save() {  # live -> $1, unless the live one is clearly smaller than what $1 holds for the same versions
  local l k; l=$(kb "$d3dm_live"); k=$(kb "$1")
  [ "$l" -gt 0 ] || return 1
  if [ $((l * 10)) -ge $((k * 9)) ] || ! d3dm_same "$1"; then
    mkdir -p "$1" && rsync -a --delete "$d3dm_live/" "$1/" && return 0
  fi
  return 1
}
d3dm_guard() {  # best effort: called with "|| true", so nothing in it stops a launch
  if ps -Ao comm= | grep -F "\\$d3dm_name" >/dev/null; then echo "d3dmetal cache: left alone, the game is running"; return 0; fi
  mkdir -p "$user/cache/d3dmetal"
  local was jw; was="$(cat "$d3dm_mark" 2>/dev/null || true)"
  if [ -n "$was" ] && [ "$was" != "$d3dm_mode" ]; then
    d3dm_save "$user/cache/d3dmetal/$d3dm_name.$was" && echo "d3dmetal cache: the $was cache saved to user/cache/d3dmetal/$d3dm_name.$was"
    jw="$(d3dm_for "$d3dm_keep")"
    if [ -d "$d3dm_keep" ] && [ "$jw" != macOS ] && [ "$jw" != D3DMetal ]; then
      mkdir -p "$d3dm_live" && rsync -a --delete "$d3dm_keep/" "$d3dm_live/" && echo "d3dmetal cache: the $d3dm_mode cache put back ($(( $(kb "$d3dm_keep") / 1024 )) MB)"
    elif [ -d "$d3dm_keep" ]; then
      echo "d3dmetal cache: the $d3dm_mode copy was compiled for another macOS or D3DMetal: not put back"
    else
      echo "d3dmetal cache: first run with $d3dm_mode; it starts from the $was cache, which stays saved"
    fi
  fi
  printf '%s\n' "$d3dm_mode" > "$d3dm_mark"
  d3dm_prune
  if [ "${1:-}" = after ] && grep -a -q -E '\([0-9]+ being made\)' "$log" 2>/dev/null; then
    sw_vers -productVersion > "$d3dm_ran" 2>/dev/null || true
  fi
  if [ "${1:-}" = before ] && { [ ! -d "$d3dm_keep" ] || [ "$(d3dm_for "$d3dm_keep")" = none ]; }; then return 0; fi
  local l k jl jk; l=$(kb "$d3dm_live"); k=$(kb "$d3dm_keep")
  jl="$(d3dm_for "$d3dm_live")"; jk="$(d3dm_for "$d3dm_keep")"
  if [ "${1:-}" = before ] && [ "$jk" = current ] && [ "$jl" != current ] && [ "$jl" != none ]; then
    mkdir -p "$d3dm_live" && rsync -a --delete "$d3dm_keep/" "$d3dm_live/" && echo "d3dmetal cache: the copy put back ($((k / 1024)) MB): the live one was compiled for another macOS or D3DMetal"
  elif [ "$k" -gt 0 ] && ! d3dm_same "$d3dm_keep"; then
    d3dm_save "$d3dm_keep" && echo "d3dmetal cache: compiled again for a new macOS or D3DMetal ($((l / 1024)) MB so far); the copy in user/cache/d3dmetal/$d3dm_name.$d3dm_mode follows it"
  elif [ $((l * 10)) -lt $((k * 9)) ] && [ "$jk" != macOS ] && [ "$jk" != D3DMetal ]; then
    mkdir -p "$d3dm_live" && rsync -a --delete "$d3dm_keep/" "$d3dm_live/" && echo "d3dmetal cache: restored $((k / 1024)) MB of $d3dm_mode (the live one had $((l / 1024)) MB)"
    d3dm_prune
  elif d3dm_save "$d3dm_keep"; then
    echo "d3dmetal cache: $((l / 1024)) MB, copy in user/cache/d3dmetal/$d3dm_name.$d3dm_mode up to date"
  fi
  return 0
}
d3dm_guard before || true

args=(run "$(winpath "$title")")
[ $execute = 1 ] && args+=(--execute)
[ $series_s = 1 ] && args+=(--console series-s)
[ "$stream_budget" != default ] && args+=(--stream-budget "$stream_budget")
[ ${#extra[@]} -gt 0 ] && args+=("${extra[@]}")
args+=(--)
[ $intro = 1 ] || args+=(-skipToIIS)

log="$user/logs/play.log"
if [ -s "$log" ]; then mv "$log" "$user/logs/play-$(date -r "$log" +%Y%m%d-%H%M%S).log"; fi
ls -t "$user"/logs/play-2*.log 2>/dev/null | tail -n +11 | while IFS= read -r old; do rm -f "$old"; done || true

prefix=()
if [ "${MASKFIX:-1}" != 0 ] && [ -f "$macos/maskfix.dll" ]; then
  key="$(stat -f '%z-%m' "$title")"
  sites="$user/cache/sites/$key-v2.txt"   # kept with the player's files: an update replaces engine/
  if [ ! -s "$sites" ] && [ -s "$macos/sites/$key-v2.txt" ]; then   # where 2.0 and older made it
    mkdir -p "$user/cache/sites" && cp -p "$macos/sites/$key-v2.txt" "$sites"
  fi
  if [ ! -s "$sites" ]; then
    echo "maskfix: listing the title's vector stores Rosetta cannot resume (once)"
    mkdir -p "$user/cache/sites"
    have_python || { echo "the first launch needs python3: install Apple's Command Line Tools (xcode-select --install), then start again" >&2; exit 1; }
    (cd "$user/cache/sites" && python3 -I "$macos/src/find-sites.py" "$title" "$sites.tmp") && mv "$sites.tmp" "$sites"
  fi
  if [ $layer = 1 ]; then
    export LARP_ROSETTA_STORES="$(winpath "$sites")"
  else
    export MASKFIX_SITES="$(winpath "$sites")"
  fi
  export MASKFIX_LOG="$(winpath "$user/logs/maskfix.log")"
  prefix=("$macos/maskfix-run.exe")
fi
echo "game: $title, as an Xbox Series $([ $series_s = 1 ] && echo S || echo X)"
if [ -n "$frame_rate" ]; then fr_said="$frame_rate (LARP_FRAME_RATE)"; else fr_said="the in-game menu's (F10)"; fi
echo "frame rate $fr_said, stream budget $stream_budget, output size $resolution, add-ons $licenses (options.ini)"
echo "mouse and keyboard: $([ -f "$config/bindings.ini" ] && echo "as bindings.ini binds them" || echo "larp's fixed keyboard table")"
echo "log:  $log"
cd "$root"
set +e
profile='(version 1)(allow default)(deny file-write* (subpath (param "GAME")))'
[ "${LARP_NETWORK:-0}" = 1 ] || profile="$profile"'(deny network-outbound (remote ip "*:*"))'
game_mode_tool=""
if [ "${LARP_GAME_MODE:-0}" = 1 ]; then game_mode_tool="$(xcrun -f gamepolicyctl 2>/dev/null || true)"; fi
game_mode_back() { [ -n "$game_mode_tool" ] && "$game_mode_tool" game-mode set auto >/dev/null 2>&1; game_mode_tool=""; }
if [ -n "$game_mode_tool" ]; then
  if "$game_mode_tool" game-mode set on >/dev/null 2>&1; then
    trap game_mode_back EXIT INT TERM
    echo "game mode: forced on for this run (LARP_GAME_MODE=1)"
  else
    game_mode_tool=""
  fi
fi
/usr/bin/sandbox-exec -D "GAME=$game_dir" -p "$profile" \
  "$wine" --bottle "$CX_BOTTLE" "${prefix[@]}" "$exe" "${args[@]}" > "$log" 2>&1
rc=$?
game_mode_back
d3dm_guard after || true
echo "exit $rc"
exit $rc
