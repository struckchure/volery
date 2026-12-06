// Module window is Bevy's `bevy_window`: the backend-independent `Window`
// component and `CursorOptions`, the window messages, `WindowPlugin` with
// its exit conditions, and `SurfaceHandles`, the native handles the render
// side presents to. The backend (`volery.sdl`) creates the OS windows and
// writes the messages.
module window

import volery.pkg.ecs
import volery.pkg.math

// default_window_title is the title of a default `Window`.
pub const default_window_title = 'App'

// PrimaryWindow marks the app's main window (Bevy's `PrimaryWindow`).
pub struct PrimaryWindow {}

// ClosingWindow marks a window that will be despawned next frame (Bevy's
// `ClosingWindow`).
pub struct ClosingWindow {}

// PresentMode is how frames are presented (Bevy's `PresentMode`).
pub enum PresentMode {
	auto_vsync
	auto_no_vsync
	fifo
	fifo_relaxed
	immediate
	mailbox
}

// MonitorCurrent is the monitor the window is on (Bevy's
// `MonitorSelection::Current`).
pub struct MonitorCurrent {}

// MonitorPrimary is the primary monitor (Bevy's `MonitorSelection::Primary`).
pub struct MonitorPrimary {}

// MonitorIndex is the monitor at `index` in the backend's list (Bevy's
// `MonitorSelection::Index`).
pub struct MonitorIndex {
pub:
	index int
}

// MonitorEntity is the monitor with this `Monitor` entity (Bevy's
// `MonitorSelection::Entity`).
pub struct MonitorEntity {
pub:
	entity ecs.Entity
}

// MonitorSelection picks a monitor (Bevy's `MonitorSelection`).
pub type MonitorSelection = MonitorCurrent | MonitorEntity | MonitorIndex | MonitorPrimary

// VideoModeCurrent keeps the monitor's current video mode (Bevy's
// `VideoModeSelection::Current`).
pub struct VideoModeCurrent {}

// VideoModeSelection picks the video mode of exclusive fullscreen (Bevy's
// `VideoModeSelection`): the current one or a specific `VideoMode`.
pub type VideoModeSelection = VideoMode | VideoModeCurrent

// Windowed is a normal window (Bevy's `WindowMode::Windowed`).
pub struct Windowed {}

// BorderlessFullscreen covers a monitor with a borderless window at the
// monitor's current mode (Bevy's `WindowMode::BorderlessFullscreen`).
pub struct BorderlessFullscreen {
pub:
	monitor MonitorSelection = MonitorCurrent{}
}

// Fullscreen is exclusive fullscreen on a monitor with a video mode
// (Bevy's `WindowMode::Fullscreen`). Without a matching mode the backend
// falls back to borderless fullscreen and logs a warning, as Bevy does.
pub struct Fullscreen {
pub:
	monitor    MonitorSelection   = MonitorCurrent{}
	video_mode VideoModeSelection = VideoModeCurrent{}
}

// WindowMode is windowed or fullscreen (Bevy's `WindowMode`).
pub type WindowMode = BorderlessFullscreen | Fullscreen | Windowed

// is_windowed reports whether the mode is `Windowed`.
pub fn (m WindowMode) is_windowed() bool {
	return m is Windowed
}

// CompositeAlphaMode is how a window's alpha composites with the desktop
// (Bevy's `CompositeAlphaMode`). macOS and Linux honour any non-opaque mode
// on a transparent window; D3D11 has no transparent swapchain without
// DirectComposition, so its windows stay opaque.
pub enum CompositeAlphaMode {
	auto
	opaque
	pre_multiplied
	post_multiplied
	inherit
}

// PanGestureTouches is the touch count range of a pan gesture (Bevy's
// `recognize_pan_gesture: Option<(u8, u8)>`).
pub struct PanGestureTouches {
pub:
	min u8
	max u8
}

// WindowLevel is the stacking of a window (Bevy's `WindowLevel`).
pub enum WindowLevel {
	normal
	always_on_bottom
	always_on_top
}

// WindowTheme is light or dark decorations (Bevy's `WindowTheme`).
pub enum WindowTheme {
	light
	dark
}

// WindowPositionAutomatic leaves the position to the OS.
pub struct WindowPositionAutomatic {}

// WindowPositionCentered centres the window on a monitor.
pub struct WindowPositionCentered {
pub:
	monitor MonitorSelection = MonitorCurrent{}
}

// WindowPositionAt places the window's top left at a physical position.
pub struct WindowPositionAt {
pub:
	position math.IVec2
}

// WindowPosition is where a window is (Bevy's `WindowPosition`).
pub type WindowPosition = WindowPositionAt | WindowPositionAutomatic | WindowPositionCentered

// WindowResolution is a window's size (Bevy's `WindowResolution`):
// physical pixels and a scale factor from the OS, with an optional
// override. Logical size = physical size / scale factor.
pub struct WindowResolution {
mut:
	physical_width        u32 = 1280
	physical_height       u32 = 720
	scale_factor_override ?f32
	scale_factor          f32 = 1.0
}

// WindowResolution.new returns a resolution of `w` × `h` physical pixels.
pub fn WindowResolution.new(w u32, h u32) WindowResolution {
	return WindowResolution{
		physical_width:  w
		physical_height: h
	}
}

// with_scale_factor_override returns the resolution with an override.
pub fn (r WindowResolution) with_scale_factor_override(f f32) WindowResolution {
	mut n := r
	n.scale_factor_override = f
	return n
}

// width is the logical width.
pub fn (r &WindowResolution) width() f32 {
	return f32(r.physical_width) / r.scale_factor()
}

// height is the logical height.
pub fn (r &WindowResolution) height() f32 {
	return f32(r.physical_height) / r.scale_factor()
}

// size is the logical size.
pub fn (r &WindowResolution) size() math.Vec2 {
	return math.vec2(r.width(), r.height())
}

// physical_width is the width in physical pixels.
pub fn (r &WindowResolution) physical_width() u32 {
	return r.physical_width
}

// physical_height is the height in physical pixels.
pub fn (r &WindowResolution) physical_height() u32 {
	return r.physical_height
}

// physical_size is the size in physical pixels.
pub fn (r &WindowResolution) physical_size() math.UVec2 {
	return math.UVec2{r.physical_width, r.physical_height}
}

// scale_factor is the override if set, else the OS's factor.
pub fn (r &WindowResolution) scale_factor() f32 {
	if f := r.scale_factor_override {
		return f
	}
	return r.scale_factor
}

// base_scale_factor is the OS's scale factor.
pub fn (r &WindowResolution) base_scale_factor() f32 {
	return r.scale_factor
}

// scale_factor_override returns the override, if any.
pub fn (r &WindowResolution) scale_factor_override() ?f32 {
	return r.scale_factor_override
}

// set sets the logical size.
pub fn (mut r WindowResolution) set(w f32, h f32) {
	sf := r.scale_factor()
	r.set_physical_resolution(u32(w * sf), u32(h * sf))
}

// set_physical_resolution sets the physical size.
pub fn (mut r WindowResolution) set_physical_resolution(w u32, h u32) {
	r.physical_width = w
	r.physical_height = h
}

// set_scale_factor sets the OS's scale factor (backends call it).
pub fn (mut r WindowResolution) set_scale_factor(f f32) {
	r.scale_factor = f
}

// set_scale_factor_and_apply_to_physical_size sets the OS's scale factor
// and scales the physical size by it (used at window creation).
pub fn (mut r WindowResolution) set_scale_factor_and_apply_to_physical_size(f f32) {
	r.scale_factor = f
	r.physical_width = u32(f32(r.physical_width) * f)
	r.physical_height = u32(f32(r.physical_height) * f)
}

// set_scale_factor_override sets or clears the override.
pub fn (mut r WindowResolution) set_scale_factor_override(f ?f32) {
	r.scale_factor_override = f
}

// WindowResizeConstraints bounds a window's logical size (Bevy's
// `WindowResizeConstraints`).
pub struct WindowResizeConstraints {
pub mut:
	min_width  f32 = 180
	min_height f32 = 120
	max_width  f32 = math.f32_infinity
	max_height f32 = math.f32_infinity
}

// check_constraints returns the constraints with minimums of at least 1
// and maximums no smaller than the minimums.
pub fn (c WindowResizeConstraints) check_constraints() WindowResizeConstraints {
	mut n := c
	if n.min_width < 1 {
		n.min_width = 1
	}
	if n.min_height < 1 {
		n.min_height = 1
	}
	if n.max_width < n.min_width {
		n.max_width = n.min_width
	}
	if n.max_height < n.min_height {
		n.max_height = n.min_height
	}
	return n
}

// EnabledButtons says which title-bar buttons work (Bevy's
// `EnabledButtons`).
pub struct EnabledButtons {
pub mut:
	minimize bool = true
	maximize bool = true
	close    bool = true
}

// WindowInternal holds requests and state only the backend reads (Bevy's
// `InternalWindowState`).
pub struct WindowInternal {
pub mut:
	maximize_request         ?bool
	minimize_request         ?bool
	drag_move_request        bool
	drag_resize_request      ?math.CompassOctant
	physical_cursor_position ?math.DVec2
}

// take_move_request returns and clears the drag-move request.
pub fn (mut i WindowInternal) take_move_request() bool {
	r := i.drag_move_request
	i.drag_move_request = false
	return r
}

// take_resize_request returns and clears the drag-resize request.
pub fn (mut i WindowInternal) take_resize_request() ?math.CompassOctant {
	r := i.drag_resize_request
	i.drag_resize_request = none
	return r
}

// take_maximize_request returns and clears the maximize request.
pub fn (mut i WindowInternal) take_maximize_request() ?bool {
	r := i.maximize_request
	i.maximize_request = none
	return r
}

// take_minimize_request returns and clears the minimize request.
pub fn (mut i WindowInternal) take_minimize_request() ?bool {
	r := i.minimize_request
	i.minimize_request = none
	return r
}

// Window is an OS window (Bevy's `Window`, the single-window field set).
// Spawn one to open a window; change its fields and the backend applies
// them; despawn it to close it. It requires `CursorOptions`.
pub struct Window {
pub mut:
	title              string = default_window_title
	name               ?string
	present_mode       PresentMode
	mode               WindowMode     = Windowed{}
	position           WindowPosition = WindowPositionAutomatic{}
	resolution         WindowResolution
	resize_constraints WindowResizeConstraints
	resizable          bool = true
	enabled_buttons    EnabledButtons
	decorations        bool = true
	transparent        bool
	// recognize_* turn on the iOS gesture recognizers (Bevy's fields;
	// macOS always reports its trackpad gestures).
	recognize_pinch_gesture     bool
	recognize_rotation_gesture  bool
	recognize_doubletap_gesture bool
	// recognize_pan_gesture enables pans with this many touches.
	recognize_pan_gesture ?PanGestureTouches
	// composite_alpha_mode is how a transparent window blends with what is
	// behind it (Bevy's `CompositeAlphaMode`).
	composite_alpha_mode CompositeAlphaMode
	focused              bool = true
	window_level         WindowLevel
	ime_enabled          bool
	ime_position         math.Vec2
	window_theme         ?WindowTheme
	visible              bool = true
	// fit_canvas_to_parent makes the web canvas fill the page and follow its
	// size (Bevy's `fit_canvas_to_parent`; SDL's fill-document mode, so it
	// fills the whole page rather than a parent element). Web only.
	fit_canvas_to_parent bool
	internal             WindowInternal
}

// required makes `CursorOptions` a required component (Bevy's
// `#[require(CursorOptions)]`).
pub fn (w Window) required() []ecs.Required {
	return [ecs.require(CursorOptions{})]
}

// start_drag_move starts moving the window with the pressed mouse button,
// as if the user grabbed its title bar; call it while the left button is
// down, for example on `just_pressed` (Bevy's `start_drag_move`).
pub fn (mut w Window) start_drag_move() {
	w.internal.drag_move_request = true
}

// start_drag_resize starts resizing the window from the edge or corner
// `direction` with the pressed mouse button, as if the user grabbed the
// window's frame there (Bevy's `start_drag_resize`). Not supported on
// macOS, as in winit.
pub fn (mut w Window) start_drag_resize(direction math.CompassOctant) {
	w.internal.drag_resize_request = direction
}

// set_maximized asks the backend to maximize or restore the window.
pub fn (mut w Window) set_maximized(maximized bool) {
	w.internal.maximize_request = maximized
}

// set_minimized asks the backend to minimize or restore the window.
pub fn (mut w Window) set_minimized(minimized bool) {
	w.internal.minimize_request = minimized
}

// width is the logical width.
pub fn (w &Window) width() f32 {
	return w.resolution.width()
}

// height is the logical height.
pub fn (w &Window) height() f32 {
	return w.resolution.height()
}

// size is the logical size.
pub fn (w &Window) size() math.Vec2 {
	return w.resolution.size()
}

// physical_width is the width in physical pixels.
pub fn (w &Window) physical_width() u32 {
	return w.resolution.physical_width
}

// physical_height is the height in physical pixels.
pub fn (w &Window) physical_height() u32 {
	return w.resolution.physical_height
}

// physical_size is the size in physical pixels.
pub fn (w &Window) physical_size() math.UVec2 {
	return w.resolution.physical_size()
}

// scale_factor is the window's scale factor.
pub fn (w &Window) scale_factor() f32 {
	return w.resolution.scale_factor()
}

// cursor_position is the cursor in logical pixels, none outside the
// window.
pub fn (w &Window) cursor_position() ?math.Vec2 {
	p := w.physical_cursor_position()?
	sf := w.scale_factor()
	return math.vec2(p.x / sf, p.y / sf)
}

// physical_cursor_position is the cursor in physical pixels, none outside
// the window.
pub fn (w &Window) physical_cursor_position() ?math.Vec2 {
	if p := w.internal.physical_cursor_position {
		if p.x >= 0 && p.y >= 0 && p.x < f64(w.physical_width()) && p.y < f64(w.physical_height()) {
			return math.vec2(f32(p.x), f32(p.y))
		}
	}
	return none
}

// set_cursor_position stores the cursor position in logical pixels.
pub fn (mut w Window) set_cursor_position(p ?math.Vec2) {
	if v := p {
		sf := f64(w.scale_factor())
		w.internal.physical_cursor_position = math.dvec2(f64(v.x) * sf, f64(v.y) * sf)
	} else {
		w.internal.physical_cursor_position = none
	}
}

// set_physical_cursor_position stores the cursor position in physical
// pixels.
pub fn (mut w Window) set_physical_cursor_position(p ?math.DVec2) {
	w.internal.physical_cursor_position = p
}
