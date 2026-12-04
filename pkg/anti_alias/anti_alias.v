module anti_alias

import volery.pkg.app

// AntiAliasPlugin adds FXAA, SMAA, TAA and contrast adaptive sharpening
// (Bevy's `AntiAliasPlugin`; DLSS is not ported).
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
	if !a.is_plugin_added[CasPlugin]() {
		a.add_plugins(CasPlugin{})
	}
}
