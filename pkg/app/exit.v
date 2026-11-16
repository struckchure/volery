module app

import volery.pkg.ecs

// AppExit is the message that asks the app to exit, and how `run` says the
// app exited (Bevy's `AppExit`): success (code 0) or an error code from 1
// to 255. When several are written in one update, the first error wins.
pub struct AppExit {
pub:
	code u8
}

// AppExit.success returns the successful exit.
pub fn AppExit.success() AppExit {
	return AppExit{}
}

// AppExit.error returns the exit with error code 1 (Bevy's
// `AppExit::error()`).
pub fn AppExit.error() AppExit {
	return AppExit{1}
}

// AppExit.from_code returns the exit with `code`: success for 0, an error
// otherwise.
pub fn AppExit.from_code(code u8) AppExit {
	return AppExit{code}
}

// is_success reports whether the exit is a success.
pub fn (e AppExit) is_success() bool {
	return e.code == 0
}

// is_error reports whether the exit is an error.
pub fn (e AppExit) is_error() bool {
	return e.code != 0
}

// str returns `Success` or `Error(code)`, as Bevy's `Debug` output.
pub fn (e AppExit) str() string {
	return if e.code == 0 { 'Success' } else { 'Error(${e.code})' }
}

// should_exit returns the exit asked for by the `AppExit` messages of this
// and the previous update: the first error, or success; none when there
// are no such messages.
pub fn (a &App) should_exit() ?AppExit {
	msgs := a.s.world.get_resource[ecs.Messages[AppExit]]() or { return none }
	mut cursor := ecs.MessageCursor{}
	exits := cursor.read(msgs)
	if exits.len == 0 {
		return none
	}
	for e in exits {
		if e.is_error() {
			return e
		}
	}
	return AppExit.success()
}
