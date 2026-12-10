// Module camera is Volery's counterpart of Bevy 0.20.1's `bevy_camera`:
// cameras, projections, render targets, visibility and CPU frustum
// culling. Spec: docs/phases/phase-05-window-input-render-core.md.
module camera

import volery.pkg.asset
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.math
import volery.pkg.math.ops
import volery.pkg.shape
import volery.pkg.transform

// Viewport is the part of the target a camera draws to, in physical pixels
// (Bevy's `Viewport`).
pub struct Viewport {
pub mut:
	physical_position math.UVec2
	physical_size     math.UVec2 = math.UVec2{1, 1}
	depth_min         f32
	depth_max         f32 = 1
}

// ClearColorConfigKind says how a camera clears its target.
pub enum ClearColorConfigKind {
	default_color // use the `ClearColor` resource
	custom        // use `ClearColorConfig.color`
	none          // do not clear
}

// ClearColorConfig is Bevy's `ClearColorConfig` enum.
pub struct ClearColorConfig {
pub:
	kind  ClearColorConfigKind
	color color.Color = color.srgb_u8(43, 44, 47)
}

// clear_custom returns the config clearing to `c`.
pub fn clear_custom(c color.Color) ClearColorConfig {
	return ClearColorConfig{
		kind:  .custom
		color: c
	}
}

// ClearColor is the default clear colour (Bevy's `ClearColor` resource,
// default sRGB (43, 44, 47)).
pub struct ClearColor {
pub mut:
	color color.Color = color.srgb_u8(43, 44, 47)
}

// BlendState is how a camera's output blends onto its target (wgpu's
// `BlendState`, the presets Bevy uses).
pub enum BlendState {
	replace
	alpha_blending
	premultiplied_alpha_blending
}

// CameraOutputMode says whether a camera writes its output to the target
// (Bevy's `CameraOutputMode`): `write` with an optional blend state and
// clear colour, or `skip`.
pub struct CameraOutputMode {
pub:
	skip        bool
	blend_state ?BlendState
	clear_color ClearColorConfig = ClearColorConfig{
		kind: .none
	}
}

// MsaaWriteback says when the main texture is written back to the MSAA
// texture (Bevy's `MsaaWriteback`).
pub enum MsaaWriteback {
	auto
	off
	always
}

// RenderTargetInfo is the target's physical size and scale factor.
pub struct RenderTargetInfo {
pub mut:
	physical_size math.UVec2
	scale_factor  f32 = 1
}

// SubCameraView makes a camera render one part of a larger view (Bevy's
// `SubCameraView`): only the part of the whole image given by `size` and
// `offset`, relative to `full_size`, is projected to the camera's viewport.
//
// With four 1920x1080 monitors in a 2x2 grid, one camera per monitor and a
// whole image of 3840x2160, the cameras use `full_size` 3840x2160, `size`
// 1920x1080 and the offsets (0, 0), (1920, 0), (0, 1080) and (1920, 1080).
// Only the ratios matter: `full_size` 32x18, `size` 16x9 and an offset of
// (16, 9) give the last camera the same image.
pub struct SubCameraView {
pub mut:
	// full_size is the size of the entire camera view.
	full_size math.UVec2 = math.UVec2{1, 1}
	// offset is the sub view's top-left corner in the entire view.
	offset math.Vec2
	// size is the size of the sub view.
	size math.UVec2 = math.UVec2{1, 1}
}

// same_sub_camera_view reports whether two optional sub views are equal.
fn same_sub_camera_view(a ?SubCameraView, b ?SubCameraView) bool {
	if x := a {
		if y := b {
			return x.full_size == y.full_size && x.offset == y.offset && x.size == y.size
		}
		return false
	}
	return b == none
}

// ComputedCameraValues are the values `camera_system` keeps up to date.
pub struct ComputedCameraValues {
pub mut:
	clip_from_view    math.Mat4 = math.mat4_identity
	target_info       ?RenderTargetInfo
	old_viewport_size ?math.UVec2
	// old_sub_camera_view is the sub view `clip_from_view` was computed for.
	old_sub_camera_view ?SubCameraView
}

// Camera is a view into the world (Bevy's `Camera` component). It requires
// a frustum, visible entities, a transform, visibility and a render target.
pub struct Camera {
pub mut:
	viewport       ?Viewport
	order          int
	is_active      bool = true
	computed       ComputedCameraValues
	output_mode    CameraOutputMode
	msaa_writeback MsaaWriteback
	clear_color    ClearColorConfig
	invert_culling bool
	// sub_camera_view, when set, makes this camera a sub camera of a larger
	// view (see `SubCameraView`).
	sub_camera_view ?SubCameraView
}

// required returns the components a camera requires.
pub fn (c Camera) required() []ecs.Required {
	return [ecs.require(Frustum{}), ecs.require(VisibleEntities{}), ecs.require(transform.Transform{}),
		ecs.require(Visibility.inherited), ecs.require(RenderTarget{})]
}

// to_logical converts a physical size to logical pixels.
pub fn (c &Camera) to_logical(physical math.UVec2) ?math.Vec2 {
	t := c.computed.target_info?
	return math.Vec2{f32(physical.x) / t.scale_factor, f32(physical.y) / t.scale_factor}
}

// physical_viewport_size returns the viewport's size, or the target's.
pub fn (c &Camera) physical_viewport_size() ?math.UVec2 {
	if v := c.viewport {
		return v.physical_size
	}
	return c.physical_target_size()
}

// physical_target_size returns the target's physical size, if known.
pub fn (c &Camera) physical_target_size() ?math.UVec2 {
	t := c.computed.target_info?
	return t.physical_size
}

// logical_viewport_size returns the viewport's size in logical pixels.
pub fn (c &Camera) logical_viewport_size() ?math.Vec2 {
	return c.to_logical(c.physical_viewport_size()?)
}

// logical_viewport_rect returns the viewport's rectangle in logical pixels.
pub fn (c &Camera) logical_viewport_rect() ?math.Rect {
	mut min := math.UVec2{0, 0}
	if v := c.viewport {
		min = v.physical_position
	}
	size := c.physical_viewport_size()?
	lmin := c.to_logical(min)?
	lmax := c.to_logical(math.UVec2{min.x + size.x, min.y + size.y})?
	return math.Rect{lmin, lmax}
}

// target_scaling_factor returns the target's scale factor, if known.
pub fn (c &Camera) target_scaling_factor() ?f32 {
	t := c.computed.target_info?
	return t.scale_factor
}

// clip_from_view returns the projection matrix `camera_system` computed.
pub fn (c &Camera) clip_from_view() math.Mat4 {
	return c.computed.clip_from_view
}

// viewport_to_ndc converts a logical viewport position to NDC x and y.
pub fn (c &Camera) viewport_to_ndc(p math.Vec2) !math.Vec2 {
	r := c.logical_viewport_rect() or { return error('NoViewportSize') }
	s := r.size()
	x := (p.x - r.min.x) / s.x * 2 - 1
	y := (p.y - r.min.y) / s.y * 2 - 1
	return math.Vec2{x, -y}
}

// viewport_to_world_2d returns the world position under a logical
// viewport position of a 2D camera (Bevy's `viewport_to_world_2d`): the
// origin of the ray `viewport_to_world` casts.
pub fn (c &Camera) viewport_to_world_2d(camera_transform &transform.GlobalTransform, p math.Vec2) !math.Vec2 {
	ray := c.viewport_to_world(camera_transform, p)!
	return math.vec2(ray.origin.x, ray.origin.y)
}

// viewport_to_world returns the ray through a logical viewport position
// (Bevy's `viewport_to_world`).
pub fn (c &Camera) viewport_to_world(camera_transform &transform.GlobalTransform, p math.Vec2) !shape.Ray3d {
	ndc := c.viewport_to_ndc(p)!
	view_from_clip := c.computed.clip_from_view.inverse()
	near := view_from_clip.project_point3a(math.vec3a(ndc.x, ndc.y, 1))
	far := view_from_clip.project_point3a(math.vec3a(ndc.x, ndc.y, 1.1920929e-07))
	origin := camera_transform.affine.transform_point3a(near).to_vec3()
	dir := camera_transform.affine.transform_vector3a(far - near).to_vec3()
	d := math.dir3(dir) or { return error('InvalidData') }
	return shape.Ray3d{origin, d}
}

// world_to_ndc converts a world position to NDC, or none when it cannot
// be projected.
pub fn (c &Camera) world_to_ndc(camera_transform &transform.GlobalTransform, p math.Vec3) ?math.Vec3 {
	clip_from_world := c.computed.clip_from_view * math.mat4_from_affine3a(camera_transform.affine.inverse())
	ndc := clip_from_world.project_point3a(math.vec3a(p.x, p.y, p.z)).to_vec3()
	if !ndc.is_finite() {
		return none
	}
	return ndc
}

// world_to_viewport converts a world position to a logical viewport
// position, failing behind the near plane or past the far plane.
pub fn (c &Camera) world_to_viewport(camera_transform &transform.GlobalTransform, p math.Vec3) !math.Vec2 {
	r := c.logical_viewport_rect() or { return error('NoViewportSize') }
	ndc := c.world_to_ndc(camera_transform, p) or { return error('InvalidData') }
	if ndc.z < 0 {
		return error('PastFarPlane')
	}
	if ndc.z > 1 {
		return error('PastNearPlane')
	}
	s := r.size()
	return math.Vec2{(ndc.x + 1) / 2 * s.x + r.min.x, (1 - ndc.y) / 2 * s.y + r.min.y}
}

// RenderTargetKind says what a camera draws to.
pub enum RenderTargetKind {
	window
	image
	none
}

// RenderTarget is what a camera draws to (Bevy's `RenderTarget`
// component): a window (`window` none means the primary window), an
// image, or nothing.
pub struct RenderTarget {
pub mut:
	kind         RenderTargetKind
	window       ?ecs.Entity
	image        asset.Handle[image.Image]
	scale_factor f32 = 1
}

// render_target_image returns a target drawing to `h`.
pub fn render_target_image(h asset.Handle[image.Image]) RenderTarget {
	return RenderTarget{
		kind:  .image
		image: h
	}
}

// render_target_window returns a target drawing to window entity `e`.
pub fn render_target_window(e ecs.Entity) RenderTarget {
	return RenderTarget{
		kind:   .window
		window: e
	}
}

// Camera3d marks a 3D camera (Bevy's `Camera3d`); it requires a `Camera`
// and a perspective `Projection`.
pub struct Camera3d {
pub mut:
	depth_load_op_clear ?f32 = f32(0)
	depth_texture_usage u32
}

// required returns the components a 3D camera requires.
pub fn (c Camera3d) required() []ecs.Required {
	return [ecs.require(Camera{}), ecs.require(Projection{}), ecs.require(camera.Exposure{})]
}

// Camera2d marks a 2D camera (Bevy's `Camera2d`); it requires a `Camera`
// and the 2D orthographic `Projection`.
pub struct Camera2d {}

// required returns the components a 2D camera requires.
pub fn (c Camera2d) required() []ecs.Required {
	return [ecs.require(Camera{}),
		ecs.require(Projection.from_orthographic(OrthographicProjection.default_2d()))]
}

// Exposure is a camera's exposure in EV100 (Bevy's `Exposure`, default
// 9.7, a sunlit scene's blender value).
pub struct Exposure {
pub mut:
	ev100 f32 = 9.7
}

// exposure returns the multiplier for `ev100` (Bevy's `exposure`).
pub fn (e Exposure) exposure() f32 {
	return f32(1) / (f32(1.2) * pow2(e.ev100))
}

fn pow2(x f32) f32 {
	return ops.exp2(x)
}

// PhysicalCameraParameters are a physical camera's settings (Bevy's
// `PhysicalCameraParameters`), used by depth of field and exposure.
pub struct PhysicalCameraParameters {
pub mut:
	// aperture_f_stops is the f-number.
	aperture_f_stops f32 = 1.0
	// shutter_speed_s is the shutter speed in seconds.
	shutter_speed_s f32 = 1.0 / 125.0
	// sensitivity_iso is the film speed.
	sensitivity_iso f32 = 100.0
	// sensor_height is the height of the image sensor in meters; focal
	// length is derived from it and the field of view. The default, 18.66 mm,
	// is the Super 35 format.
	sensor_height f32 = 0.01866
}

// ev100 returns the EV100 of these settings (Bevy's `ev100`).
pub fn (p PhysicalCameraParameters) ev100() f32 {
	return ops.log2(p.aperture_f_stops * p.aperture_f_stops * 100.0 / (p.shutter_speed_s * p.sensitivity_iso))
}
