# Thief II on iPhone and iPad

This package contains two source patches, a host shader build, an iPhone framework build script and a two-thumb layout exercise. It targets the Mac release v2026.11.23.3 and the companion renderer's Thief branch. The device build uses the public Mac engine and the iPhone Metal framework. The separate, historical Build 58 integration is described below. Device gameplay and frame rates require testing with a retail installation.

## Try the iPhone build

[Download an iPhone test IPA from Releases](https://github.com/arjuk7/Thief2-iOS-Private/releases). The app uses the earlier Thief II bundle ID, `local.private.darkengine.thief2`. In LiveContainer, import the IPA as an update to the existing Thief II app. For a standalone installation, sign and install with SideStore. Start the app once to create the data folder. In Files, choose **On My iPhone → Thief II Metal → Thief2** and copy in the contents of your installed PC game, including the resource folders. Keep `cam.cfg` and `miss8.mis` directly inside `Thief2`. Return to the app and tap **Check Again**. Start with **Original Lighting** (called Classic in builds 59 and earlier) to check the installation, then open the same save with Path Tracing. The **Graphics** control at the top opens the path-tracing settings.

**Build 61 lighting modes.** Original Lighting uses the game's lightmaps. Enhanced Lighting uses OpenGL ES 3 to draw the Mac port's realtime lights with separate world and object shadow maps. Low selects 4 lamps and 128 px shadow faces, Balanced selects 8 and 256 px, and High selects 12 and 384 px. Nearby effect lights can also contribute. Path Tracing uses the embedded Metal renderer. The three modes are selected at launch.

**Build 60 startup recovery:** The launcher checks `cam.cfg`, `dark.cfg`, `miss8.mis` and interface-resource presence before starting. The engine also searches the selected installation’s local `res` folder and falls back to the retail interface fonts if the configured font cannot bind. Existing configs and saves are not rewritten. A remaining resource failure reports instructions and writes diagnostics to `Documents/Thief2-last-launch.log`. Presence checks cannot prove that an archive is complete; only a launch with the player’s retail data can verify that. Build and simulator checks do not establish mission playability.

In a mission, drag on the left to move and on the right to aim. Use the labeled controls for menu, crouch, jump, weapon, interaction and attack. Menus accept direct taps. An external game controller uses the engine's SDL input path. The two alternative touch layouts in the study are prototypes.

The device build script is `device/build-game.sh`. Pass the prepared source directory and the directory containing the compiled iPhone `RTGL1.framework`. It builds the game with the iPhone SDK and packages the app and framework into an IPA. The same scripts can run on any compatible Mac runner.

[Read the seven-page control study](docs/Thief-II-iOS-Control-Study.pdf) · [Open the touch exercise source](touch-lab.html)

From a clone of this repository, change to `metal-ios/` before running the commands below. The scripts fetch the pinned upstream source trees and apply the included patches.

## Reproduce the shader build

Use Git, a C++20-capable host toolchain, Make, CMake, Python 3 and a host glslangValidator or glslang. Set GLSLANG_VALIDATOR to the executable's absolute path when needed.

```sh
bash prepare-sources.sh ./work
bash build-renderer.sh ./work shaders
```

The preparation script pins all three revision IDs and applies each patch to its own donor. It can be rerun in the same checkout. The renderer's pinned Thief branch already contains the game-specific Metal changes. Applying the numbered Mac release patches again would duplicate changes.

The host step translates the shader sources for SPIRV-Cross's iOS platform. Both the native Metal shader compiler and linker require Apple's toolchain. The host output includes Metal source, workgroup sizes and available intersector variants. The per-file SHA-256 list records the reference Linux output and pins the glslang and SPIRV-Cross versions used here. Compiler-version differences can change these hashes.

## Build the device framework

On a Mac with Xcode 26 or newer and its Metal compiler installed, use the same working directory.

```sh
bash build-renderer.sh ./work device
```

The script builds the translator for the host, builds RTGL1 for arm64 iPhoneOS with iOS 17 as the separate framework deployment floor and checks the Mach-O platform. It prepares the Metal shaders inside RTGL1.framework beside the binary. The device framework built successfully with the Apple SDK in [run 46226835115](https://github.com/arjuk7/Thief2-iOS-Private/actions/runs/46226835115). The classic app can retain its own existing deployment floor.

## Integrate into the private game

1. Recover the current Build 58 + Nov 25 touch checkout. Record its HEAD and the current device build procedure. Keep its iOS platform, touch, import, save and controller paths. The private phase 55 runner is useful for historical tests. Its CI workflow checkout is insufficient as a game source tree.
2. Port the Mac engine hooks used by `src/unixsrc/render/rtgl1.cpp` into the matching private engine paths. Trace the world cell geometry, objects and skinned actors, light list, texture lifetime, camera, HUD and legacy 2D compositing. Connect the donor’s render interface when RT is active and retain the existing GLES3 surface and touch path everywhere else. The Mac-side patches apply to their pinned donors. The private target needs a source-level merge.
3. Embed and sign the framework inside the app at `Frameworks/RTGL1.framework`. Stage `renderer/Tools/BlueNoise_LDR_RGBA_128.ktx2` at `rt/BlueNoise_LDR_RGBA_128.ktx2` in the bundle. The patched donor looks up the executable in the embedded framework and the compute shader libraries beside it. Audit any optional material tables and renderer data used by the selected asset profile. Use each player's own game installation for mission data.
4. Add Classic/GLES3/Metal choices to the private launcher or pause menu according to the available backends. Initialize a fresh install with the existing GLES3 lights and shadows. Set THIEF_RT only for explicit full-RT requests. Check iOS version, Metal device and tier-2 argument buffers before offering full RT, then confirm framework, shader and acceleration-structure creation. A failed switch must restore the working drawable and surface a useful reason. Preserve settings and saves across switches. Keep an accessible startup renderer selector for recovery.
5. The donor patch exposes 14 live settings, pages them in a points-based touch panel and reuses the existing value, mutation and save functions. The standalone donor entry appears at top centre when RT is active. In the private target, expose that panel from Pause > Graphics, route its SDL finger events before gameplay, and release prior input owners when entering or leaving. Test touch, synthesized mouse and controller events together. Round-trip custom layouts and physical controller glyphs.
6. Preserve both original and traced stealth visibility. The patch chooses original light-gem and guard calculations by default on iOS. Manual graphics changes and presets leave this choice independent. Full RT Low initially requests 540p output before internal scaling, 30 fps pacing and a 30 fps resolution target. All mobile presets are provisional until warmed-device measurements exist.

## Verify the result

Two independently prepared shader builds produced identical contents for all 134 output files. In Chromium, 11 interaction checks passed for each of the two touch layouts. A Linux host test exercised the actual iOS graphics-panel handlers with an SDL dummy window, including opening and closing the panel, changing frame rate by touch, paging, preserving guard visibility across a preset change, and reloading saved values. Results are in `evidence/`. To rerun the panel test after preparing the donors, install the Linux SDL2 and zlib development packages, pkg-config and g++, then run `bash check-settings-linux.sh ./work`. The app and framework now build with the Apple SDK. Physical touch comfort, mission rendering and frame time still need device validation.

The [control study](docs/Thief-II-iOS-Control-Study.pdf) describes the real mission route and pass criteria. The HTML exercise runs locally in a browser with JavaScript enabled. Use landscape and two simultaneous touch contacts. It covers walk/look ownership, crouch, corner lean, the weapon wheel, stow, bow cancel and explicit item use. It emits a local JSON event log on request. It does not simulate mission AI, shadows, lockpicking or traversal.

For the first native comparison, use an identical save and exposure. Capture a moving lamp or opening door, a moving caster, a water arrow extinguishing a torch and indirect light or reflections from an off-screen surface. Confirm HUD and light gem readability and compare actual guard response with each visibility mode. Record native device/OS, build SHA, requested/effective backend, internal/output resolution and frame timings after 15 minutes. Subsequent tests cover suspend/resume, rotation, memory pressure, renderer fallback and the touch tasks.

Use the same build scripts for Codemagic, Azure Pipelines, Bitrise or an authorized GitHub runner. Select one compatible runner with available capacity, distribute privately, and build the unsigned IPA from the integrated app. The repository workflows build and publish unsigned test IPAs.

## Sources

- Mac engine at [7b9cabc](https://github.com/loui1989/thief-rt-mac/tree/7b9cabc233d665291412123c323f18fef7faef64)
- Metal renderer at [871a144](https://github.com/loui1989/RayTracedGL1/tree/871a1445353123235e360fc83cd42ad6cedafb93)
- Translator libraries at [7affe74](https://github.com/KhronosGroup/SPIRV-Cross/tree/7affe74d77f93a622bb5002789d5332d32e512ee)
- Historical control tests at [phase 55](https://github.com/arjuk7/Thief2-iOS-Private/blob/7035a65d1b8e82c5afe675945e07106a7f7564ec/.github/workflows/thief2-phase55.yml)
