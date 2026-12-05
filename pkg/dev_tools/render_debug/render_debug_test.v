module render_debug

import encoding.binary
import math as stdmath
import volery.pkg.ecs
import volery.pkg.shader
import volery.shaders.gen

// Bevy's defaults: hidden, depth, fully opaque; F1 and F2, keys off.
fn test_defaults() {
	o := RenderDebugOverlay{}
	assert !o.enabled && o.mode == .depth && o.opacity == f32(1.0)
	g := GlobalRenderDebugOverlay{}
	assert !g.enabled && g.mode == .depth && g.opacity == f32(1.0)
	k := RenderDebugOverlayKeybindings{}
	assert !k.enable_keybindings && k.cycle_mode == .f1 && k.cycle_opacity == .f2
}

// CycleMode walks the supported modes in Bevy's order and disables the
// overlay after the last one.
fn test_cycle_mode_deferred_camera() {
	cams := [CameraPrepasses{
		depth:    true
		deferred: true
	}]
	mut c := GlobalRenderDebugOverlay{}
	mut seen := []RenderDebugMode{}
	for _ in 0 .. 6 {
		apply_event(mut c, .cycle_mode, cams)
		assert c.enabled
		seen << c.mode
	}
	assert seen == [RenderDebugMode.depth, .normal, .deferred, .deferred_base_color,
		.deferred_emissive, .deferred_metallic_roughness]
	apply_event(mut c, .cycle_mode, cams)
	assert !c.enabled
	apply_event(mut c, .cycle_mode, cams)
	assert c.enabled && c.mode == .depth
}

fn test_cycle_mode_forward_prepasses() {
	cams := [CameraPrepasses{
		normal:         true
		motion_vectors: true
	}]
	mut c := GlobalRenderDebugOverlay{}
	apply_event(mut c, .cycle_mode, cams)
	assert c.enabled && c.mode == .normal
	apply_event(mut c, .cycle_mode, cams)
	assert c.enabled && c.mode == .motion_vectors
	apply_event(mut c, .cycle_mode, cams)
	assert !c.enabled
	// No camera with a buffer: nothing to enable.
	mut d := GlobalRenderDebugOverlay{}
	apply_event(mut d, .cycle_mode, [CameraPrepasses{}])
	assert !d.enabled
}

fn test_cycle_opacity() {
	mut c := GlobalRenderDebugOverlay{}
	mut seen := []f32{}
	for _ in 0 .. 4 {
		apply_event(mut c, .cycle_opacity, [])
		seen << c.opacity
	}
	assert seen == [f32(0.5), 0.8, 1.0, 0.5]
}

fn test_extraction_keeps_enabled_cameras() {
	mut world := ecs.World.new()
	mut state := OverlayState{
		component: world.register_component[RenderDebugOverlay]()
	}
	on := world.spawn(RenderDebugOverlay{
		enabled: true
		mode:    .normal
		opacity: 0.5
	})
	world.spawn(RenderDebugOverlay{})
	extract_overlays(world, mut state)
	assert state.configs.len == 1
	assert state.configs[on.to_bits()].mode == .normal
}

fn test_uniform() {
	u := overlay_uniform(RenderDebugOverlay{ opacity: 0.8 })
	assert u.len == 16
	assert stdmath.f32_from_bits(binary.little_endian_u32_at(u, 0)) == f32(0.8)
	assert binary.little_endian_u32_at(u, 4) == 0
}

fn test_defs_follow_bevy_specialize() {
	names := fn (defs []shader.ShaderDefVal) []string {
		return defs.map(it.name)
	}
	assert names(overlay_defs(.normal, true, true, true, true)) == ['DEBUG_NORMAL', 'NORMAL_PREPASS',
		'DEFERRED_PREPASS']
	assert names(overlay_defs(.depth, true, false, false, false)) == ['DEBUG_DEPTH', 'DEPTH_PREPASS']
	assert names(overlay_defs(.motion_vectors, true, true, false, true)) == ['DEBUG_MOTION_VECTORS']
	assert names(overlay_defs(.deferred_emissive, true, false, false, true)) == [
		'DEBUG_DEFERRED_EMISSIVE',
		'DEFERRED_PREPASS',
	]
}

// Every mode compiles on every dialect with and without its buffer, reads
// the image it is given in view 1 with the matching sample type, and its
// config block is the size the packer writes.
fn test_programs_compile() {
	t := gen.table()
	for d in shader.all_dialects() {
		for mode in cycle_modes {
			for has in [false, true] {
				defs := overlay_defs(mode, has, has, has, has)
				v := t.get(shader_module, d, defs) or { panic('${d} ${mode} ${has}: ${err}') }
				blocks := v.uniform_blocks.filter(it.slot == 0)
				assert blocks.len == 1 && blocks[0].size == overlay_uniform(RenderDebugOverlay{}).len
				assert v.views.any(it.slot == 0)
				assert v.views.any(it.slot == 1) == has
				if has && mode in [.deferred, .deferred_base_color, .deferred_emissive,
					.deferred_metallic_roughness] {
					assert v.views.filter(it.slot == 1)[0].sample_type == .uint
				}
			}
		}
	}
}
