module anti_alias

import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.render

fn test_fxaa_defaults_and_extraction_refresh() {
	assert !Fxaa{}.enabled
	mut world := ecs.World.new()
	mut state := FxaaState{ component: world.register_component[Fxaa]() }
	e := world.spawn(Fxaa{ enabled: true })
	extract_fxaa(world, mut state)
	assert state.settings[e.to_bits()].enabled
	world.insert(e, Fxaa{}) or { panic(err) }
	extract_fxaa(world, mut state)
	assert !state.settings[e.to_bits()].enabled
	world.remove[Fxaa](e) or { panic(err) }
	extract_fxaa(world, mut state)
	assert state.settings.len == 0
}

fn test_fxaa_plugin_and_bypass_stages_do_not_allocate() {
	mut a := app.App.new()
	a.add_plugins(render.RenderPlugin{})
	a.add_plugins(FxaaPlugin{})
	mut world := a.world_mut()
	e := world.spawn(Fxaa{ enabled: true })
	a.update()
	mut ctx := render.context()
	assert ctx.view_batch_hooks.len == 1
	source := render.Texture{ descriptor: render.TextureDescriptor{ width: 9, height: 5 } }
	hook := ctx.view_batch_hooks[0]
	view := render.ExtractedView{ entity: e }
	result := hook(&view, &render.ViewTargetInfo{}, .before_tonemapping, source, mut ctx) or {
		panic(err)
	}
	assert result.descriptor == source.descriptor
	result_disabled := apply_fxaa(Fxaa{}, .after_tonemapping, source, mut ctx) or {
		panic(err)
	}
	assert result_disabled.descriptor == source.descriptor
	assert ctx.texture_cache.len() == 0
}
