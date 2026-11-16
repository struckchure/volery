// Canonical StandardMaterial shader callback adapter. No second renderer.
module pbr

import volery.pkg.environment_render
import volery.pkg.render

pub fn bind_environment(view render.ViewKey, mut pass render.TrackedRenderPass) render.DrawResult {
	return environment_render.bind_environment(view, mut pass)
}
