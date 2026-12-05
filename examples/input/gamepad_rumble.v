// gamepad_rumble (Bevy's `examples/input/gamepad_rumble.rs`): face buttons
// start rumble effects of different strengths and lengths, Start stops
// them. Scripted runs plug in a virtual gamepad, press North, East, South,
// West and Start, and log the motor values SDL received after each, then
// exit; `VOLERY_INTERACTIVE=1` rumbles real gamepads.
import time
import volery
import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.input
import volery.pkg.log as vlog
import volery.pkg.sdl
import volery.pkg.window

const log = vlog.target('gamepad_rumble')

fn main() {
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{})
		.add_plugins(input.InputPlugin{})
		.add_plugins(sdl.SdlPlugin{ script: script() })
		.add_systems(app.update, ecs.group([ecs.system(GamepadSystem{}), ecs.system(ShowMotors{})]))
		.run()
}

struct PadItem {
	entity  ecs.Entity
	gamepad &input.Gamepad
}

struct GamepadSystem {
mut:
	gamepads        ecs.Query[PadItem]
	rumble_requests ecs.MessageWriter[input.GamepadRumbleRequest]
}

fn (mut s GamepadSystem) run() ! {
	for p in s.gamepads.iter() {
		if p.gamepad.just_pressed(.north) {
			log.info('North face button: strong (low-frequency) with low intensity for rumble for 5 seconds. Press multiple times to increase intensity.')
			s.rumble_requests.write(input.GamepadRumbleRequest(input.GamepadRumbleAdd{
				gamepad:   p.entity
				intensity: input.GamepadRumbleIntensity.strong_motor(0.1)
				duration:  5 * time.second
			}))
		}
		if p.gamepad.just_pressed(.east) {
			log.info('East face button: maximum rumble on both motors for 5 seconds')
			s.rumble_requests.write(input.GamepadRumbleRequest(input.GamepadRumbleAdd{
				gamepad:   p.entity
				duration:  5 * time.second
				intensity: input.gamepad_rumble_max
			}))
		}
		if p.gamepad.just_pressed(.south) {
			log.info('South face button: low-intensity rumble on the weak motor for 0.5 seconds')
			s.rumble_requests.write(input.GamepadRumbleRequest(input.GamepadRumbleAdd{
				gamepad:   p.entity
				duration:  500 * time.millisecond
				intensity: input.GamepadRumbleIntensity.weak_motor(0.25)
			}))
		}
		if p.gamepad.just_pressed(.west) {
			log.info('West face button: custom rumble intensity for 5 second')
			s.rumble_requests.write(input.GamepadRumbleRequest(input.GamepadRumbleAdd{
				gamepad:   p.entity
				intensity: input.GamepadRumbleIntensity{
					strong_motor: 0.5
					weak_motor:   0.25
				}
				duration:  5 * time.second
			}))
		}
		if p.gamepad.just_pressed(.start) {
			log.info('Start button: Interrupt the current rumble')
			s.rumble_requests.write(input.GamepadRumbleRequest(input.GamepadRumbleStop{
				gamepad: p.entity
			}))
		}
	}
}

// ShowMotors logs what the scripted virtual gamepad's motors were last set
// to (not in Bevy's example; it shows the rumble without hardware).
struct ShowMotors {
	backend ecs.Res[sdl.GamepadBackend]
mut:
	frame int
	last  int
}

fn (mut s ShowMotors) run() ! {
	s.frame++
	if sdl.interactive() {
		return
	}
	low, high, calls := s.backend.get().state.virtual_rumble(0)
	if calls > s.last {
		s.last = calls
		log.info('motors: low frequency ${low}, high frequency ${high}')
	}
}

fn script() sdl.ScriptedInput {
	mut steps := [sdl.at(1, sdl.ScriptGamepadConnect{})]
	for i, b in [input.GamepadButton.north, .east, .south, .west, .start] {
		f := 3 + 2 * i
		steps << sdl.at(f, sdl.ScriptGamepadButton{ button: b, down: true })
		steps << sdl.at(f + 1, sdl.ScriptGamepadButton{ button: b })
	}
	return sdl.ScriptedInput{
		steps:      steps
		exit_after: 16
	}
}
