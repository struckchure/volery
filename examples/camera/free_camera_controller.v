// free_camera_controller: a fly camera (WASD moves, E/Q up and down, Shift
// runs, right mouse or M grabs the cursor, Esc releases it).
import volery.pkg.camera_controller
import volery.pkg.dev_tools.camera_demo as support

fn main() {
	support.run(camera_controller.ControllerKind.free) or {
		eprintln(err)
		exit(1)
	}
}
