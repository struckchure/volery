module states

import volery.pkg.app
import volery.pkg.log as vlog
import volery.pkg.state

enum Phase {
	menu
	game
}

fn test_log_transitions() {
	vlog.reset()
	sink := &vlog.CaptureSink{}
	vlog.install(level: .info, read_env: false, sinks: [vlog.LogSink(sink)])!
	defer {
		vlog.reset()
	}
	mut a := app.App.new()
	a.add_plugins(state.StatesPlugin{})
	state.init_state[Phase](mut a)
	a.add_systems(app.update, log_transitions[Phase]())
	a.update()
	{
		mut w := a.world_mut()
		mut next := w.resource_mut[state.NextState[Phase]]()
		next.get_mut().set(.game)
	}
	a.update()
	msgs := sink.messages().filter(it.contains('transition'))
	assert msgs.len == 2, '${sink.messages()}'
	assert msgs[0].ends_with('transition: None => Some(menu)')
	assert msgs[1].ends_with('transition: Some(menu) => Some(game)')
}
