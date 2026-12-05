// Port of Bevy 0.20's `bevy_dev_tools/src/schedule_data`: write every
// schedule's systems, sets, edges, accesses and ambiguities to a RON file
// (`app_data.ron`) for graph viewers.
//
// Volery: the data comes from `ecs.World.schedule_snapshot`. Names are
// Volery's (V type names and set names), not Rust paths; dependency edges
// are the schedule's own (Volery's build adds no edges between systems to
// report, its sync points live outside the graph).
module schedule_data

import os
import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.log as vlog
import volery.pkg.reflect

const logger = vlog.target('volery.dev_tools.schedule_data')

// SerializeSchedulesPlugin writes the schedule data once, before the first
// frame runs, from the schedule `schedule` (Bevy's plugin, `Main` by
// default).
pub struct SerializeSchedulesPlugin {
pub:
	schedule ecs.ScheduleLabel = app.main_label
}

// SerializeSchedulesPlugin.in_schedule collects from `label` instead.
pub fn SerializeSchedulesPlugin.in_schedule(label ecs.ScheduleLabel) SerializeSchedulesPlugin {
	return SerializeSchedulesPlugin{
		schedule: label
	}
}

// SerializeSchedulesSystems is the collecting system's set.
pub struct SerializeSchedulesSystems {}

// SerializeSchedulesFilePath is where the data goes (Bevy's resource,
// `app_data.ron` by default).
pub struct SerializeSchedulesFilePath {
pub mut:
	path string = 'app_data.ron'
}

// build adds the file path and the collecting system.
pub fn (p SerializeSchedulesPlugin) build(mut a app.App) {
	if !a.world().contains_resource[SerializeSchedulesFilePath]() {
		a.init_resource[SerializeSchedulesFilePath]()
	}
	a.add_systems(p.schedule, ecs.system(CollectSystemData{}).run_if(ecs.run_once()).in_set(ecs.set(SerializeSchedulesSystems{})).before(ecs.system_set[app.RunMain]()))
}

struct CollectSystemData {
mut:
	world ecs.WorldAccess
}

fn (mut s CollectSystemData) run() ! {
	mut w := s.world.get_mut()
	data := collect(mut w) or {
		logger.warn('could not collect the schedule data: ${err.msg()}')
		return
	}
	path := w.resource[SerializeSchedulesFilePath]().path
	os.write_file(path, data.to_ron_with('    ')) or {
		logger.warn('could not write the schedule data to `${path}`: ${err.msg()}')
	}
}

// collect returns Bevy's `AppData` for every schedule of `w`, as a RON
// value (`(schedules: [...])`).
pub fn collect(mut w ecs.World) !reflect.Value {
	mut schedules := []reflect.Value{}
	for label in w.schedule_labels() {
		snap := w.schedule_snapshot(label)!
		schedules << schedule_value(snap, mut w)
	}
	return reflect.struct_value('', [reflect.Field{'schedules', reflect.list_value(schedules)}])
}

// ComponentTrace numbers the components a schedule mentions, with the
// components each requires (Bevy's `ComponentTrace`).
struct ComponentTrace {
mut:
	index      map[int]int
	components []reflect.Value
}

fn (mut t ComponentTrace) get(id ecs.ComponentId, mut w ecs.World) int {
	if i := t.index[int(id)] {
		return i
	}
	info := w.components().info(id)
	// Reserve the slot first, so required components that require this one
	// do not loop.
	slot := t.components.len
	t.components << reflect.Value{}
	t.index[int(id)] = slot
	mut required := []reflect.Value{}
	if f := info.required_fn {
		for r in f() {
			rid := r.id(mut w)
			required << num(t.get(rid, mut w))
		}
	}
	t.components[slot] = reflect.struct_value('', [
		reflect.Field{'name', reflect.str_value(info.name)},
		reflect.Field{'required', reflect.list_value(required)},
	])
	return slot
}

fn (mut t ComponentTrace) list(ids []ecs.ComponentId, mut w ecs.World) reflect.Value {
	mut out := []reflect.Value{}
	for id in ids {
		out << num(t.get(id, mut w))
	}
	return reflect.list_value(out)
}

fn num(n int) reflect.Value {
	return reflect.number(n.str())
}

fn node_value(n ecs.ScheduleNodeRef) reflect.Value {
	return reflect.tuple_value(if n.is_set { 'SystemSet' } else { 'System' }, [num(n.index)])
}

fn access_value(a ecs.Access, mut t ComponentTrace, mut w ecs.World) reflect.Value {
	reads := if a.read_all { reflect.list_value([]) } else { t.list(a.reads.iter(), mut w) }
	writes := if a.write_all { reflect.list_value([]) } else { t.list(a.writes.iter(), mut w) }
	return reflect.struct_value('', [
		reflect.Field{'reads', reads},
		reflect.Field{'writes', writes},
		reflect.Field{'reads_inverted', reflect.boolean(a.read_all)},
		reflect.Field{'writes_inverted', reflect.boolean(a.write_all)},
		reflect.Field{'archetypal', t.list(a.archetypal.iter(), mut w)},
	])
}

fn schedule_value(s ecs.ScheduleSnapshot, mut w ecs.World) reflect.Value {
	mut t := ComponentTrace{}
	mut systems := []reflect.Value{}
	for sys in s.systems {
		mut accesses := []reflect.Value{}
		for fa in sys.filtered_accesses {
			mut filters := []reflect.Value{}
			for f in fa.filter_sets {
				filters << reflect.struct_value('', [
					reflect.Field{'with', t.list(f.with.iter(), mut w)},
					reflect.Field{'without', t.list(f.without.iter(), mut w)},
				])
			}
			accesses << reflect.struct_value('', [
				reflect.Field{'access', access_value(fa.access, mut t, mut w)},
				reflect.Field{'filter_sets', reflect.list_value(filters)},
			])
		}
		systems << reflect.struct_value('', [
			reflect.Field{'name', reflect.str_value(sys.name)},
			reflect.Field{'apply_deferred', reflect.boolean(sys.apply_deferred)},
			reflect.Field{'exclusive', reflect.boolean(sys.exclusive)},
			reflect.Field{'deferred', reflect.boolean(sys.deferred)},
			reflect.Field{'filtered_accesses', reflect.list_value(accesses)},
		])
	}
	mut sets := []reflect.Value{}
	for set in s.sets {
		sets << reflect.struct_value('', [
			reflect.Field{'name', reflect.str_value(set.name)},
			reflect.Field{'conditions', reflect.list_value(set.conditions.map(reflect.struct_value('',
				[reflect.Field{'name', reflect.str_value(it)}])))},
		])
	}
	mut hierarchy := []reflect.Value{}
	for e in s.hierarchy {
		if !e.from.is_set {
			continue
		}
		hierarchy << reflect.tuple_value('', [
			reflect.tuple_value('', [num(e.from.index)]),
			node_value(e.to),
		])
	}
	mut dependency := []reflect.Value{}
	for e in s.dependency {
		dependency << reflect.tuple_value('', [node_value(e.from), node_value(e.to)])
	}
	mut conflicts := []reflect.Value{}
	for c in s.conflicts {
		access := if c.all {
			reflect.ident('World')
		} else {
			reflect.tuple_value('Components', [t.list(c.components, mut w)])
		}
		conflicts << reflect.struct_value('', [
			reflect.Field{'system_1', num(c.system_1)},
			reflect.Field{'system_2', num(c.system_2)},
			reflect.Field{'conflicting_access', access},
		])
	}
	return reflect.struct_value('', [
		reflect.Field{'name', reflect.str_value(s.name)},
		reflect.Field{'systems', reflect.list_value(systems)},
		reflect.Field{'system_sets', reflect.list_value(sets)},
		reflect.Field{'hierarchy', reflect.list_value(hierarchy)},
		reflect.Field{'dependency', reflect.list_value(dependency)},
		reflect.Field{'components', reflect.list_value(t.components)},
		reflect.Field{'conflicts', reflect.list_value(conflicts)},
	])
}

// schedule_value_of returns one schedule's `ScheduleData` as a RON value
// (the remote protocol's `schedule.graph` uses it).
pub fn schedule_value_of(mut w ecs.World, label ecs.ScheduleLabel) !reflect.Value {
	snap := w.schedule_snapshot(label)!
	return schedule_value(snap, mut w)
}
