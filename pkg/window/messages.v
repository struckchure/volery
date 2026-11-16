module window

import volery.pkg.ecs
import volery.pkg.input
import volery.pkg.math

// WindowResized is a change of a window's logical size (Bevy's
// `WindowResized`).
pub struct WindowResized {
pub:
	window ecs.Entity
	width  f32
	height f32
}

// RequestRedraw asks a reactive app for an update (Bevy's
// `RequestRedraw`).
pub struct RequestRedraw {}

// WindowCreated is sent once the OS window of an entity exists (Bevy's
// `WindowCreated`).
pub struct WindowCreated {
pub:
	window ecs.Entity
}

// WindowCloseRequested is a click on the close button (Bevy's
// `WindowCloseRequested`).
pub struct WindowCloseRequested {
pub:
	window ecs.Entity
}

// WindowClosed is sent after a window entity was despawned (Bevy's
// `WindowClosed`).
pub struct WindowClosed {
pub:
	window ecs.Entity
}

// WindowClosing is sent when a window was marked `ClosingWindow` (Bevy's
// `WindowClosing`).
pub struct WindowClosing {
pub:
	window ecs.Entity
}

// WindowDestroyed is sent once the OS window is gone (Bevy's
// `WindowDestroyed`).
pub struct WindowDestroyed {
pub:
	window ecs.Entity
}

// CursorMoved is a cursor move over a window, in logical pixels (Bevy's
// `CursorMoved`).
pub struct CursorMoved {
pub:
	window   ecs.Entity
	position math.Vec2
	delta    ?math.Vec2
}

// str prints like Bevy's `Debug`.
pub fn (c CursorMoved) str() string {
	d := if v := c.delta { 'Some(${input.debug_vec2(v)})' } else { 'None' }
	return 'CursorMoved { window: ${c.window}, position: ${input.debug_vec2(c.position)}, delta: ${d} }'
}

// CursorEntered is the cursor entering a window (Bevy's `CursorEntered`).
pub struct CursorEntered {
pub:
	window ecs.Entity
}

// CursorLeft is the cursor leaving a window (Bevy's `CursorLeft`).
pub struct CursorLeft {
pub:
	window ecs.Entity
}

// ImePreedit is text being composed (Bevy's `Ime::Preedit`).
pub struct ImePreedit {
pub:
	window ecs.Entity
	value  string
	cursor ?[2]int
}

// ImeCommit is composed text (Bevy's `Ime::Commit`).
pub struct ImeCommit {
pub:
	window ecs.Entity
	value  string
}

// ImeEnabled is the IME turning on (Bevy's `Ime::Enabled`).
pub struct ImeEnabled {
pub:
	window ecs.Entity
}

// ImeDisabled is the IME turning off (Bevy's `Ime::Disabled`).
pub struct ImeDisabled {
pub:
	window ecs.Entity
}

// Ime is an input method event (Bevy's `Ime`).
pub type Ime = ImeCommit | ImeDisabled | ImeEnabled | ImePreedit

// WindowFocused is a window gaining or losing focus (Bevy's
// `WindowFocused`).
pub struct WindowFocused {
pub:
	window  ecs.Entity
	focused bool
}

// WindowOccluded is a window becoming hidden or visible (Bevy's
// `WindowOccluded`).
pub struct WindowOccluded {
pub:
	window   ecs.Entity
	occluded bool
}

// WindowScaleFactorChanged is a change of a window's effective scale
// factor (Bevy's `WindowScaleFactorChanged`).
pub struct WindowScaleFactorChanged {
pub:
	window       ecs.Entity
	scale_factor f64
}

// WindowBackendScaleFactorChanged is the OS reporting a scale factor
// (Bevy's `WindowBackendScaleFactorChanged`).
pub struct WindowBackendScaleFactorChanged {
pub:
	window       ecs.Entity
	scale_factor f64
}

// DroppedFile is a file dropped on a window.
pub struct DroppedFile {
pub:
	window   ecs.Entity
	path_buf string
}

// HoveredFile is a file dragged over a window.
pub struct HoveredFile {
pub:
	window   ecs.Entity
	path_buf string
}

// HoveredFileCanceled is a drag leaving a window without a drop.
pub struct HoveredFileCanceled {
pub:
	window ecs.Entity
}

// FileDragAndDrop is a drag-and-drop event (Bevy's `FileDragAndDrop`).
pub type FileDragAndDrop = DroppedFile | HoveredFile | HoveredFileCanceled

// str prints like Bevy's `Debug`.
pub fn (f FileDragAndDrop) str() string {
	return match f {
		DroppedFile { 'DroppedFile { window: ${f.window}, path_buf: "${f.path_buf}" }' }
		HoveredFile { 'HoveredFile { window: ${f.window}, path_buf: "${f.path_buf}" }' }
		HoveredFileCanceled { 'HoveredFileCanceled { window: ${f.window} }' }
	}
}

// WindowMoved is a window moving, in physical pixels (Bevy's
// `WindowMoved`).
pub struct WindowMoved {
pub:
	window   ecs.Entity
	position math.IVec2
}

// WindowThemeChanged is the OS theme changing (Bevy's
// `WindowThemeChanged`).
pub struct WindowThemeChanged {
pub:
	window ecs.Entity
	theme  WindowTheme
}

// AppLifecycle is the app's lifecycle on mobile platforms (Bevy's
// `AppLifecycle`).
pub enum AppLifecycle {
	idle
	running
	will_suspend
	suspended
	will_resume
}

// is_active reports whether the app is running or about to change state.
pub fn (l AppLifecycle) is_active() bool {
	return l in [.running, .will_suspend, .will_resume]
}

// WindowEvent is every window and input message in one stream, in the
// order the backend received them (Bevy's `WindowEvent`).
pub type WindowEvent = AppLifecycle
	| CursorEntered
	| CursorLeft
	| CursorMoved
	| FileDragAndDrop
	| Ime
	| RequestRedraw
	| WindowBackendScaleFactorChanged
	| WindowCloseRequested
	| WindowCreated
	| WindowDestroyed
	| WindowFocused
	| WindowMoved
	| WindowOccluded
	| WindowResized
	| WindowScaleFactorChanged
	| WindowThemeChanged
	| input.MouseButtonInput
	| input.MouseMotion
	| input.MouseWheel
	| input.PinchGesture
	| input.RotationGesture
	| input.DoubleTapGesture
	| input.PanGesture
	| input.TouchInput
	| input.KeyboardInput
	| input.KeyboardFocusLost
