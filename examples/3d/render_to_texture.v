// render_to_texture: renders a scene into a texture and checks the render
// target's lifetime.
import volery.pkg.dev_tools.render_workflow

fn main() {
	render_workflow.run_render_to_texture() or { panic(err) }
}
