module light

import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.math
import volery.pkg.transform

// VolumetricLight makes a light shine through volumetric fog (Bevy's
// `bevy_light::VolumetricLight`): on a `DirectionalLight` with shadow maps it
// casts light shafts (god rays); point and spot lights scatter into the fog
// too. Apply it sparingly: the fog's cost grows with each volumetric light.
pub struct VolumetricLight {}

// VolumetricFog on a `Camera3d` turns on volumetric fog and volumetric
// lighting for it (Bevy's `bevy_light::VolumetricFog`). The fog itself is
// made of `FogVolume`s.
pub struct VolumetricFog {
pub mut:
	// ambient_color is the colour of the fog's ambient light, separate from
	// `AmbientLight`: an environment map counts as ambient light here, so
	// with one this should approximate its average colour.
	ambient_color color.Color = color.color_white
	// ambient_intensity is the ambient light's brightness; set it to 0
	// without an environment map.
	ambient_intensity f32 = 0.1
	// jitter is the largest random offset of each ray's start, in metres
	// (interleaved gradient noise), for use with temporal anti-aliasing.
	jitter f32
	// step_count is the number of raymarching steps: more steps band less
	// and cost more.
	step_count u32 = 64
}

// FogVolume is a unit cube of fog at the origin, placed and scaled with a
// `Transform` (Bevy's `bevy_light::FogVolume`). Only cameras with
// `VolumetricFog` see it, lit by `VolumetricLight`s and the fog's ambient
// light.
pub struct FogVolume {
pub mut:
	// fog_color is the colour of the fog; light must reach it to show.
	fog_color color.Color = color.color_white
	// density_factor is how dark the fog is.
	density_factor f32 = 0.1
	// density_texture is an optional 3D voxel density texture (its red
	// channel scales `density_factor`), mapped onto the cube.
	density_texture ?asset.Handle[image.Image]
	// density_texture_offset offsets the density texture in UVW
	// coordinates, to scroll a repeating texture (with a `repeat` sampler)
	// over time, like fog moving in the wind.
	density_texture_offset math.Vec3
	// absorption is the fraction of light absorbed at each step; higher is
	// darker.
	absorption f32 = 0.3
	// scattering is the fraction of light scattered toward and away from
	// the viewer.
	scattering f32 = 0.3
	// scattering_asymmetry is the fraction scattered toward the viewer
	// rather than away (the Henyey-Greenstein g): higher values make light
	// shafts show when the camera faces their source and fade when it
	// looks away.
	scattering_asymmetry f32 = 0.5
	// light_tint is a non-physical tint of the light.
	light_tint color.Color = color.color_white
	// light_intensity scales the light (non-physical); 1 leaves it as is.
	light_intensity f32 = 1.0
}

// required returns what a fog volume requires: a transform and visibility.
pub fn (f FogVolume) required() []ecs.Required {
	return [ecs.require(transform.Transform{}), ecs.require(camera.Visibility.inherited)]
}
