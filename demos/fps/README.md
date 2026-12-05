# FPS demo: zombie town

A first-person shooter built on Volery. You walk a low-poly town and shoot zombies that come at you in waves. It uses glTF scenes, skinned animation with transitions, PBR with cascaded sun shadows, distance fog, UI text and audio, and Phase 11's rendering: an atmosphere sky, TAA with sharpening, bloom, a vignette, decals for bullet holes and blood, depth of field while aiming and, optionally, SSAO (see [Graphics](#graphics)).

All models and sounds are CC0 (Kenney and Quaternius); see [assets/CREDITS.md](assets/CREDITS.md).

## Run

From the repository root, with the patched compiler that `v` is under vvm (see the [main README](../../README.md)):

```sh
v run demos/fps
```

Building takes about 90 s and needs up to about 3.7 GB of memory (measured peaks 1.9–3.7 GB). For macOS GL 4.1, build with `v -d volery_gl run demos/fps`.

Click to grab the mouse; while it is free (before the first click or after Esc) the game is paused. The controls are listed in the top right:

| Key | Action |
|---|---|
| WASD, Shift, Space | move, sprint, jump |
| Left click | fire (the repeater is automatic, the blaster semi-automatic) |
| Right click | aim down the sights |
| R, 1 / 2 | reload, switch weapons |
| Esc / Enter | release the mouse / restart after dying |

`FPS_AUTOPILOT=1` starts a bot instead. It shoots the nearest zombie it can see, saves `build/fps-0.png` to `build/fps-3.png`, prints the frame times (mean, median, p95, max, after the first 2 s), and exits after about 33 s.

`FPS_VIEWTEST=1` checks the arms and guns: with no zombies, it saves the hip and sight poses, six phases of a reload and the blaster to `build/fps-view-*.png`, then exits. `FPS_MUTE=1` plays no sounds.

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

All of the game's state is one resource. A few exclusive (`WorldAccess`) systems read and write the world directly, which keeps the number of generic query instances, and so the compiler's memory use, low.

Zombies follow a breadth-first distance field from the player's cell, which is rebuilt four times a second. Each zombie's `AnimationPlayer` shares one `AnimationGraph` of the six clips in `zombie.glb`, and `AnimationTransitions` cross-fades walk, run, attack and idle. Killed zombies freeze their pose and tip over backwards, then sink into the ground.
