// Module input is Bevy's `bevy_input`: button and axis state, keyboard,
// mouse, touch and gesture messages, the systems that turn the messages
// into state once a frame, and run conditions on buttons. Gamepads arrive
// in Phase 12. The window backend (`volery.sdl`) writes the messages.
module input

import volery.pkg.app
import volery.pkg.ecs

// InputSystems is the set the input systems run in, in `PreUpdate`
// (Bevy's `InputSystems`).
pub struct InputSystems {}

// InputPlugin adds the input messages, resources and systems (Bevy's
// `InputPlugin`).
pub struct InputPlugin {}

// build adds the messages, resources and systems.
pub fn (p InputPlugin) build(mut a app.App) {
	a.add_message[KeyboardInput]()
	a.add_message[KeyboardFocusLost]()
	a.add_message[MouseButtonInput]()
	a.add_message[MouseMotion]()
	a.add_message[MouseWheel]()
	a.add_message[PinchGesture]()
	a.add_message[RotationGesture]()
	a.add_message[DoubleTapGesture]()
	a.add_message[PanGesture]()
	a.add_message[TouchInput]()
	a.init_resource[ButtonInput[KeyCode]]()
	a.init_resource[ButtonInput[Key]]()
	a.init_resource[ButtonInput[MouseButton]]()
	a.init_resource[AccumulatedMouseMotion]()
	a.init_resource[AccumulatedMouseScroll]()
	a.init_resource[Touches]()
	set := ecs.system_set[InputSystems]()
	a.add_systems(app.pre_update, ecs.system(KeyboardInputSystem{}).in_set(set), ecs.system(MouseButtonInputSystem{}).in_set(set),
		ecs.system(AccumulateMouseMotionSystem{}).in_set(set), ecs.system(AccumulateMouseScrollSystem{}).in_set(set),
		ecs.system(TouchScreenInputSystem{}).in_set(set))
}
