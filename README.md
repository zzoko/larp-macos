# larp-macos

Translation layer that runs Xbox Series code on an Apple Silicon Mac.

**No title files, assets or code of any kind are included, linked or downloaded.** Not affiliated with Microsoft or any title's developer or publisher.

[How does larp-macos develop from larp?](#what-does-this-repository-add-to-larp)\
[Why these requirements?](#why-these-requirements-and-why-not-m1-or-m2)

## Requirements

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/requirements-dark.svg">
  <img alt="Mac: Apple M3 or newer (enforced), M5 Pro or better recommended. Memory: 16 GB or more; recommended 16 GB for Series S, 24 GB for Series X. macOS: 27 or newer (enforced), tested with 27.3.1. Apple's toolkit: Game Porting Toolkit 4.0 beta 4 (enforced). Files: Xbox Series, at the supported build (enforced)." src="docs/requirements-light.svg" width="100%">
</picture>

## Performance

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/performance-dark.svg">
  <img alt="Average FPS on the Series S profile at 1920x1080 in the open world, lower or higher depending on scene. MacBook Pro, M5 (10-core GPU, 4S + 6E CPU): about 20, 40 (2x) with frame generation. MacBook Pro, M5 Pro (20-core GPU, 6S + 12P CPU): about 40, 80 (2x) with frame generation. The Series S/X consoles run at 30." src="docs/performance-light.svg" width="100%">
</picture>

## Quick start

1. Download `larp-macos-<version>.zip` from the [latest release](https://github.com/zzoko/larp-macos/releases/latest) and unzip it where you want to keep it. About 12 GB of free space are needed.
2. Open **`Play.app`**. It isn't notarized, so if macOS blocks it, allow it once under System Settings › Privacy & Security › Open Anyway.
3. Choose your files' folder and press **Set up**. It asks once for Apple's Game Porting Toolkit (free, with your Apple account) and shows how to get it.
4. Set up then makes all of the title's shaders. This happens once and takes about 20 minutes on a base M5. The progress is under **Status**, and you can stop and go on later.
5. Press **Play**. Anything missing shows under Status.

Keys and controllers are set under **Controls** in Play.app (or in `user/controls.ini`). Xbox, DualShock 4 and DualSense pads also work. Picture settings are under **Graphics**, and in the title with F10.

**Updating:** use **Updates** in Play.app. Your settings and saves in `user/` are kept.

<br>
<br>

## Details

<details>
<summary><b>How does larp-macos develop from larp?</b><a name="what-does-this-repository-add-to-larp"></a></summary>

larp was developed for Windows. larp-macos turns it into a Mac version: it talks to Metal directly, brings its own Wine, and adds what a Mac needs to run the title correctly, quickly and with one click. This is not a full list, only the noteworthy parts:

- **Play.app**
  - Setup, settings and play in one app. CrossOver isn't needed.
  - Runs the title with its folder read-only and no network. Settings, saves, shaders and logs are in `user/`.
  - The title's F10 settings are in the app too, with the console's own value beside each one.
  - Installs updates itself, keeping your settings and saves.
- **Metal engine**
  - The title's graphics go straight to Metal, with the Mac's own ray tracing and mesh shading.
  - The GPU reads the title's memory where it already is, so less has to be copied and kept twice.
  - If the graphics chip stops answering for a moment, the title carries on instead of freezing.
- **Shaders**
  - Set up makes every shader once, and all of them are loaded before the title's window opens, so none is compiled while you play.
  - An update makes only those shaders again that it changes.
  - Effects that can't be translated exactly, such as parts of the ray tracing, water, clouds and shadows, have versions written for the Mac.
- **Picture**
  - Upscaling with FSR 4 Lite or MetalFX, and 2x frame generation with AMD Redstone or MetalFX. The map, icons and text stay still in generated frames.
  - Frames follow the display's refresh, without tearing. HDR also works with frame generation.
  - Anti-lag shows your input on screen sooner. It is on by default.
- **Controls**
  - Mouse and keyboard, Xbox and PlayStation controllers. Button prompts change to what you used last and show the letters of your own keyboard.
  - F10 works with the mouse, the keyboard and a controller.
  - Optional first-person view, off by default.
- **Sound**
  - The same sound path for every output, Bluetooth headphones included.
  - Speech is decoded beside the title's audio thread, as the console's audio unit does.
- **Cores and threads**
  - Sound, storage and the work for the graphics chip go ahead of the title's other work, since a Mac can't give them cores of their own as the console does.
  - The console processor's own instructions run without slowing the title down, and waiting for the GPU leaves the cores to others.

</details>

<details>
<summary><b>Why these requirements, and why not M1 or M2</b><a name="why-these-requirements-and-why-not-m1-or-m2"></a></summary>

The requirements below are what it takes to draw what the console draws, ensure it can run correctly and have the title run as close to the native version as it can.

- **Apple M3 or newer:** the title's lighting is ray traced, on Series S as well as Series X. M3 was the first Mac chip with ray-tracing hardware, and also added hardware mesh shading, which the title uses heavily. M1 and M2 can only trace rays on their regular shader cores, at a fraction of the speed.
- **macOS 27 or newer:** larp-macos is made for macOS 27's version of Metal, its shader compiler and MetalFX. These change between macOS releases, so what works on one isn't known to work on an older one.
- **Apple's Game Porting Toolkit 4.0 beta 4:** larp-macos uses its shader converter and CrossArchitecture, which runs the title's x86-64 code. They come from Apple only, so Play.app asks for your own download.
- **Memory:** the title's memory, its graphics, the loaded shaders, Wine and Apple's CrossArchitecture all share the Mac's memory, where the console gives the title about 8 GB (Series S) or 13.5 GB (Series X) of its own. The recommended sizes are for playing with few other apps open.
- **Apple Silicon only:** the Metal engine and larp's Wine are made for Apple's own chips and don't run on Intel Macs.

So a build on M1 or M2 couldn't show the title as intended. Whatever the translation method, those chips have no ray-tracing hardware: the ray-traced passes either run on the shader cores, much slower, or are left out, and then every scene is lit differently from how it was intended to look.

`LARP_SKIP_CHECKS=1` (in `user/settings.ini`, or in Terminal for one launch) skips the requirement checks and continues with unmet requirements, untested.

</details>

<details>
<summary><b>Translation path</b></summary>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/translation-path-dark.svg">
  <img alt="Xbox Series title (x86-64 code, Xbox system APIs, console GPU commands and shaders) → larp-mac.exe, from larp-macos (larp for the Mac, built as a Windows x86-64 program: loads the title and runs the Xbox system APIs itself, turns the console's GPU work straight into Metal and, during Set up, the shaders into finished Metal pipelines with Apple's converter) → larp's Wine, from larp-macos (native ARM: runs Windows programs on macOS, with larp's Metal library for ray tracing, upscaling, frame generation and the picture on screen; Apple's CrossArchitecture runs the x86-64 code of the title and larp) → macOS, Metal, Apple GPU." src="docs/translation-path-light.svg" width="100%">
</picture>

</details>

<details>
<summary><b>Layout</b></summary>

```
Play.app        sets up, changes settings, plays and installs updates
user/           yours: made on this Mac, and kept by an update
  settings.ini    the title's folder, the console, the output size, the add-ons on your account,
                  and any launcher switch you add
  controls.ini    mouse and keyboard: what each key and button does, and the mouse's sensitivity
  photos/         the photos you take in photo mode
  data/           everything else the title writes (saves, F10 settings)
  cache/          the finished shaders
  logs/           what Set up and the last launches did
  mac/ wine/ made/ toolkit/   made by Set up: the Metal engine, Wine, and the parts from AMD's and Apple's files
engine/         nothing to edit: an update replaces it whole
  bin/            SDL3 for controllers, and AMD's files for FSR 4 and Redstone
  macos/          the Mac version
    larp-mac.exe    larp for the Mac, built as a Windows x86-64 program
    mac.tar.xz      Wine, the Metal engine and the Mac's own shaders, packed; Set up unpacks them into user/
    setup.sh        what Play.app's Set up runs, or run it in Terminal; its top lists its options
    run.sh          plays (Play.app runs it, or run it in Terminal)
    settings.txt    every launcher switch with its default and what it does
    settings/ src/  the settings each launch starts with, and the steps of setup.sh and run.sh
LICENSE         larp-macos's license, and the licenses and credits of the parts from others
.larp-macos-release   what this release is, for Play.app's updater
```

</details>

<details>
<summary><b>License, source and credits</b></summary>

larp is made by CNF. Thanks to them for creating it and doing the heavy lifting on Windows. larp-macos further builds upon it to work with macOS and ARM. larp builds on VIctory, used XCL as a reference, and its mouse and keyboard support comes from Darner. Parts of the Metal engine, anti-lag, the DualSense triggers and the drawn button prompts come from HybridMac by bobaknabe.

larp-macos releases are free to use, change and share for any noncommercial purpose under the PolyForm
Noncommercial License 1.0.0 (`LICENSE`), but not to sell. Parts made by others keep their own licenses, which
are in the same file.

</details>
