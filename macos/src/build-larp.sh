#!/bin/zsh
# Builds macos/larp-mac.exe: the larp source (LARP_SRC, default the repo's larp/ folder) copied to a build
# folder, with macos/patches/*.patch applied to the copy. The source folder is not changed.
# The build folder is the same on every Mac (LARP_BUILD_DIR, default /private/tmp/larp-macos-build) and the
# paths of this user's home are remapped (--remap-path-prefix): the program names no user and no Mac's
# folders (Rust keeps source paths for its panic messages, debug info and larp's own source-tree check).
# Toolchain: the system's rustup (Homebrew) with the Rust version the source pins (its rust-toolchain.toml)
# and its x86_64-pc-windows-gnullvm target; Homebrew's llvm, lld and mingw-w64; the linker wrapper in
# macos/tools/gnullvm-cc.sh. LARP_TOOLS=<dir with rustup/ and cargo/> uses a toolchain of its own instead.
set -eu
here="${0:A:h:h}"
src="${LARP_SRC:-${here:h}/larp}"
[[ -f "$src/Cargo.toml" ]] || { echo "no larp source at $src"; exit 1; }
work="${LARP_BUILD_DIR:-/private/tmp/larp-macos-build}"
mkdir -p "$work/src"
rsync -a --delete --exclude target --exclude .git --exclude .DS_Store "$src/" "$work/src/"
cd "$work/src"
for p in "$here"/patches/*.patch; do
  echo "patch: ${p:t}"
  patch -p1 --no-backup-if-mismatch -s < "$p" || { echo "patch does not apply: $p"; exit 1; }
done
# The replacement shaders need dxc (Windows) to compile; the package ships them compiled
# (bin/shader-replace), so those stand in as the build's outputs, marked newer than their sources.
mkdir -p target/shader-replace
cp "$here/../bin/shader-replace/"* target/shader-replace/
touch target/shader-replace/*
export PATH="/opt/homebrew/opt/llvm/bin:$PATH"
if [[ -n "${LARP_TOOLS:-}" ]]; then
  export RUSTUP_HOME="$LARP_TOOLS/rustup" CARGO_HOME="$LARP_TOOLS/cargo" RUSTUP_TOOLCHAIN=stable PATH="$LARP_TOOLS/cargo/bin:$PATH"
  cargo=(cargo)
else
  toolchain="$(sed -n 's/^channel *= *"\(.*\)"/\1/p' rust-toolchain.toml 2>/dev/null | head -n1)"
  toolchain="${toolchain:-stable}"
  rustup run "$toolchain" rustc --print target-list >/dev/null 2>&1 || { echo "no Rust $toolchain: rustup toolchain install $toolchain"; exit 1; }
  [[ -d "$(rustup run "$toolchain" rustc --print sysroot)/lib/rustlib/x86_64-pc-windows-gnullvm" ]] || {
    echo "Rust $toolchain lacks the Windows target: rustup target add x86_64-pc-windows-gnullvm --toolchain $toolchain"; exit 1; }
  # Homebrew's rustup has no cargo/rustc shims on PATH: the toolchain's own bin folder goes first.
  export PATH="$(rustup run "$toolchain" rustc --print sysroot)/bin:$PATH"
  cargo=(cargo)
fi
export CC_x86_64_pc_windows_gnullvm=x86_64-w64-mingw32-gcc CXX_x86_64_pc_windows_gnullvm=x86_64-w64-mingw32-g++ AR_x86_64_pc_windows_gnullvm=x86_64-w64-mingw32-ar
export CARGO_TARGET_X86_64_PC_WINDOWS_GNULLVM_LINKER="$here/tools/gnullvm-cc.sh"
export CARGO_TARGET_DIR="$work/target"
remap=(--remap-path-prefix="$HOME=~" --remap-path-prefix="$work=/larp-build")
[[ -n "${LARP_TOOLS:-}" ]] && remap+=(--remap-path-prefix="$LARP_TOOLS=/larp-tools")
export RUSTFLAGS="${RUSTFLAGS:-} ${remap[*]}"
# the C and assembly some crates build (blake3's) keep their paths too: gcc's own remapping
cmap="-ffile-prefix-map=$HOME=~ -ffile-prefix-map=$work=/larp-build"
export CFLAGS_x86_64_pc_windows_gnullvm="${CFLAGS_x86_64_pc_windows_gnullvm:-} $cmap"
export CXXFLAGS_x86_64_pc_windows_gnullvm="${CXXFLAGS_x86_64_pc_windows_gnullvm:-} $cmap"
"${cargo[@]}" rustc --release --locked -p larp --target x86_64-pc-windows-gnullvm -- -C link-arg=/opt/homebrew/opt/mingw-w64/toolchain-x86_64/x86_64-w64-mingw32/lib/libpthread.a -C link-arg=-luuid
# LARP_OUT: where the program goes (default macos/larp-mac.exe)
out="${LARP_OUT:-$here/larp-mac.exe}"
cp "$CARGO_TARGET_DIR/x86_64-pc-windows-gnullvm/release/larp.exe" "$out"
# the C++ runtime it links (Homebrew mingw-w64's), beside it
m=/opt/homebrew/opt/mingw-w64/toolchain-x86_64/x86_64-w64-mingw32
cp "$m/lib/libstdc++-6.dll" "$m/lib/libgcc_s_seh-1.dll" "$m/bin/libwinpthread-1.dll" "$here/"
echo "built $out"
