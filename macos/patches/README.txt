PATCH INDEX (one line each; the notes further down and the top of each file say more)

  #     What it does                                                   Switch (run.sh value)
  0001  shader cache keyed by a version name, kept across rebuilds     LARP_CACHE_VERSION (mac1)
  0002  GPU memory budget set by hand (the Mac's RAM is the card's)    LARP_CARD_BUDGET_MB (7000)
  0003  ray-tracing structures in buffers of their own (D3DMetal)      LARP_RT_WHOLE (1)
  0004  game's 30 s watchdog fed for the whole run (slow first frames) LARP_FEED_WATCHDOG (1)
  0005  3-channel 32-bit buffer views split for Metal                  LARP_SPLIT_RGB32 (1)
  0006  shader translator adjusted for Apple's shader converter        LARP_VERTEX_ATTRIBUTES, _MESH_FOR_METAL,
        (vertex attributes, mesh shaders, no doubles, group memory,    _NO_DOUBLES, _PAIRS_WITH_LDS,
        64-bit atomics, sample gradients, quad reads)                   _ATOMIC64_OLD_BY_LOAD, _SAMPLE_GRADIENTS,
                                                                        _QUAD_READS_WHERE_MADE (all 1/derived)
  0007  ray-list programs loop to the list's end (ray tracing)         LARP_RAY_LIST_LOOP_LIMIT (32768)
  0008  blocky shadows: writable texture sizes asked at level 0        LARP_UAV_SIZE_AT_LEVEL0 (1)
  0009  Rosetta-unsafe vector stores replaced at load                  LARP_ROSETTA_STORES (sites/ list)
  0010  loading crash: live memory views never unmapped to join/cut    LARP_VIEW_JOIN (0)
  0011  Metal 4 renders: full barrier after each compute pass          LARP_FULL_BARRIER (dispatch, Metal 4 only)
  0012  input never freezes on a blocked game callback or busy menu    (always on)
  (0013: retired 2026-12-09: larp's DLSS frame generation now goes through NVIDIA Streamline)
  0014  present sync interval: vsync, smooth when macOS composites     LARP_PRESENT_INTERVAL (1)
  0015  keyboard no longer frozen after a stall (F10 reset, pause):    (always on)
        1024 readings kept, a too-old reference catches up
  (0016, 0017: retired 2026-12-07, replaced by 0019)
  0018  closing F10 menu can't leave the game without input           (always on)
        (waits for menu keys only, 1 s at most)
  0019  16:9 picture keeps its shape in any full screen: black bars   LARP_SCALING (aspect)
        (swap chain in the window's shape, picture drawn centred 1:1)
  0020  clean sound on outputs not at 48 kHz (Bluetooth headphones):   LARP_SPATIAL_STREAM (auto)
        larp's own spatial stream, paced as at 48 kHz; no start-screen stop
  0021  the menus' mouse cursor points into the letterboxed picture    (with LARP_SCALING=aspect)
        (0019's bars; larp's mouse and keyboard, bindings.ini)
  0022  a pad that comes later is found: SDL started again every 3 s   (always on)
        while no pad is open (turned on, or back after a pause)
  0023  mouse clicks held during the pipelines' warm-up, as the pad    (always on)
        (the menu waits, not a black loading screen; hover still selects)
  0024  depth of field follows depth, no tile-shaped patches:          (always on)
        (unsigned targets cleared to +inf hold D3D12's value, not 0)

  Not patches, set in run.sh: D3DM_MTL4=0 (Metal 3; Metal 4 measured slower), D3DM_ENABLE_METALFX=1 (DLSS
  upscaling on MetalFX), LARP_ALIAS_SHARE=1, WINEMSYNC=1, ROSETTA_ADVERTISE_AVX=1. Shader-translation switches
  (0006-0008) are part of the shader cache key: changing one recompiles every shader on the next launch
  (~15+ minutes); other switches and plain rebuilds keep the caches.

THE REST OF macos/
  run.sh            the launcher: bottle, switches, sandbox (game folder read-only, no network), logs, caches
  larp-mac.exe      larp built with these patches (build/src is the patched source, build/target its build)
  shader-replace/   replacement shaders for D3DMetal's 2,097,152-view heap (ray tracing; VIEWS.txt says the size)
  sites/            per-executable list of the stores 0009 replaces (made once by src/find-sites.py)
  maskfix*.exe/.dll the launch helper; now only rebinds d3dcompiler_47.dll (preload/)
  src/              build scripts (build-larp.sh applies these patches) and the helper's sources
  tools/dxc         shader compiler for the replacement shaders
  tools/gnullvm-cc.sh  linker wrapper for the Windows build (Homebrew clang + lld + mingw-w64)

  Rebuilding: ./setup.sh --build (in the repo's top folder) copies larp/ to macos/build/src, applies these
  patches, builds larp-mac.exe with the system's rustup (the Rust version larp/rust-toolchain.toml pins, plus
  its x86_64-pc-windows-gnullvm target) and Homebrew's llvm, lld and mingw-w64, then maskfix and the
  replacement shaders. larp/ itself is never changed.
  After replacing larp/ with a newer larp: a patch that no longer applies stops the build (0006 is the
  likeliest to need porting); if the shader translator changed, bump LARP_CACHE_VERSION in run.sh (one full
  recompile on the next launch).

Source changes for macOS (CrossOver, D3DMetal, Rosetta), applied in name order to a COPY of the larp
source by src/build-larp.sh; the source folder itself is never changed. Each file says at its top what
it does and which switch turns it on; run.sh sets the switches.

They come from the earlier macOS port's `mac` branch, after an audit of what its commits held.
Kept: what answers something D3DMetal, Metal or Apple's shader converter refused in this setup's own
logs, and what keeps the shader cache. Left out:
  - the ambient stand-in for indirect light (a temporary replacement from before ray tracing worked)
  - LARP_PIPELINES_ON_DEMAND, LARP_HOST_RAY_TRACING=0 and the wave64 report: diagnostics
  - LARP_SHADER_LOOP_LIMIT in release builds and LARP_COMPUTE_LOOP_LIMIT: diagnostics; the layer's own
    limits (128 turns in pixel programs, 256 in mesh and vertex, 4096 in compute) stay
  - the offline example tools (xlate, names)
  - that port's uncommitted work

0007 is the one functional piece of that port's last, uncommitted ray tracing work (the ray list
programs' loop limit); the rest of that work was diagnostics and is left out.

0008 is that port's blocky-shadow fix (its commit c02e41f) without the diagnostics that came with it.

After a new larp source: run src/build-larp.sh again; a patch that no longer applies stops it.

0009 replaces the stores Rosetta cannot resume in the loader, after the title is loaded and before its
threads start (LARP_ROSETTA_STORES, the list run.sh makes); maskfix.dll now only rebinds d3dcompiler_47.

0006's sample-gradient and quad-read changes are on (LARP_SAMPLE_GRADIENTS, LARP_QUAD_READS_WHERE_MADE).

0010 is the fix for the crash while loading into the world (about half the loads; a null pointer at one of
~16 places in the title): each physical-page mapping stays its own view (LARP_VIEW_JOIN=0), so live pages
are never unmapped for a moment to join or cut a view. 4 of 4 test loads reached the world, as fast.

0011 makes D3DMetal's Metal 4 path render (LARP_FULL_BARRIER=dispatch, run.sh sets it only with
D3DM_MTL4=1): a full barrier behind each compute dispatch. Metal 3 stays the default (it measured faster).

0012 keeps input flowing: after some minutes in the world the pads and the keyboard stopped together and the
last key held stayed held (the input poll thread had stopped). The title's device callbacks now run on a thread
of their own and the menu takes the settings with a try-lock; each says once in the log when it happens.

0013 (retired 2026-12-09) let DLSS frame generation run on CrossOver's D3DMetal (MetalFX frame interpolation, 2x)
by taking NGX's unset FrameGeneration.Available as available (LARP_DLSSG_ASSUME=1). It stayed off: D3DMetal 4.0b3
on macOS 27.2 answers "Frame interpolation not present on this OS" when the feature is made. larp's DLSS frame
generation now goes through NVIDIA Streamline, which needs NVIDIA's cards and drivers, so there is nothing left
for it; FSR's frame generation is the one here.

0014 adds LARP_PRESENT_INTERVAL, the sync interval of every present (run.sh: 1, vsync). larp presents at 0
with tearing allowed, which turned choppy whenever macOS composited the window (an overlay, a recording).
The F10 menu's Sync interval is the game's own setting and doesn't change this: it only sets the frame rate
while the frame-rate cap is 0, which the menu doesn't offer.

0015 is the input freeze after an F10 upscaler change or a long pause: the title walks keyboard readings from
the last one it took; with only 32 kept, a stall left its reference behind, larp answered REFERENCE_TOO_OLD on
every call and the last key held stayed held. 1024 are kept now, and a forward walk from a reference too old
gets the oldest kept reading, from which the title catches up (said once in the log). 0012 hardened the poll
thread against blocking, which turned out not to be this freeze's cause; it stays as a safeguard.

0016 sets the swap chain's scaling (LARP_SCALING): aspect asks for DXGI_SCALING_ASPECT_RATIO_STRETCH so the
game's 16:9 output keeps its shape on the Mac's 16:10 screen; if D3DMetal refuses it, the swap chain is made
stretched as before and the log says "the scaling asked for is refused".

0017: D3DMetal accepts 0016's DXGI_SCALING_ASPECT_RATIO_STRETCH but still stretches. With LARP_SCALING=aspect,
Alt+Enter makes the borderless window the largest centred 16:9 part of the monitor (2560x1440 on a 2560x1664
M5 Air, notch area included) over a black window that never takes the focus; Alt+Enter again takes both back.
macOS's own full screen (the green button) still stretches: letterboxing that would mean drawing the bars in
larp's present paths. Not tested yet in play.

0018 is the input loss after changing settings in the F10 menu: on closing, the menu withheld all input
until nothing at all was held, and a key whose release macOS did not pass on (Fn+F10) or a resting stick kept
it withheld for good. It now waits for the menu's own keys only, one second at most, and says once in the
log when it gives up with a menu key still held. (0015's catch-up and 0012's thread changes never fired in the
sessions that lost input; they stay as safeguards.)

0019 replaces 0016 and 0017 (both removed): the swap chain takes the window's shape around the 16:9 picture
(3840x2496 for a 3840x2160 picture in a 2560x1664 window) and the picture is drawn into it centred, 1:1, the rest
black; D3DMetal then scales evenly. Works for Alt+Enter and macOS's green-button full screen alike, and the
window keeps covering the screen, so macOS can keep presenting directly (0017's smaller window could not).

0020 is for outputs that run at another rate than 48 kHz, most Bluetooth headphones (44.1 kHz). Wine's spatial
stream goes by such a device's period: it signals the game before a block fits (AUDCLNT_E_BUFFER_TOO_LARGE), the
game rebuilds its audio about twice a second, so nothing is heard, and the records of those rebuilds fill a buffer
at its start until it stops on an assert at its 31st second (frame 113, int3 at the image's +0x4dcbc9d). The game
also writes a block only when its sound engine has a new one: signalled at that device's pace it left one block in
four or five unwritten, so 23% of what was heard repeated the 10 ms before (choppy), at any frame rate. larp now
makes the stream itself on such outputs and signals the game every 10.67 ms, as Wine does at 48 kHz; Wine's plain
stream converts the rate. Measured over 34 minutes of play on a 44.1 kHz device: repeated blocks from 23% to 0.9%,
almost none while every frame came within 50 ms; two thirds of the rest where one of the game's own frames took
over 150 ms. Outputs at 48 kHz keep Wine's stream. LARP_SPATIAL_CAPTURE=<file> records what the game writes (raw
32-bit float stereo, 48 kHz) and logs the stream's figures every 5 s. Found with CX_DEBUGMSG=+mmdevapi,+coreaudio
and that recording.

0021 points the menus' and the map's mouse cursor (larp's mouse and keyboard, bindings.ini) into the letterboxed
picture. larp takes the cursor's position as a share of the window's client area; with 0019's bars on a 16:10
screen that pointed up to a bar's height (112 of 1664 rows) away from the item under the mouse near the top and
bottom. The positions of the mouse messages larp's input side is given are made the point they are in the picture,
stretched back over the client area; the wheel's turns and the 1:1 aim's raw counts are not touched.

0022 finds a pad that comes after the start. Under Wine, SDL lists the pads there are when it starts and is never
told of one that comes later: a DualSense turned off and on stayed unseen until a relaunch, and so did one SDL let
go of after the game had been paused (SIGSTOP) for 29 minutes while macOS kept it connected. With no pad open, the
pad thread now stops SDL and starts it again every 3 s (the same hints, its gamepads only), which lists the pads
there are then; with a pad open nothing changes. Tested in play: a DualSense turned off and on came back by itself
(21 s from off to back, the time it was off included).

0023 holds mouse clicks while larp makes the title's pipelines at the start, as it already holds the pad and the
keys: the title stays at its menu. larp adds the mouse's presses (a left click is A on a menu) to the pad after
that hold, from the window's messages, so a click went through: the world started and stood on a black loading
screen until the last pipeline was made (6 min 40 s, with 18,944 still queued, in one run). Now a click does
nothing until the progress bar at the top is gone, and the cursor still highlights what it points at. Tested in
play: clicks during the warm-up did nothing.

0024 clears unsigned integer render targets to the value D3D12 gives. D3D12 saturates a clear colour into an
unsigned format, so +inf clears to the largest value; D3DMetal hands the colour to Metal as a float, and Metal
(x86 code under Rosetta) turns +inf into 0. The depth of field clears its half-resolution transparent-depth target
to +inf every frame, meaning "no transparent surface here"; it held 0, the blur radius was taken as if a surface
stood at the camera in every pixel, and every tile the blur ran on was blurred whole: square patches whatever the
depth, straight cuts along a row of tiles, sharp characters with blurred lower halves, bright points smeared into
blocks. Such clears now go through an unordered access clear of larp's, whose integers reach Metal unchanged;
every other clear is as before. Found with the pass recorder (the target held 0 in every texel of 93 recorded
frames); tested in play.

UPDATING LARP (maintainers; not for players, the README tells them to leave larp/ alone)

  1. Replace larp/ with the new larp source.
  2. ./setup.sh --build. If a patch no longer applies, the build stops and names it: port that patch to the
     new source, then build again.
  3. If the shader translator changed, change LARP_CACHE_VERSION in macos/run.sh (the next launch then
     recompiles every shader). If larp's replacement shaders changed, --build rebuilds them too.
  4. Test before trusting it: a load into the world, a few F10 changes, a few minutes of play.
  5. Update the README's "larp" section (the release it now is).

  Pinned now (2026-12-09): larp's release package built from upstream commit 67a25de with no uncommitted changes
  (per its BUILD.txt); its src.zip as larp/ byte for byte; bin/, options.ini and bindings.ini from its larp.zip,
  without larp.exe and the Windows launch and setup scripts (.cmd, .ps1). Ported from the v2026.12.05 package
  (commit 57b0877 with 177 uncommitted changes): every patch applied unchanged but 0013 (retired); 0021 added for
  larp's new mouse cursor.
