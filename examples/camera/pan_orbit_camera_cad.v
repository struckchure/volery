// pan_orbit_camera_cad: a CAD-style camera (right mouse orbits, middle mouse or
// Shift+right pans, the wheel zooms; numpad 1/3/7 snap views, 5 toggles
// projection).
import volery.pkg.camera_controller
import volery.pkg.dev_tools.camera_demo as support

fn main() {
	support.run(camera_controller.ControllerKind.pan_orbit) or {
		eprintln(err)
		exit(1)
	}
}
