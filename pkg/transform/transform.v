// Module transform is Bevy's `bevy_transform`: `Transform` (local),
// `GlobalTransform` (world) and their propagation down the `ChildOf`
// hierarchy in `PostUpdate`, skipping subtrees where nothing changed
// (Bevy's static-scene optimisation).
module transform

import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.math
import volery.pkg.reflect

// Transform is an entity's position, rotation and scale relative to its
// parent (Bevy's `Transform`). Adding it adds `GlobalTransform`.
pub struct Transform {
pub mut:
	translation math.Vec3
	rotation    math.Quat = math.quat_identity
	scale       math.Vec3 = math.vec3_one
}

// identity is the transform that changes nothing.
pub const identity = Transform{}

// required makes `Transform` require `GlobalTransform` (Bevy's
// `#[require(GlobalTransform, TransformTreeChanged)]`).
pub fn (t Transform) required() []ecs.Required {
	return [ecs.require(GlobalTransform{}), ecs.require(TransformTreeChanged{})]
}

// from_xyz returns a translation.
pub fn from_xyz(x f32, y f32, z f32) Transform {
	return Transform{
		translation: math.Vec3{x, y, z}
	}
}

// from_translation returns a translation.
pub fn from_translation(t math.Vec3) Transform {
	return Transform{
		translation: t
	}
}

// from_rotation returns a rotation.
pub fn from_rotation(r math.Quat) Transform {
	return Transform{
		rotation: r
	}
}

// from_scale returns a scale.
pub fn from_scale(s math.Vec3) Transform {
	return Transform{
		scale: s
	}
}

// from_matrix decomposes an affine matrix.
pub fn from_matrix(m math.Mat4) Transform {
	s, r, t := math.affine3a_from_mat4(m).to_scale_rotation_translation()
	return Transform{t, r, s}
}

// with_translation returns `t` with a new translation.
pub fn (t Transform) with_translation(v math.Vec3) Transform {
	return Transform{
		...t
		translation: v
	}
}

// with_rotation returns `t` with a new rotation.
pub fn (t Transform) with_rotation(r math.Quat) Transform {
	return Transform{
		...t
		rotation: r
	}
}

// with_scale returns `t` with a new scale.
pub fn (t Transform) with_scale(s math.Vec3) Transform {
	return Transform{
		...t
		scale: s
	}
}

// looking_at returns `t` rotated so -Z points at `target`, with `up`
// (Bevy's `looking_at`).
pub fn (t Transform) looking_at(target math.Vec3, up math.Vec3) Transform {
	mut out := t
	out.look_at(target, up)
	return out
}

// looking_to returns `t` rotated so -Z points along `dir`.
pub fn (t Transform) looking_to(dir math.Vec3, up math.Vec3) Transform {
	mut out := t
	out.look_to(dir, up)
	return out
}

// look_at rotates the transform so -Z points at `target`.
pub fn (mut t Transform) look_at(target math.Vec3, up math.Vec3) {
	t.look_to(target - t.translation, up)
}

// look_to rotates the transform so -Z points along `dir`; a zero `dir`
// or one parallel to `up` keeps a usable rotation, as in Bevy.
pub fn (mut t Transform) look_to(dir math.Vec3, up math.Vec3) {
	back := dir.neg().try_normalize() or { math.vec3_z }
	up_n := up.try_normalize() or { math.vec3_y }
	right0 := up_n.cross(back).try_normalize() or { up_n.any_orthonormal_vector() }
	up2 := back.cross(right0)
	t.rotation = math.quat_from_mat3(math.mat3_from_cols(right0, up2, back))
}

// local_x is the transform's local +X in world space.
pub fn (t &Transform) local_x() math.Vec3 {
	return t.rotation.mul_vec3(math.vec3_x)
}

// local_y is the transform's local +Y.
pub fn (t &Transform) local_y() math.Vec3 {
	return t.rotation.mul_vec3(math.vec3_y)
}

// local_z is the transform's local +Z.
pub fn (t &Transform) local_z() math.Vec3 {
	return t.rotation.mul_vec3(math.vec3_z)
}

// forward is -Z (Bevy's `forward`).
pub fn (t &Transform) forward() math.Vec3 {
	return t.local_z().neg()
}

// back is +Z.
pub fn (t &Transform) back() math.Vec3 {
	return t.local_z()
}

// right is +X.
pub fn (t &Transform) right() math.Vec3 {
	return t.local_x()
}

// left is -X.
pub fn (t &Transform) left() math.Vec3 {
	return t.local_x().neg()
}

// up is +Y.
pub fn (t &Transform) up() math.Vec3 {
	return t.local_y()
}

// down is -Y.
pub fn (t &Transform) down() math.Vec3 {
	return t.local_y().neg()
}

// rotate applies `r` after the current rotation (world axes).
pub fn (mut t Transform) rotate(r math.Quat) {
	t.rotation = (r * t.rotation)
}

// rotate_x rotates around the world X axis.
pub fn (mut t Transform) rotate_x(angle f32) {
	t.rotate(math.quat_from_rotation_x(angle))
}

// rotate_y rotates around the world Y axis.
pub fn (mut t Transform) rotate_y(angle f32) {
	t.rotate(math.quat_from_rotation_y(angle))
}

// rotate_z rotates around the world Z axis.
pub fn (mut t Transform) rotate_z(angle f32) {
	t.rotate(math.quat_from_rotation_z(angle))
}

// rotate_local applies `r` in local space.
pub fn (mut t Transform) rotate_local(r math.Quat) {
	t.rotation = t.rotation * r
}

// rotate_local_x rotates around the local X axis.
pub fn (mut t Transform) rotate_local_x(angle f32) {
	t.rotate_local(math.quat_from_rotation_x(angle))
}

// rotate_local_y rotates around the local Y axis.
pub fn (mut t Transform) rotate_local_y(angle f32) {
	t.rotate_local(math.quat_from_rotation_y(angle))
}

// rotate_local_z rotates around the local Z axis.
pub fn (mut t Transform) rotate_local_z(angle f32) {
	t.rotate_local(math.quat_from_rotation_z(angle))
}

// rotate_around rotates the transform around `point` by `r`.
pub fn (mut t Transform) rotate_around(point math.Vec3, r math.Quat) {
	t.translation = point + r.mul_vec3(t.translation - point)
	t.rotate(r)
}

// translate_around moves the translation around `point` by `r`.
pub fn (mut t Transform) translate_around(point math.Vec3, r math.Quat) {
	t.translation = point + r.mul_vec3(t.translation - point)
}

// compute_affine returns the transform as an affine matrix.
pub fn (t &Transform) compute_affine() math.Affine3A {
	return math.affine3a_from_scale_rotation_translation(t.scale, t.rotation, t.translation)
}

// to_matrix returns the transform as a 4×4 matrix.
pub fn (t &Transform) to_matrix() math.Mat4 {
	return math.mat4_from_scale_rotation_translation(t.scale, t.rotation, t.translation)
}

// mul_transform composes `t` (parent) with `child`.
pub fn (t Transform) mul_transform(child Transform) Transform {
	return Transform{
		translation: t.transform_point(child.translation)
		rotation:    t.rotation * child.rotation
		scale:       t.scale * child.scale
	}
}

// transform_point applies the transform to a point.
pub fn (t &Transform) transform_point(p math.Vec3) math.Vec3 {
	return t.rotation.mul_vec3(p * t.scale) + t.translation
}

// is_finite reports whether every component is finite.
pub fn (t &Transform) is_finite() bool {
	return t.translation.is_finite() && t.rotation.is_finite() && t.scale.is_finite()
}

// GlobalTransform is an entity's world-space transform, computed by
// propagation (Bevy's `GlobalTransform`, an `Affine3A`).
pub struct GlobalTransform {
pub mut:
	// A constructor on a literal, not `math.affine3a_identity` or
	// `math.vec3_one`: in larger module graphs the pinned V drops a const
	// whose only use is a cross-module field default (undeclared C
	// identifier).
	affine math.Affine3A = math.affine3a_from_scale(math.Vec3{1, 1, 1})
}

// GlobalTransform.from returns the global transform of a root transform.
pub fn GlobalTransform.from(t Transform) GlobalTransform {
	return GlobalTransform{t.compute_affine()}
}

// global_from_xyz returns a translation.
pub fn global_from_xyz(x f32, y f32, z f32) GlobalTransform {
	return GlobalTransform{math.affine3a_from_translation(math.Vec3{x, y, z})}
}

// translation returns the world position.
pub fn (g &GlobalTransform) translation() math.Vec3 {
	return g.affine.translation.to_vec3()
}

// to_scale_rotation_translation decomposes the transform.
pub fn (g &GlobalTransform) to_scale_rotation_translation() (math.Vec3, math.Quat, math.Vec3) {
	return g.affine.to_scale_rotation_translation()
}

// rotation returns the world rotation.
pub fn (g &GlobalTransform) rotation() math.Quat {
	_, r, _ := g.affine.to_scale_rotation_translation()
	return r
}

// scale returns the world scale.
pub fn (g &GlobalTransform) scale() math.Vec3 {
	s, _, _ := g.affine.to_scale_rotation_translation()
	return s
}

// compute_transform returns the equivalent `Transform`.
pub fn (g &GlobalTransform) compute_transform() Transform {
	s, r, t := g.affine.to_scale_rotation_translation()
	return Transform{t, r, s}
}

// mul_transform composes the global transform with a local one.
pub fn (g &GlobalTransform) mul_transform(t Transform) GlobalTransform {
	return GlobalTransform{g.affine * t.compute_affine()}
}

// transform_point applies the transform to a point.
pub fn (g &GlobalTransform) transform_point(p math.Vec3) math.Vec3 {
	return g.affine.transform_point3(p)
}

// forward is the world -Z direction.
pub fn (g &GlobalTransform) forward() math.Vec3 {
	return g.affine.transform_vector3(math.vec3_z).neg().normalize()
}

// right is the world +X direction.
pub fn (g &GlobalTransform) right() math.Vec3 {
	return g.affine.transform_vector3(math.vec3_x).normalize()
}

// up is the world +Y direction.
pub fn (g &GlobalTransform) up() math.Vec3 {
	return g.affine.transform_vector3(math.vec3_y).normalize()
}

// reparented_to returns the `Transform` that keeps this global transform
// under parent `parent`.
pub fn (g &GlobalTransform) reparented_to(parent &GlobalTransform) Transform {
	rel := GlobalTransform{parent.affine.inverse() * g.affine}
	return rel.compute_transform()
}

// TransformTreeChanged marks subtrees whose transforms changed (Bevy's
// marker for the static-scene optimisation).
pub struct TransformTreeChanged {}

// TransformSystems are the transform system sets (Bevy's enum).
pub enum TransformSystems {
	propagate
}

// TransformPlugin propagates transforms in `PostUpdate` (and once in
// `PostStartup`, as Bevy does).
pub struct TransformPlugin {}

// build registers the transform types for reflection and adds the
// propagation system.
pub fn (p TransformPlugin) build(mut a app.App) {
	a.register_type[Transform]()
	a.register_type[GlobalTransform]()
	a.add_systems(app.post_startup, ecs.system(PropagateTransforms{}).in_set(ecs.set(TransformSystems.propagate)))
	a.add_systems(app.post_update, ecs.system(PropagateTransforms{}).in_set(ecs.set(TransformSystems.propagate)))
}

// to_ron writes the global transform as Bevy does: a tuple of the twelve
// affine floats, column by column.
pub fn (g GlobalTransform) to_ron() reflect.Value {
	cols := g.affine.to_cols_array()
	return reflect.tuple_value('', [reflect.tuple_value('', cols[..].map(reflect.number(reflect.float32_text(it))))])
}

// from_ron reads the twelve affine floats.
pub fn (mut g GlobalTransform) from_ron(v reflect.Value) ! {
	inner := if v.items.len == 1 && v.items[0].kind == .tuple { v.items[0] } else { v }
	if inner.items.len != 12 {
		return error('GlobalTransform: expected 12 floats')
	}
	mut a := [12]f32{}
	for i in 0 .. 12 {
		a[i] = f32(inner.items[i].as_f64()!)
	}
	g.affine = math.affine3a_from_cols_array(a)
}
