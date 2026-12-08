# Motion matching demo

A Mixamo X Bot you steer over a ground plane. Its animation is chosen by motion matching: there is no state machine and no blend tree. An overlay shows the playing clip and frame, the path you ask for (blue) and the path the matched clip takes (orange).

The Mixamo character and clips are **not in the repository**: Adobe's terms allow using them in a project but not redistributing the files. You download them once ([Assets](#assets)).

## Run

From the repository root:

```sh
v run demos/motion_matching
```

| Input | Action |
|---|---|
| W A S D, left stick | move, relative to the camera |
| Shift, right trigger | run |
| Right mouse button or Ctrl, left trigger | strafe: keep facing where the camera looks |
| Click, then move the mouse; right stick | orbit the camera (Esc frees the mouse) |
| Q / E | orbit without the mouse |
| F1 | overlay on or off |
| F2 | skeleton and foot markers |

The gamepad mapping is written but has not been tried with a controller.

`MM_AUTOPILOT=1` plays a 23 s script (stand, walk, run, turns, stop, strafes). It saves a screenshot of each step to `build/mm-NN.png` and prints, per step: the clips played, the jumps between clips, the mean distance from the character to the simulated point, and how fast feet slid while their clip held them still. `MM_AUTOPILOT=turn` plays a second script instead: standing while the camera orbits, in strafe and free. `MM_TRACE=1` adds a line for every jump and `MM_SHOTS=0` skips the screenshots.

## How it works

The code that matters is in [`mm/`](mm), which needs only the maths module and has its own tests (`v -W test demos/motion_matching/mm`).

1. **Clips** ([`mm/clip.v`](mm/clip.v)). Each glTF animation is sampled at 30 Hz. Mixamo rigs have no root bone, so a root is derived: the hips' ground position and their turning since the first frame, averaged over one stride in a looping clip. The hips are then stored relative to that root. Every clip is also mirrored left to right, which doubles the data and supplies the turns Mixamo lacks.
2. **Database** ([`mm/database.v`](mm/database.v)). Every frame gets 27 numbers in the root's frame: both feet's positions and velocities, the hips' velocity, and the root's position and facing 20, 40 and 60 frames ahead. Each group is normalised and weighted; the trajectory weighs most.
3. **Controller** ([`mm/controller.v`](mm/controller.v)). The input drives a simulated point through critically damped springs. Running the same springs ahead gives the wanted trajectory.
4. **Matching** ([`mm/matcher.v`](mm/matcher.v)). Every 0.1 s, and at once when the input changes sharply, the query is the playing frame's pose features with the wanted trajectory. A brute-force search over the 1,864 rows finds the nearest; playback jumps there if it beats the playing frame.
5. **Inertialization** ([`mm/inertialize.v`](mm/inertialize.v)). A jump leaves an offset in pose and velocity that decays like a critically damped spring (half-life 0.1 s), so only one clip plays at a time and the motion stays continuous.
6. **Root.** The character moves by the clip's root motion and is pulled towards the simulated point, by at most half the clip's own speed, so standing feet are not dragged.

The demo writes the joint transforms itself ([`character.v`](character.v)); the engine's `AnimationPlayer` is left without a graph. [docs/limitations.md](../../docs/limitations.md) lists what the engine lacks for this.

## Tuning

These environment variables change the behaviour without a rebuild:

| Variable | Default | Meaning |
|---|---|---|
| `MM_W_FOOT_POS`, `MM_W_FOOT_VEL`, `MM_W_HIP_VEL` | 0.5 | pose feature weights |
| `MM_W_TRAJ_POS`, `MM_W_TRAJ_DIR` | 2.0, 2.5 | trajectory feature weights |
| `MM_SEARCH_INTERVAL` | 0.1 | seconds between searches |
| `MM_INERTIALIZE` | 0.1 | half-life of a jump's offset, seconds |
| `MM_KEEP_PLAYING` | 0.05 | how much better a match must be to jump |
| `MM_ADJUST_POS`, `MM_ADJUST_YAW` | 0.25, 0.35 | half-lives of the pull towards the simulation |
| `MM_ADJUST_SHARE` | 0.5 | the pull's limit, as a share of the clip's speed |
| `MM_MAX_DISTANCE`, `MM_MAX_ANGLE` | 0.35 m, 1.0 rad | furthest the character may be from the simulation |

## Known limits

- The clip set is small (20 short clips). There is no jog between the walk (1.1 m/s) and the run (4.4 m/s), no start straight into a run, and no sharp running turn. In those cases the character is pulled along and its feet slide.
- There is no foot IK, so some sliding remains even in plain walking (about 0.1 m/s in the scripted run).

## Assets

1. Sign in at [mixamo.com](https://www.mixamo.com) (an Adobe account) and download into `demos/motion_matching/assets/mixamo/fbx/`:
   - the character **X Bot**: FBX Binary, T-pose, saved as `X Bot.fbx`;
   - these clips, on X Bot: FBX Binary, **Without Skin**, 30 frames per second, no keyframe reduction, **In Place off** where offered:
     Idle, Walking, Running, Fast Run, Walking Backwards, Running Backward, Left Strafe Walking, Right Strafe Walking, Left Strafe, Right Strafe, Walking Left Turn, Walking Turn 180, Running Right Turn, Left Turn 90, Right Turn 90, Left Turn, Right Turn, Start Walking, Stop Walking, Run To Stop.
   Any other locomotion clip in the folder is added too; the file name becomes the clip's name.
2. Convert them (Blender 4.5):

   ```sh
   /Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup \
     -P demos/motion_matching/tools/mixamo_to_glb.py -- \
     demos/motion_matching/assets/mixamo/fbx demos/motion_matching/assets/mixamo/xbot.glb
   ```

`assets/mixamo/` is git-ignored. See [assets/CREDITS.md](assets/CREDITS.md).
