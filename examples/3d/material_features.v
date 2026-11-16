// material_features: `StandardMaterial` features (selected with
// VOLERY_MATERIAL_FEATURE) on real images and meshes.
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
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.pbr
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.transform
import volery.pkg.window

const feature_capture = 'build/material-feature.png'

fn feature_case() string {
	name := os.getenv('VOLERY_MATERIAL_FEATURE')
	return if name == '' { 'base' } else { name }
}

fn feature_inputs() pbr.StandardMaterial {
	name := feature_case()
	return pbr.StandardMaterial{
		base_color:                     if name in ['base', 'uv1', 'uv_transform', 'parallax',
			'lightmap'] {
			color.color_white
		} else if name in ['specular_bevy', 'specular_khronos', 'anisotropy', 'coat'] {
			color.linear_rgb(0, 0, 0)
		} else {
			color.linear_rgba(0.3, 0.5, 0.7, if name in ['emissive', 'a2c'] {
				f32(0.5)
			} else {
				f32(1)
			})
		}
		unlit:                          name in ['base', 'uv1', 'uv_transform', 'parallax', 'a2c']
		metallic:                       if name in ['normal', 'mr', 'occlusion'] {
			f32(0.25)
		} else {
			f32(0)
		}
		perceptual_roughness:           0.6
		normal_map_scale:               0.8
		flip_normal_map_y:              true
		occlusion_strength:             0.75
		anisotropy_strength:            if name == 'anisotropy' { f32(0.5) } else { f32(0) }
		clearcoat:                      if name == 'coat' { f32(0.75) } else { f32(0) }
		clearcoat_perceptual_roughness: 0.6
		specular_texture_encoding:      if name == 'specular_khronos' { .khronos } else { .bevy }
		emissive:                       if name == 'emissive' {
			color.LinearRgba{ red: 0.2, green: 0.4, blue: 0.8, alpha: 0.25 }
		} else {
			color.linear_rgba_black
		}
		alpha_mode:                     if name == 'emissive' {
			.blend
		} else if name == 'a2c' {
			.alpha_to_coverage
		} else {
			.opaque
		}
		parallax_depth_scale:           2
		max_parallax_layer_count:       64
		uv_transform:                   if name == 'uv_transform' {
			math.affine2_from_scale_angle_translation(math.Vec2{0.5, 1}, 0, math.Vec2{0.4, 0})
		} else if name == 'parallax' {
			math.affine2_from_scale_angle_translation(math.Vec2{1, 1}, 0, math.Vec2{0.2, 0})
		} else {
			math.affine2_identity
		}
	}
}

fn feature_image(width u32, bytes []u8) image.Image {
	return image.Image{
		...image.Image.new_fill(width, 1, bytes, .rgba8_unorm)
		sampler: image.ImageSampler{
			is_default: false
			descriptor: image.ImageSamplerDescriptor{ min_filter: .nearest, mag_filter: .nearest }
		}
	}
}

fn feature_quad() mesh.Mesh {
	mut out := mesh.Mesh.new(.triangle_list, image.RenderAssetUsages{})
	out.insert_attribute(mesh.attribute_position, mesh.float32x3([
		[f32(-1), -1, 0]!,
		[f32(1), -1, 0]!,
		[f32(1), 1, 0]!,
		[f32(-1), -1, 0]!,
		[f32(1), 1, 0]!,
		[f32(-1), 1, 0]!,
	]))
	out.insert_attribute(mesh.attribute_uv_0, mesh.float32x2([
		[f32(0), 0]!,
		[f32(1), 0]!,
		[f32(1), 1]!,
		[f32(0), 0]!,
		[f32(1), 1]!,
		[f32(0), 1]!,
	]))
	out.insert_attribute(mesh.attribute_normal, mesh.float32x3([][3]f32{len: 6, init: [
		f32(0),
		0,
		1,
	]!}))
	out.insert_attribute(mesh.attribute_uv_1, mesh.float32x2([][2]f32{len: 6, init: [
		f32(0.75),
		0.5,
	]!}))
	out.insert_attribute(mesh.attribute_tangent, mesh.float32x4([][4]f32{len: 6, init: [
		f32(1),
		0,
		0,
		1,
	]!}))
	out.insert_attribute(mesh.attribute_color, mesh.float32x4([][4]f32{len: 6, init: [
		f32(1),
		1,
		1,
		1,
	]!}))
	return out
}

fn main() {
	name := feature_case()
	assert name in ['base', 'uv1', 'uv_transform', 'normal', 'mr', 'occlusion', 'emissive', 'parallax',
		'specular_bevy', 'specular_khronos', 'anisotropy', 'coat', 'lightmap', 'a2c']
	os.mkdir_all('build') or { panic(err) }
	os.rm(feature_capture) or {}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:        'Full StandardMaterial numeric features'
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
		.add_systems(app.startup, ecs.system(SetupFeatures{}))
		.add_systems(app.update, ecs.system(CaptureFeatures{}))
	a.insert_resource(light.GlobalAmbientLight{
		brightness: if name == 'occlusion' {
			f32(2)
		} else {
			f32(0)
		}
	})
	a.run()
	ctx := render.context()
	assert ctx.views.len == 1 && ctx.views[0].hdr
	view := ctx.views[0]
	mut world := a.world_mut()
	projection := world.get[camera.Projection](view.entity) or { panic('missing projection') }
	data := pbr.extract_physical_lighting(mut world, view.entity, *projection, view.world_from_view) or { panic(err) }
	raw := os.read_bytes(feature_capture) or { panic('missing feature screenshot: ${err}') }
	capture := image.decode(raw, .png, false) or { panic(err) }
	if name == 'lightmap' {
		check_feature_patch(&capture, int(capture.width) / 4, math.Vec3{0.2, 0.4, 0.6}.mul_scalar(view.exposure))
		check_feature_patch(&capture, int(capture.width) * 3 / 4, math.Vec3{153, 51, 26}.div_scalar(255).mul_scalar(view.exposure))
	} else if name == 'a2c' {
		coverage := if view.format.sample_count > 1 { f32(0.5) } else { f32(1) }
		check_feature_patch(&capture, int(capture.width) / 2, math.Vec3{0.3, 0.5, 0.7}.mul_scalar(coverage))
	} else {
		check_feature_patch(&capture, int(capture.width) / 2, feature_expected(data, view.exposure))
	}
	println('STANDARD_MATERIAL_FEATURE_PASS: ${name}')
}

fn feature_expected(data pbr.PhysicalLighting, exposure f32) math.Vec3 {
	name := feature_case()
	m := feature_inputs()
	if name == 'base' { return math.Vec3{128, 64, 192}.div_scalar(255) }
	if name == 'uv1' { return math.Vec3{200, 20, 50}.div_scalar(255) }
	if name == 'uv_transform' { return math.Vec3{200, 20, 50}.div_scalar(255) }
	if name == 'parallax' { return math.Vec3{32, 64, 128}.div_scalar(255) }
	if name == 'emissive' {
		e := math.Vec3{m.emissive.red, m.emissive.green, m.emissive.blue} *
			math.Vec3{128, 64, 255}.div_scalar(255).mul_scalar(0.5)
		// Old semantics: emission scales with material alpha, then ordinary
		// source-alpha blending scales its contribution a second time.
		return pbr.expose_physical_lighting(math.Vec3{}, math.Vec4{e.x, e.y, e.z, m.emissive.alpha}, exposure).mul_scalar(0.5)
	}
	base_color := m.base_color.to_linear()
	base := math.Vec3{base_color.red, base_color.green, base_color.blue}
	n := if name == 'normal' {
		pbr.lighting_mikk_normal(math.Vec3{0, 0, 1}, math.Vec4{1, 0, 0, 1},
			math.Vec3{(128 / f32(255) * 2 - 1) * 0.8, -(191 / f32(255) * 2 - 1) * 0.8, 238 / f32(255) * 2 - 1}, false)
	} else {
		math.Vec3{0, 0, 1}
	}
	if name in ['specular_bevy', 'specular_khronos', 'anisotropy', 'coat'] {
		mut f0 := math.Vec3{0.04, 0.04, 0.04}
		if name.starts_with('specular_') {
			f0 = pbr.lighting_specular_f0(0.5, math.Vec3{1, 1, 1}, 128 / f32(255),
				math.Vec3{128, 255, 64}.div_scalar(255), name == 'specular_khronos', true)
		}
		rough := m.perceptual_roughness * m.perceptual_roughness
		mut distribution := f32(1 / (stdmath.pi * rough * rough))
		if name == 'anisotropy' {
			strength := 0.5 * 128 / f32(255)
			ab := rough * rough
			at := ab + (1 - ab) * strength * strength
			distribution = pbr.lighting_anisotropic_distribution(at, ab, 1, 0, 0)
		}
		fab := pbr.lighting_f_ab(m.perceptual_roughness, 1)
		mut value := (f0 * (math.Vec3{1, 1, 1} + f0.mul_scalar(1 / (fab.x + fab.y) - 1))).mul_scalar(distribution * 0.25)
		if name == 'coat' {
			coat := pbr.lighting_coat_normal_incidence(0.75 * 128 / f32(255), 0.6 * 128 / f32(255))
			value = value.mul_scalar((1 - coat.x) * (1 - coat.x)) + math.Vec3{coat.y, coat.y, coat.y}
		}
		return value.mul_scalar((if name.starts_with('specular_') { f32(50) } else { f32(7) }) * exposure)
	}
	metallic := if name == 'mr' { m.metallic * 64 / f32(255) } else { m.metallic }
	pr := if name == 'mr' {
		m.perceptual_roughness * 128 / f32(255)
	} else {
		m.perceptual_roughness
	}
	radiance := pbr.physical_lighting_reference(data, math.Vec3{}, n, math.Vec3{0, 0, 1}, base, metallic, pr, m.reflectance)
	ao := if name == 'occlusion' { 1 - 0.75 * (1 - 128 / f32(255)) } else { f32(1) }
	return radiance.mul_scalar(exposure * ao)
}

fn check_feature_patch(capture &image.Image, center_x int, expected math.Vec3) {
	assert expected.is_finite() && expected.min_element() >= 0 && expected.max_element() < 0.95, 'feature oracle must retain RGB8 headroom; do not hide HDR errors with display clipping'
	srgb := color.linear_rgb(expected.x, expected.y, expected.z).to_srgba()
	rgb := [int(srgb.red * 255 + 0.5), int(srgb.green * 255 + 0.5), int(srgb.blue * 255 + 0.5)]
	for dy in -2 .. 3 {
		for dx in -2 .. 3 {
			offset := ((int(capture.height) / 2 + dy) * int(capture.width) + center_x + dx) * 4
			for channel in 0 .. 3 {
				delta := int(capture.data[offset + channel]) - rgb[channel]
				assert delta >= -4 && delta <= 4, '${feature_case()} ch${channel}: got${capture.data[offset + channel]}, expected${rgb[channel]}'
			}
		}
	}
}

struct SetupFeatures {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
	images    ecs.ResMut[asset.Assets[image.Image]]
}

fn (mut s SetupFeatures) run() ! {
	name := feature_case()
	mut m := feature_inputs()
	pixel := s.images.get_mut().add(feature_image(1, [u8(128), 64, 192, 255]))
	split := s.images.get_mut().add(feature_image(2, [u8(32), 64, 128, 255, 200, 20, 50, 255]))
	if name == 'base' { m.base_color_texture = pbr.MaterialTexture{ handle: pixel } }
	if name == 'uv1' {
		m.base_color_texture = pbr.MaterialTexture{ handle: split, channel: .uv1 }
	}
	if name == 'uv_transform' {
		m.base_color_texture = pbr.MaterialTexture{ handle: split, transform: math.affine2_from_scale_angle_translation(math.Vec2{1, 1}, 0, math.Vec2{0.1, 0}) }
	}
	if name == 'normal' {
		m.normal_map_texture = pbr.MaterialTexture{
			handle: s.images.get_mut().add(feature_image(1, [
				u8(128),
				191,
				238,
				255,
			]))
		}
	}
	if name == 'mr' {
		m.metallic_roughness_texture = pbr.MaterialTexture{
			handle: s.images.get_mut().add(feature_image(1, [
				u8(255),
				128,
				64,
				255,
			]))
		}
	}
	if name == 'occlusion' {
		m.occlusion_texture = pbr.MaterialTexture{
			handle: s.images.get_mut().add(feature_image(1, [
				u8(128),
				128,
				128,
				255,
			]))
		}
	}
	if name == 'emissive' {
		m.emissive_texture = pbr.MaterialTexture{
			handle: s.images.get_mut().add(feature_image(1, [
				u8(128),
				64,
				255,
				255,
			]))
		}
	}
	if name == 'parallax' {
		m.base_color_texture = pbr.MaterialTexture{ handle: split }
		m.depth_map = pbr.MaterialTexture{ handle: s.images.get_mut().add(image.Image.new_fill(1, 1, [u8(128)], .r8_unorm)) }
	}
	if name.starts_with('specular_') {
		m.specular_texture = pbr.MaterialTexture{
			handle: s.images.get_mut().add(feature_image(1, [
				u8(255),
				255,
				255,
				128,
			]))
		}
		m.specular_color_texture = pbr.MaterialTexture{
			handle: s.images.get_mut().add(feature_image(1, [
				u8(128),
				255,
				64,
				255,
			]))
		}
	}
	if name == 'anisotropy' {
		m.anisotropy_texture = pbr.MaterialTexture{
			handle: s.images.get_mut().add(feature_image(1, [
				u8(255),
				128,
				128,
				255,
			]))
		}
	}
	if name == 'coat' {
		m.clearcoat_texture = pbr.MaterialTexture{
			handle: s.images.get_mut().add(feature_image(1, [
				u8(128),
				255,
				255,
				255,
			]))
		}
		m.clearcoat_roughness_texture = pbr.MaterialTexture{
			handle: s.images.get_mut().add(feature_image(1, [
				u8(255),
				128,
				255,
				255,
			]))
		}
		m.clearcoat_normal_texture = pbr.MaterialTexture{
			handle: s.images.get_mut().add(image.Image.new_fill(1, 1, mesh.float32([
				f32(0.5),
				0.5,
				1,
				1,
			]).data, .rgba32_float))
		}
	}
	quad := s.meshes.get_mut().add(feature_quad())
	material := s.materials.get_mut().add(m)
	if name == 'lightmap' {
		for i in 0 .. 2 {
			tex := if i == 0 { [u8(51), 102, 153, 255] } else { [u8(153), 51, 26, 255] }
			lm := s.images.get_mut().add(feature_image(1, tex))
			entity := s.commands.spawn(mesh.Mesh3d{quad})
			entity.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{material})
			entity.insert(transform.from_xyz(if i == 0 { f32(-1) } else { f32(1) }, 0, 0).with_scale(math.Vec3{0.6, 0.6, 1}))
			entity.insert(pbr.Lightmap{ image: lm })
		}
	} else {
		s.commands.spawn(mesh.Mesh3d{quad}).insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{material})
	}
	if name in ['normal', 'mr', 'specular_bevy', 'specular_khronos', 'anisotropy', 'coat'] {
		entity := s.commands.spawn(light.DirectionalLight{
			illuminance: if name.starts_with('specular_') {
				f32(50)
			} else if name == 'mr' {
				f32(2)
			} else {
				f32(7)
			}
		})
		if name == 'normal' {
			entity.insert(transform.identity.looking_at(math.Vec3{0, -1, -1}, math.Vec3{0, 1, 0}))
		}
	}
	cam := s.commands.spawn(camera.Camera3d{})
	position := if name == 'parallax' { math.Vec3{2, 0, 5} } else { math.Vec3{0, 0, 5} }
	cam.insert(transform.from_translation(position).looking_at(math.Vec3{}, math.Vec3{0, 1, 0}))
	cam.insert(camera.Projection.from_orthographic(camera.OrthographicProjection{ scaling_mode: camera.ScalingMode{ kind: .fixed, a: 4, b: 3 } }))
	cam.insert(camera.Camera{ clear_color: camera.clear_custom(color.linear_rgb(0, 0, 0)) })
	cam.insert(camera.Exposure{ ev100: 2 })
	cam.insert(render.Tonemapping.none)
	cam.insert(render.DebandDither.disabled)
	cam.insert(if os.getenv('VOLERY_PROBE_MSAA') == '4' {
		render.Msaa.sample4
	} else {
		render.Msaa.off
	})
}

struct CaptureFeatures {
mut:
	commands ecs.Commands
	frames   ecs.Res[app.FrameCount]
	exit     ecs.MessageWriter[app.AppExit]
}

fn (mut s CaptureFeatures) run() ! {
	frame := s.frames.get().count
	if frame == 10 {
		if feature_case() == 'a2c' {
			ctx := render.context()
			assert ctx.views.len == 1
			samples := ctx.views[0].format.sample_count
			state := pbr.mesh_material_state()
			assert state.pipelines.len > 0
			for _, pipeline in state.pipelines {
				descriptor := render.pipeline_cache().get_render_pipeline_descriptor(pipeline)
				assert descriptor.multisample.count == samples
				assert descriptor.multisample.alpha_to_coverage_enabled == (samples > 1)
			}
		}
		s.commands.spawn(render.Screenshot{ path: feature_capture })
	}
	if frame >= 16 { s.exit.write(app.AppExit.success()) }
}
