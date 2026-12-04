# FPS demo: zombie town

A first-person shooter built on Volery. You walk a low-poly town and shoot zombies that come at you in waves. It uses glTF scenes, skinned animation with transitions, PBR with cascaded sun shadows, distance fog, UI text and audio.

All models and sounds are CC0 (Kenney and Quaternius); see [assets/CREDITS.md](assets/CREDITS.md).

## Run

From the repository root, with the patched compiler that `v` is under vvm (see the [main README](../../README.md)):

```sh
v run demos/fps
```

Building takes about 70 s and needs about 4 GB of memory.

Click to grab the mouse; while it is free (before the first click or after Esc) the game is paused. The controls are listed in the top right:

| Key | Action |
|---|---|
| WASD, Shift, Space | move, sprint, jump |
| Left click | fire (the repeater is automatic, the blaster semi-automatic) |
| Right click | aim down the sights |
| R, 1 / 2 | reload, switch weapons |
| Esc / Enter | release the mouse / restart after dying |

`FPS_AUTOPILOT=1` starts a bot instead. It shoots the nearest zombie it can see, saves `build/fps-0.png` to `build/fps-3.png`, and exits after about 33 s.

`FPS_VIEWTEST=1` checks the arms and guns: with no zombies, it saves the hip and sight poses, six phases of a reload and the blaster to `build/fps-view-*.png`, then exits. `FPS_MUTE=1` plays no sounds.

## How it is built

| File | Contents |
|---|---|
| `main.v` | plugins and systems |
| `level.v` | the town (an 11×11 grid of 6 m city tiles with roads, houses, trees and cover walls), the box colliders, the clouds, the camera and fog, and a 1 m navigation grid |
| `game.v` | the `Game` resource and the `GameLoop` system: input, player movement and collision, the two guns (ray casts against zombie capsules and head spheres, recoil, aiming, reloads), zombie waves and AI, particles, and the autopilot |
| `viewmodel.v` | the guns in your hands: a rig on the camera holding both blasters, a power cell, the muzzle flash and two low-poly gloved arms. The forearms run from each wrist to a shoulder point fixed to the camera. In the reload the gun rolls over, the left hand pulls the cell, drops it (it falls into the world), brings a new one up from below and slaps it home |
| `hud.v` | ammo, health, wave and score, the crosshair, banners and the damage overlay |

All of the game's state is one resource. A few exclusive (`WorldAccess`) systems read and write the world directly, which keeps the number of generic query instances, and so the compiler's memory use, low.

Zombies follow a breadth-first distance field from the player's cell, which is rebuilt four times a second. Each zombie's `AnimationPlayer` shares one `AnimationGraph` of the six clips in `zombie.glb`, and `AnimationTransitions` cross-fades walk, run, attack and idle. Killed zombies freeze their pose and tip over backwards, then sink into the ground.
