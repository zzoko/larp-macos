#!/bin/zsh
# Builds macos/shader-replace/: larp's replacement shaders (the source's shaders/replace) compiled for
# THIS host's view heap. As the earlier macOS port found: the package's compiled replacements
# (bin/shader-replace) have the heap's limits baked in for a heap of 1,000,000 views (NVIDIA's cap):
# the null slot 999,999, the heap view's slot 606,783 and the end of the title's slots 606,782. D3DMetal
# takes the larger heap of 2,097,152 (the log: "host view heaps: hold 2097152 views"), where the layer
# puts those at 2,097,151, 1,703,935 and 1,703,934, so the shipped replacements clamp to the wrong slots and read and write the wrong
# resources: all eight ray-tracing trace passes and 77 other programs (light atlas, fog volume, the
# final composite among them). Here the sources are copied, the two limits rewritten, and each compiled
# with dxc as the layer's own build does (apps/larp/build.rs). The source folder is not changed.
#
#   build-replacements.sh [views]     views: the heap's size, default 2097152
# dxc (Microsoft's, x64) is in macos/tools/dxc and runs in the bottle.
set -eu
here="${0:A:h:h}"
src="${LARP_SRC:-${here:h}/larp}/shaders/replace"
views="${1:-2097152}"
wine="${CX_APP:-/Applications/CrossOver Preview.app}/Contents/SharedSupport/CrossOver/bin/wine"
bottle="${CX_BOTTLE:-CNF Larp}"
work="$here/build/replace-src"; out="$here/shader-replace"
[[ -d "$src" ]] || { echo "no replacement sources at $src"; exit 1; }
# Wine must run in the bottle (it cannot while the game runs there: its session is inside the sandbox).
"$wine" --bottle "$bottle" --no-gui cmd /c exit 0 >/dev/null 2>&1 \
  || { echo "Wine does not run in the bottle \"$bottle\" (is the game running? quit it first)"; exit 1; }
winpath() { print -r -- "Z:$1" | tr / '\\'; }
rm -rf "$work" "$out.new"; mkdir -p "$work" "$out.new"
cp "$src"/* "$work/"
# In a heap of 1,000,000: the null slot 999,999; the heap view's slot 606,783 (the lists' 2^17 single and
# 2^18 staged slots lie between); the null slot that ends the title's slots, 606,782.
null=$((views - 1)); heapview=$((views - 393217)); titleend=$((views - 393218))
n=$(cat "$work"/*.hlsl "$work"/*.hlsli 2>/dev/null | grep -o -E '\b(999999|606783|606782)u\b' | wc -l | tr -d ' ')
perl -pi -e "s/\\b999999u\\b/${null}u/g; s/\\b606783u\\b/${heapview}u/g; s/\\b606782u\\b/${titleend}u/g" "$work"/*.hlsl "$work"/*.hlsli
echo "limits rewritten: $n (null slot $null, heap view $heapview, end of the title's slots $titleend)"
one() {
  local f=$1 n=${1%.hlsl} p
  case $n in *.compute) p=cs_6_6;; *.pixel) p=ps_6_6;; *.vertex) p=vs_6_6;; *.mesh) p=ms_6_6;; *) echo "FAILED $f: not a stage"; return;; esac
  "$wine" --bottle "$bottle" --no-gui --cx-app "$(winpath "$here/tools/dxc/dxc.exe")" -nologo -T $p -E main -HV 2021 -O3 -Qstrip_reflect \
    -I "$(winpath "$work")" -Fo "$(winpath "$out.new/$n.dxil")" "$(winpath "$work/$f")" > "$out.new/$n.log" 2>&1 || true
  if [[ -s "$out.new/$n.dxil" ]]; then rm -f "$out.new/$n.log"; else echo "FAILED $n: $(head -3 "$out.new/$n.log")"; fi
}
cd "$work"
for f in *.hlsl; do
  one "$f" &
  while (( $(jobs -r | wc -l) >= 6 )); do sleep 0.2; done
done
wait
cp "$work"/*.views "$work"/*.interface "$out.new/" 2>/dev/null || true
made=$(ls "$out.new"/*.dxil 2>/dev/null | wc -l | tr -d ' '); want=$(ls "$work"/*.hlsl | wc -l | tr -d ' ')
[[ "$made" == "$want" ]] || { echo "only $made of $want compiled; macos/shader-replace is left as it was"; rm -rf "$out.new"; exit 1; }
print -r -- "$views" > "$out.VIEWS.txt"   # beside the folder: larp refuses any other file in it
rm -rf "$out"; mv "$out.new" "$out"
echo "built $out: $made shaders for a view heap of $views"
