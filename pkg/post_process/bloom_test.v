module post_process

import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.render

fn test_bloom_extraction_refreshes_changes_and_component_removal() {
	mut world := ecs.World.new()
	mut state := BloomState{ component: world.register_component[Bloom]() }
	e := world.spawn(Bloom{ enabled: true, high_pass_frequency: 2 })
	extract_bloom(world, mut state)
	assert state.settings[e.to_bits()].high_pass_frequency == 2
	world.insert(e, Bloom{ intensity: 0.25 }) or { panic(err) }
	extract_bloom(world, mut state)
	assert !state.settings[e.to_bits()].enabled
	assert state.settings[e.to_bits()].intensity == f32(0.25)
	world.remove[Bloom](e) or { panic(err) }
	extract_bloom(world, mut state)
	assert state.settings.len == 0
}

fn test_bloom_plugin_extracts_into_batch_hook_and_validates_before_gpu_use() {
	mut a := app.App.new()
	a.add_plugins(render.RenderPlugin{})
	a.add_plugins(BloomPlugin{})
	mut world := a.world_mut()
	e := world.spawn(Bloom{ enabled: true, max_mip_dimension: 10000 })
	a.update()
	mut ctx := render.context()
	assert ctx.view_batch_hooks.len == 1
	source := render.Texture{
		descriptor: render.TextureDescriptor{
			width:  7
			height: 3
			format: .rgba16_float
		}
	}
	hook := ctx.view_batch_hooks[0]
	view := render.ExtractedView{ entity: e }
	if _ := hook(&view, &render.ViewTargetInfo{}, .bloom, source, mut ctx) {
		assert false, 'enabled invalid bloom must fail before GPU allocation'
	}
	untouched := hook(&view, &render.ViewTargetInfo{}, .after_tonemapping, source, mut ctx) or {
		panic(err)
	}
	assert untouched.descriptor == source.descriptor
	world.remove[Bloom](e) or { panic(err) }
	a.update()
	result := hook(&view, &render.ViewTargetInfo{}, .bloom, source, mut ctx) or {
		panic(err)
	}
	assert result.descriptor == source.descriptor
}

fn test_disabled_zero_intensity_and_ldr_bloom_are_allocation_free() {
	mut ctx := render.RenderContext{}
	hdr := render.Texture{
		descriptor: render.TextureDescriptor{
			width:  1
			height: 8
			format: .rgba16_float
		}
	}
	ldr := render.Texture{ descriptor: render.TextureDescriptor{ width: 1, height: 8 } }
	for settings in [Bloom{}, Bloom{ enabled: true, intensity: 0 }] {
		result := apply_bloom(settings, .bloom, hdr, mut ctx) or { panic(err) }
		assert result.descriptor == hdr.descriptor
	}
	result := apply_bloom(Bloom{ enabled: true }, .bloom, ldr, mut ctx) or {
		panic(err)
	}
	assert result.descriptor == ldr.descriptor
	assert ctx.texture_cache.len() == 0
}

fn test_bloom_uniforms_pack_the_pass_for_the_shader() {
	first := bloom_uniforms(BloomPass{ kind: 1, settings: Bloom.old_school() }, 200, 100)
	assert first.len == 12
	assert first[0] == f32(0.6)
	assert first[4] == f32(1) / 200 && first[5] == f32(1) / 100
	// pass, blend, additive, threshold in use
	assert first[8..] == [f32(1), 0, 1, 1]
	up := bloom_uniforms(BloomPass{ kind: 3, blend: 0.25, settings: Bloom.anamorphic() },
		50, 100)
	assert up[4] == f32(4) / 50 && up[5] == f32(1) / 100
	assert up[8..] == [f32(3), 0.25, 0, 0]
}
