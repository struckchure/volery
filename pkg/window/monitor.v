module window

import volery.pkg.ecs
import volery.pkg.math

// Monitor is a display, one entity each, spawned and despawned by the
// window backend as displays come and go (Bevy's `Monitor`). Read only:
// changing it does not change the display.
pub struct Monitor {
pub:
	name                    ?string
	physical_height         u32
	physical_width          u32
	physical_position       math.IVec2
	refresh_rate_millihertz ?u32
	scale_factor            f64 = 1.0
	video_modes             []VideoMode
}

// physical_size is the monitor's size in physical pixels.
pub fn (m &Monitor) physical_size() math.UVec2 {
	return math.UVec2{m.physical_width, m.physical_height}
}

// PrimaryMonitor marks the primary monitor (Bevy's `PrimaryMonitor`).
pub struct PrimaryMonitor {}

// VideoMode is one of a monitor's fullscreen modes (Bevy's `VideoMode`).
pub struct VideoMode {
pub:
	physical_size           math.UVec2
	bit_depth               u16
	refresh_rate_millihertz u32
}

// OnMonitor links a window to the monitor it is on (Bevy's `OnMonitor`
// relationship); the backend keeps it current.
pub struct OnMonitor {
pub:
	monitor ecs.Entity
}

// relationship_target pairs `OnMonitor` with `HasWindows`.
pub fn (o OnMonitor) relationship_target() HasWindows {
	return HasWindows{}
}

// HasWindows lists the windows on a monitor (Bevy's `HasWindows`).
pub struct HasWindows {
pub mut:
	entities []ecs.Entity
}

// relationship pairs `HasWindows` with `OnMonitor`.
pub fn (h HasWindows) relationship() OnMonitor {
	return OnMonitor{}
}

// linked_spawn is Bevy's `linked_spawn` on `HasWindows`; the backend
// removes `HasWindows` before despawning a monitor, so its windows stay.
pub fn (h HasWindows) linked_spawn() bool {
	return true
}
