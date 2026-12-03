module picking

import time
import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.input

// Plugins and settings, ported from Bevy 0.20 `bevy_picking/src/lib.rs`.

// PickingSystems are the picking system sets (Bevy's `PickingSystems`):
// `input` and `post_input` in `First`, the rest in `PreUpdate`, in order.
pub enum PickingSystems {
	input
	post_input
	process_input
	backend
	hover
	post_hover
	last
}

fn pset(s PickingSystems) ecs.SystemSet {
	return ecs.set(s)
}

// PickingSettings turns picking and its stages on or off (Bevy's
// `PickingSettings`). Systems check it when they run, where Bevy uses run
// conditions.
pub struct PickingSettings {
pub mut:
	is_enabled                bool          = true
	is_input_enabled          bool          = true
	is_hover_enabled          bool          = true
	is_window_picking_enabled bool          = true
	multi_click_interval      time.Duration = 500 * time.millisecond
}

// DefaultPickingPlugins are the input, picking and interaction plugins
// (Bevy's `DefaultPickingPlugins`). Backends are separate plugins.
pub struct DefaultPickingPlugins {}

// build adds the three plugins.
pub fn (p DefaultPickingPlugins) build(mut a app.App) {
	a.add_plugins(PointerInputPlugin{})
	a.add_plugins(PickingPlugin{})
	a.add_plugins(InteractionPlugin{})
}

// PickingPlugin is the core: pointer state, rays, window hits and the system
// sets (Bevy's `PickingPlugin`).
pub struct PickingPlugin {}

// build adds the core resources, messages and systems.
pub fn (p PickingPlugin) build(mut a app.App) {
	a.init_resource[PickingSettings]()
	a.init_resource[PointerMap]()
	a.init_resource[RayMap]()
	a.add_message[PointerInput]()
	a.add_message[PointerHits]()
	a.add_systems(app.pre_update, ecs.chain([ecs.system(PointerInputReceive{}),
		ecs.system(RayMapRepopulate{})]).in_set(pset(.process_input)))
	a.add_systems(app.pre_update, ecs.system(UpdateWindowHits{}).in_set(pset(.backend)))
	a.configure_sets(app.first, ecs.chain_sets([pset(.input), pset(.post_input)]))
	a.configure_sets(app.first, pset(.input).after(ecs.system_set[ecs.MessageUpdateSystem]()))
	a.configure_sets(app.pre_update, ecs.chain_sets([pset(.process_input), pset(.backend),
		pset(.hover), pset(.post_hover), pset(.last)]))
	a.configure_sets(app.pre_update, pset(.process_input).after(ecs.set(input.InputSystems{})))
}

// InteractionPlugin builds the hover map and sends pointer events (Bevy's
// `InteractionPlugin`).
pub struct InteractionPlugin {}

// build adds the hover resources, the event messages and the hover systems.
pub fn (p InteractionPlugin) build(mut a app.App) {
	a.init_resource[HoverMap]()
	a.init_resource[PreviousHoverMap]()
	a.init_resource[PickingSettings]()
	a.init_resource[PointerCaptureMap]()
	a.init_resource[PointerState]()
	add_event_messages(mut a)
	a.add_systems(app.pre_update, ecs.chain([ecs.system(GenerateHoverMap{}),
		ecs.system(UpdateInteractions{}),
		ecs.group([ecs.system(UpdateIsHovered{}), ecs.system(UpdateIsDirectlyHovered{})]),
		ecs.system(PointerEvents{})]).in_set(pset(.hover)))
}

fn add_event_messages(mut a app.App) {
	a.add_message[PointerCancel]()
	a.add_message[PointerClick]()
	a.add_message[PointerPress]()
	a.add_message[PointerDragDrop]()
	a.add_message[PointerDragEnd]()
	a.add_message[PointerDragEnter]()
	a.add_message[PointerDrag]()
	a.add_message[PointerDragLeave]()
	a.add_message[PointerDragOver]()
	a.add_message[PointerDragStart]()
	a.add_message[PointerMove]()
	a.add_message[PointerOut]()
	a.add_message[PointerOver]()
	a.add_message[PointerLeave]()
	a.add_message[PointerEnter]()
	a.add_message[PointerRelease]()
	a.add_message[PointerScroll]()
}
