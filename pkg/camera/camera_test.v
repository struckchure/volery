module camera

import math as vmath
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.ecs
import volery.pkg.math
import volery.pkg.math.ops
import volery.pkg.mesh
import volery.pkg.shape
import volery.pkg.transform

// Ports of `bevy_camera` tests: `primitives.rs`, `projection.rs`,
// `visibility/mod.rs`, `visibility/render_layers.rs`, `camera.rs`.

fn hs(x f32, y f32, z f32, w f32) shape.HalfSpace {
	return shape.half_space(math.vec4(x, y, z, w))
}

fn big_frustum() Frustum {
	return frustum([hs(-0.9701, -0.2425, -0.0000, 7.7611), hs(-0.0000, 1.0000, -0.0000, 4.0000),
		hs(-0.0000, -0.2425, -0.9701, 2.9104), hs(-0.0000, -1.0000, -0.0000, 4.0000),
		hs(-0.0000, -0.2425, 0.9701, 2.9104), hs(0.9701, -0.2425, -0.0000, -1.9403)]!)
}

fn small_frustum() Frustum {
	return frustum([hs(-0.9701, -0.2425, -0.0000, 0.7276), hs(-0.0000, 1.0000, -0.0000, 1.0000),
		hs(-0.0000, -0.2425, -0.9701, 0.7276), hs(-0.0000, -1.0000, -0.0000, 1.0000),
		hs(-0.0000, -0.2425, 0.9701, 0.7276), hs(0.9701, -0.2425, -0.0000, 0.7276)]!)
}

fn long_frustum() Frustum {
	return frustum([hs(-0.9998, -0.0222, -0.0000, -1.9543), hs(-0.0000, 1.0000, -0.0000, 45.1249),
		hs(-0.0000, -0.0168, -0.9999, 2.2718), hs(-0.0000, -1.0000, -0.0000, 45.1249),
		hs(-0.0000, -0.0168, 0.9999, 2.2718), hs(0.9998, -0.0222, -0.0000, 7.9528)]!)
}

fn sph(x f32, y f32, z f32, r f32) Sphere {
	return Sphere{math.vec3a(x, y, z), r}
}

fn test_intersects_sphere_cases() {
	assert !big_frustum().intersects_sphere(sph(0.9167, 0, 0, 0.75), true)
	assert big_frustum().intersects_sphere(sph(7.9288, 0, 2.9728, 2), true)
	f := small_frustum()
	assert f.intersects_sphere(sph(0, 0, 0, 3), true) // surrounding
	assert f.intersects_sphere(sph(0, 0, 0, 0.7), true) // contained
	assert f.intersects_sphere(sph(0, 0, 0.9695, 0.7), true) // one plane
	assert f.intersects_sphere(sph(1.2037, 0, 0.9695, 0.7), true) // two planes
	assert f.intersects_sphere(sph(1.2037, -1.0988, 0.9695, 0.7), true) // three planes
	assert !f.intersects_sphere(sph(-1.7020, 0, 0, 0.7), true) // dodges one plane
	assert !long_frustum().intersects_sphere(sph(-4.4889, 46.9021, 0, 0.75), true)
	assert long_frustum().intersects_sphere(sph(-4.9957, 0, -0.7396, 4.4094), true)
}

fn test_sphere_intersects_obb() {
	assert sph(0, 0, 0, 1).intersects_obb(Aabb{math.vec3a_zero, math.vec3a_splat(0.5)},
		math.affine3a_identity)
	assert sph(1, 0, 0, 0).intersects_obb(Aabb{math.vec3a_zero, math.vec3a_x}, math.affine3a_identity)
	assert sph(0, 0, 0, 10).intersects_obb(Aabb{math.vec3a(1, 1, 1), math.vec3a_zero},
		math.affine3a_identity)
	tr := math.affine3a_from_rotation_translation(math.quat_from_rotation_y(f32(vmath.pi)),
		math.Vec3{5, 0, 0})
	assert sph(5, 0, 0, 1).intersects_obb(Aabb{math.vec3a_zero, math.vec3a_zero}, tr)
}

fn test_aabb_enclosing() {
	if _ := Aabb.enclosing([]) {
		assert false
	}
	assert Aabb.enclosing([math.vec3_one])? == Aabb.from_min_max(math.vec3_one, math.vec3_one)
	assert Aabb.enclosing([math.vec3_y, math.vec3_x, math.vec3_z])? == Aabb.from_min_max(math.vec3_zero,
		math.vec3_one)
	assert Aabb.enclosing([math.vec3_neg_x, math.Vec3{2, 0, 0}, math.Vec3{0, -5, 0}, math.vec3_z,
		math.vec3_zero])? == Aabb.from_min_max(math.Vec3{-1, -5, 0}, math.Vec3{2, 0, 1})
}

fn contains_aabb_test_frustum() Frustum {
	p := PerspectiveProjection{
		fov:          f32(vmath.pi / 2)
		aspect_ratio: 1
		near:         1
		far:          100
	}
	g := transform.global_from_xyz(2, 2, 0)
	return compute_frustum(p, &g)
}

fn contains_aabb_test_frustum_with_rotation() Frustum {
	half := ops.sqrt(f32(49.5 * 49.5 * 0.5)) + ops.sqrt(0.5)
	near := f32(50.5) - half
	far := near + 2 * half
	fov := 2 * ops.atan(half / near)
	p := PerspectiveProjection{
		aspect_ratio: 1
		near:         near
		far:          far
		fov:          fov
	}
	return compute_frustum(p, &transform.GlobalTransform{})
}

fn test_aabb_frustum_containment() {
	f := contains_aabb_test_frustum()
	model := math.affine3a_from_translation(math.Vec3{2, 2, -50.5})
	assert f.contains_aabb(Aabb{math.vec3a_zero, math.vec3a(0.99, 0.99, 49.49)}, model)
	assert !f.contains_aabb(Aabb{math.vec3a_zero, math.vec3a(0.99, 0.99, 49.6)}, model)
	assert !f.contains_aabb(Aabb{math.vec3a_zero, math.vec3a(0.99, 0.99, 0.99)}, math.affine3a_from_translation(math.Vec3{0, 0, 49.6}))
	fr := contains_aabb_test_frustum_with_rotation()
	rot := math.affine3a_from_rotation_translation(math.quat_from_rotation_x(f32(vmath.pi / 4)),
		math.Vec3{0, 0, -50.5})
	assert fr.contains_aabb(Aabb{math.vec3a_zero, math.vec3a(0.99, 0.99, 49.49)}, rot)
	assert !fr.contains_aabb(Aabb{math.vec3a_zero, math.vec3a(0.99, 0.99, 49.6)}, rot)
}

fn test_identity_optimized_equivalence() {
	cases := [
		[Aabb{math.vec3a_zero, math.vec3a_splat(1)}, Aabb{}],
	]
	_ = cases
	aabbs := [Aabb{math.vec3a_zero, math.vec3a_splat(1)},
		Aabb{math.vec3a(2, -1, 0.5), math.vec3a(1, 2, 0.5)},
		Aabb{math.vec3a(1, 1, 1), math.vec3a_zero}]
	spaces := [hs(1, 0, 0, -0.5), hs(1, 1, 1, -1), hs(0, 0, 1, -2)]
	for i in 0 .. 3 {
		assert aabbs[i].is_in_half_space(spaces[i], math.affine3a_identity) == aabbs[i].is_in_half_space_identity(spaces[i])
	}
	for fr in [small_frustum(), long_frustum(), big_frustum()] {
		for a in [Aabb{math.vec3a_zero, math.vec3a_splat(0.5)},
			Aabb{math.vec3a(1, 0, 0.5), math.vec3a_splat(0.9)},
			Aabb{math.vec3a_splat(100), math.vec3a_splat(1)}] {
			assert fr.intersects_obb(a, math.affine3a_identity, true, true) == fr.intersects_obb_identity(a)
		}
	}
}

fn test_custom_near_plane_is_respected() {
	d := PerspectiveProjection{}.get_clip_from_view()
	c := PerspectiveProjection{
		near: 0.01
	}.get_clip_from_view()
	assert d != c
	assert c.w_axis.z == f32(0.01)
}

// render_layers.rs

fn test_rendering_mask_sanity() {
	assert RenderLayers.layer(0).blocks == [u64(1)]
	assert RenderLayers.layer(1).blocks == [u64(2)]
	l01 := RenderLayers.layer(0).with(1)
	assert l01.blocks == [u64(3)]
	assert l01.without(0).blocks == [u64(2)]
	l2345 := RenderLayers.layer(0).with(2345)
	assert l2345.blocks.len == 37
	assert l2345.blocks[0] == 1
	assert l2345.blocks[36] == u64(2199023255552)
	assert l2345.intersects(RenderLayers.layer(0))
	assert RenderLayers.layer(1).intersects(RenderLayers.layer(1))
	assert RenderLayers.layer(0).with(3).intersects(RenderLayers.layer(3))
	assert RenderLayers{}.intersects(RenderLayers{})
	assert !RenderLayers.layer(0).intersects(RenderLayers.layer(1))
	assert !RenderLayers.none().intersects(RenderLayers.none())
	assert RenderLayers.from_layers([0, 2, 16, 30]).iter() == [0, 2, 16, 30]
	assert RenderLayers.from_layers([0, 1, 2, 3]).str() == 'RenderLayers([0, 1, 2, 3])'
	tricky := [0, 5, 17, 55, 999, 1025, 1026]
	assert RenderLayers.from_layers(tricky).iter() == tricky
}

fn test_render_layer_ops() {
	a := RenderLayers.from_layers([2, 4, 6])
	b := RenderLayers.from_layers([1, 2, 3, 4, 5])
	many := RenderLayers{[u64(0xffffffffffffffff)]}
	assert a.union(b) == RenderLayers.from_layers([1, 2, 3, 4, 5, 6])
	assert a.intersection(b) == RenderLayers.from_layers([2, 4])
	assert a.symmetric_difference(b) == RenderLayers.from_layers([1, 3, 5, 6])
	assert RenderLayers.none().intersection(many) == RenderLayers.none()
	assert RenderLayers.none().union(many) == many
	assert RenderLayers.none().symmetric_difference(many) == many
}

fn test_render_layer_shrink() {
	l := RenderLayers.from_layers([1, 77])
	assert l.blocks.len == 2
	assert l.without(77).blocks.len == 1
}

fn test_render_layer_iter_no_overflow() {
	assert RenderLayers.from_layers([63]).iter() == [63]
}

// visibility/mod.rs

fn inh_visible(mut a app.App, e ecs.Entity) bool {
	w := a.world()
	return w.get[InheritedVisibility](e) or { panic('no InheritedVisibility') }.get()
}

fn child(mut w ecs.World, parent ecs.Entity, v Visibility) ecs.Entity {
	e := w.spawn(v)
	w.insert(e, ecs.ChildOf{parent}) or { panic(err) }
	return e
}

fn propagate_app() &app.App {
	mut a := app.App.new()
	a.add_systems(app.update, ecs.system(VisibilityPropagate{}))
	return a
}

fn test_visibility_propagation() {
	mut a := propagate_app()
	mut w := a.world_mut()
	root1 := w.spawn(Visibility.hidden)
	r1c1 := child(mut w, root1, .inherited)
	r1c2 := child(mut w, root1, .hidden)
	r1c1g1 := child(mut w, r1c1, .inherited)
	r1c2g1 := child(mut w, r1c2, .inherited)
	root2 := w.spawn(Visibility.inherited)
	r2c1 := child(mut w, root2, .inherited)
	r2c2 := child(mut w, root2, .hidden)
	r2c1g1 := child(mut w, r2c1, .inherited)
	r2c2g1 := child(mut w, r2c2, .inherited)
	a.update()
	for e in [root1, r1c1, r1c2, r1c1g1, r1c2g1] {
		assert !inh_visible(mut a, e)
	}
	assert inh_visible(mut a, root2)
	assert inh_visible(mut a, r2c1)
	assert !inh_visible(mut a, r2c2)
	assert inh_visible(mut a, r2c1g1)
	assert !inh_visible(mut a, r2c2g1)
}

fn test_visibility_propagation_on_parent_change() {
	mut a := propagate_app()
	mut w := a.world_mut()
	parent1 := w.spawn(Visibility.hidden)
	parent2 := w.spawn(Visibility.visible)
	child1 := child(mut w, parent1, .inherited)
	child2 := child(mut w, parent1, .inherited)
	a.update()
	w = a.world_mut()
	w.insert(parent2, Visibility.visible)!
	w.insert(child2, ecs.ChildOf{parent2})!
	a.update()
	assert !inh_visible(mut a, child1)
	assert inh_visible(mut a, child2)
}

fn test_visibility_propagation_on_parent_removed() {
	mut a := propagate_app()
	mut w := a.world_mut()
	parent := w.spawn(Visibility.hidden)
	c := child(mut w, parent, .inherited)
	a.update()
	assert !inh_visible(mut a, c)
	w = a.world_mut()
	w.remove[ecs.ChildOf](c)!
	a.update()
	assert inh_visible(mut a, c)
}

fn test_visibility_propagation_unconditional_visible() {
	mut a := propagate_app()
	mut w := a.world_mut()
	root1 := w.spawn(Visibility.visible)
	r1c1 := child(mut w, root1, .inherited)
	r1c2 := child(mut w, root1, .hidden)
	r1c1g1 := child(mut w, r1c1, .visible)
	r1c2g1 := child(mut w, r1c2, .visible)
	root2 := w.spawn(Visibility.inherited)
	root3 := w.spawn(Visibility.hidden)
	a.update()
	assert inh_visible(mut a, root1)
	assert inh_visible(mut a, r1c1)
	assert !inh_visible(mut a, r1c2)
	assert inh_visible(mut a, r1c1g1)
	assert inh_visible(mut a, r1c2g1)
	assert inh_visible(mut a, root2)
	assert !inh_visible(mut a, root3)
}

fn changed(w &ecs.World, e ecs.Entity) bool {
	id := w.component_id[InheritedVisibility]() or { return false }
	t := w.ticks_by_id(e, id) or { return false }
	return t.is_changed(w.last_change_tick().tick, w.read_change_tick().tick)
}

fn test_visibility_propagation_change_detection() {
	mut w := ecs.World.new()
	mut s := ecs.Schedule.new(ecs.default_schedule_label)
	s.add_systems(ecs.system(VisibilityPropagate{}))
	id1 := w.spawn(Visibility.inherited)
	id2 := child(mut w, id1, .inherited)
	id3 := child(mut w, id2, .hidden)
	id4 := child(mut w, id3, .inherited)
	ids := [id1, id2, id3, id4]
	s.run(mut w)
	w.clear_trackers()
	assert ids.map(changed(w, it)) == [false, false, false, false]
	w.clear_trackers()
	w.insert(id1, Visibility.hidden)!
	s.run(mut w)
	assert ids.map(changed(w, it)) == [true, true, false, false]
	w.clear_trackers()
	s.run(mut w)
	assert ids.map(changed(w, it)) == [false, false, false, false]
	w.clear_trackers()
	w.insert(id3, Visibility.inherited)!
	s.run(mut w)
	assert ids.map(changed(w, it)) == [false, false, false, false]
	w.clear_trackers()
	w.insert(id2, Visibility.visible)!
	s.run(mut w)
	assert ids.map(changed(w, it)) == [false, true, true, true]
	w.clear_trackers()
	s.run(mut w)
	assert ids.map(changed(w, it)) == [false, false, false, false]
}

struct Empty {}

fn test_visibility_propagation_with_invalid_parent() {
	mut w := ecs.World.new()
	mut s := ecs.Schedule.new(ecs.default_schedule_label)
	s.add_systems(ecs.system(VisibilityPropagate{}))
	parent := w.spawn(Empty{})
	c := child(mut w, parent, .inherited)
	s.run(mut w)
	assert w.get[InheritedVisibility](c)?.get()
}

fn test_ensure_visibility_enum_size() {
	assert sizeof(Visibility) == 1
}

struct TestVisibilityClassHook {}

fn (t &TestVisibilityClassHook) on_add(mut dw ecs.DeferredWorld, ctx ecs.HookContext) {
	add_visibility_class[TestVisibilityClassHook](mut dw, ctx)
}

fn (t TestVisibilityClassHook) required() []ecs.Required {
	return [ecs.require(VisibilityClass{})]
}

fn test_add_visibility_class_hook() {
	mut w := ecs.World.new()
	e := w.spawn(TestVisibilityClassHook{})
	assert w.get[VisibilityClass](e)?.ids.len == 1
}

struct ManualMark {
mut:
	on bool
}

struct ObservedChanged {
mut:
	on bool
}

struct MarkItem {
mut:
	v ecs.Mut[ViewVisibility]
}

struct Marker {
mut:
	q    ecs.Query[MarkItem]
	mark ecs.Res[ManualMark]
}

fn (mut s Marker) run() ! {
	if s.mark.get().on {
		for mut it in s.q.iter_mut() {
			set_visible(mut it.v)
		}
	}
}

struct ChangedVV {
	e ecs.Entity
	c ecs.Changed[ViewVisibility]
}

struct Observer {
mut:
	q   ecs.Query[ChangedVV]
	obs ecs.ResMut[ObservedChanged]
}

fn (mut s Observer) run() ! {
	if s.q.iter().collect().len > 0 {
		s.obs.get_mut().on = true
	}
}

fn set_res(mut a app.App, mark bool, obs bool) {
	mut w := a.world_mut()
	mut m := w.resource_mut[ManualMark]()
	m.get_mut().on = mark
	mut o := w.resource_mut[ObservedChanged]()
	o.get_mut().on = obs
}

fn vv(mut a app.App, e ecs.Entity) bool {
	return a.world().get[ViewVisibility](e) or { panic('no ViewVisibility') }.get()
}

fn test_view_visibility_lifecycle() {
	mut a := app.App.new()
	a.add_plugins(asset.AssetPlugin{})
	a.add_plugins(mesh.MeshPlugin{})
	a.add_plugins(transform.TransformPlugin{})
	a.add_plugins(VisibilityPlugin{})
	a.init_resource[ManualMark]()
	a.init_resource[ObservedChanged]()
	a.add_systems(app.post_update, ecs.system(Marker{}).in_set(ecs.set(VisibilitySystems.check_visibility)),
		ecs.system(Observer{}).after(ecs.set(VisibilitySystems.mark_newly_hidden_entities_invisible)))
	mut w := a.world_mut()
	e := w.spawn(view_visibility_hidden)
	a.update()
	set_res(mut a, false, false)
	// Frame 1: nothing.
	a.update()
	assert !vv(mut a, e)
	assert !a.world().resource[ObservedChanged]().on
	// Frame 2: visible.
	set_res(mut a, true, false)
	a.update()
	assert vv(mut a, e)
	assert a.world().resource[ObservedChanged]().on
	// Frame 3: still visible, not changed.
	set_res(mut a, true, false)
	a.update()
	assert vv(mut a, e)
	assert !a.world().resource[ObservedChanged]().on
	// Frame 4: hidden again, changed.
	set_res(mut a, false, false)
	a.update()
	assert !vv(mut a, e)
	assert a.world().resource[ObservedChanged]().on
	// Frame 5: still hidden, not changed.
	set_res(mut a, false, false)
	a.update()
	assert !vv(mut a, e)
	assert !a.world().resource[ObservedChanged]().on
}

// camera.rs

fn make_camera(projection Projection, size math.Vec2) Camera {
	mut p := projection
	vp := Viewport{
		physical_size: math.UVec2{u32(size.x), u32(size.y)}
	}
	mut c := Camera{
		viewport: vp
	}
	c.computed.target_info = RenderTargetInfo{vp.physical_size, 1}
	p.update(size.x, size.y)
	c.computed.clip_from_view = p.get_clip_from_view()
	return c
}

fn close(a math.Vec3, b math.Vec3) bool {
	return (a - b).length() < 1e-3
}

fn test_viewport_to_world_orthographic_3d_returns_forward() {
	t := transform.GlobalTransform{}
	size := math.Vec2{1600, 900}
	c := make_camera(Projection.from_orthographic(OrthographicProjection.default_3d()), size)
	r := c.viewport_to_world(&t, math.Vec2{0, 0})!
	assert close(r.direction.as_vec3(), t.forward())
	assert close(r.origin, math.Vec3{-800, 450, 0})
	r2 := c.viewport_to_world(&t, size)!
	assert close(r2.direction.as_vec3(), t.forward())
	assert close(r2.origin, math.Vec3{800, -450, 0})
}

fn test_viewport_to_world_orthographic_2d_returns_forward() {
	t := transform.GlobalTransform{}
	size := math.Vec2{1600, 900}
	c := make_camera(Projection.from_orthographic(OrthographicProjection.default_2d()), size)
	r := c.viewport_to_world(&t, math.Vec2{0, 0})!
	assert close(r.direction.as_vec3(), t.forward())
	assert close(r.origin, math.Vec3{-800, 450, 1000})
	r2 := c.viewport_to_world(&t, size)!
	assert close(r2.origin, math.Vec3{800, -450, 1000})
}

fn test_viewport_to_world_perspective_center_returns_forward() {
	t := transform.GlobalTransform{}
	size := math.Vec2{1600, 900}
	c := make_camera(Projection{}, size)
	r := c.viewport_to_world(&t, math.Vec2{800, 450})!
	assert close(r.direction.as_vec3(), t.forward())
	assert close(r.origin, t.forward().mul_scalar(0.1))
}

// End to end: a camera culls meshes outside its frustum and on other
// layers.

fn test_camera_culls_meshes() {
	mut a := app.App.new()
	a.add_plugins(asset.AssetPlugin{})
	a.add_plugins(mesh.MeshPlugin{})
	a.add_plugins(transform.TransformPlugin{})
	a.add_plugins(CameraPlugin{})
	mut w := a.world_mut()
	mut ms := w.resource_mut[asset.Assets[mesh.Mesh]]()
	h := ms.get_mut().add(mesh.cuboid(shape.Cuboid{}))
	cam := w.spawn(Camera3d{})
	w.insert(cam, transform.from_xyz(0, 0, 5))!
	w.insert(cam, RenderTarget{
		kind: .none
	})!
	inside := w.spawn(mesh.Mesh3d{h})
	behind := w.spawn(mesh.Mesh3d{h})
	w.insert(behind, transform.from_xyz(0, 0, 20))!
	other := w.spawn(mesh.Mesh3d{h})
	w.insert(other, RenderLayers.layer(1))!
	hidden := w.spawn(mesh.Mesh3d{h})
	w.insert(hidden, Visibility.hidden)!
	a.update()
	w = a.world_mut()
	assert w.get[Aabb](inside) != none
	ve := w.get[VisibleEntities](cam)?
	assert ve.get(visibility_class_id[mesh.Mesh3d]()) == [inside]
	assert w.get[ViewVisibility](inside)?.get()
	assert !w.get[ViewVisibility](behind)?.get()
	assert !w.get[ViewVisibility](other)?.get()
	assert !w.get[ViewVisibility](hidden)?.get()
	assert w.get[Projection](cam)?.is_perspective()
	assert w.get[Frustum](cam)?.half_spaces[0].normal_d() != math.vec4(0, 0, 0, 0)
}
