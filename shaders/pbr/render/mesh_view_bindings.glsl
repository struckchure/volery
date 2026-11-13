// Port of the Phase 5 part of bevy_pbr/src/render/mesh_view_bindings.wesl
// (Bevy 0.20.1): `view` and `globals` (declared in bevy_render's view and
// globals modules, uniform block slots 0 and 1). Lights, shadows, clusters,
// probes and the other view textures come with Phase 7, packed into view
// slots 0-15 and sampler slots 0-5 (§3.5).

import render::view::View;
import render::globals::Globals;
