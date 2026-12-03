module sprite

import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.math
import volery.pkg.picking
import volery.pkg.shape
import volery.pkg.transform

// Bevy 0.20's `compute_pixel_space_point_*` tests (`bevy_sprite/src/sprite.rs`)
// and the sprite backend on a hand-built ray.

fn px(s Sprite, img ?&image.Image, x f32, y f32) (math.Vec2, bool) {
	return s.compute_pixel_space_point(math.vec2(x, y), img, none)
}

fn check(s Sprite, img ?&image.Image, x f32, y f32, want_x f32, want_y f32, ok bool) {
	got, inside := px(s, img, x, y)
	assert got == math.vec2(want_x, want_y), 'at (${x}, ${y})'
	assert inside == ok, 'at (${x}, ${y})'
}

fn test_compute_pixel_space_point_for_regular_sprite() {
	img := image.Image.new(5, 10, .rgba8_unorm)
	s := Sprite{}
	check(s, &img, -2, -4.5, 0.5, 9.5, true)
	check(s, &img, 0, 0, 2.5, 5, true)
	check(s, &img, 0, 4.5, 2.5, 0.5, true)
	check(s, &img, 3, 0, 5.5, 5, false)
	check(s, &img, -3, 0, -0.5, 5, false)
}

fn test_compute_pixel_space_point_for_color_sprite() {
	// No image: a 1x1 texture stretched to the custom size.
	s := Sprite{
		custom_size: math.vec2(50, 100)
	}
	got, ok := px(s, none, -20, -40)
	assert ok && math.vec2(f32(0.1), 0.9).abs_diff_eq(got, 1e-6)
	got2, ok2 := px(s, none, 0, 10)
	assert ok2 && math.vec2(f32(0.5), 0.4).abs_diff_eq(got2, 1e-6)
	got3, ok3 := px(s, none, 75, 100)
	assert !ok3 && got3 == math.vec2(2, -0.5)
}

fn test_compute_pixel_space_point_for_sprite_with_anchor_bottom_left() {
	img := image.Image.new(5, 10, .rgba8_unorm)
	s := Sprite{
		anchor: anchor_bottom_left
	}
	check(s, &img, 0.5, 9.5, 0.5, 0.5, true)
	check(s, &img, 2.5, 5, 2.5, 5, true)
	check(s, &img, 2.5, 9.5, 2.5, 0.5, true)
	check(s, &img, 5.5, 5, 5.5, 5, false)
	check(s, &img, -0.5, 5, -0.5, 5, false)
}

fn test_compute_pixel_space_point_for_sprite_with_anchor_top_right() {
	img := image.Image.new(5, 10, .rgba8_unorm)
	s := Sprite{
		anchor: anchor_top_right
	}
	check(s, &img, -4.5, -0.5, 0.5, 0.5, true)
	check(s, &img, -2.5, -5, 2.5, 5, true)
	check(s, &img, -2.5, -0.5, 2.5, 0.5, true)
	check(s, &img, 0.5, -5, 5.5, 5, false)
	check(s, &img, -5.5, -5, -0.5, 5, false)
}

fn test_compute_pixel_space_point_for_sprite_with_flips() {
	img := image.Image.new(5, 10, .rgba8_unorm)
	fx := Sprite{
		flip_x: true
		anchor: anchor_bottom_left
	}
	check(fx, &img, 0.5, 9.5, 4.5, 0.5, true)
	check(fx, &img, 2.5, 5, 2.5, 5, true)
	check(fx, &img, 5.5, 5, -0.5, 5, false)
	fy := Sprite{
		flip_y: true
		anchor: anchor_top_right
	}
	check(fy, &img, -4.5, -0.5, 0.5, 9.5, true)
	check(fy, &img, -2.5, -0.5, 2.5, 9.5, true)
	check(fy, &img, 0.5, -5, 5.5, 5, false)
}

// backend_world has an orthographic camera at the origin looking down -z on a
// 100x100 viewport of window `win`, the mouse at the viewport's centre, and the
// ray through it in `RayMap`.
fn setup_backend(mut w ecs.World) ecs.Entity {
	w.init_resource[SpritePickingSettings]()
	w.init_resource[picking.PointerMap]()
	win := w.spawn(PickWin{})
	cam := w.spawn(camera.Camera{
		computed: camera.ComputedCameraValues{
			target_info: camera.RenderTargetInfo{
				physical_size: math.UVec2{100, 100}
			}
		}
	})
	w.insert(cam, camera.render_target_window(win)) or { panic(err) }
	w.insert(cam, camera.Projection.from_orthographic(camera.OrthographicProjection.default_2d())) or {
		panic(err)
	}
	w.insert(cam, transform.GlobalTransform{}) or { panic(err) }
	w.spawn(picking.PointerSpawn{picking.pointer_mouse, picking.pointer_location(picking.Location{
		target:   picking.window_target(win)
		position: math.vec2(50, 50)
	})})
	mut rm := picking.RayMap{}
	rm.map << picking.RayEntry{picking.RayId{cam, picking.pointer_mouse}, shape.Ray3d{math.vec3(0,
		0, 1000), math.dir3(math.vec3(0, 0, -1)) or { panic('dir') }}}
	w.insert_resource(rm)
	return cam
}

struct PickWin {}

fn spawn_sprite(mut w ecs.World, z f32, size f32, pickable picking.Pickable) ecs.Entity {
	e := w.spawn(Sprite{
		custom_size: math.vec2(size, size)
	})
	w.insert(e, transform.GlobalTransform.from(transform.from_xyz(0, 0, z))) or { panic(err) }
	w.insert(e, camera.view_visibility_visible) or { panic(err) }
	w.insert(e, pickable) or { panic(err) }
	return e
}

fn test_sprite_backend_picks_front_to_back_and_blocks() {
	mut w := ecs.World.new()
	cam := setup_backend(mut w)
	back := spawn_sprite(mut w, 0, 10, picking.Pickable{})
	front := spawn_sprite(mut w, 5, 10, picking.Pickable{
		should_block_lower: false
	})
	spawn_sprite(mut w, 9, 0, picking.Pickable{}) // zero size: never hit
	no_pickable := w.spawn(Sprite{
		custom_size: math.vec2(10, 10)
	})
	w.insert(no_pickable, transform.GlobalTransform.from(transform.from_xyz(0, 0, 7))) or {
		panic(err)
	}
	w.insert(no_pickable, camera.view_visibility_visible) or { panic(err) }
	hits := sprite_picking(w)
	assert hits.len == 1
	assert hits[0].order == 0
	assert hits[0].picks.map(it.entity) == [front, back]
	// Depth is the distance from the near plane: the nearer sprite is shallower.
	assert hits[0].picks[0].hit.depth < hits[0].picks[1].hit.depth
	assert hits[0].picks[0].hit.camera == cam
	// A blocking front sprite hides the back one.
	w.insert(front, picking.Pickable{}) or { panic(err) }
	assert sprite_picking(w)[0].picks.map(it.entity) == [front]
}

fn test_sprite_backend_alpha_threshold() {
	mut a := app.App.new()
	a.add_plugins(SpritePlugin{})
	mut w := a.world_mut()
	setup_backend(mut w)
	mut images := asset.Assets[image.Image]{
		store: w.resource[asset.Assets[image.Image]]().store
	}
	// A 2x2 image, all transparent; the pointer is over texel (1, 1).
	h := images.add(image.Image.new(2, 2, .rgba8_unorm))
	e := spawn_sprite(mut w, 0, 10, picking.Pickable{})
	mut sm := w.get_mut[Sprite](e) or { panic('none') }
	sm.get_mut().image = h
	assert sprite_picking(w)[0].picks.len == 0, 'transparent texel is not hit'
	mut st := w.resource_mut[SpritePickingSettings]()
	st.get_mut().picking_mode = .bounding_box
	assert sprite_picking(w)[0].picks.map(it.entity) == [e], 'bounding box ignores alpha'
	st.get_mut().picking_mode = .alpha_threshold
	mut img := images.get_mut(h.id) or { panic('none') }
	img.data[(1 * 2 + 1) * 4 + 3] = 255
	assert sprite_picking(w)[0].picks.map(it.entity) == [e], 'opaque texel is hit'
	// Without its image loaded a sprite counts as opaque, as in Bevy.
	images.remove(h.id) or {}
	assert sprite_picking(w)[0].picks.map(it.entity) == [e]
}
