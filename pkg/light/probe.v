module light

import volery.pkg.asset
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.math

// LightProbe marks a cuboid region that lights the fragments inside it
// (Bevy's `bevy_light::probe::LightProbe`): with an
// `environment.EnvironmentMapLight` on the same entity it is a reflection
// probe. The region is the unit cube (1×1×1) centred on the origin,
// transformed by the entity's transform.
//
// `falloff` is how gradually the probe's influence tapers off inside the
// cube on each axis, 0 (sharp) to 1 (most gradual): Bevy's shader weighs a
// point at p (in ±0.5) by (1 - 2|p|) / (2 falloff), clamped to 0..1, so a
// falloff of 0.25 gives full influence within ±0.25 and a linear ramp to 0
// at ±0.5.
// Overlapping probes blend by these weights; where they sum to less than 1,
// the view's environment map fills in.
pub struct LightProbe {
pub mut:
	falloff math.Vec3
}

// ParallaxCorrectionKind is how a reflection probe's reflections are
// parallax-corrected (Bevy's `ParallaxCorrection` variants).
pub enum ParallaxCorrectionKind {
	// none renders reflections as though infinitely distant.
	none
	// auto uses the probe's own box (Bevy's default, added to reflection
	// probes without a `ParallaxCorrection`): half extents 0.5.
	auto
	// custom uses `bounds` as the half extents, in light-probe space.
	custom
}

// ParallaxCorrection sets the simulated room a reflection probe's
// reflections are projected onto (Bevy's `ParallaxCorrection`, an enum with
// `Custom(Vec3)`; a probe without one gets `auto`).
pub struct ParallaxCorrection {
pub mut:
	kind   ParallaxCorrectionKind = .auto
	bounds math.Vec3
}

// half_extents returns the correction box's half extents in light-probe
// space, or none without parallax correction.
pub fn (p ParallaxCorrection) half_extents() ?math.Vec3 {
	return match p.kind {
		.none { none }
		.auto { math.Vec3{0.5, 0.5, 0.5} }
		.custom { p.bounds }
	}
}

// light_probe_weight is the probe's influence at `probe_space_pos` (the
// point in the probe's unit-cube space): Bevy's per-axis linear ramp from 1
// inside the falloff region to 0 at the cube's faces, the minimum over the
// axes.
pub fn light_probe_weight(probe_space_pos math.Vec3, falloff math.Vec3) f32 {
	mut weight := f32(1)
	for axis in 0 .. 3 {
		p := [probe_space_pos.x, probe_space_pos.y, probe_space_pos.z]![axis]
		f := [falloff.x, falloff.y, falloff.z]![axis]
		ap := if p < 0 { -p } else { p }
		ff := if f < 0.0001 { f32(0.0001) } else { f }
		mut w := (1 - 2 * ap) / (2 * ff)
		if w < 0 {
			w = 0
		}
		if w > 1 {
			w = 1
		}
		if w < weight {
			weight = w
		}
	}
	return weight
}

// IrradianceVolume is a voxel grid of diffuse light inside a `LightProbe`'s
// box (Bevy's `IrradianceVolume`): each voxel an ambient cube, the
// irradiance from +X, -X, +Y, -Y, +Z and -Z (Valve's ambient cube basis).
// `voxels` is a 3D image in Bevy's layout: for a grid of (x, y, z) voxels it
// is x wide, 2y high and 3z deep; the slab z in [0, z) holds the X faces,
// [z, 2z) the Y faces and [2z, 3z) the Z faces, each with the positive face
// in rows [0, y) and the negative one in rows [y, 2y).
pub struct IrradianceVolume {
pub mut:
	voxels asset.Handle[image.Image]
	// intensity scales the light, in cd/m² after scaling (Bevy's default 0).
	intensity f32
	// affects_lightmapped_meshes is false when lightmaps already hold this
	// light.
	affects_lightmapped_meshes bool = true
}

// required returns what an irradiance volume requires: a `LightProbe`.
pub fn (v IrradianceVolume) required() []ecs.Required {
	return [ecs.require(LightProbe{})]
}
