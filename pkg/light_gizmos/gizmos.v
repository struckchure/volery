// Ported from preserved Phase 6–7 light_gizmos/gizmos.v; CPU-only bridge.
module light_gizmos

import math as stdmath
import volery.pkg.app
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.gizmos
import volery.pkg.light
import volery.pkg.math
import volery.pkg.shape
import volery.pkg.transform

// Explicit opt-in; enabled=false overrides global all_lights.
pub struct LightGizmo {
pub:
	enabled      bool   = true
	config_group string = 'light'
}

// required supplies the transform and inherited visibility needed to draw a
// marked light after hierarchy propagation.
pub fn (marker LightGizmo) required() []ecs.Required {
	return [ecs.require(transform.Transform{}), ecs.require(camera.Visibility.inherited)]
}

pub struct LightGizmoConfig {
pub:
	all_lights         bool
	directional_length f32 = 1
}

// Installs all required CPU plugins, without a renderer or material dependency.
pub struct LightGizmoPlugin {}

// build installs missing CPU dependencies and schedules light geometry after
// transform and visibility propagation, before gizmo frame capture.
pub fn (plugin LightGizmoPlugin) build(mut a app.App) {
	if !a.is_plugin_added[transform.TransformPlugin]() {
		a.add_plugins(transform.TransformPlugin{})
	}
	if !a.is_plugin_added[camera.VisibilityPlugin]() {
		a.add_plugins(camera.VisibilityPlugin{})
	}
	if !a.is_plugin_added[gizmos.GizmoPlugin]() {
		a.add_plugins(gizmos.GizmoPlugin{})
	}
	a.init_resource[light_gizmos.LightGizmoConfig]()
	a.add_systems(app.post_update, ecs.system(DrawLightGizmos{})
		.in_set(ecs.set(gizmos.GizmoSystems.draw))
		.after(ecs.set(transform.TransformSystems.propagate))
		.after(ecs.set(camera.VisibilitySystems.visibility_propagate)))
}

struct DrawLightGizmos {
mut:
	world ecs.WorldAccess
}

fn (mut s DrawLightGizmos) run() ! {
	mut world := s.world.get_mut()
	options := world.resource[light_gizmos.LightGizmoConfig]()
	directional := world.register_component[light.DirectionalLight]()
	point := world.register_component[light.PointLight]()
	spot := world.register_component[light.SpotLight]()
	rect := world.register_component[light.RectLight]()
	mut slot := 0
	for kind, id in [directional, point, spot, rect] {
		for entity in world.entities_with_id(id) {
			marker := world.get[light_gizmos.LightGizmo](entity) or {
				if !options.all_lights { continue }
				&LightGizmo{}
			}
			if !marker.enabled { continue }
			if visibility := world.get[camera.Visibility](entity) {
				if visibility == .hidden { continue }
			}
			if inherited := world.get[camera.InheritedVisibility](entity) {
				if !inherited.visible { continue }
			}
			// Physical range/radius ignore scale. Normalize local -Z to keep
			// directional and spot dimensions in world meters under hierarchy.
			pose := if global := world.get[transform.GlobalTransform](entity) {
				global.affine.to_affine3()
			} else {
				math.affine3t_identity[f32]()
			}
			position := pose.transform_point3(math.Vec3{})
			if !position.is_finite() { continue }
			mut physical_pose := math.affine3t_from_translation[f32](position)
			if kind == 3 {
				// Bevy's `rect_light_gizmo`: the light's rotation, no scale.
				x := pose.transform_vector3(math.Vec3{1, 0, 0}).try_normalize() or { continue }
				y := pose.transform_vector3(math.Vec3{0, 1, 0}).try_normalize() or { continue }
				z := x.cross(y).try_normalize() or { continue }
				physical_pose = math.affine3_from_mat4(math.mat4_from_cols_array([x.x, x.y, x.z,
					f32(0), y.x, y.y, y.z, 0, z.x, z.y, z.z, 0, position.x, position.y, position.z,
					1]!))
			} else if kind != 1 {
				direction := pose.transform_vector3(math.Vec3{0, 0, -1})
				if !direction.is_finite() { continue }
				unit := direction.try_normalize() or { continue }
				up := if stdmath.abs(unit.y) > 0.99 { math.Vec3{0, 0, 1} } else { math.vec3_y }
				physical_pose = math.affine3_from_mat4(math.mat4_look_to_rh(position, unit, up).inverse())
			}
			// Stage each light atomically; invalid inputs cannot leave partial paths.
			mut staging := gizmos.GizmoFrame{}
			staging_configs := gizmos.GizmoConfigStore{}
			mut local := gizmos.new(mut staging, &staging_configs).with_transform(physical_pose)
			if kind == 0 {
				data := world.get[light.DirectionalLight](entity) or { continue }
				if !valid_color(data.color) || !finite(data.illuminance) || data.illuminance < 0
					|| !finite(options.directional_length) || options.directional_length <= 0 {
					continue
				}
				local.arrow(math.Vec3{}, math.Vec3{0, 0, -options.directional_length},
					options.directional_length * 0.2, data.color)
			} else if kind == 1 {
				data := world.get[light.PointLight](entity) or { continue }
				if !valid_local(data.color, data.intensity, data.range, data.radius) { continue }
				local.sphere(math.Vec3{}, shape.Sphere{ radius: data.range }, data.color, gizmos.CurveOptions{})
				local.sphere(math.Vec3{}, shape.Sphere{ radius: data.radius }, data.color, gizmos.CurveOptions{})
			} else if kind == 3 {
				data := world.get[light.RectLight](entity) or { continue }
				if !valid_local(data.color, data.intensity, data.range, 0) || !finite(data.width)
					|| !finite(data.height) || data.width <= 0 || data.height <= 0 {
					continue
				}
				// The rectangle in the light plane and an arrow along -Z.
				hw, hh := data.width * 0.5, data.height * 0.5
				corners := [math.Vec3{hw, hh, 0}, math.Vec3{-hw, hh, 0}, math.Vec3{-hw, -hh, 0},
					math.Vec3{hw, -hh, 0}]
				for i in 0 .. 4 {
					local.line(corners[i], corners[(i + 1) % 4], data.color)
				}
				local.arrow(math.Vec3{}, math.Vec3{0, 0, -0.6}, 0.15, data.color)
			} else {
				data := world.get[light.SpotLight](entity) or { continue }
				if !valid_local(data.color, data.intensity, data.range, data.radius) { continue }
				data.cone() or { continue }
				for angle in [data.inner_angle, data.outer_angle] {
					radius := data.range * f32(stdmath.sin(angle))
					center := math.Vec3{0, 0, -data.range * f32(stdmath.cos(angle))}
					local.circle(center, radius, data.color, gizmos.CurveOptions{})
					for edge in [math.Vec3{radius, 0, 0}, math.Vec3{-radius, 0, 0},
						math.Vec3{0, radius, 0}, math.Vec3{0, -radius, 0}] {
						local.line(math.Vec3{}, center + edge, data.color)
					}
				}
				local.line(math.Vec3{}, math.Vec3{0, 0, -data.range}, data.color)
				local.sphere(math.Vec3{}, shape.Sphere{ radius: data.radius }, data.color, gizmos.CurveOptions{})
			}
			asset := staging.snapshot(gizmos.default_group)
			if asset.segments.any(!it.start.is_finite() || !it.end.is_finite()) { continue }
			style := world.resource[gizmos.GizmoConfigStore]().get(marker.config_group)
			if !style.enabled { continue }
			layers := world.get[camera.RenderLayers](entity) or { &camera.RenderLayers{} }
			// Bounded reusable slots; never accumulate one config per entity id.
			group := 'light:auto:${slot}'
			slot++
			mut configs := world.resource_mut[gizmos.GizmoConfigStore]()
			configs.get_mut().set(group, gizmos.GizmoConfig{ ...style, render_layers: *layers })
			mut frame := world.resource_mut[gizmos.GizmoFrame]()
			mut output := gizmos.new(mut frame.get_mut(), configs.get_mut()).with_group(group)
			output.draw_asset(&asset)
		}
	}
}

fn valid_color(tint color.Color) bool {
	c := tint.to_linear()
	return math.Vec4{c.red, c.green, c.blue, c.alpha}.is_finite()
}

fn finite(value f32) bool {
	return !stdmath.is_nan(value) && !stdmath.is_inf(value, 0)
}

fn valid_local(tint color.Color, intensity f32, range f32, radius f32) bool {
	return valid_color(tint) && finite(intensity) && intensity >= 0
		&& finite(range) && range >= 0 && finite(radius) && radius >= 0
}
