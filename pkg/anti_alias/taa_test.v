module anti_alias

import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.environment
import volery.pkg.math
import volery.pkg.render
import volery.pkg.shader
import volery.shaders.gen

fn test_taa_defaults_required_and_jitter_sequence() {
	assert TemporalAntiAliasing{}.reset
	assert camera.MipBias{}.bias == -1
	mut world := ecs.World.new()
	e := world.spawn(TemporalAntiAliasing{})
	assert world.get[camera.TemporalJitter](e) != none
	assert world.get[camera.MipBias](e) != none
	assert world.get[environment.DepthPrepass](e) != none
	assert world.get[environment.MotionVectorPrepass](e) != none
	assert taa_jitter(0) == math.Vec2{0, 0}
	assert taa_jitter(3) == math.Vec2{0.25, -0.3888889}
	assert taa_jitter(11) == taa_jitter(3)
	for o in taa_halton_sequence {
		assert o.x >= -0.5 && o.x <= 0.5 && o.y >= -0.5 && o.y <= 0.5
	}
}

fn test_taa_pass_defs() {
	assert taa_pass_defs(false, false).len == 0
	assert taa_pass_defs(true, true).map(it.name) == ['TONEMAP', 'RESET']
	assert taa_pass_defs(false, true).map(it.name) == ['RESET']
}

// A `reset: true` resets once per change of the component; removing the
// component forgets the camera.
fn test_taa_reset_is_honoured_once_per_change() {
	mut world := ecs.World.new()
	mut state := TaaState{
		component: world.register_component[TemporalAntiAliasing]()
	}
	e := world.spawn(TemporalAntiAliasing{})
	extract_taa(world, mut state)
	assert state.settings[e.to_bits()].reset
	extract_taa(world, mut state)
	assert !state.settings[e.to_bits()].reset
	world.increment_change_tick()
	world.insert(e, TemporalAntiAliasing{ reset: true }) or { panic(err) }
	extract_taa(world, mut state)
	assert state.settings[e.to_bits()].reset
	extract_taa(world, mut state)
	assert !state.settings[e.to_bits()].reset
	world.remove[TemporalAntiAliasing](e) or { panic(err) }
	extract_taa(world, mut state)
	assert state.settings.len == 0 && state.reset_ticks.len == 0
}

// Bevy's `jitter_projection`: the jitter moves the projection by
// `offset * (2, -2) / size` in clip space per unit of view depth, scaled
// by the projection's own scale when orthographic; a view without jitter
// keeps its projection.
fn test_jitter_projection_perspective_and_orthographic() {
	jitter := camera.TemporalJitter{
		offset: math.Vec2{0.25, -0.5}
	}
	size := math.Vec2{100, 50}
	p := math.mat4_perspective_infinite_reverse_rh(1, 2, 0.1)
	pj := jitter.jitter_projection(p, size)
	assert pj.z_axis.x == p.z_axis.x + 0.005
	assert pj.z_axis.y == p.z_axis.y + 0.02
	assert pj.x_axis == p.x_axis && pj.w_axis == p.w_axis
	o := math.mat4_orthographic_rh(-2, 2, -1, 1, 0.1, 10)
	oj := jitter.jitter_projection(o, size)
	assert oj.z_axis.x == o.z_axis.x + 0.005 * o.x_axis.x * 0.5
	assert oj.z_axis.y == o.z_axis.y + 0.02 * o.y_axis.y * 0.5
	view := render.ExtractedView{
		clip_from_view: p
		viewport:       [0, 0, 100, 50]!
	}
	assert view.jittered_clip_from_view() == p
	jittered := render.ExtractedView{
		clip_from_view:  p
		viewport:        [0, 0, 100, 50]!
		temporal_jitter: jitter.offset
	}
	assert jittered.jittered_clip_from_view() == pj
}

// Every variant compiles on every dialect with its two targets and four
// views (macOS GL 4.1 included: TAA is a raster effect).
fn test_taa_program_compiles_for_every_variant() {
	t := gen.table()
	for d in shader.all_dialects() {
		for tonemap in [false, true] {
			for reset in [false, true] {
				t.get('anti_alias::taa', d, taa_pass_defs(tonemap, reset)) or {
					panic('${d} tonemap=${tonemap} reset=${reset}: ${err}')
				}
			}
		}
	}
}
