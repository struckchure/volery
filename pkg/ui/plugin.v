module ui

import volery.pkg.app
import volery.pkg.text
import volery.pkg.ecs

// The UI plugin, ported from Bevy 0.20 `bevy_ui/src/lib.rs` (layout side; rendering
// is `volery.pkg.ui_render`).

// UiSystems are the UI system sets in `PostUpdate`, in order (Bevy's `UiSystems`).
pub enum UiSystems {
	prepare
	propagate
	content
	layout
	post_layout
	stack
}

// UiPlugin adds UI layout: target camera propagation, text measure and layout,
// layout, stacking, clipping, and the UI picking backend (`UiPickingPlugin`).
pub struct UiPlugin {}

// build initialises the UI resources and schedules the UI systems.
pub fn (p UiPlugin) build(mut a app.App) {
	a.init_resource[UiScale]()
	a.init_resource[UiSurface]()
	a.init_resource[UiStack]()
	a.init_resource[text.RemSize]()
	add_ui_systems(mut a)
	a.add_plugins(UiPickingPlugin{})
	a.add_plugins(UiAccessibilityPlugin{})
}

fn uset(s UiSystems) ecs.SystemSet {
	return ecs.set(s)
}

fn add_ui_systems(mut a app.App) {
	a.configure_sets(app.post_update, ecs.chain_sets([uset(.prepare), uset(.propagate), uset(.content),
		uset(.layout), uset(.post_layout), uset(.stack)]))
	// Bevy does not order UI layout against transform propagation (UI uses
	// `UiGlobalTransform`); an extra edge here made a cycle with menu focus,
	// which runs after visibility propagation (found by `feathers_gallery`).
	a.add_systems(app.post_update, ecs.system(PropagateUiTargetCameras{}).in_set(uset(.propagate)))
	a.add_systems(app.post_update, ecs.system(UiLayoutSystem{}).in_set(uset(.layout)))
	a.add_systems(app.post_update, ecs.system(MeasureTextSystem{}).in_set(uset(.content))
		.after(ecs.system_set[text.DetectTextNeedsRerender]()))
	a.add_systems(app.post_update, ecs.system(TextSystem{}).in_set(uset(.post_layout)))
	a.add_systems(app.post_update, ecs.system(UpdateClippingSystem{}).in_set(uset(.post_layout)))
	a.add_systems(app.post_update, ecs.system(UiStackSystem{}).in_set(uset(.stack)))
	add_editable_text_systems(mut a)
}

// add_editable_text_systems schedules the `EditableText` layout systems around
// `text.EditableTextSystems` (Bevy's `build_text_interop`).
fn add_editable_text_systems(mut a app.App) {
	edits := ecs.set(text.EditableTextSystems.apply)
	a.configure_sets(app.post_update, edits.after(uset(.layout)).before(uset(.post_layout)))
	a.add_systems(app.post_update, ecs.system(UpdateEditableTextContentSize{}).in_set(uset(.content))
		.after(ecs.system_set[text.LoadFontAssetsIntoFontCollection]()).before(edits))
	a.add_systems(app.post_update, ecs.system(UpdateEditableTextStyles{}).in_set(uset(.content))
		.after(ecs.system_set[UpdateEditableTextContentSize]()).before(edits))
	a.add_systems(app.post_update, ecs.system(SyncEditableTextViewports{}).after(uset(.layout))
		.before(edits))
	a.add_systems(app.post_update, ecs.system(UpdateEditableTextLayout{}).in_set(uset(.post_layout)))
}
