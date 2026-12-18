#!/bin/bash
# What Play.app shows before it offers setup or Play: one key=value line each, from the same checks
# setup.sh and run.sh make (require.sh). Changes nothing. Run it from Terminal to see what the app sees:
#   engine/macos/src/status.sh
set -uo pipefail
root="$(cd "$(dirname "$0")/../../.." && pwd)"
macos="$root/engine/macos"; config="$root/config"; user="$root/user"
. "$macos/src/require.sh"
say() { printf '%s=%s\n' "$1" "$2"; }
ini() {
  [ -f "$config/macos.ini" ] || return 0
  K="$1" awk 'BEGIN { k = ENVIRON["K"] }
    { raw = $0; sub(/\r$/, "", raw); t = raw; sub(/[[:space:]];.*$/, "", t); sub(/^[[:space:]]+/, "", t)
      if (t ~ /^[;#]/ || index(t, "=") == 0) next
      key = substr(t, 1, index(t, "=") - 1); sub(/[[:space:]]+$/, "", key)
      if (key != k) next
      if (k == "game_dir" || k == "crossover_app") t = raw   # a path, to the end of the line
      v = substr(t, index(t, "=") + 1); sub(/^[[:space:]]+/, "", v); sub(/[[:space:]]+$/, "", v); print v; exit }' "$config/macos.ini"
}

skip="${LARP_SKIP_CHECKS-$(ini LARP_SKIP_CHECKS)}"
if [ "$skip" = 1 ]; then say checks_skipped 1; else say checks_skipped 0; fi
export LARP_SKIP_CHECKS=0

say mac_chip "$(sysctl -n machdep.cpu.brand_string 2>/dev/null || echo '?')"
say mac_memory_gb "$(( $(sysctl -n hw.memsize) / 1073741824 ))"
say macos "$(sw_vers -productVersion)"
if req="$(larp_require 2>&1)"; then say mac_ok 1
else say mac_ok 0; say mac_problem "$(printf '%s\n' "$req" | sed -n 's/^not supported: //p' | paste -sd ';' - | sed 's/;/; /g')"; fi
if arch -x86_64 /usr/bin/true 2>/dev/null; then say rosetta 1; else say rosetta 0; fi
py="$(command -v python3 2>/dev/null || true)"
if [ -n "$py" ] && { [ "$py" != /usr/bin/python3 ] || xcode-select -p >/dev/null 2>&1; } && python3 -I -c '' >/dev/null 2>&1; then
  say python 1; else say python 0; fi

app="${CX_APP:-$(ini crossover_app)}"; app="${app:-/Applications/CrossOver Preview.app}"
say crossover_app "$app"
cx_out="$(larp_require_crossover "$app" 2>&1)"; cx_rc=$?
ver="$(printf '%s\n' "$cx_out" | sed -n 's/^crossover: \([^,]*\), D3DMetal \(.*\)$/\1/p' | head -n1)"
d3dm="$(printf '%s\n' "$cx_out" | sed -n 's/^crossover: \([^,]*\), D3DMetal \(.*\)$/\2/p' | head -n1)"
say crossover_version "$ver"; say d3dmetal_version "$d3dm"
say crossover_tested "$LARP_TESTED_CROSSOVER with D3DMetal $LARP_TESTED_D3DMETAL"
if [ ! -x "$app/Contents/SharedSupport/CrossOver/bin/wine" ]; then say crossover_state missing
elif [ $cx_rc -ne 0 ]; then say crossover_state too-old
elif [ "$ver" = "$LARP_TESTED_CROSSOVER" ] && [ "$d3dm" = "$LARP_TESTED_D3DMETAL" ]; then say crossover_state tested
elif larp_version_at_least "$ver" "$LARP_TESTED_CROSSOVER"; then say crossover_state newer-untested
else say crossover_state older-untested; fi

game="$(ini game_dir)"
say game_dir "$game"
if [ -z "$game" ]; then say game_state unset
elif [ ! -f "$game/game_scarlett_master.exe" ]; then say game_state missing
elif g="$(larp_require_game "$game" 2>&1)"; then say game_state ok; say game_version "${g#game: version }"
else say game_state unsupported; say game_problem "$(printf '%s\n' "$g" | sed -n 's/^not supported: //p' | head -n1)"; fi
console="$(ini console)"; say console "${console:-series-s}"

bottle="${CX_BOTTLE:-$(ini CX_BOTTLE)}"; bottle="${bottle:-CNF Larp}"
say bottle "$bottle"
if [ -d "$HOME/Library/Application Support/CrossOver/Bottles/$bottle" ]; then say bottle_ok 1; else say bottle_ok 0; fi
if [ -f "$macos/larp-mac.exe" ] && [ -f "$macos/maskfix.dll" ] && [ -f "$macos/maskfix-run.exe" ] && [ -d "$macos/shader-replace" ]; then
  say programs_ok 1; else say programs_ok 0; fi
if xcrun -f gamepolicyctl >/dev/null 2>&1; then say game_mode_tool 1; else say game_mode_tool 0; fi

mb() { if [ -d "$1" ]; then echo $(( $(du -sk "$1" | cut -f1) / 1024 )); else echo 0; fi; }
mtl4="${D3DM_MTL4:-$(ini D3DM_MTL4)}"; mtl4="${mtl4:-0}"
live="$(getconf DARWIN_USER_CACHE_DIR)d3dm/larp-mac.exe"; kept="$user/cache/d3dmetal/larp-mac.exe.mtl4-$mtl4"
d3dm_uuid="$(larp_d3dm_uuid "$app")"
d3dm_newest="$(larp_d3dm_newest "$live")"
ran_on="$(cat "$kept.macos" 2>/dev/null || true)"; this_macos="$(sw_vers -productVersion 2>/dev/null || true)"
ran_here=0; if [ -n "$ran_on" ] && [ "$ran_on" = "$this_macos" ]; then ran_here=1; fi
d3dm_mb=0; outdated=""
for c in "$live" "$kept"; do
  for v in "$c"/shaders.cache/*/version.bin; do
    [ -f "$v" ] || continue
    f="$(larp_d3dm_judge "$v" "$d3dm_uuid")"
    if [ "$f" != current ] && [ $ran_here = 1 ] && [ -n "$d3dm_newest" ] && cmp -s "$v" "$d3dm_newest"; then f=current; fi
    if [ "$f" = current ]; then m="$(mb "$(dirname "$v")")"; if [ "$m" -gt "$d3dm_mb" ]; then d3dm_mb="$m"; fi
    elif [ -z "$outdated" ]; then outdated="$f"; fi
  done
done
left=""
if [ -f "$user/logs/play.log" ]; then
  made="$(sed 's/\x1b\[[0-9;]*m//g' "$user/logs/play.log" | grep -a -o -E '\([0-9]+ being made\)' | tr -dc '0-9\n' || true)"
  if [ -n "$made" ] && ! grep -q -x 0 <<< "$made"; then left="$(tail -n1 <<< "$made")"; fi
fi
larp_mb=$(mb "$user/cache/shaders")
say shader_cache_mb "$larp_mb"; say d3dmetal_cache_mb "$d3dm_mb"
if [ "$d3dm_mb" -eq 0 ] && [ -n "$outdated" ]; then say shaders outdated; say shaders_outdated_by "$outdated"
elif [ "$d3dm_mb" -gt 0 ] && [ -n "$left" ] && [ "$left" -gt 0 ]; then say shaders partial; say shaders_left "$left"
elif [ "$larp_mb" -ge 100 ] && [ "$d3dm_mb" -ge 1000 ]; then say shaders compiled
else say shaders not-compiled; fi

if ps -Ao comm= | grep -F '\larp-mac.exe' >/dev/null; then say running 1; else say running 0; fi   # not -q: see run.sh
log="$user/logs/play.log"
if [ -f "$log" ]; then
  say last_run "$(date -r "$log" '+%Y-%m-%d %H:%M')"
  crash="$(sed 's/\x1b\[[0-9;]*m//g' "$log" | grep -a -E '^larp: .* 0x[0-9a-f]{8} at |panicked at|stall: no frame begun for 60 s' | tail -n1 | cut -c1-300)"
  say last_crash "$crash"
  skip="$(sed 's/\x1b\[[0-9;]*m//g' "$log" | grep -a -F 'a view looks up a handle that is not in the table' | tail -n1 | cut -c1-300)"
  say last_skip "$skip"
  back="$(sed 's/\x1b\[[0-9;]*m//g' "$log" | grep -a -F 'a new queue runs it now' | grep -a -v -F 'test=true' | tail -n1 | cut -c1-300)"
  say last_recovered "$back"
fi
