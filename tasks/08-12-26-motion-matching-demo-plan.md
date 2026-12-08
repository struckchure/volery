# Motion matching demo: plan

Task list: [08-12-26-motion-matching-demo-todo.md](08-12-26-motion-matching-demo-todo.md).
Written 2026-12-08. Status: built the same day; MM0 to MM8 are done except the user's play test and a second tuning round. The pure code went into `demos/motion_matching/mm/` (its own module, so its tests build in seconds), not into the files listed under Design.

## Goal

`demos/motion_matching`: a player-controlled Mixamo X Bot walks and runs on a
ground plane. Its pose comes from motion matching: a database of pose and
trajectory features, searched every few frames, with inertialization between
the matched clips. There is no state machine. A debug overlay shows the current
clip and frame and the predicted and matched trajectories.

## What Volery already has

| Need | Where | State |
|---|---|---|
| glTF / GLB loading, scenes | `pkg/gltf`, `pkg/gltf_scene` (`GltfSceneAsset`, `#SceneN`) | Ready |
| Skinned meshes | `mesh.SkinnedMesh`, joint matrices in storage buffers; shadows and prepass since Phase 11 | Ready (at most 256 joints per skin; X Bot has 65) |
| Clips from glTF | `GltfSceneAsset.named_animations`, `AnimationClip.curves_for_target`, `sample_clamped` | Ready: clips can be sampled at any time outside the player |
| Playback and blending | `AnimationPlayer`, `AnimationGraph` (blend, additive, masks), `AnimationTransitions` | Ready, but not used here (see below) |
| Input | `pkg/input`: keyboard, mouse, gamepad | Ready |
| Debug lines | `pkg/gizmos`: `line`, `linestrip`, `arrow`, `circle`, `sphere`, stroke `text` | Ready |
| UI text | `pkg/text`, `pkg/ui`, `pkg/ui_render` (as in `demos/fps/hud.v`) | Ready |
| Follow camera | `pkg/camera_controller` has orbit, free and CAD cameras | No follow camera: the demo writes a small one |

## What is missing (all built in the demo, no engine changes planned)

1. **Root motion.** Mixamo rigs have no root bone: the motion is on `mixamorig:Hips`.
   The demo derives a root per frame (hips projected on the ground, facing from
   the hips' forward axis, both smoothed) and stores the hips relative to it.
2. **Direct pose writing.** The graph blends whole clips by weight. Motion
   matching jumps to a new clip and frame every ~0.1 s, so the demo bakes the
   clips to dense 30 Hz arrays at load and writes the joint `Transform`s itself.
   The spawned `AnimationPlayer` gets no graph, so `animate_targets` leaves the
   joints alone.
3. **Inertialization.** Not in the engine (Bevy has none either). The demo keeps
   a decaying offset per joint and for the root (critically damped spring,
   half-life about 0.1 s).
4. **Feature database and search.** New code.
5. **Character controller.** A spring-damped velocity and facing from the
   input, and the same spring run forward to predict the trajectory.

If a real engine gap shows up (for example a skinning bug with a 65-joint
rig or the armature's 0.01 scale from the FBX import), I will stop and report
it before changing `pkg/`.

## Assets

- **Source.** X Bot and the clips come from mixamo.com. The download needs an
  Adobe sign-in, so the user downloads them (list in the demo README, MM0).
- **Licence.** Mixamo's FAQ allows royalty-free use in projects, including
  games, but not redistribution of the raw character and animation files.
  Adobe publishes no separate licence text; forum answers from Adobe staff say
  the same. A converted GLB is still the same content. So **no Mixamo file is
  committed**: `demos/motion_matching/assets/mixamo/` is git-ignored, and the
  repository holds only the conversion script and the download list.
- **Conversion.** `demos/motion_matching/tools/mixamo_to_glb.py`, run with
  Blender 4.5 headless (installed at `/Applications/Blender.app`), as
  `demos/fps/tools/zombie_blend_to_glb.py` does. It imports `X Bot.fbx` (with
  skin) and every clip FBX (without skin) in a folder, renames each action after its
  file, and exports one `xbot.glb` with all actions.
- **Download settings.** FBX Binary, 30 fps, no keyframe reduction, "In Place"
  **off** (the root motion is needed). X Bot itself: T-pose, with skin.
- **Clip set** (about 25 clips; the exact Mixamo names are settled at MM0 with
  the user): idle; walk, jog/run and sprint forward; walk and run backward;
  left and right strafe at walk and run speed; walk and run arcs left and
  right; turns in place (90° and 180°, both ways); idle-to-walk and
  idle-to-run starts; walk-to-stop and run-to-stop. The demo also mirrors
  every clip (swap `Left*`/`Right*` joints, reflect in X), which doubles the data.
- **Without the files** the demo prints where to get them and exits. The pure
  code (MM1 to MM4) is tested on synthetic clips and does not need them.

## Design

Layout, following `demos/fps`:

```
demos/motion_matching/
  main.v          app, plugins, scene (ground, light, camera)
  clips.v         bake glTF clips to 30 Hz arrays, root motion, mirroring
  database.v      features, normalisation, search
  controller.v    input, spring-damped velocity, trajectory prediction
  inertialize.v   offsets and springs
  character.v     per-frame update: search, advance, write joints
  debug.v         gizmos and UI text
  autopilot.v     scripted input and screenshots (MM_AUTOPILOT=1)
  *_test.v        tests of the pure parts
  tools/mixamo_to_glb.py
  assets/mixamo/  (git-ignored)
  README.md
```

- **Features** (27 numbers per frame, the usual set from Clavet 2016 and
  Holden 2020): left and right foot positions and velocities and the hip
  velocity, all in root space; the root's future position (x, z) and facing
  (x, z) at 20, 40 and 60 frames ahead. Each feature is normalised by its
  standard deviation and weighted.
- **Search.** Brute force over about 4,000 to 6,000 frames × 27 floats: under
  0.1 ms, so no acceleration structure. It runs every 0.1 s, and at once when
  the input changes sharply. The current frame gets a small bonus so the clip
  keeps playing unless another is clearly better. The last 60 frames of
  non-looping clips are not candidates.
- **Playback.** Between searches the current clip advances at 30 Hz with
  interpolation between baked frames. On a jump, the inertializer records the
  pose and velocity difference and decays it.
- **Root.** The character's root moves by the animation's root motion. It is
  pulled towards the controller's simulated position when the two drift apart
  (clamped, as in Holden's demo), so the character follows the input without
  much foot sliding.
- **Controls.** WASD or left stick to move (camera-relative), Shift or full
  stick to run, mouse or right stick to orbit the camera. F1 toggles the
  overlay, F2 the skeleton and foot features.
- **Overlay.** UI text: clip name, frame, time since the last search, match
  cost, database size, speed. Gizmos: the predicted trajectory (three points
  with facing arrows), the matched frame's trajectory in another colour, and
  the simulated position against the character's root.
- **Verification.** `MM_AUTOPILOT=1` drives a fixed input path (walk, run,
  turn, stop, strafe), saves screenshots to `build/` and prints the clips it
  chose and the mean foot-slide speed. I check the screenshots and the log;
  the user checks how it feels.

## Risks

- **Mixamo clips are short loops**, not long motion-capture takes. Matching
  works, but transitions are only as good as the starts, stops and turns in
  the set. More clips can be added without code changes.
- **Tuning** (feature weights, half-lives, the clip set) is the open-ended
  part. The estimate includes two rounds.
- **FBX import quirks**: centimetre units leave a 0.01 scale on the armature
  node, and bone roll differs from Mixamo's. Both are handled in the
  conversion script if they cause trouble.

## Estimate (agent wall-clock)

| Task | Time | Build cycles |
|---|---|---|
| MM0 asset pipeline (after the files arrive) | 30 min | 2 Blender runs, 1 build |
| MM1 clip baking, root motion, mirroring | 45 min | 3 to 4 test runs |
| MM2 features and search | 40 min | 3 to 4 test runs |
| MM3 controller and trajectory | 30 min | 2 to 3 test runs |
| MM4 inertialization | 30 min | 2 to 3 test runs |
| MM5 app and character | 60 min | 5 to 8 demo builds |
| MM6 debug overlay | 30 min | 3 to 4 demo builds |
| MM7 autopilot and tuning | 60 to 90 min | 8 to 12 demo builds and runs |
| MM8 README, credits, EXAMPLES entry | 15 min | 0 |

Total: about 5.5 to 6.5 hours and 30 to 40 build or test cycles. MM1 to MM4
(about 2.5 hours) do not depend on the Mixamo files.

## Out of scope

Engine changes, foot IK, a learned (neural) matcher, terrain, web and mobile
builds, GL 4.1. Files owned by the build-speed thread (`cmd/volery`,
`.v-patches`, `PATCHES.md`) are not touched.
