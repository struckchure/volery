// Bounded native lifecycle probe; retains one App through owner-window removal.
import volery.dev_tools.render_workflow

fn main() {
	render_workflow.run_window_reopen() or { panic(err) }
}
