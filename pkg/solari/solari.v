// volery.pkg.solari: Bevy 0.20's `bevy_solari` (experimental raytraced
// lighting), Phase 14 T14g. Built on the native-API escape hatch
// (`render.native_*`, Metal ray queries; Phase 14 T14a, T14f), since sokol
// has no ray tracing (D14).
//
// What is here: the raytracing scene (`RaytracingMesh3d`, a BLAS per mesh, a
// TLAS per frame, the scene's geometry, materials and lights for the
// shaders) and the reference pathtracer (`PathtracingPlugin`, `Pathtracer`).
// Solari's realtime lighting (`SolariLightingPlugin`: ReSTIR DI/GI, world
// cache, DLSS-RR) is deferred (Phase 14 T14h), so `SolariPlugins` holds the
// scene plugin only, and cameras use the pathtracer.
//
// Divergences from Bevy (spec §3.6):
// - No binding arrays (D16): one vertex buffer, one index buffer, and one
//   rgba8 2D array texture holding every material texture resized to
//   `RaytracingScenePlugin.texture_size`.
// - BLASes and the TLAS are built on the CPU's request and waited for, at
//   the start of the render schedule; Bevy builds them on the GPU timeline.
// - No environment map light (misses are black) and no previous-frame data
//   (the realtime path needs those).
// - The sun's angular size is Bevy's default (0.0093 rad): Volery's
//   `DirectionalLight` has no `sun_disk_angular_size` yet.
module solari

import volery.pkg.app
import volery.pkg.asset
import volery.pkg.mesh

// RaytracingMesh3d marks a mesh for ray tracing (Bevy's `RaytracingMesh3d`).
// The entity also needs a `pbr.MeshMaterial3d[pbr.StandardMaterial]` and a
// `GlobalTransform`. Meshes must be triangle lists with positions, normals
// and UVs (tangents are optional).
pub struct RaytracingMesh3d {
pub:
	mesh asset.Handle[mesh.Mesh]
}

// Pathtracer renders a camera with Solari's reference pathtracer (Bevy's
// `Pathtracer`), accumulating samples over frames. Set `reset` to restart
// the accumulation; it restarts by itself when the camera moves or the
// view changes size. The camera should be `Hdr` (Bevy requires it).
pub struct Pathtracer {
pub mut:
	reset bool
}

// RaytracingScenePlugin builds the raytracing scene (Bevy's
// `RaytracingScenePlugin`). It needs the native `ray_query` feature; without
// it the scene stays empty and a warning is logged once.
pub struct RaytracingScenePlugin {
pub:
	// texture_size is the side of every layer of the material texture array.
	texture_size int = 1024
}

// PathtracingPlugin adds the reference pathtracer (Bevy's
// `PathtracingPlugin`; not in `SolariPlugins`, as in Bevy). Add it after
// `RaytracingScenePlugin`.
pub struct PathtracingPlugin {}

// SolariPlugins is Bevy's plugin group: the scene plugin (its realtime
// lighting plugin is deferred, Phase 14 T14h).
pub struct SolariPlugins {
pub:
	scene RaytracingScenePlugin
}

// build adds the group's plugins.
pub fn (p SolariPlugins) build(mut a app.App) {
	a.add_plugins(p.scene)
}

// is_unique is true.
pub fn (p RaytracingScenePlugin) is_unique() bool {
	return true
}

// is_unique is true.
pub fn (p PathtracingPlugin) is_unique() bool {
	return true
}
