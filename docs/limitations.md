# Known limitations

Engine limits found while building demos, with the workaround in use. Each row
is a candidate for later engine work; remove a row when the limit is gone.

## Animation and characters

Found 2026-12-08 while planning `demos/motion_matching`
([plan](../tasks/08-12-26-motion-matching-demo-plan.md)).

| # | Limit | Effect | Workaround today | A possible fix |
|---|---|---|---|---|
| A1 | Only glTF/GLB loads; there is no FBX loader. | Mixamo and most motion-capture sets ship FBX. | Convert with Blender (`demos/motion_matching/tools/mixamo_to_glb.py`). | An import step in the content pipeline (`volery` CLI) that runs the conversion. |
| A2 | The animation graph blends whole clips by weight and writes straight to components. There is no pose buffer to read, edit or blend by hand. | No pose post-processing (inertialization, IK, look-at, layering by code) through the engine's player. | Bake clips to arrays and write the joint `Transform`s directly; the `AnimationPlayer` gets no graph. | A pose type and an "evaluate into a pose" step between the graph and the commit. Bevy has none, so this departs from it. |
| A3 | No inertialization. | Switching clips needs a cross-fade (`AnimationTransitions`), which plays two clips at once. | Written in the demo (`inertialize.v`). | An inertializing transition beside the cross-fade, built on A2. |
| A4 | No root motion. | A clip's travel stays in its root or hip joint; nothing moves the entity. | The demo derives a root from the hips and moves the character itself. | Root-motion extraction in the glTF clip loader, and a component that applies the delta. |
| A5 | No inverse kinematics. | Feet slide a little and cannot lock to the ground; no hand or look-at targets. | Accepted in the demo. | Two-bone IK and foot locking, built on A2. |
| A6 | No retargeting. | Every clip must be authored on the character's own skeleton. | Mixamo exports clips on the chosen character. | A humanoid mapping and a retarget step at import. |
| A7 | No follow camera and no character controller. | Each game writes its own. | Small ones in `demos/fps` and `demos/motion_matching`. | A follow or third-person controller in `pkg/camera_controller`. |
| A9 | (Data, not engine.) Mixamo has no plain jog, no idle-to-run start and no sharp running turn; its clips are single strides. | Motion matching has nothing to match between a 1.1 m/s walk and a 4.4 m/s run, or for a sharp turn at a run: the character is pulled along and its feet slide. | Mirrored clips, a heavy trajectory weight, inertialization. | A motion-capture set with long takes (to be found under a licence that allows committing it), or A5. |
| A8 | `AnimationPlugin` is not in `DefaultPlugins`. | Apps add it by hand. | One `add_plugins` line. | Add it to `DefaultPlugins` (already listed in the Phase 10 report). |

## glTF

| # | Limit | Effect | Workaround today | A possible fix |
|---|---|---|---|---|
| G1 | The loader rejects a `KHR_materials_specular` `specularColorFactor` above 1 (`pkg/gltf/material_extensions.v`, `meta_unit`). | A model exported by Blender from an FBX fails to load: Blender writes a factor of 2 for a specular level of 1. Found 2026-12-08 with the Mixamo X Bot. | The conversion script resets the specular level before export. | Accept factors above 1, if the extension allows them (to be checked against the Khronos text and Bevy's loader), or clamp with a warning instead of failing the whole file. |
| G2 | A failed model load only logs an error; an app that waits for the scene waits for ever. | The demo hung with a blank scene until I read the log. | The demo checks `AssetServer.load_state` and exits with an error. | A load-failure message or event apps can react to. |

## Workflow

| # | Limit | Effect | Workaround today | A possible fix |
|---|---|---|---|---|
| W1 | A demo build is slow (the FPS demo's V step was about 84 s on the test Mac). | Tuning by rebuild is slow. | Read tunables from environment variables. | The build-speed work in `cmd/volery` and the compiler patches; hot-reloaded settings files. |
