module light

import math as stdmath
import volery.pkg.asset
import volery.pkg.color
import volery.pkg.math

// Atmosphere is a planet's atmosphere (Bevy's `bevy_light::Atmosphere`):
// a spherical shell around the entity's position, `inner_radius` (the
// ground) to `outer_radius`, filled with a `ScatteringMedium`. Cameras with
// `pbr.AtmosphereSettings` render the sky and aerial perspective of the
// nearest atmosphere, and directional lights reach the scene through it.
// Bevy's `on_add` hook moves an untransformed atmosphere to -Y ×
// `inner_radius`, so the ground is at y = 0; Volery's extraction applies
// the same rule to an identity transform.
pub struct Atmosphere {
pub mut:
	// inner_radius is the planet's radius, in metres.
	inner_radius f32
	// outer_radius is where the atmosphere ends, from the planet's centre.
	outer_radius f32
	// ground_albedo is the ground's average albedo (linear RGB).
	ground_albedo math.Vec3
	// medium is what the atmosphere is made of.
	medium asset.Handle[ScatteringMedium]
}

// Atmosphere.earth is Earth's atmosphere (Bevy's `Atmosphere::earth`).
pub fn Atmosphere.earth(medium asset.Handle[ScatteringMedium]) Atmosphere {
	return Atmosphere{
		inner_radius:  6_360_000
		outer_radius:  6_460_000
		ground_albedo: math.Vec3{0.3, 0.3, 0.3}
		medium:        medium
	}
}

// Atmosphere.mars is Mars' atmosphere radii and albedo (Bevy's
// `Atmosphere::mars`).
pub fn Atmosphere.mars(medium asset.Handle[ScatteringMedium]) Atmosphere {
	return Atmosphere{
		inner_radius:  3_389_500
		outer_radius:  3_509_500
		ground_albedo: math.Vec3{0.1, 0.1, 0.1}
		medium:        medium
	}
}

// FalloffLinear is density proportional to the normalized altitude's
// complement p (1 at the ground, 0 at the top).
pub struct FalloffLinear {}

// FalloffExponential is an exponential falloff with `scale` the scale
// height as a fraction of the atmosphere's thickness.
pub struct FalloffExponential {
pub:
	scale f32
}

// FalloffTent is a tent centred at `center` (in p) and `width` wide, as for
// Earth's ozone layer.
pub struct FalloffTent {
pub:
	center f32
	width  f32
}

// FalloffCurve is an arbitrary density curve over p in 0..1 (Bevy's
// `Falloff::Curve`; a closure here).
pub struct FalloffCurve {
pub:
	curve fn (p f32) f32 @[required]
}

// Falloff is how a scattering term's density changes with altitude
// (Bevy's `Falloff`), sampled at p = 1 - normalized altitude.
pub type Falloff = FalloffCurve | FalloffExponential | FalloffLinear | FalloffTent

// sample returns the falloff at p (Bevy's `Falloff::sample`).
pub fn (f Falloff) sample(p f32) f32 {
	return match f {
		FalloffLinear {
			p
		}
		FalloffExponential {
			if f.scale == 0 {
				p
			} else {
				s := -1.0 / f64(f.scale)
				exp_p_s := stdmath.exp((1.0 - f64(p)) * s)
				exp_s := stdmath.exp(s)
				f32((exp_p_s - exp_s) / (1.0 - exp_s))
			}
		}
		FalloffTent {
			f32(stdmath.max(1.0 - stdmath.abs(f64(p) - f.center) / (0.5 * f.width), 0.0))
		}
		FalloffCurve {
			f.curve(p)
		}
	}
}

// PhaseIsotropic scatters equally in all directions.
pub struct PhaseIsotropic {}

// PhaseRayleigh is Rayleigh scattering, by small molecules.
pub struct PhaseRayleigh {}

// PhaseMie is the Henyey-Greenstein approximation of Mie scattering, by
// aerosols, with `asymmetry` its g.
pub struct PhaseMie {
pub:
	asymmetry f32 = 0.8
}

// PhaseCurve is an arbitrary grey phase function of -(L·V) in -1..1.
pub struct PhaseCurve {
pub:
	curve fn (neg_l_dot_v f32) f32 @[required]
}

// PhaseChromaticCurve is an arbitrary coloured phase function of -(L·V).
pub struct PhaseChromaticCurve {
pub:
	curve fn (neg_l_dot_v f32) color.LinearRgba @[required]
}

// PhaseFunction is how a scattering term distributes light by angle
// (Bevy's `PhaseFunction`). Bevy's `ChromaticTexture` variant, a phase
// texture converted into a chromatic curve when it loads, is not ported:
// build a `PhaseChromaticCurve` instead.
pub type PhaseFunction = PhaseChromaticCurve
	| PhaseCurve
	| PhaseIsotropic
	| PhaseMie
	| PhaseRayleigh

// sample returns the phase function at -(L·V) (Bevy's
// `PhaseFunction::sample`).
pub fn (p PhaseFunction) sample(neg_l_dot_v f32) color.LinearRgba {
	frac_4_pi := f32(0.25 / stdmath.pi)
	frac_3_16_pi := f32(0.1875 / stdmath.pi)
	return match p {
		PhaseIsotropic {
			gray(frac_4_pi)
		}
		PhaseRayleigh {
			gray(frac_3_16_pi * (1 + neg_l_dot_v * neg_l_dot_v))
		}
		PhaseMie {
			g := p.asymmetry
			denom := 1 + g * g - 2 * g * neg_l_dot_v
			gray(frac_4_pi * (1 - g * g) / (denom * f32(stdmath.sqrt(denom))))
		}
		PhaseCurve {
			gray(p.curve(neg_l_dot_v))
		}
		PhaseChromaticCurve {
			p.curve(neg_l_dot_v)
		}
	}
}

fn gray(v f32) color.LinearRgba {
	return color.LinearRgba{v, v, v, 1}
}

// ScatteringTerm is one kind of particle in a medium (Bevy's
// `ScatteringTerm`): its absorption and scattering coefficients (per
// metre, at full density), density falloff and phase function.
pub struct ScatteringTerm {
pub mut:
	absorption math.Vec3
	scattering math.Vec3
	falloff    Falloff       = FalloffLinear{}
	phase      PhaseFunction = PhaseMie{}
}

// ScatteringMedium is what an atmosphere is made of (Bevy's
// `ScatteringMedium` asset), baked by the renderer into density and
// scattering LUTs of `falloff_resolution` × `phase_resolution`.
pub struct ScatteringMedium {
pub mut:
	label              string
	falloff_resolution u32 = 256
	phase_resolution   u32 = 256
	terms              []ScatteringTerm
}

// ScatteringMedium.new returns a medium of `terms` (Bevy's
// `ScatteringMedium::new`).
pub fn ScatteringMedium.new(falloff_resolution u32, phase_resolution u32, terms []ScatteringTerm) ScatteringMedium {
	return ScatteringMedium{
		falloff_resolution: falloff_resolution
		phase_resolution:   phase_resolution
		terms:              terms
	}
}

// with_density_multiplier scales every term's coefficients (Bevy's).
pub fn (m ScatteringMedium) with_density_multiplier(multiplier f32) ScatteringMedium {
	mut out := ScatteringMedium{
		...m
		terms: m.terms.clone()
	}
	for mut t in out.terms {
		t.absorption = t.absorption.mul_scalar(multiplier)
		t.scattering = t.scattering.mul_scalar(multiplier)
	}
	return out
}

// ScatteringMedium.earth is Earth's air (Bevy's `ScatteringMedium::earth`):
// Rayleigh scattering by molecules, Mie scattering and absorption by
// aerosols, and absorption by the ozone layer.
pub fn ScatteringMedium.earth(falloff_resolution u32, phase_resolution u32) ScatteringMedium {
	return ScatteringMedium{
		label:              'earth_atmosphere'
		falloff_resolution: falloff_resolution
		phase_resolution:   phase_resolution
		terms:              [
			ScatteringTerm{
				scattering: math.Vec3{5.802e-6, 13.558e-6, 33.100e-6}
				falloff:    FalloffExponential{
					scale: f32(8.0 / 60.0)
				}
				phase:      PhaseRayleigh{}
			},
			ScatteringTerm{
				absorption: math.Vec3{3.996e-6, 3.996e-6, 3.996e-6}
				scattering: math.Vec3{0.444e-6, 0.444e-6, 0.444e-6}
				falloff:    FalloffExponential{
					scale: f32(1.2 / 60.0)
				}
				phase:      PhaseMie{
					asymmetry: 0.8
				}
			},
			ScatteringTerm{
				absorption: math.Vec3{0.650e-6, 1.881e-6, 0.085e-6}
				falloff:    FalloffTent{
					center: 0.75
					width:  0.3
				}
				phase:      PhaseIsotropic{}
			},
		]
	}
}

// ScatteringMedium.default_earth is Bevy's `ScatteringMedium::default()`:
// Earth's air at 256 × 256.
pub fn ScatteringMedium.default_earth() ScatteringMedium {
	return ScatteringMedium.earth(256, 256)
}

// SunDisk is how a directional light's sun disk looks in the atmosphere's
// sky (Bevy's `SunDisk`): its angular size in radians and intensity. A
// directional light without one uses `sun_disk_earth`.
pub struct SunDisk {
pub mut:
	angular_size f32 = 0.00930842
	intensity    f32 = 1.0
}

// sun_disk_earth is the Sun seen from Earth (Bevy's `SunDisk::EARTH`).
pub const sun_disk_earth = SunDisk{}

// sun_disk_mars is the Sun seen from Mars (Bevy's `SunDisk::MARS`).
pub const sun_disk_mars = SunDisk{
	angular_size: 0.00615
	intensity:    1.0
}

// sun_disk_off hides the disk but keeps the light (Bevy's `SunDisk::OFF`).
pub const sun_disk_off = SunDisk{
	angular_size: 0
	intensity:    0
}

// AtmosphereEnvironmentMapLight lights a camera's scene with its
// atmosphere's sky (Bevy's `AtmosphereEnvironmentMapLight`): the sky is
// rendered into a cube map of `size` (rounded up to powers of two) every
// frame and filtered into diffuse and specular environment light, as a
// `GeneratedEnvironmentMapLight` would be. The camera needs
// `pbr.AtmosphereSettings`; off without compute.
pub struct AtmosphereEnvironmentMapLight {
pub mut:
	// intensity scales the light.
	intensity f32 = 1.0
	// affects_lightmapped_mesh_diffuse is whether lightmapped meshes take
	// its diffuse light.
	affects_lightmapped_mesh_diffuse bool = true
	// size is the cube map's face size.
	size math.UVec2 = math.UVec2{128, 128}
}

// validated_size is Bevy's `validate_environment_map_size`: each side
// rounded up to a power of two, at least 1.
pub fn (a AtmosphereEnvironmentMapLight) validated_size() math.UVec2 {
	return math.UVec2{next_power_of_two(a.size.x), next_power_of_two(a.size.y)}
}

fn next_power_of_two(v u32) u32 {
	mut p := u32(1)
	for p < v {
		p <<= 1
	}
	return p
}
