// Bounded native capture by default; VOLERY_INTERACTIVE=1 for actual input.
// RMB orbit, MMB/Shift-RMB pan, wheel zoom; numpad 1/3/7 snap, 5 projection.
import volery.camera_controller
import volery.dev_tools.camera_demo as support

fn main() {
	support.run(camera_controller.ControllerKind.pan_orbit) or {
		eprintln(err)
		exit(1)
	}
}
