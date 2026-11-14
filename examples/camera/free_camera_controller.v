// Bounded native capture by default; VOLERY_INTERACTIVE=1 for actual input.
// WASD E/Q movement, Shift run, RMB/M grab, Esc release.
import volery.camera_controller
import volery.dev_tools.camera_demo as support

fn main() {
	support.run(camera_controller.ControllerKind.free) or {
		eprintln(err)
		exit(1)
	}
}
