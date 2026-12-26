# larp-macos

<details>
<summary><b>Why the macOS development has become closed source</b></summary>

WinMac includes code ported from larp-macos. The original commits credited this project, but those credits were purposefully removed, along with the names of other projects it drew from, including larp, VODKA and dualsense-ps5-parity. I raised this with the maintainer and it was not resolved.

That is part of why newer versions of larp-macos are released without source. Versions up to 2.0 were released under GPL-3.0-or-later, and that license still applies to existing copies and forks.

</details>

<h2></h2>

Translation layer that runs Xbox Series code on an Apple Silicon Mac.

**No title files, assets or code of any kind are included, linked or downloaded.** Not affiliated with Microsoft or any title's developer or publisher.

- One click to run. `Play.app` does the setup too, so no Terminal or ini editing.
- No bloat, only what is needed to run and to interact with macOS.
- No visual downgrades. Nothing is disabled or lowered to get it running or to gain FPS.
- As little stutter, display tearing and frame generation artifacts as possible, with special attention paid to how shaders are loaded, how frames are displayed with v-sync, and better motion vector based frame generation.
- Translation overhead is kept to a minimum where possible.

[How does larp-macos develop from larp?](#what-does-this-repository-add-to-larp)\
[Why these requirements?](#why-these-requirements-and-why-not-m1-or-m2)

## Requirements

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/requirements-dark.svg">
  <img alt="Mac: Apple M3 or newer (enforced), M5 Pro or better recommended. Memory: 24 GB or more; recommended 32 GB for Series S, 48 GB for Series X. macOS: 27 or newer (enforced), tested with 27.2.1. CrossOver: Preview 27.0.0.41428 or newer with D3DMetal 4 or newer (enforced), tested with Preview 27.0.0.41531 and D3DMetal 4.0b4. Files: Xbox Series, at the supported build (enforced)." src="docs/requirements-light.svg" width="100%">
</picture>

## Performance

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/performance-dark.svg">
  <img alt="Average FPS on the Series S profile at 1920x1080 in the open world, lower or higher depending on scene. MacBook Pro, M5 (10-core GPU, 4S + 6E CPU): about 20, 40 (2x) with frame generation. MacBook Pro, M5 Pro (20-core GPU, 6S + 12P CPU): about 35, 70 (2x) with frame generation. The Series S/X consoles run at 30." src="docs/performance-light.svg" width="100%">
</picture>

## Quick start

1. Download `larp-macos-<version>.zip` from the [latest release](https://github.com/zzoko/larp-macos/releases/latest) and unzip it where you want to keep it.
2. Open **`Play.app`**. It isn't notarized, so if macOS blocks it, allow it once under System Settings › Privacy & Security › Open Anyway.
3. Choose your files' folder, press **Set up**, then **Play**. Anything missing shows under Status.

Mouse and keyboard follow `user/controls.ini`; Xbox, DualShock 4 and DualSense pads also work.

> [!WARNING]
> Settings under the **Untested** tab in the F10 debug menu can cause graphics issues. Best left at the console's values.

**Updating:** use **Updates** in Play.app. Your settings and saves in `user/` are kept, and **Roll back** restores the previous version if the new one doesn't start.

<br>
<br>

## Details

<details>
<summary><b>How does larp-macos develop from larp?</b><a name="what-does-this-repository-add-to-larp"></a></summary>

Larp was developed for Windows, the unmodified source running through CrossOver won't run the title correctly; the additions introduced below for macOS aim to make it work as expected and improve performance and seamless setup. This is not a full list, only some noteworthy ones:

- **Play.app**
  - Installation, setup and play in one app. Without it, each step is a separate Terminal job: checking the requirements, setting up the CrossOver bottle, editing the ini files and launching the title.
  - Runs the title with its folder read-only and no network. Settings, saves, compiled shaders and logs are in `user/`.
  - Installs updates itself, keeping your settings and saves.
- **Loading and stability**
  - Live memory views are no longer unmapped to join or cut them (loading crash).
  - Vector stores Rosetta can't run are replaced when the title loads.
  - The title's 30 s watchdog is fed for the whole run, so slow first frames don't end it.
  - A handle missing from the title's table is skipped for a frame instead of searched for forever (freeze).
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
  - Input polling never waits on a blocked title callback or a busy menu.
  - Keyboard input catches up after a stall (F10 reset, pause), and closing the F10 menu can't leave the title without input.
  - A pad connected later is found.
  - Mouse clicks are held while pipelines warm up.
  - Sound on outputs not at 48 kHz (Bluetooth headphones) goes through larp's spatial stream, paced as at 48 kHz.
- **Cores and threads**
  - larp's stand-ins for the console's hardware (audio decoding, storage, the GPU's front end) run ahead of the title's job workers.
  - The title's threads share the cores at one priority, its real-time audio above, since a Mac can't give them cores of their own as the console does.
  - Opus audio is decoded beside the title's audio thread, as the console's audio unit does.
- **Speed-up (on by default)**
  - The console processor's own instructions run without exceptions, and its waits for the GPU sleep instead of spinning.

</details>

<details>
<summary><b>Why these requirements, and why not M1 or M2</b><a name="why-these-requirements-and-why-not-m1-or-m2"></a></summary>

The requirements below are what it takes to draw what the console draws, ensure it can run correctly and have the title run as close to the native version as it can.

- **Apple M3 or newer:** the title's lighting is ray traced, on Series S as well as Series X. M3 was the first Mac chip with ray-tracing hardware, and also added hardware mesh shading, which the title uses heavily. M1 and M2 can only trace rays on their regular shader cores, at a fraction of the speed. Every fix here was made and tested on M3 and newer.
- **macOS 27 or newer:** the fixes were made against macOS 27's Metal shader compiler, Rosetta and MetalFX. These change between macOS releases, so a fix made against one isn't known to hold on another. Below macOS 15, Rosetta can't run the AVX instructions the title uses at all.
- **CrossOver Preview with D3DMetal 4:** the ray-tracing passes run as replacement shaders built for D3DMetal 4's descriptor heap. The regular CrossOver still ships D3DMetal 3.
- **Memory:** the title's memory, its translated GPU resources, D3DMetal's compiled pipelines, Wine and Rosetta all share the Mac's memory, where the console gives the title about 8 GB (Series S) or 13.5 GB (Series X) of its own. 24 GB works but swaps; the recommended sizes leave room.
- **Apple Silicon only:** D3DMetal doesn't run on Intel Macs.

So a build on M1 or M2 couldn't show the title as intended. Whatever the translation method, those chips have no ray-tracing hardware: the ray-traced passes either run on the shader cores, much slower, or are left out, and then every scene is lit differently from how it was intended to look.

`LARP_SKIP_CHECKS=1` (in `user/settings.ini`, or in Terminal for one launch) skips the requirement checks and continues with unmet requirements, untested.

</details>

<details>
<summary><b>Translation path</b></summary>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/translation-path-dark.svg">
  <img alt="Xbox Series title (x86-64 code, Xbox system APIs, console GPU commands and shaders) → larp-mac.exe, from larp-macos (larp with its macOS patches, built as a Windows x86-64 program: loads the title and patches it in memory, runs the Xbox system APIs itself, turns the console's GPU work into Direct3D 12 and its shaders into DXIL) → CrossOver Preview (Wine, in the bottle CNF Larp; D3DMetal: Direct3D 12 to Metal, DXIL to Metal shaders, DLSS to MetalFX) → Rosetta 2 (runs all the x86-64 code on Apple Silicon) → macOS, Metal, Apple GPU." src="docs/translation-path-light.svg" width="100%">
</picture>

</details>

<details>
<summary><b>Layout</b></summary>

```
Play.app        the launcher: setup the first time, then play; installs updates
user/           made at the first launch, never touched by an update
  settings.ini    the title's folder, the console, the output size, the add-ons on your account, the stream budget,
                  and any launcher switch you add
  controls.ini    mouse and keyboard: what each key and button does, and the mouse's sensitivity
  photos/         the photos you take in photo mode
  data/           everything else the title writes (saves, F10 settings); beside it cache/ and logs/
engine/         nothing to edit: an update replaces it whole
  bin/            larp's runtime files from its release package (DLSS, FSR, SDL3, D3D12, MSVC)
  macos/          the macOS layer
    run.sh          plays (Play.app runs it, or run it in Terminal); its top lists every switch with its default
    setup.sh        what Play.app's Set up runs, or run it in Terminal; its top lists its options
    larp-mac.exe    larp with the macOS fixes, built as a Windows x86-64 program
    lib*.dll        the GCC and mingw-w64 runtime libraries larp-mac.exe needs
    maskfix*        the launch helper; preload/ holds Microsoft's d3dcompiler_47 it loads
    shader-replace/ replacement shaders for D3DMetal's view heap (ray tracing)
    src/            the checks Play.app shows (status.sh, require.sh) and set-icon.py, the running title's icon
LICENSE, THIRD-PARTY-NOTICES   larp-macos's license, and the licenses of the parts from others
.larp-macos-release            what this release is, for Play.app's updater
```

</details>

<details>
<summary><b>License, source and credits</b></summary>

larp is made by CNF. Thanks to them for creating it and doing the heavy lifting on Windows. larp-macos further builds upon it to work with macOS and ARM. larp builds on VIctory, used XCL as a reference, and its mouse and keyboard support comes from Darner.

larp-macos releases are free to use under the PolyForm Strict License 1.0.0 (`LICENSE`): for any noncommercial
use, and to change for yourself, but not to share or sell. Parts made by others keep their own licenses
(`THIRD-PARTY-NOTICES`).

</details>

