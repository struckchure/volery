// window_drag_move (Bevy's `examples/window/window_drag_move.rs`): a window
// without decorations that moves or resizes when dragged with the left
// mouse button (`Window.start_drag_move`, `start_drag_resize`). A cycles
// the left-click action (move, resize, nothing); S and D change the resize
// direction. Drag resize is not available on macOS (as in winit) and
// dragging is not on Wayland. Scripted runs press A, D, S and click once,
// logging the action and direction, then exit; `VOLERY_INTERACTIVE=1` opens
// the real window to drag.
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.input
import volery.pkg.log as vlog
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.text
import volery.pkg.ui
import volery.pkg.ui_render
import volery.pkg.window

const log = vlog.target('window_drag_move')

const directions = [math.CompassOctant.north, .north_east, .east, .south_east, .south, .south_west,
	.west, .north_west]

enum LeftClickAction {
	nothing
	move
	resize
}

struct State {
mut:
	action LeftClickAction = .move
	dir    int             = 7
}

struct ActionSpan {}

struct DirSpan {}

fn main() {
	mut a := app.App.new()
	a.insert_resource(State{})
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				decorations: false
			}
		})
		.add_plugins(input.InputPlugin{})
	a.add_plugins(asset.AssetPlugin{})
		.add_plugins(image.ImagePlugin{})
		.add_plugins(mesh.MeshPlugin{})
		.add_plugins(camera.CameraPlugin{})
		.add_plugins(render.RenderPlugin{})
	a.add_plugins(text.TextPlugin{})
		.add_plugins(ui.UiPlugin{})
		.add_plugins(ui_render.UiRenderPlugin{})
		.add_plugins(sdl.SdlPlugin{ script: script() })
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.group([ecs.system(HandleInput{}),
			ecs.system(MoveOrResizeWindows{})]))
		.run()
}

struct Setup {
mut:
	commands ecs.Commands
}

fn (mut s Setup) run() ! {
	s.commands.spawn(camera.Camera3d{})
	panel := s.commands.spawn(ui.Node{
		position_type: .absolute
		padding:       ui.ui_rect_all(ui.px(5))
	})
		.insert(ui.BackgroundColor{color.color_black.with_alpha(0.75)})
		.insert(ui.GlobalZIndex{max_i32})
		.id()
	root := s.commands.spawn(ui.Text{''}).insert(ecs.ChildOf{panel}).id()
	for t in ['Demonstrate drag move and drag resize without window decorations.\n\n', 'Controls:\n',
		'A - change left click action ['] {
		s.commands.spawn(text.TextSpan{t}).insert(ecs.ChildOf{root})
	}
	s.commands.spawn(text.TextSpan{'Move'}).insert(ActionSpan{}).insert(ecs.ChildOf{root})
	s.commands.spawn(text.TextSpan{']\n'}).insert(ecs.ChildOf{root})
	s.commands.spawn(text.TextSpan{'S / D - change resize direction ['}).insert(ecs.ChildOf{root})
	s.commands.spawn(text.TextSpan{'NorthWest'}).insert(DirSpan{}).insert(ecs.ChildOf{root})
	s.commands.spawn(text.TextSpan{']\n'}).insert(ecs.ChildOf{root})
}

struct ActionItem {
	_     ecs.With[ActionSpan]
	not_d ecs.Without[DirSpan]
mut:
	span &text.TextSpan
}

struct DirItem {
	_ ecs.With[DirSpan]
mut:
	span &text.TextSpan
}

fn octant_name(o math.CompassOctant) string {
	return match o {
		.north { 'North' }
		.north_east { 'NorthEast' }
		.east { 'East' }
		.south_east { 'SouthEast' }
		.south { 'South' }
		.south_west { 'SouthWest' }
		.west { 'West' }
		.north_west { 'NorthWest' }
	}
}

fn action_name(a LeftClickAction) string {
	return match a {
		.nothing { 'Nothing' }
		.move { 'Move' }
		.resize { 'Resize' }
	}
}

// HandleInput changes the action and direction (Bevy's `handle_input`).
struct HandleInput {
	keys ecs.Res[input.ButtonInput[input.KeyCode]]
mut:
	state   ecs.ResMut[State]
	actions ecs.Query[ActionItem]
	dirs    ecs.Query[DirItem]
}

fn (mut s HandleInput) run() ! {
	k := s.keys.get()
	mut st := s.state.get_mut()
	if k.just_pressed(.key_a) {
		st.action = match st.action {
			.move { .resize }
			.resize { .nothing }
			.nothing { .move }
		}
		log.info('left click action: ${action_name(st.action)}')
		for mut item in s.actions.iter_mut() {
			item.span.text = action_name(st.action)
		}
	}
	if k.just_pressed(.key_s) || k.just_pressed(.key_d) {
		st.dir = if k.just_pressed(.key_s) {
			(st.dir + directions.len - 1) % directions.len
		} else {
			(st.dir + 1) % directions.len
		}
		name := octant_name(directions[st.dir])
		log.info('resize direction: ${name}')
		for mut item in s.dirs.iter_mut() {
			item.span.text = name
		}
	}
}

struct WindowItem {
mut:
	w &window.Window
}

// MoveOrResizeWindows starts the drag on a left press (Bevy's
// `move_or_resize_windows`).
struct MoveOrResizeWindows {
	mouse ecs.Res[input.ButtonInput[input.MouseButton]]
	state ecs.Res[State]
mut:
	windows ecs.Query[WindowItem]
}

fn (mut s MoveOrResizeWindows) run() ! {
	if !s.mouse.get().just_pressed(.left) {
		return
	}
	st := s.state.get()
	for mut item in s.windows.iter_mut() {
		match st.action {
			.nothing {}
			.move {
				item.w.start_drag_move()
			}
			.resize {
				item.w.start_drag_resize(directions[st.dir])
			}
		}
	}
}

fn script() sdl.ScriptedInput {
	mut steps := []sdl.ScriptStep{}
	for i, code in [input.KeyCode.key_a, .key_d, .key_s] {
		f := 2 + 3 * i
		steps << sdl.at(f, sdl.ScriptKey{ code: code, down: true })
		steps << sdl.at(f + 1, sdl.ScriptKey{ code: code })
	}
	steps << sdl.at(12, sdl.ScriptMouseButton{ button: .left, down: true })
	steps << sdl.at(13, sdl.ScriptMouseButton{ button: .left })
	return sdl.ScriptedInput{
		steps:      steps
		exit_after: 16
	}
}
