# FPS demo: zombie town

A first-person shooter built on Volery. You walk a low-poly town and shoot zombies that come at you in waves. It uses glTF scenes, skinned animation with transitions, PBR with cascaded sun shadows, distance fog, UI text and audio, and Phase 11's rendering: an atmosphere sky, TAA with sharpening, bloom, a vignette, decals for bullet holes and blood, depth of field while aiming and, optionally, SSAO (see [Graphics](#graphics)).

All models and sounds are CC0 (Kenney and Quaternius); see [assets/CREDITS.md](assets/CREDITS.md).

## Run

From the repository root, with the patched compiler that `v` is under vvm (see the [main README](../../README.md)):

```sh
v run demos/fps
```

On the test Mac, the V step took about 84 s and peaked at 4.84 GB of physical footprint with `VJOBS=1`, down from 5.74 GB before [compiler patch M](../../PATCHES.md#m-avoid-repeated-name-work-in-the-monomorphizer); linking the executable takes additional time. For macOS GL 4.1, build with `v -d volery_gl run demos/fps`. The default build compiles the C at `-O0`; `v -prod run demos/fps` (or the platform builds below, which use `-O2`) runs about twice as fast.

Click to grab the mouse; while it is free (before the first click or after Esc) the game is paused. The controls are listed in the top right:

| Key | Action |
|---|---|
| WASD, Shift, Space | move, sprint, jump |
| Left click | fire (the repeater is automatic, the blaster semi-automatic) |
| Right click | aim down the sights |
| R, 1 / 2 | reload, switch weapons |
| Esc / Enter | release the mouse / restart after dying |

`FPS_AUTOPILOT=1` starts a bot instead. It shoots the nearest zombie it can see, saves `build/fps-0.png` to `build/fps-3.png`, prints the GC heap and live set on its status lines and the frame times at the end (mean, median, p95, max, after the first 2 s), and exits after about 33 s. `FPS_AUTOPILOT_SECS=<n>` keeps it playing longer; `FPS_SHOTS=0` skips the screenshots (encoding one 2560×1440 PNG allocates about 118 MB, which shows in memory measurements).

`FPS_VIEWTEST=1` checks the arms and guns: with no zombies, it saves the hip and sight poses, six phases of a reload and the blaster to `build/fps-view-*.png`, then exits. `FPS_MUTE=1` plays no sounds.

## Web, iOS and Android

`tools/platform.vsh` builds the demo for the other platforms (Phase 12). Set up each platform's libraries once with `tools/deps.vsh` (see the [main README](../../README.md)). Everything runs from the repository root.

**Web** (WebGL2; Chrome, Firefox, Safari):

```sh
v run tools/deps.vsh --web                    # once: emscripten builds of SDL3 and the C libraries
FPS_QUALITY=low FPS_AUTOPILOT=1 FPS_SHOTS=0 FPS_MUTE=1 \
  v run tools/platform.vsh web demos/fps --precompiled-shaders
python3 -m http.server 8642 --directory build/web/fps   # then open http://localhost:8642/
```

`--precompiled-shaders` leaves the shader compiler out of the wasm. It runs the demo once on macOS GL 4.1 to record the shader variants it uses; the `FPS_*` variables make that run an autopilot one at `low` quality. To also allow `?FPS_QUALITY=high` in the browser, record that variant set too and pass it in:

```sh
v -d volery_gl -o build/fps-gl demos/fps
VOLERY_SHADER_KEYS=build/fps-keys-high.txt FPS_QUALITY=high FPS_AUTOPILOT=1 FPS_SHOTS=0 FPS_MUTE=1 ./build/fps-gl
# then add `--shader-keys build/fps-keys-high.txt` to the platform.vsh command
```

The page fills the browser window. Every URL parameter becomes an environment variable (`index.html?FPS_QUALITY=high`, `?FPS_AUTOPILOT=1`). The download is `fps.wasm` 11 MB and `fps.data` 4 MB, about 5.7 MB gzipped.

**iOS** (Metal):

```sh
v run tools/deps.vsh --ios                    # once
v run tools/platform.vsh ios demos/fps --landscape                # simulator: build/ios/fps/Fps.app
xcrun simctl boot "iPhone 17"; open -a Simulator
xcrun simctl install booted build/ios/fps/Fps.app
xcrun simctl launch booted org.volery.examples.fps
```

For a device, sign with your development identity (`security find-identity -v -p codesigning`) and a provisioning profile that lists the device. A wildcard team profile works:

```sh
VOLERY_IOS_SIGN_IDENTITY="Apple Development: <you> (<id>)" \
VOLERY_IOS_PROFILE=~/Library/Developer/Xcode/UserData/Provisioning\ Profiles/<uuid>.mobileprovision \
  v run tools/platform.vsh ios demos/fps --device --landscape     # build/ios/fps-device/Fps.app
xcrun devicectl list devices                  # the Identifier column
xcrun devicectl device install app --device <identifier> build/ios/fps-device/Fps.app
xcrun devicectl device process launch --device <identifier> --console org.volery.examples.fps
```

To hand out an `.ipa`, zip the app as `Payload/Fps.app`: `mkdir -p Payload && cp -R build/ios/fps-device/Fps.app Payload/ && zip -qry Fps.ipa Payload`. On the device, Developer Mode must be on (Settings → Privacy & Security).

**Android** (GLES3, arm64):

```sh
v run tools/deps.vsh --android                # once
v run tools/platform.vsh android demos/fps --landscape            # build/android/fps/fps.apk
adb install -r build/android/fps/fps.apk
adb shell am start -n org.volery.examples.fps/.VoleryActivity
```

On the web, iOS and Android the demo uses `low` quality by default; `FPS_QUALITY` (or `?FPS_QUALITY=` on the web) overrides it. The GLES3 / WebGL2 tier has no compute, so SSAO and the atmosphere are off there in any case. `--landscape` keeps phones and tablets in landscape. Phones and tablets start with the touch controls on; on the web they turn on with the first touch:

| Touch | Action |
|---|---|
| Left half: put a thumb down and drag | move (a floating stick; past its rim you sprint) |
| Right half: drag | look |
| FIRE (hold), AIM (toggles) | fire, aim down the sights |
| R, 1\|2, JUMP | reload, switch weapons, jump |
| Tap | start, resume, restart after dying |

The game pauses when the app goes to the background or the page is hidden, and on the web when the browser releases the mouse (Esc).

## Memory

The demo was the test case for a memory pass ([report](../../tasks/06-12-26-fps-demo-platforms-report.md)). Metal `high`, autopilot, 2026-12-06:

| | Before | After |
|---|---|---|
| GC allocation per frame | ~10 MB | ~3 MB |
| GC heap after 30 s | 440 MB and growing | 100 MB, flat |
| Live GC memory | ~300 MB | 35 MB |
| GPU (IOAccelerator) | ~60 MB | ~30 MB |
| Frame time, `-O2` (median / p95) | 9.4 / 17.7 ms | 8.3 / 8.8 ms (120 Hz cap) |

The changes are in the engine:
- The renderer caches pipelines and reuses its per-frame buffers.
- The UI and the ECS no longer allocate or make closures every frame.
- The 21 town models share one colour-map texture.
- The 63 s ambience track streams (1.2 MB encoded instead of 21 MB decoded).
- The tonemapping LUTs are embedded zlib-compressed.

## Graphics

`FPS_QUALITY` picks how the town is drawn:

| Value | What it turns on |
|---|---|
| `low` | the plain forward look: MSAA 4, the sky colour as the clear colour, distance fog, an ambient light |
| `high` (default) | HDR with `tony_mc_mapface`; `TemporalAntiAliasing` with `ContrastAdaptiveSharpening`; an `Atmosphere` sky with real sunlight (`RAW_SUNLIGHT`) and a sunny-day `Exposure` (EV100 13); `Bloom` (the muzzle flash glows); a light `Vignette`; `ForwardDecal`s for bullet holes on walls and the ground and blood under hit zombies (textures generated at start-up; the newest 48 holes and 32 splats stay); a Gaussian `DepthOfField` while aiming down the sights, focused on what the crosshair is on |
| `ultra` | `high` and `ScreenSpaceAmbientOcclusion` |

`FPS_OFF` switches single effects off, e.g. `FPS_OFF=dof,vignette`: `taa`, `ssao`, `sky`, `bloom`, `vignette`, `decals`, `dof`.

On macOS GL 4.1 (no compute) the demo leaves out SSAO and the atmosphere itself, so the sky keeps its colour; TAA, bloom, the vignette, decals and depth of field work there.

Frame times from the autopilot at 2560×1440 on an Apple-silicon Mac, measured back to back while other builds were running (so they are rough):

| | median | p95 |
|---|---|---|
| Metal, `low` | 11.0–11.5 ms | 15.2–15.4 ms |
| Metal, `high` | 13.5–18.5 ms | 20.9–27.3 ms |
| Metal, `ultra` | about 5 ms more than `high` | |
| GL 4.1, `low` and `high` | 16.7 ms (60 Hz vsync) | 18.6 / 25.8 ms |

`high` costs most in the extra prepass of the whole town (depth and motion vectors, for TAA and the decals). SSAO costs about 5 ms at any quality level, which is why it is only in `ultra`.

Left out:

- `AtmosphereEnvironmentMapLight`. Bevy lights an atmosphere scene with it, but here it ran sokol's view pool dry (about 100 storage views for its cubes; `VIEW_POOL_EXHAUSTED` every frame). Volery creates the sokol device with the default pool sizes (32 shaders, 64 pipelines, 256 views), so a sky-blue ambient light, scaled to the exposure, stands in.
- Volumetric fog with sun shafts. Thin haze over the town cost 6 ms (17 ms at 32 steps), showed little, and used up the shader pool, so the decal shader failed to create.
- Auto exposure and motion blur. The light does not change, and blur on fast mouse looks does not suit a shooter.

## How it is built

| File | Contents |
|---|---|
| `main.v` | plugins and systems |
| `level.v` | the town (an 11×11 grid of 6 m city tiles with roads, houses, trees and cover walls), the box colliders, the sun, the clouds, the camera, and a 1 m navigation grid |
| `game.v` | the `Game` resource and the `GameLoop` system: input, player movement and collision, the two guns (ray casts against zombie capsules and head spheres, recoil, aiming, reloads), zombie waves and AI, particles, and the autopilot |
| `viewmodel.v` | the guns in your hands: a rig on the camera holding both blasters, a power cell, the muzzle flash and two low-poly gloved arms. The forearms run from each wrist to a shoulder point fixed to the camera. In the reload the gun rolls over, the left hand pulls the cell, drops it (it falls into the world), brings a new one up from below and slaps it home |
| `hud.v` | ammo, health, wave and score, the crosshair (tighter and green while aiming), banners and the damage overlay |
| `graphics.v` | `FPS_QUALITY` and `FPS_OFF`: the camera's effects, the sky and light balance, the decals and their generated textures, and depth of field while aiming |
| `touch.v` | the touch controls: the floating stick, the look drag and the buttons, and their HUD |
| `web.v` | the browser's pointer lock (Esc there releases the mouse without the game seeing the key) |

All of the game's state is one resource. A few exclusive (`WorldAccess`) systems read and write the world directly, which keeps the number of generic query instances, and so the compiler's memory use, low.

Zombies follow a breadth-first distance field from the player's cell, which is rebuilt four times a second. Each zombie's `AnimationPlayer` shares one `AnimationGraph` of the six clips in `zombie.glb`, and `AnimationTransitions` cross-fades walk, run, attack and idle. Killed zombies freeze their pose and tip over backwards, then sink into the ground.
