module diagnostic

import volery.pkg.app
import volery.pkg.ecs

// Builds with `-d volery_no_sysinfo_plugin` (Bevy without its
// `sysinfo_plugin` feature): no `SystemInfo`, and the plugin only warns.

// SystemInformationDiagnosticsPlugin warns that system information is off
// in this build.
pub struct SystemInformationDiagnosticsPlugin {}

// build adds the warning.
pub fn (p SystemInformationDiagnosticsPlugin) build(mut a app.App) {
	a.add_systems(app.startup, ecs.system(SysinfoUnsupported{}))
}

struct SysinfoUnsupported {}

fn (mut s SysinfoUnsupported) run() ! {
	logger.warn('This platform and/or configuration is not supported!')
}

fn init_system_info(mut _ app.App) {}
