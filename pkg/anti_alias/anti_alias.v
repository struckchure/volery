module anti_alias

import volery.pkg.app

// AntiAliasPlugin adds FXAA, SMAA and TAA (Bevy's `AntiAliasPlugin`, which
// adds FXAA, SMAA, TAA, contrast adaptive sharpening and optional DLSS).
// `pbr.PbrPlugin` adds it, as Bevy's `DefaultPlugins` do. RenderPlugin must
// already be installed.
pub struct AntiAliasPlugin {}

// build adds each technique's plugin once.
pub fn (p AntiAliasPlugin) build(mut a app.App) {
	if !a.is_plugin_added[FxaaPlugin]() {
		a.add_plugins(FxaaPlugin{})
	}
	if !a.is_plugin_added[SmaaPlugin]() {
		a.add_plugins(SmaaPlugin{})
	}
	if !a.is_plugin_added[TemporalAntiAliasPlugin]() {
		a.add_plugins(TemporalAntiAliasPlugin{})
	}
}
