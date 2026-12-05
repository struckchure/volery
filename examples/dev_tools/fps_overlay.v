// fps_overlay (Bevy's `examples/dev_tools/fps_overlay.rs`): the FPS overlay
// with its frame time graph; keys 1–5 change its colour, size, text and
// graph at run time.
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.dev_tools.ci_testing
import volery.pkg.dev_tools.fps_overlay
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.input
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.text
import volery.pkg.ui
import volery.pkg.ui_render
import volery.pkg.window
import time

// OverlayColor holds the two overlay colours (Bevy's associated consts).
const overlay_red = color.srgb(1.0, 0.0, 0.0)
const overlay_green = color.srgb(0.0, 1.0, 0.0)

fn main() {
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{})
		.add_plugins(input.InputPlugin{})
	a.add_plugins(asset.AssetPlugin{})
		.add_plugins(image.ImagePlugin{})
		.add_plugins(camera.CameraPlugin{})
		.add_plugins(render.RenderPlugin{})
	a.add_plugins(text.TextPlugin{})
		.add_plugins(ui.UiPlugin{})
		.add_plugins(ui_render.UiRenderPlugin{})
	a.add_plugins(sdl.SdlPlugin{})
		.add_plugins(ci_testing.CiTestingPlugin{})
	a.add_plugins(fps_overlay.FpsOverlayPlugin{
		config: fps_overlay.FpsOverlayConfig{
			text_config:             text.TextFont{
				// Here we define size of our overlay
				font_size: text.FontSize.px(42)
			}
			// We can also change color of the overlay
			text_color:              overlay_green
			// We can also set the refresh interval for the FPS counter
			refresh_interval:        100 * time.millisecond
			enabled:                 true
			frame_time_graph_config: fps_overlay.FrameTimeGraphConfig{
				enabled:    true
				// The minimum acceptable fps
				min_fps:    30
				// The target fps
				target_fps: 144
			}
		}
	})
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(CustomizeConfig{}))
		.run()
}

struct Setup {
mut:
	commands ecs.Commands
}

fn (mut s Setup) run() ! {
	// We need to spawn a camera (2d or 3d) to see the overlay
	s.commands.spawn(camera.Camera2d{})
	// Instruction text
	s.commands.spawn(ui.Text{'Press 1 to toggle the overlay color.\nPress 2 to decrease the overlay size.\nPress 3 to increase the overlay size.\nPress 4 to toggle the text visibility.\nPress 5 to toggle the frame time graph.'})
		.insert(ui.Node{
			position_type: .absolute
			bottom:        ui.px(12)
			left:          ui.px(12)
		})
}

struct CustomizeConfig {
mut:
	keys    ecs.Res[input.ButtonInput[input.KeyCode]]
	overlay ecs.ResMut[fps_overlay.FpsOverlayConfig]
}

fn (mut s CustomizeConfig) run() ! {
	keys := s.keys.get()
	cfg := s.overlay.get()
	if keys.just_pressed(.digit1) {
		mut o := s.overlay.get_mut()
		// Changing resource will affect overlay
		o.text_color = if cfg.text_color == overlay_green { overlay_red } else { overlay_green }
	}
	if cfg.text_config.font_size.unit == .px {
		mut px := cfg.text_config.font_size.value
		if keys.just_pressed(.digit2) {
			px = if px - 2 > 2 { px - 2 } else { 2 }
		}
		if keys.just_pressed(.digit3) {
			px += 2
		}
		if px != cfg.text_config.font_size.value {
			mut o := s.overlay.get_mut()
			o.text_config.font_size = text.FontSize.px(px)
		}
	}
	if keys.just_pressed(.digit4) {
		mut o := s.overlay.get_mut()
		o.enabled = !o.enabled
	}
	if keys.just_released(.digit5) {
		mut o := s.overlay.get_mut()
		o.frame_time_graph_config.enabled = !o.frame_time_graph_config.enabled
	}
}
