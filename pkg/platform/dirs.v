module platform

import os

// preferences_dir returns the directory for application settings, or none
// (Bevy's `dirs::preferences_dir`, crates/bevy_platform/src/dirs/):
// - Linux: `$XDG_CONFIG_HOME` if it is an absolute path, else `~/.config`
//   (the XDG Base Directory rule: relative and empty values are ignored).
// - macOS: `~/Library/Preferences`.
// - Windows: the LocalAppData folder (`%LOCALAPPDATA%`).
// - Elsewhere: none.
pub fn preferences_dir() ?string {
	$if freestanding {
		// No OS, no file system (Bevy's `no_std` builds have no settings files).
		return none
	} $else $if linux {
		if xdg := is_absolute_path(os.getenv('XDG_CONFIG_HOME')) {
			return xdg
		}
		return os.join_path(home_dir()?, '.config')
	} $else $if macos {
		return os.join_path(home_dir()?, 'Library', 'Preferences')
	} $else $if windows {
		local := os.getenv('LOCALAPPDATA')
		if local == '' {
			return none
		}
		return local
	} $else {
		return none
	}
}

// is_absolute_path returns `path` if it is absolute, or none. An empty path
// is not absolute (dirs/linux.rs `is_absolute_path`).
fn is_absolute_path(path string) ?string {
	if path != '' && os.is_abs_path(path) {
		return path
	}
	return none
}

// home_dir returns the user's home directory, or none if it is unknown.
fn home_dir() ?string {
	home := os.home_dir()
	if home == '' {
		return none
	}
	return home
}
