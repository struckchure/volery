module remote

import sync
import x.json2
import volery.pkg.ecs
import volery.pkg.reflect

// The watching methods (Bevy's `+watch` handlers): run every frame, they
// send a result when something changed since their previous run.

pub const get_components_watch_method = 'world.get_components+watch'
pub const list_components_watch_method = 'world.list_components+watch'
pub const observe_watch_method = 'world.observe+watch'

fn watch_methods() []NamedMethod {
	return [
		watching(get_components_watch_method, process_remote_get_components_watching_request),
		watching(list_components_watch_method, process_remote_list_components_watching_request),
		watching(observe_watch_method, process_remote_observe_watching_request),
	]
}

fn watching(name string, h WatchingHandler) NamedMethod {
	return NamedMethod{name, RemoteMethod{
		watching: h
	}}
}

fn changed_since(w &ecs.World, e ecs.Entity, id ecs.ComponentId, st &WatchState, added bool) bool {
	a, c := w.component_ticks_by_id(e, id) or { return false }
	t := if added { a } else { c }
	return t > st.last_run && t <= st.this_run
}

// removed_from reads the removals of `id` since the request's previous run
// and reports whether `e` is among them.
fn removed_from(w &ecs.World, e ecs.Entity, id ecs.ComponentId, mut st WatchState) bool {
	seen := st.cursors[int(id)] or { u64(0) }
	entities, next := w.read_removed_by_id(id, seen)
	st.cursors[int(id)] = next
	return e in entities
}

fn component_name(mut w ecs.World, id ecs.ComponentId) ?string {
	if c := reflected_by_id(mut w, id) {
		return c.path
	}
	info := w.components().get_info(id)?
	return info.name
}

// process_remote_get_components_watching_request answers
// `world.get_components+watch`: like `world.get_components` for the
// components changed since the previous frame, plus `removed`, the paths
// removed from the entity.
pub fn process_remote_get_components_watching_request(params ?json2.Any, mut w ecs.World, mut st WatchState) !WatchResult {
	obj := params_object(params)!
	e := field_entity(obj, 'entity')!
	paths := string_list(field(obj, 'components')!, 'components')!
	strict := opt_bool(obj, 'strict')
	check_entity(w, e)!
	mut changed := []string{}
	mut removed := []string{}
	mut errors := map[string]json2.Any{}
	for path in paths {
		r := registry_of(mut w)
		reg := r.get_with_type_path(path) or {
			err := component_error_msg('Unknown component type: `${path}`')
			if strict {
				return err
			}
			errors[path] = err.to_json()
			continue
		}
		id := w.components().component_id_by_type_idx(reg.info.type_idx) or {
			err := component_error_msg('Unknown component: `${path}`')
			if strict {
				return err
			}
			errors[path] = err.to_json()
			continue
		}
		if changed_since(w, e, id, st, false) {
			changed << path
			continue
		}
		if removed_from(w, e, id, mut st) {
			removed << path
		}
	}
	if changed.len == 0 && removed.len == 0 {
		return watch_nothing()
	}
	mut components := map[string]json2.Any{}
	for path in changed {
		value := get_one_component(mut w, e, path) or {
			if strict {
				return err
			}
			errors[path] = brp_error(err).to_json()
			continue
		}
		components[path] = value
	}
	mut out := map[string]json2.Any{}
	out['components'] = json2.Any(components)
	out['removed'] = json2.Any(removed.map(json2.Any(it)))
	if !strict {
		out['errors'] = json2.Any(errors)
	}
	return watch_send(out)
}

// process_remote_list_components_watching_request answers
// `world.list_components+watch`: `{added, removed}`, the components the
// entity gained and lost since the previous frame.
pub fn process_remote_list_components_watching_request(params ?json2.Any, mut w ecs.World, mut st WatchState) !WatchResult {
	obj := params_object(params)!
	e := field_entity(obj, 'entity')!
	ids := w.entity_component_ids(e) or { return entity_not_found_error(e) }
	mut added := []string{}
	for id in ids {
		if changed_since(w, e, id, st, true) {
			if name := component_name(mut w, id) {
				added << name
			}
		}
	}
	mut removed := []string{}
	for id in w.removed_component_ids() {
		if removed_from(w, e, id, mut st) {
			if name := component_name(mut w, id) {
				removed << name
			}
		}
	}
	if added.len == 0 && removed.len == 0 {
		return watch_nothing()
	}
	return watch_send(json2.Any({
		'added':   json2.Any(added.map(json2.Any(it)))
		'removed': json2.Any(removed.map(json2.Any(it)))
	}))
}

// EventBuffer collects the events one `world.observe+watch` key observed
// (Bevy's `Arc<Mutex<Vec<Value>>>`).
@[heap]
pub struct EventBuffer {
mut:
	mu     &sync.Mutex = sync.new_mutex()
	events []json2.Any
}

fn (mut b EventBuffer) push(v json2.Any) {
	b.mu.lock()
	b.events << v
	b.mu.unlock()
}

fn (mut b EventBuffer) drain() []json2.Any {
	b.mu.lock()
	defer {
		b.mu.unlock()
	}
	out := b.events.clone()
	b.events.clear()
	return out
}

// BrpEventObservers holds the buffers of the observers `world.observe+watch`
// added, by `event` or `event@entity` (Bevy's resource).
pub struct BrpEventObservers {
mut:
	observers map[string]&EventBuffer
}

// EventRecorder is the observer `world.observe+watch` adds for event `E`.
pub struct EventRecorder[E] {
	buffer &EventBuffer = unsafe { nil }
mut:
	ev ecs.On[E]
}

fn (mut o EventRecorder[E]) run() ! {
	mut b := unsafe { o.buffer }
	b.push(value_to_json(reflect.to_value(o.ev.event())))
}

// process_remote_observe_watching_request answers `world.observe+watch`:
// `{event, entity?}` → the events of that type (on that entity) triggered
// since the previous frame, as an array; the observer is added on the first
// request for its key and kept.
pub fn process_remote_observe_watching_request(params ?json2.Any, mut w ecs.World, mut st WatchState) !WatchResult {
	obj := params_object(params)!
	event := field_string(obj, 'event')!
	mut target := ?ecs.Entity(none)
	if t := obj['entity'] {
		if t !is json2.Null {
			target = as_entity(t)!
		}
	}
	key := if t := target { '${event}@${t}' } else { event }
	if !w.contains_resource[BrpEventObservers]() {
		w.insert_resource(BrpEventObservers{})
	}
	mut buffer := &EventBuffer(unsafe { nil })
	if b := w.resource[BrpEventObservers]().observers[key] {
		buffer = b
	} else {
		r := registry_of(mut w)
		reg := r.get_with_type_path(event) or {
			return resource_error_msg('Unknown event type: `${event}`')
		}
		re := reflect.data[ReflectEvent](reg) or {
			return resource_error_msg('Event `${event}` is not reflectable')
		}
		buffer = &EventBuffer{}
		re.observe(mut w, target, buffer)
		w.flush_commands()
		mut res := w.resource_mut[BrpEventObservers]()
		res.get_mut().observers[key] = buffer
	}
	events := buffer.drain()
	if events.len == 0 {
		return watch_nothing()
	}
	return watch_send(json2.Any(events))
}
