module ci_testing

import volery.pkg.app

// Bevy's `config.rs` `deserialize` test.
fn test_deserialize() {
	c := parse_config('
(
    setup: (
        fixed_frame_time: Some(0.03),
    ),
    events: [
        (100, Custom("Hello, world!")),
        (200, Screenshot),
        (300, AppExit),
    ],
)')!
	ft := c.fixed_frame_time or { panic('no fixed frame time') }
	assert ft == f32(0.03)
	assert c.events == [
		CiTestingEvent{100, .custom, 'Hello, world!'},
		CiTestingEvent{200, .screenshot, ''},
		CiTestingEvent{300, .app_exit, ''},
	]
}

fn test_events_run_on_their_frame() {
	mut a := app.App.new()
	a.add_plugins(CiTestingPlugin{
		config: CiTestingConfig{
			events: [CiTestingEvent{1, .custom, 'hi'}, CiTestingEvent{2, .app_exit, ''}]
		}
	})
	a.update()
	assert a.world_mut().resource[CiTestingConfig]().events.len == 2
	a.update()
	assert a.world_mut().resource[CiTestingConfig]().events.len == 1
	a.update()
	assert a.world_mut().resource[CiTestingConfig]().events.len == 0
	assert a.should_exit() != none
}
