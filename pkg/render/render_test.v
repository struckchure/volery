module render

import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.mesh
import volery.pkg.shape
import volery.pkg.transform
import os
import volery.shaders.gen
import volery.pkg.shader
import volery.pkg.shader.build
import volery.pkg.window

// Render plugin tests without a GPU: the sub-app, its schedule and window
// extraction.

fn test_render_sub_app_extracts_windows() {
	mut a := app.App.new()
	a.add_plugins(RenderPlugin{})
	mut w := a.world_mut()
	w.spawn(window.Window{})
	a.update()
	assert a.get_sub_app(render_app) != none
	// No `WindowSurface` yet (no backend in this test): nothing to present.
	assert context().windows.len == 0
}

fn headless_app() &app.App {
	mut a := app.App.new()
	a.add_plugins(asset.AssetPlugin{})
	a.add_plugins(mesh.MeshPlugin{})
	a.add_plugins(RenderPlugin{})
	a.add_plugins(MeshRenderAssetPlugin{})
	mut ctx := context()
	ctx.init_headless() or { panic(err) }
	return a
}

// One test owns sokol's dummy device: buffers, textures, the texture
// cache, fallback images and render asset preparation.
fn test_resources_and_render_assets_on_dummy_device() {
	mut a := headless_app()
	mut ctx := context()
	assert ctx.device.ready
	f := ctx.fallback or { panic('no fallback image') }
	assert f.cube.descriptor.layers == 6

	vb := create_buffer_with_data(.vertex, []u8{len: 64}, 'vb') or { panic(err) }
	assert vb.size == 64
	if _ := create_buffer_with_data(.vertex, [], 'empty') {
		assert false, 'an empty immutable buffer must fail'
	}
	if !storage_buffers_supported() {
		if _ := create_transient_buffer(.storage, 16, 'sb') {
			assert false, 'storage buffers must fail without backend support'
		}
	}
	tb := create_transient_buffer(.vertex, 16, 'tb') or { panic(err) }
	if _ := tb.write([]u8{len: 32}, 0) {
		assert false, 'an overflowing write must fail'
	}
	if _ := vb.write([]u8{len: 4}, 0) {
		assert false, 'writing an immutable buffer must fail'
	}

	d := TextureDescriptor{
		width:  4
		height: 4
		format: .rgba8_unorm
		usage:  TextureUsages{
			render_attachment: true
		}
	}
	t1 := ctx.texture_cache.get(d) or { panic(err) }
	t2 := ctx.texture_cache.get(d) or { panic(err) }
	assert t1.image.id != t2.image.id // both taken this frame
	ctx.texture_cache.update()
	t3 := ctx.texture_cache.get(d) or { panic(err) }
	assert t3.image.id in [t1.image.id, t2.image.id] // reused next frame
	for _ in 0 .. 5 {
		ctx.texture_cache.update()
	}
	assert ctx.texture_cache.len() == 0 // freed after 3 unused frames

	// A mesh added in the main world is prepared in the render world.
	mut w := a.world_mut()
	mut res := w.resource_mut[asset.Assets[mesh.Mesh]]()
	mut meshes := res.get_mut()
	h := meshes.add(mesh.cuboid(shape.Cuboid{}))
	// This fixture has no Mesh3d component. Keep its source asset owned
	// while testing asynchronous render-asset preparation across updates.
	owner := meshes.retain(h) or { panic(err) }
	defer {
		owner.release() or { panic(err) }
	}
	a.update()
	a.update()
	gm := render_assets[GpuMesh]().get_by_key(asset_key(h.id)) or { panic('mesh not prepared') }
	assert gm.vertex_count == 24
	assert gm.element_count() == 36
}

fn test_cameras_are_extracted_as_views() {
	mut a := app.App.new()
	a.add_plugins(transform.TransformPlugin{})
	a.add_plugins(camera.CameraPlugin{})
	a.add_plugins(RenderPlugin{})
	mut w := a.world_mut()
	win := w.spawn(window.Window{})
	w.insert(win, window.PrimaryWindow{}) or { panic(err) }
	cam2 := w.spawn(camera.Camera2d{})
	w.insert(cam2, camera.Camera{
		order:       1
		clear_color: camera.clear_custom(color.srgb(1, 0, 0))
	}) or { panic(err) }
	w.spawn(camera.Camera3d{})
	a.update()
	a.update()
	views := context().views
	assert views.len == 2
	assert views[0].core == .core_3d // order 0 first
	assert views[1].core == .core_2d
	c := views[1].clear or { panic('the 2D camera clears') }
	assert c == [f32(1), 0, 0, 1]!
	assert views[0].viewport[2] > 0
}

// The first variant of every root in the engine's warm-up list compiles
// and converts to a sokol description, with its stages, uniform blocks and
// pairs in place.
fn test_shader_variants_convert_to_sokol_descriptions() {
	t := gen.table()
	specs := build.parse_manifest(os.read_file(os.join_path(os.dir(@FILE), '..', '..', 'shaders', 'variants.manifest')) or {
		panic(err)
	}) or { panic(err) }
	for spec in specs {
		module := shader.Shader.from_glsl('', 'embedded://' + spec.path).module_key() or {
			panic(spec.path)
		}
		v := t.get(module, .metal_macos, spec.def_sets()[0]) or { panic(err) }
		d := shader_desc(v) or { panic('${v.module} ${v.dialect}: ${err}') }
		assert !isnil(d.vertex_func.source) || !isnil(d.compute_func.source)
		for ub in v.uniform_blocks {
			assert d.uniform_blocks[ub.slot].size == u32(ub.size)
		}
	}
	blit := t.get('core_pipeline::blit', .metal_macos, []) or { panic(err) }
	d := shader_desc(blit) or { panic(err) }
	assert d.views[0].texture.stage == .fragment
	assert d.samplers[0].stage == .fragment
}
