# Motion matching demo: task list

Plan: [08-12-26-motion-matching-demo-plan.md](08-12-26-motion-matching-demo-plan.md).
Commit messages start with the task id (`MM1: …`). Nothing is committed until the user asks.

## Waiting on the user

- [x] Approve the plan and the "no Mixamo files in the repository" rule.
- [x] Download X Bot and the clip set from mixamo.com (settings and list in the plan) into `demos/motion_matching/assets/mixamo/fbx/`.

## MM0: asset pipeline (needs the files)

- [x] Add `demos/motion_matching/assets/mixamo/` to `.gitignore`.
- [x] `tools/mixamo_to_glb.py`: X Bot FBX + clip FBXs → one `xbot.glb`, actions named after the files.
- [x] Load `xbot.glb`: mesh, skin and clip names are right, scale is 1 unit = 1 m (checked in the demo itself).
- [x] Write the final clip list (the Mixamo names actually used) in the README.

## MM1: clips (`mm/clip.v`)

- [x] Bake a clip to 30 Hz local joint positions and rotations from the glTF animation samplers.
- [x] Derive the root (position, facing) from the hips; store the hips relative to it.
- [x] Mark looping clips; mirror every clip.
- [x] Tests on a synthetic four-joint figure: baking, root extraction, mirroring.

## MM2: database and search (`mm/database.v`)

- [x] Forward kinematics for the feet and hips in root space; velocities by finite difference.
- [x] Build the 27-number feature rows, normalise, apply weights.
- [x] Brute-force search with the continue-playing bonus and excluded clip ends.
- [x] Tests: a query built from frame N finds frame N; clip ends are never returned.

## MM3: controller (`mm/controller.v`)

- [x] Camera-relative desired velocity and facing from keyboard and gamepad.
- [x] Critically damped springs for velocity and facing.
- [x] Predict positions and facings at 20, 40 and 60 frames.
- [x] Tests: spring convergence, prediction equals stepping the simulation.

## MM4: inertialization (`mm/inertialize.v`)

- [x] Per-joint rotation and position offsets with velocities; decay by half-life.
- [x] Root offset.
- [x] Tests: output is continuous across a pose jump and converges to the target.

## MM5: app and character (`main.v`, `character.v`)

- [x] App, plugins, ground plane, sun light with shadows, follow camera.
- [x] Spawn the X Bot scene, map joints to entities, leave its `AnimationPlayer` without a graph.
- [x] Per frame: search on schedule, advance, inertialize, write joint `Transform`s and the root.
- [x] Pull the root towards the simulated position (clamped).
- [x] Message and clean exit when the assets are missing.

## MM6: debug overlay (`debug.v`)

- [x] UI text: clip, frame, time since search, cost, database size, speed.
- [x] Gizmos: predicted trajectory, matched trajectory, simulated position and root.
- [x] F1 overlay, F2 skeleton and foot features.

## MM7: autopilot and tuning (`autopilot.v`)

- [x] `MM_AUTOPILOT=1`: scripted path, screenshots to `build/`, chosen-clip log, mean foot-slide speed.
- [x] Tune weights, half-lives and the search interval (one round on the scripted run; a second waits for the user's impressions).
- [ ] Ask the user to try it; note what they report.

## MM8: documentation

- [x] `demos/motion_matching/README.md`: run, controls, how it works, asset download and conversion steps.
- [x] `assets/CREDITS.md`: Mixamo (Adobe), not redistributed.
- [ ] Mention the demo in the root `README.md` next to `demos/fps` (after the user has tried it).
- [x] `v fmt`, the demo's tests, build the demo.
- [ ] Move this plan and list to `tasks/archive/` when all are ticked.

## Not tested

- [ ] Gamepad input (written, no controller here).

## After the first play test (2026-12-08)

- [x] Standing in strafe while Q/E orbits: twitching and stumbling. Causes and fixes: the prediction took a turning facing to be about to stop (now `Controller.desired_turn`); a clip that had ended could only hand over to the tail of another stop (now to looping clips only, and a one-shot clip does not jump back into itself); Q/E turned per frame, not per second; standing facing is limited to 3 rad/s. Checked with `MM_AUTOPILOT=turn`.
- [ ] The end of a turn on the spot still settles through `Stop Walking` / `Run To Stop` for about a second (gap up to 5 cm; up to 18 cm after a half turn).
