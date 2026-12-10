# larp-macos

> [!IMPORTANT]
> **No title files are included.** Bring your own legally obtained copy of the title. Setup asks for the folder, and it runs from there, read-only.

Runs an Xbox Series title on an Apple Silicon Mac: the official larp compatibility layer with the macOS fixes it needs (in `macos/`), run through CrossOver Preview's D3DMetal and Rosetta 2.

larp, the macOS compatibility patches and the supported game build were tested together and are updated together in this repository. Don't drop a newer larp into `larp/`: the patches will no longer apply correctly.

> **Performance will be further improved as CNF upstream updates are available.**

## Requirements

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/requirements-dark.svg">
  <img alt="Mac: Apple M3 or newer (enforced), M5 Pro or better recommended. Memory: 24 GB or more; recommended 32 GB for Series S, 48 GB for Series X. macOS: 27 or newer (enforced), tested with 27.2.1. CrossOver: Preview 27.0.0.41303 or newer with D3DMetal 4 or newer (enforced), tested with D3DMetal 4.0b3. Title: your own Xbox Series files at the supported build (enforced)." src="docs/requirements-light.svg" width="100%">
</picture>

<details>
<summary>Also needed: python3, and the tools to rebuild</summary>

| | |
|---|---|
| python3 | Apple's Command Line Tools (`xcode-select --install`) or Homebrew's; setup checks and offers it |
| To rebuild only | Homebrew `mingw-w64 llvm lld`, `rustup` with the toolchain in `larp/rust-toolchain.toml` and target `x86_64-pc-windows-gnullvm` |

</details>

`LARP_SKIP_CHECKS=1` skips the requirement checks and continues with unmet requirements.

## Quick start

1. Double-click **`Setup.command`** (or run `./setup.sh` in Terminal). It asks for:
   - the game's folder (drag it in);
   - the console the game sees: Series S (the default) or Series X (more demanding; 48 GB recommended);
   - optionally, an existing larp folder to copy saves from.

   It checks this Mac and CrossOver and sets up the bottle and the programs by itself. Run it again any time;
   finished steps are kept.
2. Double-click **`macos/Play.command`** to play.

Mouse and keyboard work as `bindings.ini` binds them, and so do Xbox, DualShock 4 and DualSense pads. A
smaller `resolution` in `options.ini` (as `2560x1440`) costs the GPU less than the game's default 4K; the
add-ons you own are its `licenses`.

The first launch compiles every shader: 15+ minutes at the title screen, once per Mac.

Saves and the F10 settings are kept in `data/`, caches in `cache/`, the log in `logs/play.log`.

Without questions (for scripts): `./setup.sh --game <folder> [--console s|x] [--import <folder>] [--build] --yes`

## Layout

```
larp/      the official larp source, unmodified (the macOS changes are applied at build time)
macos/     the macOS layer
  patches/   0001–0012, 0014, 0015, 0018–0023 (0013, 0016, 0017 retired): what each fixes and which
             switch it uses (patches/README.txt: index first)
  run.sh     the launcher; its top lists every variable, its default and its patch
  Play.command, setup's builds: larp-mac.exe, maskfix*, shader-replace/ (prebuilt, rebuilt by setup --build)
  src/       build scripts, maskfix sources, find-sites.py
  tools/     dxc (shader compiler), gnullvm-cc.sh (linker wrapper); preload/ Microsoft's d3dcompiler_47
bin/       larp's runtime files from its release package (DLSS, FSR, SDL3, D3D12, MSVC); see bin/RUNTIME.txt
docs/      README images and their generator
options.ini   larp's options: the output size, the add-ons you own, the stream budget (the frame-rate cap
              is the in-game F10 menu's)
bindings.ini  mouse and keyboard: what each key and button does, and the mouse's sensitivity
```

## Translation path

```
Xbox Series title            x86-64 code, Xbox system APIs, console GPU commands and shaders
   │
larp-mac.exe                 larp with macos/patches, built as a Windows x86-64 program
   │   • loads the game and patches it in memory
   │   • runs the Xbox system APIs itself (memory, storage, input, saves, audio)
   │   • turns the console's GPU work into Direct3D 12 and its shaders into DXIL
   │
CrossOver Preview (Wine)     runs Windows programs on macOS, in the bottle "CNF Larp"
   │   • D3DMetal: Direct3D 12 → Metal, DXIL → Metal shaders, DLSS → MetalFX
   │
Rosetta 2                    runs all the x86-64 code (game, larp, Wine) on Apple Silicon
   │
macOS · Metal · Apple GPU
```

<details>
<summary><h2>larp</h2></summary>

larp is made by CNF: thanks to them for creating it and doing the heavy lifting; this repository only adds
what macOS needs on top.

`larp/` is the official larp source of its release built from upstream commit 67a25de (pinned 2026-12-09),
unchanged; the macOS layer's patches are applied to a copy when it is built. `bin/`, `options.ini` and
`bindings.ini` come from the same release, without its Windows launcher and setup scripts. That release's
Windows setup downloads DLSS and FSR rather than shipping them; `bin/dlss` and `bin/fsr` keep the earlier
release's copies, the same versions it pins (`bin/RUNTIME.txt`).

</details>

<details>
<summary><h2>Licenses and credits</h2></summary>

larp is GPL-3.0 (`LICENSE`); the patches and scripts here are under the same licence. larp builds on
[VIctory](https://github.com/Marvisak/VIctory) and [XCL](https://github.com/ivall/xcl). `bin/` holds
redistributable runtime files of NVIDIA (DLSS), AMD (FidelityFX), SDL, Microsoft (D3D12 Agility SDK, MSVC
runtime) from larp's release packages; `macos/tools/dxc` is Microsoft's DirectX Shader Compiler and
`macos/preload/d3dcompiler_47.dll` Microsoft's HLSL compiler. The game is not included.

</details>
