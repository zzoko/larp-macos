# larp-macos

> [!IMPORTANT]
> No title files are included. You must bring a copy you own.

Translation layer that can run an Xbox Series title on an Apple Silicon Mac.

Key features of this repository:
- No setup needed, click one button and it runs on Mac.
- No bloat, only what is needed to run the title and interact with macOS.
- No visual downgrades or nerfing the title in any way from how it's intended to look.
- Least stutter, display tear and frame generation artifacts possible, special attention paid to how shaders are loaded, how frames are displayed with v-sync, as well as better motion vector based frame generation.
- Aims to minimize the translation overhead where possible.

> Started from scratch using the Windows source code of larp by CNF. larp-macos adds the macOS fixes larp needs to run through CrossOver Preview's D3DMetal and Rosetta 2.

[What does larp-macos add to larp?](#what-does-this-repository-add-to-larp)\
[Why these requirements?](#why-these-requirements-and-why-not-m1-or-m2)

## Requirements

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/requirements-dark.svg">
  <img alt="Mac: Apple M3 or newer (enforced), M5 Pro or better recommended. Memory: 24 GB or more; recommended 32 GB for Series S, 48 GB for Series X. macOS: 27 or newer (enforced), tested with 27.2.1. CrossOver: Preview 27.0.0.41428 or newer with D3DMetal 4 or newer (enforced), tested with Preview 27.0.0.41428 and D3DMetal 4.0b4. python3: Apple's Command Line Tools (xcode-select --install) or Homebrew's; setup checks and offers it. Title: your own Xbox Series files at the supported build (enforced)." src="docs/requirements-light.svg" width="100%">
</picture>

## Performance

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/performance-dark.svg">
  <img alt="Average FPS on the Series S profile at 1920x1080 in the open world, lower or higher depending on scene. MacBook Pro, M5 (10-core GPU, 4S + 6E CPU): about 15, 30 with frame generation. MacBook Pro, M5 Pro (20-core GPU, 6S + 12P CPU): about 25, 50 with frame generation. The Series S/X consoles run at 30." src="docs/performance-light.svg" width="100%">
</picture>

## Quick start

1. Download `larp-macos-<version>.zip` from the [latest release](https://github.com/zzoko/larp-macos/releases/latest)
   and unzip it where you want to keep it.
2. Double-click **`Play.app`**. If macOS says it cannot verify it (a downloaded copy is not notarized): System
   Settings › Privacy & Security › Open Anyway, once.
3. Choose the title's folder, press **Set up**, then **Play**. Anything missing shows under Status.

Mouse and keyboard work as `config/bindings.ini` binds them, and so do Xbox, DualShock 4 and DualSense pads.

> [!WARNING]
> Settings under the **Untested** tab in the F10 debug menu can cause graphics issues. I recommend not changing them from what the console uses.

## Updating

Play.app updates itself: under **Updates**, choose how often it checks, or press **Check now**. An update replaces Play.app and `engine/`, and leaves your files as they are:

- `user/`, your saves, compiled shaders and logs, is never touched.
- `config/` keeps your changes; settings new in a release are added at the end of your files, commented out with their defaults.

The previous version is kept until the game has run once, so **Roll back** under **Updates** can put it back if it doesn't start.

<br>
<br>

## About larp-macos

<details>
<summary><b>What does larp-macos add to larp?</b><a name="what-does-this-repository-add-to-larp"></a></summary>

Larp was developed for Windows, the unmodified source running through CrossOver will not run the title and have tons of issues, the fixes below aim to make it work as intended:

- **Play.app**
  - Installation, setup and play in one app. Without it, each step is a separate Terminal job: checking the requirements, setting up the CrossOver bottle, editing the ini files and launching the game.
  - Runs the game with its folder read-only and no network. Settings are in `config/`; saves, compiled shaders and logs in `user/`.
  - Installs updates itself, keeping your settings and saves.
- **Loading and stability**
  - Live memory views are no longer unmapped to join or cut them (loading crash).
  - Vector stores Rosetta can't run are replaced when the game loads.
  - The game's 30 s watchdog is fed for the whole run, so slow first frames don't end it.
  - A handle missing from the game's table is skipped for a frame instead of searched for forever (freeze).
  - A GPU queue that macOS stops running after GPU errors is replaced, so the picture comes back instead of staying frozen.
- **Shaders and graphics**
  - Shader translation adjusted for Apple's shader converter: vertex attributes, mesh shaders, no doubles, group memory, 64-bit atomics, sample gradients, quad reads.
  - 3-channel 32-bit buffer views split for Metal.
  - Unsigned targets cleared to +inf hold D3D12's value instead of 0 (depth of field patches).
  - Writable texture sizes read at level 0 (blocky shadows).
  - Full barrier after each compute pass on Metal 4.
  - GPU memory budget set by hand, since the Mac's memory is shared.
  - Shader cache keyed by a version name and kept across updates.
  - Presents at vsync, smooth while macOS composites the window.
- **Ray tracing**
  - Acceleration structures in buffers of their own.
  - Ray-list programs loop to the end of the list.
  - Room left in compacted sizes, so structures survive an update that grows them.
  - Replacement shaders for D3DMetal's view heap.
- **Input and audio**
  - Input polling never waits on a blocked game callback or a busy menu.
  - Keyboard input catches up after a stall (F10 reset, pause), and closing the F10 menu can't leave the game without input.
  - A pad connected later is found.
  - Mouse clicks are held while pipelines warm up.
  - Sound on outputs not at 48 kHz (Bluetooth headphones) goes through larp's spatial stream, paced as at 48 kHz.
- **Cores and audio**
  - larp's stand-ins for the console's hardware (audio decoding, storage, the GPU's front end) run ahead of the game's job workers.
  - The game's threads share the cores at one priority, its real-time audio above, since a Mac can't give them cores of their own as the console does.
  - Opus audio is decoded beside the game's audio thread, as the console's audio unit does.
- **Speed-up (on by default; a switch in Play.app)**
  - The console processor's own instructions run without exceptions, and its waits for the GPU sleep instead of spinning.

</details>

<details>
<summary><b>Why these requirements, and why not M1 or M2</b><a name="why-these-requirements-and-why-not-m1-or-m2"></a></summary>

The requirements below are what it takes to draw what the console draws, ensure it can run correctly and have the title runs as close to the native version as it can.

- **Apple M3 or newer:** the title's lighting is ray traced, on Series S as well as Series X. M3 was the first Mac chip with ray-tracing hardware, and also added hardware mesh shading, which the title uses heavily. M1 and M2 can only trace rays on their regular shader cores, at a fraction of the speed. Every fix here was made and tested on M3 and newer.
- **macOS 27 or newer:** the fixes were made against macOS 27's Metal shader compiler, Rosetta and MetalFX. These change between macOS releases, so a fix made against one isn't known to hold on another. Below macOS 15, Rosetta can't run the AVX instructions the title uses at all.
- **CrossOver Preview with D3DMetal 4:** the ray-tracing passes run as replacement shaders built for D3DMetal 4's descriptor heap. The regular CrossOver still ships D3DMetal 3.
- **Memory:** the game's memory, its translated GPU resources, D3DMetal's compiled pipelines, Wine and Rosetta all share the Mac's memory, where the console gives the game about 8 GB (Series S) or 13.5 GB (Series X) of its own. 24 GB works but swaps; the recommended sizes leave room.
- **Apple Silicon only:** D3DMetal doesn't run on Intel Macs.

So a build running on M1 or M2 would not accurately show that. Whatever the translation method, those chips have no ray-tracing hardware: the ray-traced passes either run on the shader cores, much slower, or are left out, and then every scene is lit differently from it was intended to look like.

`LARP_SKIP_CHECKS=1` (in `config/macos.ini`, or in Terminal for one launch) skips the requirement checks and continues with unmet requirements, untested.

</details>

<details>
<summary><b>Translation path</b></summary>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/translation-path-dark.svg">
  <img alt="Xbox Series title, your files (x86-64 code, Xbox system APIs, console GPU commands and shaders) → larp-mac.exe, from larp-macos (larp with its macOS patches, built as a Windows x86-64 program: loads the game and patches it in memory, runs the Xbox system APIs itself, turns the console's GPU work into Direct3D 12 and its shaders into DXIL) → CrossOver Preview (Wine, in the bottle CNF Larp; D3DMetal: Direct3D 12 to Metal, DXIL to Metal shaders, DLSS to MetalFX) → Rosetta 2 (runs all the x86-64 code on Apple Silicon) → macOS, Metal, Apple GPU." src="docs/translation-path-light.svg" width="100%">
</picture>

</details>

<details>
<summary><b>Layout</b></summary>

```
Play.app        the launcher: setup the first time, then play; installs updates
config/         everything you may edit (updates keep your changes)
  macos.ini       the game's folder, the console, the CrossOver app, and every launcher switch (commented out
                  with its default)
  options.ini     larp's options: the output size, the add-ons you own, the stream budget (its frame_rate is
                  not used on the Mac: the cap is the in-game F10 menu's)
  bindings.ini    mouse and keyboard: what each key and button does, and the mouse's sensitivity
user/           made at the first launch: everything the game writes, data/ (saves, F10 settings), cache/, logs/
engine/         nothing to edit: an update replaces it whole
  bin/            larp's runtime files from its release package (DLSS, FSR, SDL3, D3D12, MSVC)
  macos/          the macOS layer
    run.sh          plays (Play.app runs it, or run it in Terminal); its top lists every switch with its default
    setup.sh        what Play.app's Set up runs, or run it in Terminal; its top lists its options
    larp-mac.exe    larp with the macOS fixes, built as a Windows x86-64 program
    lib*.dll        the GCC and mingw-w64 runtime libraries larp-mac.exe needs
    maskfix*        the launch helper; preload/ holds Microsoft's d3dcompiler_47 it loads
    shader-replace/ replacement shaders for D3DMetal's view heap (ray tracing)
    src/            the checks Play.app shows (status.sh, require.sh) and two helpers run.sh uses
                    (find-sites.py, set-icon.py)
LICENSE, THIRD-PARTY-NOTICES   larp-macos's license, and the licenses of the parts from others
.larp-macos-release            what this release is, for Play.app's updater
```

</details>

<details>
<summary><b>License, source and credits</b></summary>

larp is made by CNF: thanks to them for creating it and doing the heavy lifting; larp-macos only adds what macOS
needs on top. larp builds on [VIctory](https://github.com/Marvisak/VIctory), used [XCL](https://github.com/ivall/xcl)
as a reference, and its mouse and keyboard support comes from [Darner](https://git.gtahub.st/TrustNo1/Darner).

larp-macos releases are free to use under the PolyForm Strict License 1.0.0 (`LICENSE`): for any noncommercial
use, and to change for yourself, but not to share or sell. Parts made by others keep their own licenses
(`THIRD-PARTY-NOTICES`).

</details>

