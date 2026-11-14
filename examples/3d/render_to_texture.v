// Bounded native RTT/lifetime probe; helpers live outside the examples tree.
import volery.dev_tools.render_workflow

fn main() {
	render_workflow.run_render_to_texture() or { panic(err) }
}
