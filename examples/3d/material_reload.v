// material_reload: replaces a material's image and sampler at run time and
// checks that the material and image keep their identity.
import math as stdmath
import os
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.input
import volery.pkg.light
import volery.pkg.mesh
import volery.pkg.pbr
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.transform
import volery.pkg.window

struct ReloadProbe {
mut:
	image             ?asset.Handle[image.Image]
	material          ?asset.Handle[pbr.StandardMaterial]
	material_revision u64
	immutable_uniform []u8
	view_id           u32
}

fn reload_path(after bool) string {
	return if after {
		'build/material-reload-linear.png'
	} else {
		'build/material-reload-nearest.png'
	}
}

fn reload_image(linear bool) image.Image {
	return image.Image{
		...image.Image.new_fill(2, 1, [u8(255), 128, 0, 255, 255, 128, 255, 255], .rgba8_unorm)
		sampler: image.ImageSampler{
			is_default: false
			descriptor: image.ImageSamplerDescriptor{
				min_filter: if linear { .linear } else { .nearest }
				mag_filter: if linear { .linear } else { .nearest }
			}
		}
	}
}

fn reload_quad() mesh.Mesh {
	mut m := mesh.Mesh.new(.triangle_list, image.RenderAssetUsages{})
	m.insert_attribute(mesh.attribute_position, mesh.float32x3([
		[f32(-1), -1, 0]!,
		[f32(1), -1, 0]!,
		[f32(1), 1, 0]!,
		[f32(-1), -1, 0]!,
		[f32(1), 1, 0]!,
		[f32(-1), 1, 0]!,
	]))
	// A constant UV1=.5 selects the right texel with nearest filtering and
	// averages the two texels with linear filtering. No mip/derivative ambiguity.
	m.insert_attribute(mesh.attribute_uv_0, mesh.float32x2([][2]f32{len: 6, init: [
		f32(0.5),
		0.5,
	]!}))
	m.insert_attribute(mesh.attribute_uv_1, mesh.float32x2([][2]f32{len: 6, init: [
		f32(0.5),
		0.5,
	]!}))
	m.insert_attribute(mesh.attribute_normal, mesh.float32x3([][3]f32{len: 6, init: [
		f32(0),
		0,
		1,
	]!}))
	m.insert_attribute(mesh.attribute_tangent, mesh.float32x4([][4]f32{len: 6, init: [
		f32(1),
		0,
		0,
		1,
	]!}))
	m.insert_attribute(mesh.attribute_color, mesh.float32x4([][4]f32{len: 6, init: [
		f32(1),
		1,
		1,
		1,
	]!}))
	return m
}

fn main() {
	os.mkdir_all('build') or { panic(err) }
	for after in [false, true] { os.rm(reload_path(after)) or {} }
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:        'Live StandardMaterial sampler replacement'
				resolution:   window.WindowResolution.new(320, 240)
				present_mode: if os.getenv('VOLERY_PROBE_NO_VSYNC') == '1' {
					.immediate
				} else {
					.auto_vsync
				}
			}
		})
		.add_plugins(input.InputPlugin{}).add_plugins(asset.AssetPlugin{})
		.add_plugins(image.ImagePlugin{}).add_plugins(mesh.MeshPlugin{})
		.add_plugins(camera.CameraPlugin{}).add_plugins(render.RenderPlugin{})
		.add_plugins(pbr.PbrPlugin{}).add_plugins(sdl.SdlPlugin{})
		.add_systems(app.startup, ecs.system(SetupReload{}))
		.add_systems(app.update, ecs.system(CaptureReload{}))
	a.insert_resource(ReloadProbe{})
	a.insert_resource(light.GlobalAmbientLight{ brightness: 0 })
	a.run()
	ctx := render.context()
	assert ctx.views.len == 1 && ctx.views[0].hdr
	for after in [false, true] {
		bytes := os.read_bytes(reload_path(after)) or { panic('missing reload screenshot: ${err}') }
		captured := image.decode(bytes, .png, false) or { panic(err) }
		strength := if after { f32(0.25) } else { f32(0.5) }
		rough := f32(0.6 * 0.6)
		ab := rough * rough
		at := ab + (1 - ab) * strength * strength
		d := pbr.lighting_anisotropic_distribution(at, ab, 1, 0, 0)
		fab := pbr.lighting_f_ab(0.6, 1)
		radiance := 0.04 * (1 + 0.04 * (1 / (fab.x + fab.y) - 1)) * d * 0.25 * 7
		linear := radiance * ctx.views[0].exposure
		assert linear > 0 && linear < 0.95
		srgb := color.linear_rgb(linear, linear, linear).to_srgba()
		expected := int(srgb.red * 255 + 0.5)
		for dy in -2 .. 3 {
			for dx in -2 .. 3 {
				offset := ((int(captured.height) / 2 + dy) * int(captured.width) + int(captured.width) / 2 + dx) * 4
				for channel in 0 .. 3 {
					delta := int(captured.data[offset + channel]) - expected
					assert stdmath.abs(delta) <= 4, 'reload after=${after}: got${captured.data[offset + channel]}, expected${expected}'
				}
			}
		}
	}
	println('STANDARD_MATERIAL_RELOAD_PASS: current image/sampler, unchanged material revision and prepared UB3')
}

struct SetupReload {
mut:
	commands  ecs.Commands
	probe     ecs.ResMut[ReloadProbe]
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
	images    ecs.ResMut[asset.Assets[image.Image]]
}

fn (mut s SetupReload) run() ! {
	image_handle := s.images.get_mut().add(reload_image(false))
	material := s.materials.get_mut().add(pbr.StandardMaterial{
		base_color:           color.linear_rgb(0, 0, 0)
		perceptual_roughness: 0.6
		anisotropy_strength:  0.5
		anisotropy_texture:   pbr.MaterialTexture{ handle: image_handle, channel: .uv1 }
	})
	s.probe.get_mut().image = image_handle
	s.probe.get_mut().material = material
	quad := s.meshes.get_mut().add(reload_quad())
	s.commands.spawn(mesh.Mesh3d{quad}).insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{material})
	s.commands.spawn(light.DirectionalLight{ illuminance: 7 })
	cam := s.commands.spawn(camera.Camera3d{})
	cam.insert(transform.from_xyz(0, 0, 5))
	cam.insert(camera.Projection.from_orthographic(camera.OrthographicProjection{
		scaling_mode: camera.ScalingMode{ kind: .fixed, a: 4, b: 3 }
	}))
	cam.insert(camera.Camera{ clear_color: camera.clear_custom(color.linear_rgb(0, 0, 0)) })
	cam.insert(camera.Exposure{ ev100: 2 })
	cam.insert(render.Tonemapping.none)
	cam.insert(render.DebandDither.disabled)
	cam.insert(render.Msaa.off)
}

struct CaptureReload {
mut:
	commands  ecs.Commands
	probe     ecs.ResMut[ReloadProbe]
	images    ecs.ResMut[asset.Assets[image.Image]]
	materials ecs.Res[asset.Assets[pbr.StandardMaterial]]
	frames    ecs.Res[app.FrameCount]
	exit      ecs.MessageWriter[app.AppExit]
}

fn (mut s CaptureReload) run() ! {
	frame := s.frames.get().count
	image_handle := s.probe.get().image or { return error('reload image missing') }
	material := s.probe.get().material or { return error('reload material missing') }
	if frame == 12 {
		s.images.get_mut().insert(image_handle.id, reload_image(true))
	}
	if frame == 8 || frame == 20 {
		state := pbr.mesh_material_state()
		assert state.slots.len == 1
		prepared := &state.slots[0]
		assert prepared.bind_group.views.len == 0 && prepared.bind_group.samplers.len == 0
		gpu := render.render_assets[render.GpuImage]().get(image_handle.id) or { return error('reload image not prepared') }
		revision := s.materials.get().revision(material.id) or { return error('material missing') }
		if frame == 8 {
			s.probe.get_mut().material_revision = revision
			s.probe.get_mut().immutable_uniform = prepared.uniforms[0].bytes.clone()
			s.probe.get_mut().view_id = gpu.texture.view.id
			// Keep the exact enum check without pinned-V's missing imported
			// enum assertion-stringifier emission.
			assert int(gpu.sampler.descriptor.mag_filter) == int(image.FilterMode.nearest)
		} else {
			assert revision == s.probe.get().material_revision
			assert prepared.uniforms[0].bytes == s.probe.get().immutable_uniform
			assert gpu.texture.view.id != s.probe.get().view_id
			assert int(gpu.sampler.descriptor.mag_filter) == int(image.FilterMode.linear)
		}
		s.commands.spawn(render.Screenshot{ path: reload_path(frame == 20) })
	}
	if frame >= 26 { s.exit.write(app.AppExit.success()) }
}
