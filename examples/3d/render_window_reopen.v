// render_window_reopen: closes and reopens the window while keeping the same
// App, and checks that rendering carries on.
import volery.pkg.dev_tools.render_workflow

fn main() {
	render_workflow.run_window_reopen() or { panic(err) }
}
