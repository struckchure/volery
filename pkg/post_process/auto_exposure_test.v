module post_process

import encoding.binary
import math as stdmath
import volery.pkg.app
import volery.pkg.curve
import volery.pkg.math
import volery.pkg.render
import volery.pkg.shader
import volery.shaders.gen

fn ae_f32_at(buf []u8, i int) f32 {
	return stdmath.f32_from_bits(binary.little_endian_u32_at(buf, i * 4))
}

fn test_auto_exposure_defaults_match_bevy() {
	a := AutoExposure{}
	assert a.range_min == -8.0 && a.range_max == 8.0
	assert a.filter_low == 0.10 && a.filter_high == 0.90
	assert a.speed_brighten == 3.0 && a.speed_darken == 1.0
	assert a.exponential_transition_distance == 1.5
	assert a.metering_mask == none && a.compensation_curve == none
	req := a.required()
	assert req.len == 1
	assert auto_exposure_initial_state(a) == 0
	assert auto_exposure_initial_state(AutoExposure{ range_min: 1, range_max: 4 }) == 1
	assert auto_exposure_initial_state(AutoExposure{ range_min: -6, range_max: -2 }) == -2
	flat := AutoExposureCompensationCurve{}
	assert flat.lut.len == 256 && flat.lut.all(it == 0)
}

fn test_auto_exposure_uniform_packing() {
	buf := auto_exposure_uniform(AutoExposure{})
	assert buf.len == 32
	want := [f32(-8), 1.0 / 16.0, 16, 0.1, 0.9, 3, 1, 1.5]
	for i, w in want {
		assert ae_f32_at(buf, i) == w
	}
	c := compensation_curve_uniform(&AutoExposureCompensationCurve{
		min_log_lum:      -4
		max_log_lum:      4
		min_compensation: -2
		max_compensation: 2
	})
	assert c.len == 16
	assert ae_f32_at(c, 0) == -4 && ae_f32_at(c, 1) == 0.125
	assert ae_f32_at(c, 2) == -2 && ae_f32_at(c, 3) == 4
}

// Bevy's example curve: -2 stops at -4 EV, flat at 0 from 0 to 2 EV, +2 at 4 EV.
fn test_compensation_curve_from_linear_spline() {
	points := [math.Vec2{-4, -2}, math.Vec2{0, 0}, math.Vec2{2, 0}, math.Vec2{4, 2}]
	c := curve.linear_spline(points).to_curve() or { panic(err) }
	lut := AutoExposureCompensationCurve.from_curve(c) or { panic(err) }
	assert lut.min_log_lum == -4 && lut.max_log_lum == 4
	assert lut.min_compensation == -2 && lut.max_compensation == 2
	assert lut.lut[0] == 0
	assert lut.lut[255] == 255
	// 0 EV is texel 127.5: the flat middle stores 0 stops (127).
	assert lut.lut[140] == 127
	assert lut.lut[64] < lut.lut[100]
	back := curve.linear_spline([math.Vec2{0, 0}, math.Vec2{-1, 1}]).to_curve() or { panic(err) }
	if _ := AutoExposureCompensationCurve.from_curve(back) {
		assert false
	} else {
		assert err.msg() == AutoExposureCompensationCurveError.not_monotonic.msg()
	}
}

fn test_auto_exposure_hook_acts_only_in_its_stage() {
	mut a := app.App.new()
	a.add_plugins(render.RenderPlugin{})
	a.add_plugins(AutoExposurePlugin{})
	mut world := a.world_mut()
	e := world.spawn(AutoExposure{})
	assert world.get[render.Hdr](e) != none
	a.update()
	mut ctx := render.context()
	hook := ctx.view_batch_hooks[ctx.view_batch_hooks.len - 1]
	source := render.Texture{
		descriptor: render.TextureDescriptor{
			width:  4
			height: 4
			format: .rgba16_float
		}
	}
	view := render.ExtractedView{
		entity: e
	}
	for stage in [render.PostProcessStage.bloom, .effect_stack, .auto_exposure, .after_tonemapping] {
		result := hook(&view, &render.ViewTargetInfo{}, stage, source, mut ctx) or { panic(err) }
		assert result.descriptor == source.descriptor
	}
	// Without a device nothing ran, so tonemapping adds no exposure.
	assert ctx.view_auto_exposure(&view) == none
}

// Both entry points compile on every compute dialect with Bevy's bindings;
// the uniform blocks are the sizes the packers write.
fn test_auto_exposure_programs_compile() {
	t := gen.table()
	for d in [shader.Dialect.metal_macos, .glsl430, .hlsl5] {
		hist := t.get(auto_exposure_module, d, auto_exposure_pass_defs('COMPUTE_HISTOGRAM')) or {
			panic('${d}: ${err}')
		}
		assert hist.workgroup_size == [16, 16, 1]
		assert hist.views.any(it.slot == 0 && it.kind == .texture)
		assert hist.views.any(it.slot == 1 && it.kind == .texture)
		assert hist.views.any(it.slot == 3 && it.kind == .storage_buffer)
		assert hist.uniform_blocks.any(it.slot == 0 && it.size == 32)
		avg := t.get(auto_exposure_module, d, auto_exposure_pass_defs('COMPUTE_AVERAGE')) or {
			panic('${d}: ${err}')
		}
		assert avg.workgroup_size == [32, 1, 1]
		assert avg.views.any(it.slot == 2 && it.kind == .texture)
		assert avg.views.any(it.slot == 3 && it.kind == .storage_buffer)
		assert avg.views.any(it.slot == 4 && it.kind == .storage_buffer)
		assert avg.uniform_blocks.any(it.slot == 0 && it.size == 32)
		assert avg.uniform_blocks.any(it.slot == shader.ub_globals)
		assert avg.uniform_blocks.any(it.slot == 2 && it.size == 16)
		// The tonemapping pass reads the state in its own view slot.
		mut defs := render.tonemapping_pass_defs(.tony_mc_mapface, false, &render.ColorGrading{})
		defs << shader.def_bool('AUTO_EXPOSURE', true)
		tm := t.get('core_pipeline::tonemapping_frag', d, defs) or { panic('${d}: ${err}') }
		assert tm.views.any(it.slot == render.tonemapping_auto_exposure_view_slot
			&& it.kind == .storage_buffer)
	}
}
