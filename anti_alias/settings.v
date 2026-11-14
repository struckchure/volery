module anti_alias

// Fxaa matches the previous renderer's opt-in camera component. Multisampling
// remains render.Msaa: FXAA consumes the canonical driver's resolved color.
pub struct Fxaa {
pub:
	enabled bool
}
