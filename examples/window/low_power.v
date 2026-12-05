// low_power (Bevy's `examples/window/low_power.rs`): the update modes of
// `SdlSettings`. Space cycles between `game()` (continuous), `desktop_app()`
// (reactive), `desktop_app()` with a `RequestRedraw` every frame, and
// `desktop_app()` with an `EventLoopProxy` wake-up every frame. The text
// shows the mode and the frame count: in the reactive modes the cube only
// turns while the mouse moves over the window or a key is pressed.
// Scripted (non-interactive) runs press space every three frames and log
// each mode, then exit; `VOLERY_INTERACTIVE=1` opens the real window.
import time
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.color.palettes.basic
import volery.pkg.ecs
import volery.pkg.environment_render
import volery.pkg.image
import volery.pkg.input
import volery.pkg.light
import volery.pkg.log as vlog
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.pbr
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.shape
import volery.pkg.text
import volery.pkg.time as vtime
import volery.pkg.transform
import volery.pkg.ui
import volery.pkg.ui_render
import volery.pkg.window

const log = vlog.target('low_power')

enum ExampleMode {
	game
	application
	application_with_request_redraw
	application_with_wake_up
}

struct Mode {
mut:
	mode ExampleMode
}

fn main() {
	mut a := app.App.new()
	a.insert_resource(Mode{})
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:        'low_power'
				present_mode: .auto_no_vsync
			}
		})
		.add_plugins(input.InputPlugin{})
	a.add_plugins(asset.AssetPlugin{})
		.add_plugins(image.ImagePlugin{})
		.add_plugins(mesh.MeshPlugin{})
		.add_plugins(camera.CameraPlugin{})
		.add_plugins(render.RenderPlugin{})
	a.add_plugins(environment_render.EnvironmentPlugin{})
		.add_plugins(pbr.PbrPlugin{})
		.add_plugins(text.TextPlugin{})
		.add_plugins(ui.UiPlugin{})
		.add_plugins(ui_render.UiRenderPlugin{})
	// Bevy inserts `game()`, then `desktop_app()`, then this one; the last
	// insert wins.
	a.add_plugins(sdl.SdlPlugin{
		settings: sdl.SdlSettings{
			focused_mode:   sdl.UpdateContinuous{}
			unfocused_mode: sdl.reactive_low_power(10 * time.millisecond)
		}
		script:   script()
	})
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.group([ecs.system(CycleModes{}), ecs.system(RotateCube{}),
			ecs.system(UpdateText{}), ecs.system(UpdateSdl{})]))
		.run()
}

// UpdateSdl sets `SdlSettings` from the mode (Bevy's `update_winit`).
struct UpdateSdl {
	mode  ecs.Res[Mode]
	proxy ecs.Res[sdl.EventLoopProxy]
mut:
	settings ecs.ResMut[sdl.SdlSettings]
	redraw   ecs.MessageWriter[window.RequestRedraw]
}

fn (mut s UpdateSdl) run() ! {
	next := match s.mode.get().mode {
		.game {
			// Continuous with focus, low power without.
			sdl.SdlSettings.game()
		}
		.application {
			// Updates only on events (window, input) or every 5 s.
			sdl.SdlSettings.desktop_app()
		}
		.application_with_request_redraw {
			// Asks for another update right away.
			s.redraw.write(window.RequestRedraw{})
			sdl.SdlSettings.desktop_app()
		}
		.application_with_wake_up {
			// Wakes the loop as another thread would.
			s.proxy.get().wake_up()
			sdl.SdlSettings.desktop_app()
		}
	}
	mut cfg := s.settings.get_mut()
	cfg.focused_mode = next.focused_mode
	cfg.unfocused_mode = next.unfocused_mode
}

// CycleModes switches modes on space (Bevy's `cycle_modes`).
struct CycleModes {
	keys ecs.Res[input.ButtonInput[input.KeyCode]]
mut:
	mode ecs.ResMut[Mode]
}

fn (mut s CycleModes) run() ! {
	if !s.keys.get().just_pressed(.space) {
		return
	}
	mut m := s.mode.get_mut()
	m.mode = match m.mode {
		.game { .application }
		.application { .application_with_request_redraw }
		.application_with_request_redraw { .application_with_wake_up }
		.application_with_wake_up { .game }
	}
	log.info('mode: ${mode_name(m.mode)}')
}

fn mode_name(m ExampleMode) string {
	return match m {
		.game { 'game(), continuous, default' }
		.application { 'desktop_app(), reactive' }
		.application_with_request_redraw { 'desktop_app(), reactive, RequestRedraw sent' }
		.application_with_wake_up { 'desktop_app(), reactive, WakeUp sent' }
	}
}

struct Rotator {}

struct RotatorItem {
	_ ecs.With[Rotator]
mut:
	tf &transform.Transform
}

// RotateCube turns the cube by the frame time (Bevy's `rotate_cube`).
struct RotateCube {
	clock ecs.Res[vtime.Time[vtime.Empty]]
mut:
	q ecs.Query[RotatorItem]
}

fn (mut s RotateCube) run() ! {
	dt := s.clock.get().delta_secs()
	for mut item in s.q.iter_mut() {
		item.tf.rotate_x(dt)
		item.tf.rotate_local_y(dt)
	}
}

struct ModeSpan {}

struct FrameSpan {}

struct ModeSpanItem {
	_     ecs.With[ModeSpan]
	not_f ecs.Without[FrameSpan]
mut:
	span &text.TextSpan
}

struct FrameSpanItem {
	_ ecs.With[FrameSpan]
mut:
	span &text.TextSpan
}

// UpdateText shows the mode and counts frames (Bevy's `update_text`).
struct UpdateText {
	mode ecs.Res[Mode]
mut:
	frame  int
	modes  ecs.Query[ModeSpanItem]
	frames ecs.Query[FrameSpanItem]
}

fn (mut s UpdateText) run() ! {
	s.frame++
	name := mode_name(s.mode.get().mode)
	for mut item in s.modes.iter_mut() {
		item.span.text = name
	}
	for mut item in s.frames.iter_mut() {
		item.span.text = s.frame.str()
	}
}

struct Setup {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
	redraw    ecs.MessageWriter[window.RequestRedraw]
}

fn (mut s Setup) run() ! {
	s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.cuboid(shape.cuboid(0.5,
		0.5, 0.5)))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{s.materials.get_mut().add(pbr.StandardMaterial{
			base_color: color.srgb(0.8, 0.7, 0.6)
		})})
		.insert(Rotator{})
	s.commands.spawn(light.DirectionalLight{})
		.insert(transform.from_xyz(1, 1, 1).looking_at(math.Vec3{}, math.vec3_y))
	s.commands.spawn(camera.Camera3d{})
		.insert(transform.from_xyz(-2, 2, 2).looking_at(math.Vec3{}, math.vec3_y))
	s.redraw.write(window.RequestRedraw{})
	root := s.commands.spawn(ui.Text{''})
		.insert(ui.Node{
			align_self:    .flex_start
			position_type: .absolute
			top:           ui.px(12)
			left:          ui.px(12)
		})
		.id()
	s.commands.spawn(text.TextSpan{'Press space bar to cycle modes\n'})
		.insert(ecs.ChildOf{root})
	s.commands.spawn(text.TextSpan{''})
		.insert(text.TextColor{color.Color(basic.lime)})
		.insert(ModeSpan{})
		.insert(ecs.ChildOf{root})
	s.commands.spawn(text.TextSpan{'\nFrame: '})
		.insert(text.TextColor{color.Color(basic.yellow)})
		.insert(ecs.ChildOf{root})
	s.commands.spawn(text.TextSpan{''})
		.insert(text.TextColor{color.Color(basic.yellow)})
		.insert(FrameSpan{})
		.insert(ecs.ChildOf{root})
}

fn script() sdl.ScriptedInput {
	mut steps := []sdl.ScriptStep{}
	for f in [2, 5, 8, 11] {
		steps << sdl.at(f, sdl.ScriptKey{ code: .space, down: true })
		steps << sdl.at(f + 1, sdl.ScriptKey{ code: .space })
	}
	return sdl.ScriptedInput{
		steps:      steps
		exit_after: 14
	}
}
