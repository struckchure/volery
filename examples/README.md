# Examples

Volery's examples, grouped like Bevy's `examples/` directory. [EXAMPLES.md](EXAMPLES.md) says how each one is tested, and why not when it isn't. Most are ports of a Bevy example of the same name; the first line of each file says which, and what it does.

## Running an example

Run from the repository root, so `assets/` is found, after the setup in the [main README](../README.md) (V at the pinned commit, `v run tools/deps.vsh`, `v run tools/shaders.vsh`):

```sh
v run examples/hello_world.v
v run examples/ecs/change_detection.v
```

The **Runs as** column below says what to expect:

| Runs as | Meaning |
|---|---|
| prints, exits | Headless: prints to the terminal and exits. |
| window, scripted | Opens a window, plays a short scripted input session, prints what happened, and exits on its own. Set `VOLERY_INTERACTIVE=1` to keep the window open and use real input. |
| window | Opens a window and renders. Render examples capture a frame, check it, and exit; `VOLERY_INTERACTIVE=1` keeps them open. |

```sh
VOLERY_INTERACTIVE=1 v run examples/window/clear_color.v
VOLERY_INTERACTIVE=1 v run examples/input/keyboard_input.v
```

`tools/check.vsh` builds only the examples related to the changes and runs none of them; examples are not test cases ([EXAMPLES.md](EXAMPLES.md)). `VOLERY_CHECK_EXAMPLES=all` builds every example.

### The 2D, 3D, camera, gizmo, glTF and testbed examples

These need the patched compiler, which `v` is under vvm (README, step 2):

```sh
VOLERY_INTERACTIVE=1 v run examples/3d/standard_material.v
```

Their shaders are compiled the first time they are used and cached in `shaders/gen/cache/` ([the run-time shader plan](../tasks/archive/15-11-26-runtime-shader-compilation-plan.md)), so the first run of a render example takes a little longer.

They build under the compiler's 10 GiB limit, except `2d/text2d.v`. [EXAMPLES.md](EXAMPLES.md) has each example's build memory and how it is tested.

### Options

| Variable | Effect |
|---|---|
| `VOLERY_INTERACTIVE=1` | Real input; no scripted session or automatic exit |
| `VOLERY_LOG=<filter>` | Log filter, e.g. `VOLERY_LOG=volery.render=debug` |
| `VOLERY_SINGLE_THREADED=1` | Run systems on one thread |
| `-d volery_gl` (build flag) | GL instead of Metal (macOS) or D3D11 (Windows) |
| `VOLERY_PROBE_NO_VSYNC=1` | Render examples: present without vsync |
| `VOLERY_BENCH_SECS=<n>`, `VOLERY_BENCH_WARMUP=<n>` (default 5) | Window examples: bench mode. No vsync, updates without focus, no script or automatic exit; after the warm-up, counts frames for n seconds, prints `VOLERY_BENCH fps=… frames=… secs=… wait_secs=… frame_ms=… work_ms=…` to stderr (`wait_secs`: time blocked on the display; `work_ms` excludes it) and exits with status 0. `v run tools/bench.vsh examples` runs it over many examples |
| `VOLERY_PROBE_MSAA=off\|4`, `VOLERY_PROBE_HDR=1` | Render examples: the target's MSAA and HDR |
| `VOLERY_SHADOW_KIND=0\|1\|2` | `3d/shadow_biases`: directional, point or spot light |
| `VOLERY_SHADOW_FILTER=0\|1`, `VOLERY_SHADOW_CASCADES=1..4`, `VOLERY_SHADOW_CONTROL=no_caster\|no_receiver\|mask` | `3d/shadow_biases`: filter, cascades, participation case |
| `VOLERY_SKYBOX_FOG=1`, `VOLERY_SKYBOX_BLEND=1`, `VOLERY_ENV_LATE=1` | `3d/skybox`: fog, alpha blending over the sky, late environment plugin |
| `VOLERY_PREPASS=both\|depth\|normal\|none`, `VOLERY_PREPASS_DEBUG=normal\|depth` | `3d/skybox`: prepass, and capturing its raw output |
| `VOLERY_BLOOM=1`, `VOLERY_FXAA=1` | `3d/tonemapping`: add bloom and FXAA comparisons |
| `VOLERY_GIZMOS_3D=1` | `gizmos/instanced_gizmos`: 3D camera |
| `VOLERY_GLTF_FIXTURE=Triangle\|SimpleTexture` | `gltf/load_gltf`: which Khronos sample to load |
| `VOLERY_TESTBED_SCENE=<Scene>` | `testbed/3d`: start at (and in a bounded run, check only) that scene, e.g. `WhiteFurnaces` |
| `VOLERY_MATERIAL_FEATURE`, `VOLERY_PHYSICAL_CASE` | `3d/material_features`, `3d/physical_material`: which case to run |

## Screenshot tests

`ci/` holds Bevy-style CI configs (`ci/<example>.ron`: fixed frame time, when to take screenshots and exit) and the approved Metal references in `ci/reference/`. `v run tools/screenshots.vsh` builds those examples, runs them and compares the screenshots; see the [main README](../README.md#screenshot-tests). `ci/pending/` holds configs whose reference images haven't been reviewed yet, so the gate skips them.

## All examples

### Top level

| Example | What it does | Runs as |
|---|---|---|
| [`hello_world.v`](hello_world.v) | One Startup system that logs "Hello, World!". | prints, exits |

### `2d/`

| Example | What it does | Runs as |
|---|---|---|
| [`2d_shapes.v`](2d/2d_shapes.v) | Bevy's 2D primitive shapes gallery, drawn in the three 2D alpha phases, with each shape's pixels checked. | window |
| [`2d_viewport_to_world.v`](2d/2d_viewport_to_world.v) | Bevy's 2d/2d_viewport_to_world (controls printed to stdout instead of UI text): circles follow the cursor through `viewport_to_world_2d` and back through `world_to_viewport`, with arrow keys moving the camera, comma/period zooming and WASD/IJKL moving and resizing the viewport; checks the round trip, the world position and in two captures the circles, the origin rectangle and the viewport edges. | window |
| [`bloom_2d.v`](2d/bloom_2d.v) | Bevy's 2d/bloom_2d (a generated disc for the bird logo; settings printed to the terminal instead of on-screen text): a bright sprite, circle and hexagon with HDR bloom on a `Camera2d`; keys change every `Bloom` setting and the tonemapping. Checks that each shape's colour glows onto the black background only with bloom. | window |
| [`cpu_draw.v`](2d/cpu_draw.v) | Bevy's 2d/cpu_draw (V's seeded `rand` instead of ChaCha8, so the colours differ): pixels drawn into an image from the CPU with `Image.set_color_at`, one per fixed step along a spiral on a beige disc that fades out; checks the image bytes along the spiral, the untouched pixels and the two captures. | window |
| [`color_material.v`](2d/color_material.v) | 2D meshes with plain-colour `ColorMaterial`s (no texture); the captured colours and alpha are checked against computed values. | window |
| [`extended_material_2d.v`](2d/extended_material_2d.v) | A red `ColorMaterial` quad extended (`ExtendedMaterial2d`) by a shader that reuses ColorMaterial's steps and paints black stripes; checks the stripes. Volery example: Bevy has none. | window, self-check |
| [`move_sprite.v`](2d/move_sprite.v) | Bevy's 2d/move_sprite: a sprite moving left and right, turning at x = ±200; checks the turns and where two captures show it. | window |
| [`pixel_grid_snap.v`](2d/pixel_grid_snap.v) | Bevy's 2d/pixel_grid_snap (generated sprites stand in for Bevy's): a 2D camera draws a rotating sprite and capsule into a 160x90 image, shown scaled 8x next to a full-resolution sprite; checks the canvas content is whole 8x8 blocks and the other sprite is not. | window |
| [`mesh2d.v`](2d/mesh2d.v) | 2D meshes drawn with two variants of one `Material2d`; every checker cell's colour is checked from its UVs. | window |
| [`mesh2d_arcs.v`](2d/mesh2d_arcs.v) | Bevy's 2d/mesh2d_arcs (Volery's test image stands in for Bevy's icon): circular sectors and segments from 1/8 to a whole turn with mask UVs, and each shape's AABB and bounding circle drawn with gizmos; checks the turn each sector covers, the whole-turn disc and the bounds. | window |
| [`mesh2d_alpha_mode.v`](2d/mesh2d_alpha_mode.v) | Bevy's 2d/mesh2d_alpha_mode (a generated white disc on transparent black stands in for Bevy's icon): textured quads with opaque, masked and blended `ColorMaterial`s at different depths; checks black outside the disc for opaque, the cut-out for mask, the blends and the z order. | window |
| [`mesh2d_repeated_texture.v`](2d/mesh2d_repeated_texture.v) | Bevy's 2d/mesh2d_repeated_texture (a generated border panel stands in for Bevy's image; no labels): one image on three rectangles, once, scaled 2x3 by `uv_transform` with a repeat sampler, and scaled with the default clamping sampler; checks the copies, seams and clamped edges. | window |
| [`mesh2d_vertex_color_texture.v`](2d/mesh2d_vertex_color_texture.v) | Bevy's 2d/mesh2d_vertex_color_texture (Volery's test image stands in for Bevy's banner): a quad with red, green, blue and white vertex colours, plain and textured; checks the corners and that the textured quad is texture times vertex colour at every texture cell. | window |
| [`sprite.v`](2d/sprite.v) | Bevy's 2d/sprite: one sprite made from an image (Volery's test image stands in for Bevy's logo); checks the captured image pixels and the background around it. | window |
| [`sprite_animation.v`](2d/sprite_animation.v) | Bevy's 2d/sprite_animation: two sprites that play a six-frame atlas animation once per arrow-key press, at 10 and 20 frames per second (generated sheet); checks the steps, their timing and a capture. | window |
| [`sprite_flipping.v`](2d/sprite_flipping.v) | Bevy's 2d/sprite_flipping: one sprite with `flip_x` (Volery's test image stands in for Bevy's logo); checks that the capture is mirrored left to right. | window |
| [`sprite_scale.v`](2d/sprite_scale.v) | Bevy's 2d/sprite_scale: the six fill and fit scaling modes on whole images and on animated atlas frames, with `Text2d` labels (generated textures); checks the texture part each sprite shows and the empty space fitted textures leave. | window |
| [`sprite_slice.v`](2d/sprite_slice.v) | Bevy's 2d/sprite_slice: 9-slice scaling and tiling on two textures, six sprites each, with `Text2d` labels (generated textures); checks where corners, sides and centre are and how often they repeat. | window |
| [`sprite_tile.v`](2d/sprite_tile.v) | Bevy's 2d/sprite_tile (Volery's test image stands in for Bevy's icon): one sprite whose image is tiled every 128 px while its size grows and shrinks between 128 and 512 px; checks the capture repeats every tile inside the sprite and nothing drew outside. | window |
| [`transparency_2d.v`](2d/transparency_2d.v) | Bevy's 2d/transparency_2d: three overlapping sprites of one image, opaque, blue at 70% and green at 30% (Volery's test image stands in for Bevy's icon); checks the blended pixels where one, two and three sprites overlap. | window |
| [`rotation.v`](2d/rotation.v) | Bevy's 2d/rotation: a ship steered with the arrow keys in `FixedUpdate`, two enemies that snap to face it and two that turn towards it at a limited speed (generated arrowhead images); checks the ship's path, the enemies' turning and a capture. | window |
| [`rotate_to_cursor.v`](2d/rotate_to_cursor.v) | Bevy's 2d/rotate_to_cursor: a sprite that turns to face the mouse cursor, through `viewport_to_world_2d` (generated arrowhead image); checks its heading and the captures for three cursor positions. | window |
| [`sprite_sheet.v`](2d/sprite_sheet.v) | Bevy's 2d/sprite_sheet: an animated sprite stepping through atlas frames 1–6 every 0.1 s; checks the frame order and the captured frames. | window |
| [`sprites.v`](2d/sprites.v) | Sprite features in one scene: texture atlas, flips, 9-slicing, tiling, instancing and wireframe. Writes build/phase6-sprites.png. | window |
| [`texture_atlas.v`](2d/texture_atlas.v) | Bevy's 2d/texture_atlas (generated sprites in assets/textures/sprite_parts instead of the RPG pack; labels printed): `load_folder` loads a folder of sprites, and four atlases are built from it with and without padding and with linear and nearest sampling; checks the layouts, the vendor sprite drawn from each atlas, and that only the unpadded linear one bleeds its neighbour's colour. | window |
| [`tilemap_chunk.v`](2d/tilemap_chunk.v) | Bevy's 2d/tilemap_chunk on Volery's sparse `TilemapChunk` (batched sprites, not Bevy's array-texture mesh): a 64x64 chunk whose tiles change at random every 0.1 s, with two players over it; checks every tile and both players in two captures. | window |
| [`tilemap_chunk_orientation.v`](2d/tilemap_chunk_orientation.v) | Bevy's 2d/tilemap_chunk_orientation: an 8×8 tilemap chunk showing the eight tile orientations (rotations and mirrors) on two tiles, with tints, alpha and an empty row (a generated arrow tileset); checks every tile's pixels against its orientation. | window |
| [`wireframe_2d.v`](2d/wireframe_2d.v) | Bevy's 2d/wireframe_2d (keys 1–3 instead of the radio buttons): a triangle that never has a wireframe, a rectangle that follows the global setting and a circle that always has one in its own colour; checks the wireframe colours on each shape as the keys toggle the global wireframe, the global colour and the circle colour. | window |

### `3d/`

| Example | What it does | Runs as |
|---|---|---|
| [`solari.v`](3d/solari.v) | Bevy's 3d/solari with `--pathtracer`: the many-lights scene (8000 cubes, 441 emissive spheres, a checkered plane) pathtraced with hardware ray queries, accumulating over frames. Metal only (Phase 14); realtime Solari and the glTF scene are not ported. Bounded run checks that the lights light the scene. | window |
| [`3d_scene.v`](3d/3d_scene.v) | Bevy's 3d/3d_scene: a cube on a circular base lit by a shadow-casting point light; checks the cube, the lit base and the shadow. | window |
| [`3d_shapes.v`](3d/3d_shapes.v) | Bevy's 3d/3d_shapes: the 3D primitive meshes with a UV-debug texture and shadows; checks every shape drew textured. | window |
| [`3d_viewport_to_world.v`](3d/3d_viewport_to_world.v) | Bevy's 3d/3d_viewport_to_world: the cursor becomes a ray through `viewport_to_world` and a white circle is drawn where it meets the ground plane; checks two ground points project back to the cursor with the circle around it, and that a cursor in the sky gives no point. | window |
| [`animated_material.v`](3d/animated_material.v) | Bevy's 3d/animated_material (a generated neutral environment instead of the Pisa maps): nine cubes with HSL base colours a golden angle apart, every hue turned 100 degrees a second; checks each material turned by 50 degrees over 30 steps and each cube's top shows its hue in both captures. | window |
| [`anisotropy.v`](3d/anisotropy.v) | Bevy's 3d/anisotropy sphere scene, simplified (a generated anisotropy map on a second sphere instead of the barn lamp; no animation or toggles): checks anisotropy stretches the highlight and the map changes the mapped sphere. | window |
| [`anti_aliasing.v`](3d/anti_aliasing.v) | Bevy's 3d/anti_aliasing, simplified (stand-in shapes for the FlightHelmet, no environment map, menu on stdout): keys switch between no AA, MSAA, FXAA, SMAA presets and TAA, 0 toggles sharpening (CAS), O orthographic; checks each method softens the edges and leaves the rest, that TAA does not ghost behind a sliding cube and that CAS sharpens again. | window |
| [`atmospheric_fog.v`](3d/atmospheric_fog.v) | Bevy's 3d/atmospheric_fog, simplified (a generated height field for the Mountains model; no help text): `DistanceFog` with the atmospheric falloff from a visibility distance and extinction and inscattering colours, and a directional light colour; Space and S toggle them. Checks that the fog tints the sky and the distance, spares the near ground and glows towards the sun. | window |
| [`atmosphere.v`](3d/atmosphere.v) | Bevy's 3d/atmosphere, simplified (a stand-in terrain; no water, fog, SSR, TAA, Mars preset or keys): Earth's atmosphere at a low and a high sun and with the raymarched method, lighting a sphere through `AtmosphereEnvironmentMapLight`; checks a blue sky overhead, a reddened horizon toward a low sun, that both methods agree and that the sky lights the sphere (off on GL 4.1: no compute). | window |
| [`blend_modes.v`](3d/blend_modes.v) | Bevy's 3d/blend_modes (UV spheres; ASCII labels in the default font): opaque, blend, premultiplied, add and multiply spheres over a chessboard, with the alpha, unlit, HDR, colour and camera keys and labels that follow the spheres; a script checks each mode at alpha 0 and 0.5 and with HDR off. | window, scripted |
| [`bloom_3d.v`](3d/bloom_3d.v) | Bevy's 3d/bloom_3d (settings printed to the terminal instead of on-screen text): emissive spheres with HDR bloom; keys change every `Bloom` setting. Checks the natural, old-school (additive), screen-blur and anamorphic settings against the scene without bloom. | window |
| [`camera_sub_view.v`](3d/camera_sub_view.v) | Bevy's 3d/camera_sub_view: eight cameras on one scene, a perspective and an orthographic main view and three `SubCameraView`s of each (a stretched half, a magnified moving part, the top half). Checks each sub view's pixels against the part of its main view it should show. | window |
| [`clearcoat.v`](3d/clearcoat.v) | Bevy's 3d/clearcoat, simplified (generated normal maps, a dimpled sphere for the golf ball, a generated environment; no animation or UI): car paint, a coated bubble, a golf ball and scratched gold; checks the coat adds a highlight and the scratched coat spreads it. | window |
| [`clustered_decal_maps.v`](3d/clustered_decal_maps.v) | Bevy's 3d/clustered_decal_maps, simplified (generated logo, normal, metallic-roughness and emissive maps and plane normal map; six seeded decals at once, no animation, gizmos or radio buttons): clustered decals on a crimson plane under an HDR camera; checks the base colour, the normal and metallic-roughness maps and the emissive map each change the decals, and that GL 4.1 (decals off) leaves the plane unchanged. | window |
| [`clustered_decals.v`](3d/clustered_decals.v) | Bevy's 3d/clustered_decals, simplified (a generated ring for the icon; no gizmos, drag or number-input UI; the cube turns only interactively): two clustered decals on a silver cube whose material extension (`assets/shaders/custom_clustered_decal.glsl`) tints them by tag; checks decal A shows red and decal B blue, and that GL 4.1 (decals off) leaves the cube unchanged. | window |
| [`decal.v`](3d/decal.v) | Bevy's 3d/decal, simplified (a generated checker, xorshift-placed cubes, no free camera): opaque blue, blended green and additive red forward decals over a floor of turned cubes, with a depth prepass; checks each decal tints its corner and an uncovered corner stays the same. | window |
| [`deferred_rendering.v`](3d/deferred_rendering.v) | Bevy's 3d/deferred_rendering, simplified (no helmet, parallax, fog or key switches): spheres and a cube rendered deferred; checks the deferred capture against a forward one, and the render debug overlay's G-buffer normals (F1 cycles the overlay modes, F2 its opacity). | window |
| [`environment_layers.v`](3d/environment_layers.v) | A skybox and metallic receivers lit by an environment map at low and high roughness; checks the skybox face centres. An optional argument copies the capture there. | window |
| [`fog.v`](3d/fog.v) | Bevy's 3d/fog (settings printed instead of UI text): a camera orbiting a stone pyramid in `DistanceFog`; 1/2/3 pick linear, exponential or exponential-squared falloff, A/S/Z/X move the start and end or change the density, and -/=, [/], ;/' and ./slash change the fog colour. Checks the settings each key gives, the fully fogged sky in the fog's colour, the pillars in front of the fog's end and that the falloff changes the picture. | window |
| [`fog_volumes.v`](3d/fog_volumes.v) | Bevy's 3d/fog_volumes, simplified (a generated bunny-like density instead of the bunny volume; no orbit): a `FogVolume` with a 3D density texture lit by a `VolumetricLight`; checks the fog lights the shape inside its cube and nothing outside it (off on GL 4.1 with MSAA). | window |
| [`generate_custom_mesh.v`](3d/generate_custom_mesh.v) | Bevy's 3d/generate_custom_mesh (controls printed instead of UI text): a cube built from 24 vertices with custom UVs into a four-band texture; Space shifts the UVs to the other half, X/Y/Z rotate, R resets. Checks the face colours before and after Space, the rotation from holding X and that R restores the view. | window |
| [`irradiance_volumes.v`](3d/irradiance_volumes.v) | Bevy's 3d/irradiance_volumes, simplified (generated ambient-cube voxels; no fox, voxel view or controls): checks the volume colours the sphere by direction (off on GL 4.1, Bevy's WebGL2 rule). | window |
| [`light_probe_blending.v`](3d/light_probe_blending.v) | Bevy's 3d/light_probe_blending, simplified (a row of mirror spheres instead of a moving one; generated room maps): checks reflections blend from one room's probe to the other's across their falloff. | window |
| [`light_textures.v`](3d/light_textures.v) | Bevy's 3d/light_textures, simplified (generated masks, no faces model or editing UI): directional, spot and point light masks in a room; checks each mask lands where its light projects it. | window |
| [`lighting.v`](3d/lighting.v) | After Bevy's 3d/lighting: a red point light, a green spot light and a white directional light with shadows on one floor; checks where each lands. | window |
| [`lines.v`](3d/lines.v) | Bevy's 3d/lines: a custom `LineMaterial` (assets/shaders/line_material.glsl) on a green line-list mesh and a blue line-strip mesh whose indices hold a primitive restart; checks each line's colour at its midpoint and the gap the restart leaves. | window |
| [`material_features.v`](3d/material_features.v) | `StandardMaterial` features (selected with VOLERY_MATERIAL_FEATURE) on real images and meshes. | window |
| [`material_reload.v`](3d/material_reload.v) | Replaces a material's image and sampler at run time and checks that the material and image keep their identity. | window |
| [`mesh_ray_cast.v`](3d/mesh_ray_cast.v) | Bevy's 3d/mesh_ray_cast: a laser bounced 64 times inside a box of planes with `picking.mesh_ray_cast`, drawn with gizmos under bloom, plus one from the cursor; checks every bounce is on a face, the drawn path, its glow and that it moves. | window |
| [`mirror.v`](3d/mirror.v) | Bevy's 3d/mirror (a generated skinned strip for the fox; keys 1 and 2 instead of radio buttons): a second camera with `invert_culling` and an oblique near plane renders the reflected world into an image, which a `StandardMaterial` extension (assets/shaders/screen_space_texture_material.glsl) shows on the mirror at screen positions; drags move the model and orbit the camera. Checks the mirror camera is the reflected main camera and the model and its reflection in three captures. | window |
| [`mixed_lighting.v`](3d/mixed_lighting.v) | Bevy's 3d/mixed_lighting, simplified (a generated lightmap and volume; one mode): checks the lightmapped floor keeps its baked light while the irradiance volume lights the dynamic sphere. | window |
| [`order_independent_transparency.v`](3d/order_independent_transparency.v) | Bevy's 3d/order_independent_transparency, simplified (three balls, stacked quads with and without OIT, opaque occlusion test; no UI, drag, auto-instancing or custom-material scenes) plus a check scene: crossing unlit quads must blend in depth order per pixel with OIT, hidden by an opaque strip in front; with MSAA the camera logs one error and draws sorted (OIT off on GL 4.1, Bevy's WebGL2 rule). | window |
| [`orthographic.v`](3d/orthographic.v) | Bevy's 3d/orthographic: four cubes on a plane through an orthographic camera showing 6 world units of height; checks the view's scale, that distance does not shrink a cube, and the plane's and cubes' pixels. | window |
| [`parallax_mapping.v`](3d/parallax_mapping.v) | Bevy's 3d/parallax_mapping, simplified (generated brick maps; no spin, camera moves or controls): checks relief and occlusion mapping shift the cube's faces alike against no depth map. | window |
| [`parenting.v`](3d/parenting.v) | Bevy's 3d/parenting: a cube turning about its x axis with a child cube carried round it; checks the parent turned, the child's `GlobalTransform` is the parent's transform applied to its own, and both cubes are drawn there. | window |
| [`pbr.v`](3d/pbr.v) | Bevy's 3d/pbr (a generated environment instead of the Pisa maps; axis labels printed): a grid of spheres with roughness rising left to right and metallic bottom to top, plus an unlit sphere, under a directional light through an orthographic camera; checks every sphere drew, the unlit base colour, sharp against spread highlights and white plastic against gold metal highlights. | window |
| [`pccm.v`](3d/pccm.v) | Bevy's 3d/pccm, simplified (six unlit checkered walls and a matching generated probe map instead of Blender bakes; no camera control or buttons): checks parallax correction moves the reflection on the mirror box and leaves the room unchanged. | window |
| [`pcss.v`](3d/pcss.v) | Bevy's 3d/pcss, simplified (a stand-in tree, no skybox, TAA or buttons): directional, point and spot lights with soft shadows on and off; checks every shadow changes and the directional penumbra widens. | window |
| [`physical_material.v`](3d/physical_material.v) | One cuboid face shaded by `StandardMaterial`, compared pixel by pixel with a CPU BRDF. VOLERY_PHYSICAL_CASE picks the case; run one per process. | window |
| [`rect_light.v`](3d/rect_light.v) | Bevy's 3d/rect_light: a sphere on a metal floor lit by a red and a blue `RectLight` (LTC area lights) with their gizmos; checks where each light lands and that the blue light's back stays dark. | window |
| [`reflection_probes.v`](3d/reflection_probes.v) | Bevy's 3d/reflection_probes, simplified (generated room and sky maps instead of the Cubes glTF; no generated-map mode, rotation or text): checks a metallic sphere reflects the probe's room with the probe and the sky without it. | window |
| [`render_to_texture.v`](3d/render_to_texture.v) | Renders a scene into a texture and checks the render target's lifetime. | window |
| [`render_window_reopen.v`](3d/render_window_reopen.v) | Closes and reopens the window while keeping the same App, and checks that rendering carries on. | window |
| [`rotate_environment_map.v`](3d/rotate_environment_map.v) | Bevy's 3d/rotate_environment_map, simplified (a generated map, two fixed rotations): checks the skybox and the sphere's reflections turn together. | window |
| [`scrolling_fog.v`](3d/scrolling_fog.v) | Bevy's 3d/scrolling_fog, simplified (generated tileable noise, a 2048 shadow map): repeating noise fog scrolled by `density_texture_offset`, with TAA, bloom and jitter; checks the fog brightens the view and moves. | window |
| [`shadow_biases.v`](3d/shadow_biases.v) | An occluder shadowing a receiver, read back and checked. VOLERY_SHADOW_KIND, _FILTER, _CASCADES and _CONTROL pick the light and case (examples/README.md). | window |
| [`shadow_caster_receiver.v`](3d/shadow_caster_receiver.v) | Bevy's 3d/shadow_caster_receiver: a red sphere that casts, a blue one with `NotShadowCaster`, a green plane with `NotShadowCaster` and `NotShadowReceiver`; C, R and L toggle casters, receivers and the light. Checks where each shadow falls under both lights, after C and after R. | window |
| [`specular_tint.v`](3d/specular_tint.v) | Bevy's 3d/specular_tint, simplified (a generated noise map and environment; a hue per capture, no rotation or UI): checks a red and a blue tint colour the reflections and the tint map varies them. | window |
| [`spotlight.v`](3d/spotlight.v) | Bevy's 3d/spotlight (V's `rand` places the cubes): sixteen swaying, shadow-casting spot lights over forty cubes, with the movement and camera keys; checks the lit floor, the cubes' shadows, the light markers and the dark floor once the cones close. | window |
| [`spherical_area_lights.v`](3d/spherical_area_lights.v) | Bevy's 3d/spherical_area_lights: six blue point lights of growing radius over a glossy floor, each drawn as an unlit sphere of its size; checks each light's reflection in the floor is there and gets wider with the radius. | window |
| [`split_screen.v`](3d/split_screen.v) | Bevy's 3d/split_screen: four cameras, each in a quarter of the window following its size; checks each quarter's clear colour and scene. | window |
| [`skybox.v`](3d/skybox.v) | A skybox with environment lighting, plus optional fog, prepass and blending checks (VOLERY_SKYBOX_FOG, VOLERY_PREPASS, VOLERY_PREPASS_DEBUG, VOLERY_ENV_LATE, VOLERY_SKYBOX_BLEND; examples/README.md). | window |
| [`standard_material.v`](3d/standard_material.v) | One mesh switches material phase (opaque, mask, blend) without being respawned; centre pixels are checked against computed colours. | window |
| [`transparency_3d.v`](3d/transparency_3d.v) | Bevy's 3d/transparency_3d: every material's alpha fades between 0 and 1 under mask, blend, alpha-to-coverage and opaque modes; captures three alphas and checks which objects show in each. | window |
| [`texture.v`](3d/texture.v) | Bevy's 3d/texture: three alpha-blended unlit quads with one texture, plain and modulated by half-transparent red and blue base colours (a generated image stands in for Bevy's logo); checks each quad's texels and that transparent ones show through. | window |
| [`transmission.v`](3d/transmission.v) | Bevy's 3d/transmission, simplified (no controls, TAA or flicker; a generated environment map): glass spheres refract the scene through `ScreenSpaceTransmission`, a candle and paper transmit light diffusely; checks the glass shows the scene only with transmission, nothing else changes, and diffuse transmission changes the candle and paper. | window |
| [`tonemapping.v`](3d/tonemapping.v) | HDR colours through all ten tonemapping methods, with MSAA off and 4x. VOLERY_BLOOM=1 and VOLERY_FXAA=1 add bloom and FXAA comparisons. | window |
| [`two_passes.v`](3d/two_passes.v) | Bevy's 3d/two_passes: a second camera with `order: 1` and no clear draws the scene again from the other side on top of the first; checks both views' cubes are in the capture and the second pass covers the first. | window |
| [`vertex_colors.v`](3d/vertex_colors.v) | Bevy's 3d/vertex_colors: a cube whose vertices are coloured by their positions under a white material; checks the tint of each visible face and the gradient across the front face. | window |
| [`visibility_range.v`](3d/visibility_range.v) | Bevy's 3d/visibility_range, simplified (generated high- and low-poly spheres coloured by level instead of the FlightHelmet models, no environment map or on-screen text; the menu on stdout): `VisibilityRange` swaps the models by camera distance with a dithered crossfade; checks the high-poly model at 2 units, an even crossfade at 3.5, the low-poly model at 6, nothing at 10, mode 2, and the prepass. | window |
| [`volumetric_fog.v`](3d/volumetric_fog.v) | Bevy's 3d/volumetric_fog, simplified (a stand-in room with roof slats, no skybox, lights fixed, no keys): a sun, a red point light and a spot light scatter in a fog volume; checks each light's scattering and the slats' light shafts (off on GL 4.1 with MSAA). | window |
| [`wireframe.v`](3d/wireframe.v) | 3D meshes drawn as wireframes. The captured images are for inspection; nothing is compared. | window |

### `animation/`

| Example | What it does | Runs as |
|---|---|---|
| [`animated_mesh.v`](animation/animated_mesh.v) | Bevy's animation/animated_mesh on a generated skinned glTF strip (Fox.glb is not in the repo). | window |
| [`animated_transform.v`](animation/animated_transform.v) | Bevy's animation/animated_transform: a clip built in code animates translation, rotation and scale. | window |
| [`animation_events.v`](animation/animation_events.v) | Bevy's animation/animation_events: events in a clip trigger observers (no bloom). | window |
| [`animation_graph.v`](animation/animation_graph.v) | Bevy's animation/animation_graph: blend weights set with keys 1–3 and the arrows. | window, interactive |
| [`custom_skinned_mesh.v`](animation/custom_skinned_mesh.v) | Bevy's animation/custom_skinned_mesh: a mesh skinned in code (no checker texture or gizmos). | window |
| [`eased_motion.v`](animation/eased_motion.v) | Bevy's animation/eased_motion: an easing curve drives a clip. | window |
| [`morph_targets.v`](animation/morph_targets.v) | Bevy's animation/morph_targets on a generated two-target grid; logs the target names. | window, screenshot (pending review) |

### `app/`

| Example | What it does | Runs as |
|---|---|---|
| [`drag_and_drop.v`](app/drag_and_drop.v) | Prints files dragged onto the window. | window, scripted |
| [`log_layers.v`](app/log_layers.v) | `LogPlugin`'s `custom_layer` adds a sink that prints every record; `fmt_layer` replaces stderr output with a layout without timestamps. | prints, exits |
| [`headless.v`](app/headless.v) | `ScheduleRunnerPlugin` runs an app without a window, once or in a loop. | prints, exits |
| [`plugin.v`](app/plugin.v) | A custom plugin with configuration that logs a message every `wait_duration`. | prints, exits |
| [`plugin_group.v`](app/plugin_group.v) | A custom plugin group adds its plugins together. | prints, exits |
| [`settings.v`](app/settings.v) | A counter kept in a settings group, saved with a deferred save, printed instead of drawn. The file goes to a temporary directory. | prints, exits |
| [`skeleton.v`](app/skeleton.v) | Checks the repository layout: `volery.pkg.*` modules resolve inside the repo, and so do vlib modules whose names Volery also uses. | prints |

### `asset/`

| Example | What it does | Runs as |
|---|---|---|
| [`compressed_image_saver.v`](asset/compressed_image_saver.v) | Bevy's GroundSand005 textures downloaded with their `.meta` files and processed by `CompressedImageSaver` (BC7/BC5/BC4 with mipmaps in KTX2 + zstd) onto a parallax-mapped sphere; needs `v run tools/deps.vsh --texcomp` and `-d volery_compressed_image_saver`. Pending screenshot recipe (run once to process first). | window |
| [`asset_saving.v`](asset/asset_saving.v) | Draw on a 100×100 image with the mouse and a palette; F5 saves it with `ImageSaver` (to `volery_saved_assets/` in the temporary directory) and the next run loads it back. Pending screenshot recipe. | window |
| [`asset_settings.v`](asset/asset_settings.v) | One pixel-art image three times: default (linear) sampler, nearest from its `.meta` file, nearest from `load_with_settings`. Pending screenshot recipe. | window |
| [`custom_asset_reader.v`](asset/custom_asset_reader.v) | The default asset source replaced by a reader that logs each read before the file reader. Pending screenshot recipe. | window |
| [`extra_source.v`](asset/extra_source.v) | An `example_files` source (`assets/textures`) next to the default one, loaded as `example_files://volery_test.png`. Pending screenshot recipe. | window |
| [`custom_asset.v`](asset/custom_asset.v) | Bevy's `examples/asset/custom_asset.rs`, adapted to run headless: a RON-based custom asset with a custom loader. | prints, exits |
| [`web_asset.v`](asset/web_asset.v) | Bevy's bird loaded from a URL through the `https` source; run with `v -d volery_https run examples/asset/web_asset.v` (add `-d volery_web_asset_cache` to cache it). Pending screenshot recipe (needs the network). | window |
| [`processing/asset_processing.v`](asset/processing/asset_processing.v) | Bevy's asset processing example, headless: a custom loader, transformer and saver make the `LoadTransformAndSave` processor for `.cool.ron` files, which are processed to plain text in `volery_imported_assets/` under the temporary directory and loaded as text; `--watch` reprocesses edits. | prints, exits |
| [`hot_asset_reloading.v`](asset/hot_asset_reloading.v) | Loads a text asset with the file watcher on, edits the file and prints the reloaded text. | prints |

### `audio/`

| Example | What it does | Runs as |
|---|---|---|
| [`audio_control.v`](audio/audio_control.v) | Bevy's audio/audio_control: volume, speed, pause and mute on a playing sink, with scripted keys; offline render by default (`VOLERY_AUDIO_DEVICE=1` plays). | prints, exits |
| [`pitch.v`](audio/pitch.v) | Bevy's audio/pitch: sine tones from `Pitch`, offline render by default. | prints, exits |
| [`spatial_audio_3d.v`](audio/spatial_audio_3d.v) | Bevy's audio/spatial_audio_3d without its 3D scene: an emitter circling a two-ear listener; prints positions and per-ear RMS. | prints, exits |
| [`audio.v`](audio/audio.v) | Bevy's `examples/audio/audio.rs`, adapted: plays the generated tone `assets/fixtures/audio/sine440.ogg` once through `AudioPlayer`. By default it renders offline through the production mixer (no device) and prints the clip's frames, peak and RMS; `VOLERY_AUDIO_DEVICE=1` plays it on the default playback device and exits when it has finished (exit 1 without a device). | prints, exits |

```sh
VOLERY_AUDIO_DEVICE=1 v run examples/audio/audio.v
```

### `async_tasks/`

| Example | What it does | Runs as |
|---|---|---|
| [`async_compute.v`](async_tasks/async_compute.v) | Long work runs on the async-compute pool as `Task[T]`s, polled each frame; finished results spawn entities. | prints, exits |

### `camera/`

| Example | What it does | Runs as |
|---|---|---|
| [`free_camera_controller.v`](camera/free_camera_controller.v) | A fly camera (WASD moves, E/Q up and down, Shift runs, right mouse or M grabs the cursor, Esc releases it). | window |
| [`pan_orbit_camera_cad.v`](camera/pan_orbit_camera_cad.v) | A CAD-style camera (right mouse orbits, middle mouse or Shift+right pans, the wheel zooms; numpad 1/3/7 snap views, 5 toggles projection). | window |

### `dev_tools/`

| Example | What it does | Runs as |
|---|---|---|
| [`schedule_data.v`](dev_tools/schedule_data.v) | Writes every schedule's systems, sets, edges, accesses and ambiguities to `app_data.ron` in the temporary directory, after one headless frame. | prints, exits |
| [`fps_overlay.v`](dev_tools/fps_overlay.v) | The FPS overlay with its frame time graph; keys 1–5 change its colour, size, text and graph. Screenshot recipe pending review in `examples/ci/pending/fps_overlay.ron`. | window |

### `diagnostics/`

| Example | What it does | Runs as |
|---|---|---|
| [`custom_diagnostic.v`](diagnostics/custom_diagnostic.v) | A diagnostic registered with `register_diagnostic` and measured through the `Diagnostics` param, logged every second. | prints, exits |
| [`enabling_disabling_diagnostic.v`](diagnostics/enabling_disabling_diagnostic.v) | Every diagnostic toggled every 10 s; disabled ones are neither measured nor logged. Fixed 1/60 s frames, a 5 s log interval and 25 s of run time. | prints, exits |
| [`log_diagnostics.v`](diagnostics/log_diagnostics.v) | Frame-time and entity-count diagnostics logged every second of (fixed 1/60 s) real time. | prints, exits |

### `ecs/`

| Example | What it does | Runs as |
|---|---|---|
| [`hotpatching_systems.v`](ecs/hotpatching_systems.v) | Bevy's hotpatching_systems: a system, an observer and a thread's function changed while the app runs (`@[live]`); run with `v -live -d volery_hot_reload run examples/ecs/hotpatching_systems.v`, which also reloads assets and shaders. Each edit rebuilds the program as a shared library (minutes). | window |
| [`change_detection.v`](ecs/change_detection.v) | Systems change a component and a resource at random, and another system reports what changed. | prints, exits |
| [`component_hooks.v`](ecs/component_hooks.v) | `MyComponent` keeps an index of entities by key through its hooks. | prints, exits |
| [`delayed_commands.v`](ecs/delayed_commands.v) | Commands queued with a delay run once virtual time has passed it. | prints, exits |
| [`ecs_guide.v`](ecs/ecs_guide.v) | A tour of the ECS through a small game in which players score points at random. | prints, exits |
| [`entity_disabling.v`](ecs/entity_disabling.v) | Disabled entities disappear from queries unless they `Allow[Disabled]`. | prints, exits |
| [`error_handling.v`](ecs/error_handling.v) | Systems, run conditions and commands return errors, and a `FallbackErrorHandler` that warns replaces the default panic. | prints, exits |
| [`fallible_params.v`](ecs/fallible_params.v) | `Single` and `Populated` skip a system (no error) when nothing matches. | prints, exits |
| [`fixed_timestep.v`](ecs/fixed_timestep.v) | Bevy's `examples/ecs/fixed_timestep.rs`, adapted to a fixed 1/60 s frame time so FixedUpdate's cadence (64 Hz) is visible. | prints, exits |
| [`hierarchy.v`](ecs/hierarchy.v) | Bevy's `examples/ecs/hierarchy.rs`, adapted to print the hierarchy instead of drawing sprites. | prints, exits |
| [`immutable_components.v`](ecs/immutable_components.v) | An immutable `Name`-like key kept in an index by hooks; it can only change by replacement, so the index never goes stale. | prints, exits |
| [`message.v`](ecs/message.v) | Systems that write, change and read messages. | prints, exits |
| [`observers.v`](ecs/observers.v) | An `Explode` event on a mine entity is logged by a global observer and despawns the mine through an entity observer; lifecycle observers report `Mine` added and removed. | prints, exits |
| [`one_shot_systems.v`](ecs/one_shot_systems.v) | Registered systems run on demand, from the world and from commands. | prints, exits |
| [`parallel_query.v`](ecs/parallel_query.v) | Velocities move positions with `par_iter_mut`, and the bounce check runs in parallel too. | prints, exits |
| [`relationships.v`](ecs/relationships.v) | A custom `Targeting` relationship with its `TargetedBy` target. | prints, exits |
| [`removal_detection.v`](ecs/removal_detection.v) | A component is removed in one frame and the removal is seen by `RemovedComponents` in the next. | prints, exits |
| [`run_conditions.v`](ecs/run_conditions.v) | The "input" is a counter that flips every few frames. | prints, exits |
| [`startup_system.v`](ecs/startup_system.v) | Startup systems run once, before the first Update. | prints, exits |
| [`system_param.v`](ecs/system_param.v) | A group of system params used as one (Bevy's `#[derive(SystemParam)]`). In Volery any struct of params is a param group. | prints, exits |
| [`system_stepping.v`](ecs/system_stepping.v) | Bevy's `examples/ecs/system_stepping.rs`, adapted to a scripted sequence of step and continue actions. | prints, exits |

### `gizmos/`

| Example | What it does | Runs as |
|---|---|---|
| [`2d_gizmos.v`](gizmos/2d_gizmos.v) | After Bevy's gizmos/2d_gizmos: line, ray, rectangles, circle, ellipse, arc, arrow, AABB, grid and linestrip; checks each shape drew in its box. | window |
| [`3d_gizmos.v`](gizmos/3d_gizmos.v) | After Bevy's gizmos/3d_gizmos and gizmos/axes: cuboid, sphere, AABB, circle, arrow, grid and axes through a perspective camera; checks every colour appears. | window |
| [`instanced_gizmos.v`](gizmos/instanced_gizmos.v) | Lines and shapes drawn as gizmos, with no material plugin. VOLERY_GIZMOS_3D=1 uses a 3D camera; VOLERY_PROBE_HDR=1 and VOLERY_PROBE_MSAA=4 change the target. | window |
| [`light_gizmos.v`](gizmos/light_gizmos.v) | Gizmos outlining lights' shapes and ranges, on an HDR 4x MSAA target with high render-layer bits; no PBR plugin. | window |

### `gltf/`

| Example | What it does | Runs as |
|---|---|---|
| [`gltf_materials.v`](gltf/gltf_materials.v) | Loads the original `assets/fixtures/materials` glTF: a normal map without authored tangents, base-colour and metallic-roughness textures, an emissive blend and a punctual light; checks the materials, the generated tangents and the pixels. | window |
| [`load_gltf.v`](gltf/load_gltf.v) | Loads a Khronos sample glTF as a world asset and spawns it. VOLERY_GLTF_FIXTURE=Triangle (default) or SimpleTexture. | window |

### `input/`

| Example | What it does | Runs as |
|---|---|---|
| [`char_input_events.v`](input/char_input_events.v) | Prints the character of every pressed key that types one. | window, scripted |
| [`gamepad_input.v`](input/gamepad_input.v) | Bevy's input/gamepad_input: logs South, the right trigger and the left stick of every gamepad. | scripted (virtual gamepad) |
| [`gamepad_input_events.v`](input/gamepad_input_events.v) | Bevy's input/gamepad_input_events: logs gamepad connection, button and axis messages and the ordered `GamepadEvent`s. | scripted (virtual gamepad) |
| [`gamepad_rumble.v`](input/gamepad_rumble.v) | Bevy's input/gamepad_rumble: face buttons start rumble effects, Start stops them; logs the motor values. | scripted (virtual gamepad) |
| [`keyboard_input.v`](input/keyboard_input.v) | Logs when 'A' (a physical key) and '?' (a logical key) are pressed, held and released. | window, scripted |
| [`keyboard_input_events.v`](input/keyboard_input_events.v) | Prints every keyboard input message. | window, scripted |
| [`keyboard_modifiers.v`](input/keyboard_modifiers.v) | Prints when Ctrl + Shift + A is pressed. | window, scripted |
| [`mouse_grab.v`](input/mouse_grab.v) | A left click hides and locks the cursor, Escape releases it. | window, scripted |
| [`mouse_input.v`](input/mouse_input.v) | Prints mouse button state, accumulated motion and scrolling. | window, scripted |
| [`mouse_input_events.v`](input/mouse_input_events.v) | Prints every mouse message and gesture. | window, scripted |
| [`touch_draw.v`](input/touch_draw.v) | A visual touch test for phones (no Bevy counterpart): a ring under each finger with a line to where it started, a fading ring after release. | window, scripted |
| [`touch_input.v`](input/touch_input.v) | Prints touches that start, end or are canceled, and the active ones. | window, scripted |
| [`touch_input_events.v`](input/touch_input_events.v) | Prints every touch message. | window, scripted |

### `math/`

| Example | What it does | Runs as |
|---|---|---|
| [`render_primitives.v`](math/render_primitives.v) | After Bevy's math/render_primitives (2D): ten 2D primitives as meshes with `ColorMaterial`; checks each one's colour. The 3D ones are in `3d/3d_shapes.v`. | window |

### `no_std/`

| Example | What it does | Runs as |
|---|---|---|
| [`library.v`](no_std/library.v) | Bevy's no_std/library: a plugin that inserts a component after a delay (timer system, entity event, generic entity observer), with a host `main`. Build it with `v -freestanding run` (no OS threads, environment or clock; the host steps time). Checks that the bomb explodes after its fuse. | prints, exits |

### `picking/`

| Example | What it does | Runs as |
|---|---|---|
| [`mesh_picking.v`](picking/mesh_picking.v) | Bevy's picking/mesh_picking: 3D shapes recoloured by pointer events and turned by dragging, with the nearest hit and its normal drawn as gizmos; the ground ignores picking. No extrusion row (no extrusion meshes yet). | window, interactive |
| [`simple_picking.v`](picking/simple_picking.v) | Bevy's picking/simple_picking: clicking the text stacks a cube; hovering recolours the text; dragging turns cubes. | window, interactive |
| [`sprite_picking.v`](picking/sprite_picking.v) | Bevy's picking/sprite_picking: sprites with every anchor and an animated atlas sprite, recoloured by pointer over, out, press and release; hits only opaque texels. Generated images replace Bevy's bird and character. | window, interactive |

### `reflection/`

| Example | What it does | Runs as |
|---|---|---|
| [`function_reflection.v`](reflection/function_reflection.v) | Bevy's function_reflection: functions, closures, overloads and methods called with reflected arguments through `DynamicFunction` and `ArgList`. | prints, exits |
| [`custom_attributes.v`](reflection/custom_attributes.v) | Typed attribute schemas read at compile time. | prints, exits |
| [`dynamic_types.v`](reflection/dynamic_types.v) | Dynamic values are built, patched and applied to typed values. | prints, exits |
| [`generic_reflection.v`](reflection/generic_reflection.v) | Generic types get distinct registrations with composed type paths. | prints, exits |
| [`reflection.v`](reflection/reflection.v) | Registered types are read and changed by field name and path, turned into dynamic values and back, and serialised to RON. | prints, exits |
| [`reflection_types.v`](reflection/reflection_types.v) | Each reflection kind and its RON form. | prints, exits |
| [`serialization.v`](reflection/serialization.v) | A value is serialised to RON keyed by its type path and deserialised through the registry, as Bevy's `ReflectSerializer` does. | prints, exits |
| [`type_data.v`](reflection/type_data.v) | Custom type data (a table of functions) attached to a registration and used without knowing the type. | prints, exits |

### `remote/`

| Example | What it does | Runs as |
|---|---|---|
| [`server.v`](remote/server.v) | A 3D scene serving the remote protocol on 127.0.0.1:15702 (render world on 15703); Space removes the cube's `Cube` marker. | window |
| [`client.v`](remote/client.v) | Queries a running `server.v` (transforms, root entities, everything) on both ports, then writes `app::AppExit`; prints each request and response as pretty JSON. | prints, exits (needs the server) |

### `scene/`

| Example | What it does | Runs as |
|---|---|---|
| [`world_serialization.v`](scene/world_serialization.v) | Bevy's scene/world_serialization, headless: builds a world, serializes it to RON (a field left out with `ReflectIgnore`), loads the file back as a `DynamicWorldRoot` and prints what spawned. Writes `assets/serialized_worlds/`. | prints, exits |

### `shader/`

| Example | What it does | Runs as |
|---|---|---|
| [`animate_shader.v`](shader/animate_shader.v) | A shader that uses dynamic data like the time since startup. | window |
| [`array_texture.v`](shader/array_texture.v) | Bevy's shader/array_texture: a stacked image loaded as a four-layer array (`ImageLoaderSettings.array_layout`) and lit in a custom material; each cube's `MeshTag` picks its layer, cycling every 1.5 s. Volery's own texture. Built with `-d volery_hot_reload`, edits to assets/shaders/array_texture.glsl apply while it runs (a broken edit keeps the last good shader). Pending screenshot recipe. | window |
| [`automatic_instancing.v`](shader/automatic_instancing.v) | Bevy's shader/automatic_instancing, simplified (a generated 128 x 128 image instead of the 256 x 256 icon, so 16 384 cubes): one mesh and one material drawn as one instanced draw, each cube coloured by the texel its `MeshTag` names in the vertex stage; the instance data is built by compute where the backend has it (`--cpu-instancing` for the CPU path); checks the quadrant colours reach the cubes and which path built them. | window, self-check |
| [`fallback_image.v`](shader/fallback_image.v) | It tests that `FallbackImage` covers every texture dimension. | window |
| [`shader_defs.v`](shader/shader_defs.v) | One material shader, two variants. | window |
| [`extended_material.v`](shader/extended_material.v) | A red StandardMaterial sphere extended by a custom shader (assets/shaders/extended_material.glsl) that copies red into blue, quantizes the lit colour and doubles it, under a rotating light. | window, self-check |
| [`shader_prepass.v`](shader/shader_prepass.v) | Bevy's shader/shader_prepass, simplified: a quad shows the camera's depth, normal and motion-vector prepasses through `pbr::prepass::utils`; steps through the three and checks each. | window, self-check |
| [`shader_material.v`](shader/shader_material.v) | A cube drawn with a custom material, a colour uniform times a texture, through the shader assets/shaders/custom_material.glsl. | window |

### `shader_advanced/`

| Example | What it does | Runs as |
|---|---|---|
| [`custom_phase_item.v`](shader_advanced/custom_phase_item.v) | It enqueues custom draw commands in a render phase. | window |
| [`custom_shader_instancing.v`](shader_advanced/custom_shader_instancing.v) | A shader that renders a mesh many times in one draw call. | window |
| [`custom_vertex_attribute.v`](shader_advanced/custom_vertex_attribute.v) | A shader that reads a mesh's custom vertex attribute. | window |
| [`mesh_shader_intro.v`](shader_advanced/mesh_shader_intro.v) | Bevy's shader_advanced/mesh_shader_intro: a task shader launches time³ mesh workgroups that each output a coloured cube, culled by a sine wave. Metal mesh shaders through the native-API escape hatch (Phase 14); other backends show the scene only. Bounded run checks a red and a green cube. | window |
| [`specialized_mesh_pipeline.v`](shader_advanced/specialized_mesh_pipeline.v) | A custom specialiser over the mesh pipeline with its own draw function. | window |

### `state/`

| Example | What it does | Runs as |
|---|---|---|
| [`computed_states.v`](state/computed_states.v) | `InGame` and `Tutorial` are computed from `AppState`. | prints, exits |
| [`custom_transitions.v`](state/custom_transitions.v) | `OnTransition` schedules run between exit and enter, and setting the same state re-runs exit and enter. | prints, exits |
| [`states.v`](state/states.v) | A menu state that moves to in-game after a few frames, with enter and exit schedules. | prints, exits |
| [`sub_states.v`](state/sub_states.v) | `IsPaused` exists only while `AppState` is in-game. | prints, exits |

### `testbed/`

| Example | What it does | Runs as |
|---|---|---|
| [`ui.v`](testbed/ui.v) | Bevy's testbed/ui, a subset: Grid, Borders, BoxShadow, TextWrap, Overflow and EditableText scenes, switched with Space (`VOLERY_UI_SCENE` picks the first). | window, interactive |
| [`3d.v`](testbed/3d.v) | Bevy's testbed/3d: Light, Bloom, Gltf, Animation (fixture stand-ins for FlightHelmet and Fox), Gizmos, GltfCoordinateConversion (a fixture stand-in for faces.glb), the two white furnaces (one scene) and RenderLayers, switched with Space; a bounded run screenshots and checks every scene (`VOLERY_TESTBED_SCENE` picks one). | window |

### `timing/`

| Example | What it does | Runs as |
|---|---|---|
| [`time.v`](timing/time.v) | Prints real, virtual and fixed time each frame, with fixed 1/30 s frames. | prints, exits |
| [`timers.v`](timing/timers.v) | A repeating timer resource and a one-shot timer component, on fixed 0.25 s frames. | prints, exits |
| [`virtual_time.v`](timing/virtual_time.v) | Virtual time is paused, resumed and sped up while real time runs on. | prints, exits |

### `ui/`

| Example | What it does | Runs as |
|---|---|---|
| [`borders.v`](ui/borders.v) | Bevy's ui/styling/borders: bordered nodes with per-side widths and rounded corners. | window, screenshot |
| [`box_shadow.v`](ui/box_shadow.v) | Bevy's ui/styling/box_shadow, with a text readout and keys in place of its Feathers panel. | window, screenshot |
| [`button.v`](ui/button.v) | Bevy's ui/widgets/button: a headless `Button` restyled from `Hovered` and `Pressed`. | window, screenshot |
| [`directional_navigation.v`](ui/directional_navigation.v) | Bevy's ui/navigation/directional_navigation: scattered buttons navigated with the arrow keys by automatic directional navigation; Enter clicks. No gamepad. | window, interactive |
| [`feathers_counter.v`](ui/feathers_counter.v) | Bevy's ui/widgets/feathers_counter: Feathers buttons changing a counter. | window, interactive |
| [`feathers_gallery.v`](ui/feathers_gallery.v) | Bevy's ui/widgets/feathers_gallery: every Feathers control. | window, screenshot planned |
| [`feathers_number_input.v`](ui/feathers_number_input.v) | Bevy's ui/widgets/feathers_number_input: scrubbable number inputs. | window, interactive |
| [`flex_layout.v`](ui/flex_layout.v) | Bevy's ui/layout/flex_layout: `AlignItems` and `JustifyContent` combinations. | window, screenshot |
| [`generic_font_families.v`](ui/generic_font_families.v) | Bevy's ui/text/generic_font_families with system fonts (macOS). | window, screenshot |
| [`gradients.v`](ui/gradients.v) | Bevy's ui/styling/gradients: linear, radial and conic gradients; buttons switch the colour space. | window, screenshot |
| [`grid.v`](ui/grid.v) | Bevy's ui/layout/grid: an app frame laid out with CSS grid. | window, screenshot |
| [`overflow.v`](ui/overflow.v) | Bevy's ui/scroll_and_overflow/overflow: clipping of an oversized image; hovered nodes are outlined. | window, screenshot |
| [`scroll.v`](ui/scroll.v) | Bevy's ui/scroll_and_overflow/scroll: scroll lists driven by the wheel over picking's hover map; pressing an item removes it. | window, screenshot |
| [`tab_navigation.v`](ui/tab_navigation.v) | Bevy's ui/widgets/tab_navigation: buttons in four tab groups (one modal) visited with Tab and Shift+Tab; the focus is outlined. | window, interactive |
| [`text.v`](ui/text.v) | Bevy's ui/text/text: UI text with a colour animation and an FPS readout. | window, screenshot |

### `window/`

| Example | What it does | Runs as |
|---|---|---|
| [`custom_cursor_image.v`](window/custom_cursor_image.v) | Bevy's window/custom_cursor_image: an animated cursor from an atlas of generated crosshairs; T, X, Y and C toggle the atlas, flips and image sections. | window, interactive |
| [`monitor_info.v`](window/monitor_info.v) | Bevy's window/monitor_info: a window per monitor showing its name, size, refresh rate, position and scale; Escape closes one. Fullscreen when interactive, windowed and captured in bounded runs. | window |
| [`multi_window_text.v`](window/multi_window_text.v) | Bevy's window/multi_window_text: UI text and `Text2d` in two windows with scale-factor overrides 1 and 2 and render layers; checks the second capture is twice the first's size. | window |
| [`multiple_windows.v`](window/multiple_windows.v) | Bevy's window/multiple_windows: a torus seen from two windows, each with its own camera and UI label; captures both windows and checks them. | window |
| [`low_power.v`](window/low_power.v) | Bevy's window/low_power: Space cycles `game()`, `desktop_app()`, and `desktop_app()` with `RequestRedraw` or an `EventLoopProxy` wake-up every frame; the text shows the mode and frame count. | window, scripted |
| [`persisting_window_settings.v`](window/persisting_window_settings.v) | Bevy's window/persisting_window_settings: window size, position and fullscreen kept in a settings group, saved after changes and on close, restored at start; scripted runs play two sessions. | window, scripted |
| [`scale_factor_override.v`](window/scale_factor_override.v) | Bevy's window/scale_factor_override: Enter toggles a scale-factor override, Up and Down change it; the title shows the effective factor. | window, scripted |
| [`transparent_window.v`](window/transparent_window.v) | Bevy's window/transparent_window: an undecorated transparent window with one sprite; checks transparent corners in a capture. | window |
| [`window_drag_move.v`](window/window_drag_move.v) | Bevy's window/window_drag_move: drag an undecorated window to move or resize it (A, S, D choose the action and edge). | window, scripted |
| [`window_resizing.v`](window/window_resizing.v) | Bevy's window/window_resizing: keys 1–3 set the window size; the text shows each `WindowResized`. | window, interactive |
| [`clear_color.v`](window/clear_color.v) | The window is cleared to a custom colour, and pressing Space changes it. | window, scripted |
| [`screenshot.v`](window/screenshot.v) | Bevy's window/screenshot: Space saves the window to `build/screenshot-<n>.png`; a bounded run presses Space twice and checks both captures. | window |
| [`window_settings.v`](window/window_settings.v) | A hidden window with custom settings, changed by keys (V vsync, T window level, Space cursor grab, F theme, 1-3 window buttons). | window, scripted |
