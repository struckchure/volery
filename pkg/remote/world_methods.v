module remote

import x.json2
import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.reflect

// The `world.*` methods (Bevy's `builtin_methods.rs`): components and
// resources read and written by type path through `ecs.ReflectComponent`,
// entities spawned, despawned and reparented, events triggered and messages
// written through the type data `register_event` and `register_message`
// add.

pub const get_components_method = 'world.get_components'
pub const query_method = 'world.query'
pub const spawn_entity_method = 'world.spawn_entity'
pub const insert_components_method = 'world.insert_components'
pub const remove_components_method = 'world.remove_components'
pub const despawn_entity_method = 'world.despawn_entity'
pub const reparent_entities_method = 'world.reparent_entities'
pub const list_components_method = 'world.list_components'
pub const mutate_components_method = 'world.mutate_components'
pub const get_resources_method = 'world.get_resources'
pub const insert_resources_method = 'world.insert_resources'
pub const remove_resources_method = 'world.remove_resources'
pub const mutate_resources_method = 'world.mutate_resources'
pub const list_resources_method = 'world.list_resources'
pub const trigger_event_method = 'world.trigger_event'
pub const write_message_method = 'world.write_message'

fn world_methods() []NamedMethod {
	return [
		instant(get_components_method, process_remote_get_components_request),
		instant(query_method, process_remote_query_request),
		instant(spawn_entity_method, process_remote_spawn_entity_request),
		instant(insert_components_method, process_remote_insert_components_request),
		instant(remove_components_method, process_remote_remove_components_request),
		instant(despawn_entity_method, process_remote_despawn_entity_request),
		instant(reparent_entities_method, process_remote_reparent_entities_request),
		instant(list_components_method, process_remote_list_components_request),
		instant(mutate_components_method, process_remote_mutate_components_request),
		instant(get_resources_method, process_remote_get_resources_request),
		instant(insert_resources_method, process_remote_insert_resources_request),
		instant(remove_resources_method, process_remote_remove_resources_request),
		instant(mutate_resources_method, process_remote_mutate_resources_request),
		instant(list_resources_method, process_remote_list_resources_request),
		instant(trigger_event_method, process_remote_trigger_event_request),
		instant(write_message_method, process_remote_write_message_request),
	]
}

fn instant(name string, h InstantHandler) NamedMethod {
	return NamedMethod{name, RemoteMethod{
		instant: h
	}}
}

// ---- parameters ----

fn invalid_params_error(msg string) BrpError {
	return BrpError{
		code:    invalid_params
		message: msg
	}
}

// params_object is Bevy's `parse_some`: the params must be present and an
// object.
fn params_object(params ?json2.Any) !map[string]json2.Any {
	p := params or { return invalid_params_error('Params not provided') }
	if p is map[string]json2.Any {
		return p
	}
	return invalid_params_error('invalid type: expected a map')
}

fn field(obj map[string]json2.Any, name string) !json2.Any {
	return obj[name] or { return invalid_params_error('missing field `${name}`') }
}

fn field_entity(obj map[string]json2.Any, name string) !ecs.Entity {
	return as_entity(field(obj, name)!)!
}

fn as_entity(v json2.Any) !ecs.Entity {
	bits := match v {
		i64 { u64(v) }
		u64 { v }
		f64 { u64(v) }
		else { return invalid_params_error('invalid type: expected u64') }
	}
	return ecs.Entity.try_from_bits(bits) or {
		return invalid_params_error('invalid value: integer `${bits}`, expected a valid Entity')
	}
}

fn as_string(v json2.Any, name string) !string {
	if v is string {
		return v
	}
	return invalid_params_error('invalid type: expected a string for `${name}`')
}

fn field_string(obj map[string]json2.Any, name string) !string {
	return as_string(field(obj, name)!, name)!
}

fn string_list(v json2.Any, name string) ![]string {
	if v is []json2.Any {
		mut out := []string{}
		for x in v {
			out << as_string(x, name)!
		}
		return out
	}
	return invalid_params_error('invalid type: expected a sequence for `${name}`')
}

fn opt_string_list(obj map[string]json2.Any, name string) ![]string {
	v := obj[name] or { return []string{} }
	return string_list(v, name)!
}

fn opt_bool(obj map[string]json2.Any, name string) bool {
	v := obj[name] or { return false }
	return v is bool && v as bool
}

fn json_object(v json2.Any, name string) !map[string]json2.Any {
	if v is map[string]json2.Any {
		return v
	}
	return invalid_params_error('invalid type: expected a map for `${name}`')
}

// ---- registry ----

fn registry_of(mut w ecs.World) &reflect.TypeRegistry {
	return w.type_registry()
}

fn component_error_msg(msg string) BrpError {
	return BrpError{
		code:    component_error
		message: msg
	}
}

fn resource_error_msg(msg string) BrpError {
	return BrpError{
		code:    resource_error
		message: msg
	}
}

struct ReflectedComponent {
	reg &reflect.TypeRegistration
	rc  &ecs.ReflectComponent
}

// reflect_component is Bevy's `get_reflect_component`.
fn reflect_component(mut w ecs.World, path string) !ReflectedComponent {
	r := registry_of(mut w)
	reg := r.get_with_type_path(path) or {
		return component_error_msg('Unknown component type: `${path}`')
	}
	rc := reflect.data[ecs.ReflectComponent](reg) or {
		return component_error_msg("Component `${path}` isn't reflectable")
	}
	return ReflectedComponent{reg, rc}
}

fn reflect_resource(mut w ecs.World, path string) !ReflectedComponent {
	r := registry_of(mut w)
	reg := r.get_with_type_path(path) or {
		return resource_error_msg('Unknown resource type: `${path}`')
	}
	rc := reflect.data[ecs.ReflectComponent](reg) or {
		return resource_error_msg("Resource `${path}` isn't reflectable")
	}
	if !rc.is_resource {
		return resource_error_msg("Resource `${path}` isn't reflectable")
	}
	return ReflectedComponent{reg, rc}
}

fn entity_not_found_error(e ecs.Entity) BrpError {
	return BrpError{
		code:    entity_not_found
		message: 'Entity ${e} not found'
	}
}

fn check_entity(w &ecs.World, e ecs.Entity) ! {
	if !w.contains(e) {
		return entity_not_found_error(e)
	}
}

fn component_json(w &ecs.World, rc &ecs.ReflectComponent, e ecs.Entity) ?json2.Any {
	v := rc.get(w, e)?
	return value_to_json(v)
}

// ---- world.get_components ----

// process_remote_get_components_request answers `world.get_components`:
// `{entity, components, strict?}` → `{components: {path: value}, errors:
// {path: error}}`, or just the components map when strict.
pub fn process_remote_get_components_request(params ?json2.Any, mut w ecs.World) !json2.Any {
	obj := params_object(params)!
	e := field_entity(obj, 'entity')!
	paths := string_list(field(obj, 'components')!, 'components')!
	strict := opt_bool(obj, 'strict')
	check_entity(w, e)!
	mut components := map[string]json2.Any{}
	mut errors := map[string]json2.Any{}
	for path in paths {
		value := get_one_component(mut w, e, path) or {
			if strict {
				return err
			}
			errors[path] = brp_error(err).to_json()
			continue
		}
		components[path] = value
	}
	if strict {
		return components
	}
	return json2.Any({
		'components': json2.Any(components)
		'errors':     json2.Any(errors)
	})
}

fn get_one_component(mut w ecs.World, e ecs.Entity, path string) !json2.Any {
	c := reflect_component(mut w, path)!
	return component_json(w, c.rc, e) or {
		return BrpError{
			code:    component_not_present
			message: 'Component `${path}` not present in Entity ${e}'
		}
	}
}

// ---- world.query ----

struct QueryComponent {
	path string
	id   ecs.ComponentId
	rc   &ecs.ReflectComponent
}

// component_ids is Bevy's `get_component_ids`: registered components the
// world knows, and the paths that are not (an error when strict).
fn component_ids(mut w ecs.World, paths []string, strict bool) !([]QueryComponent, []string) {
	mut out := []QueryComponent{}
	mut unknown := []string{}
	for path in paths {
		r := registry_of(mut w)
		mut ok := false
		if reg := r.get_with_type_path(path) {
			if rc := reflect.data[ecs.ReflectComponent](reg) {
				if id := w.components().component_id_by_type_idx(reg.info.type_idx) {
					out << QueryComponent{path, id, rc}
					ok = true
				}
			}
		}
		if !ok {
			if strict {
				return component_error_msg("Component `${path}` isn't registered or used in the world")
			}
			unknown << path
		}
	}
	return out, unknown
}

fn has_component(w &ecs.World, e ecs.Entity, id ecs.ComponentId) bool {
	return w.get_by_id(e, id) != none
}

// process_remote_query_request answers `world.query`: `{data: {components,
// option, has}, filter: {with, without}, strict}` → `[{entity, components,
// has?}]` for every entity with the required and `with` components and none
// of the `without` ones.
pub fn process_remote_query_request(params ?json2.Any, mut w ecs.World) !json2.Any {
	mut required_paths := []string{}
	mut option_all := false
	mut option_paths := []string{}
	mut has_paths := []string{}
	mut with_paths := []string{}
	mut without_paths := []string{}
	mut strict := false
	if p := params {
		obj := json_object(p, 'params')!
		data := json_object(field(obj, 'data')!, 'data')!
		required_paths = opt_string_list(data, 'components')!
		if opt := data['option'] {
			if opt is string && opt as string == 'all' {
				option_all = true
			} else {
				option_paths = string_list(opt, 'option')!
			}
		}
		has_paths = opt_string_list(data, 'has')!
		if f := obj['filter'] {
			fo := json_object(f, 'filter')!
			with_paths = opt_string_list(fo, 'with')!
			without_paths = opt_string_list(fo, 'without')!
		}
		strict = opt_bool(obj, 'strict')
	}
	required, unknown_required := component_ids(mut w, required_paths, strict)!
	optional, _ := component_ids(mut w, option_paths, strict)!
	has, unknown_has := component_ids(mut w, has_paths, strict)!
	without, _ := component_ids(mut w, without_paths, strict)!
	with, unknown_with := component_ids(mut w, with_paths, strict)!
	if unknown_required.len > 0 || unknown_with.len > 0 {
		return json2.Any([]json2.Any{})
	}
	mut rows := []json2.Any{}
	for e in w.all_entities() {
		if w.is_resource_entity(e) {
			continue
		}
		if !required.all(has_component(w, e, it.id)) || !with.all(has_component(w, e, it.id))
			|| without.any(has_component(w, e, it.id)) {
			continue
		}
		mut components := map[string]json2.Any{}
		for c in required {
			if v := component_json(w, c.rc, e) {
				components[c.path] = v
			}
		}
		if option_all {
			ids := w.entity_component_ids(e) or { []ecs.ComponentId{} }
			for id in ids {
				if required.any(it.id == id) {
					continue
				}
				if c := reflected_by_id(mut w, id) {
					if v := component_json(w, c.rc, e) {
						components[c.path] = v
					}
				}
			}
		} else {
			for c in optional {
				if required.any(it.id == c.id) {
					continue
				}
				if v := component_json(w, c.rc, e) {
					components[c.path] = v
				}
			}
		}
		mut row := map[string]json2.Any{}
		row['entity'] = json2.Any(e.to_bits())
		row['components'] = json2.Any(components)
		mut has_map := map[string]json2.Any{}
		for c in has {
			has_map[c.path] = json2.Any(has_component(w, e, c.id))
		}
		for path in unknown_has {
			has_map[path] = json2.Any(false)
		}
		if has_map.len > 0 {
			row['has'] = json2.Any(has_map)
		}
		rows << json2.Any(row)
	}
	return json2.Any(rows)
}

// reflected_by_id finds the registration of component `id`, if reflected.
fn reflected_by_id(mut w ecs.World, id ecs.ComponentId) ?QueryComponent {
	info := w.components().get_info(id)?
	r := registry_of(mut w)
	reg := r.get_by_idx(info.type_idx)?
	rc := reflect.data[ecs.ReflectComponent](reg)?
	return QueryComponent{reg.info.type_path, id, rc}
}

// ---- spawn, insert, remove, despawn, reparent ----

fn insert_components(mut w ecs.World, e ecs.Entity, components map[string]json2.Any) ! {
	for path, value in components {
		c := reflect_component(mut w, path)!
		c.rc.insert(mut w, e, json_to_value(value)) or {
			return component_error_msg(err.msg())
		}
	}
}

// process_remote_spawn_entity_request answers `world.spawn_entity`:
// `{components: {path: value}}` → `{entity}`.
pub fn process_remote_spawn_entity_request(params ?json2.Any, mut w ecs.World) !json2.Any {
	obj := params_object(params)!
	components := json_object(field(obj, 'components')!, 'components')!
	e := w.spawn_empty()
	insert_components(mut w, e, components) or {
		w.despawn(e)
		return err
	}
	w.flush_commands()
	return json2.Any({
		'entity': json2.Any(e.to_bits())
	})
}

// process_remote_insert_components_request answers
// `world.insert_components`: `{entity, components}` → `null`.
pub fn process_remote_insert_components_request(params ?json2.Any, mut w ecs.World) !json2.Any {
	obj := params_object(params)!
	e := field_entity(obj, 'entity')!
	components := json_object(field(obj, 'components')!, 'components')!
	check_entity(w, e)!
	insert_components(mut w, e, components)!
	w.flush_commands()
	return json2.null
}

// process_remote_remove_components_request answers
// `world.remove_components`: `{entity, components}` → `null`.
pub fn process_remote_remove_components_request(params ?json2.Any, mut w ecs.World) !json2.Any {
	obj := params_object(params)!
	e := field_entity(obj, 'entity')!
	paths := string_list(field(obj, 'components')!, 'components')!
	check_entity(w, e)!
	for path in paths {
		c := reflect_component(mut w, path)!
		c.rc.remove(mut w, e) or {}
	}
	w.flush_commands()
	return json2.null
}

// process_remote_despawn_entity_request answers `world.despawn_entity`:
// `{entity}` → `null`.
pub fn process_remote_despawn_entity_request(params ?json2.Any, mut w ecs.World) !json2.Any {
	obj := params_object(params)!
	e := field_entity(obj, 'entity')!
	check_entity(w, e)!
	w.despawn(e)
	w.flush_commands()
	return json2.null
}

// process_remote_reparent_entities_request answers
// `world.reparent_entities`: `{entities, parent?}` → `null`; without a
// parent the entities lose theirs.
pub fn process_remote_reparent_entities_request(params ?json2.Any, mut w ecs.World) !json2.Any {
	obj := params_object(params)!
	v := field(obj, 'entities')!
	if v !is []json2.Any {
		return invalid_params_error('invalid type: expected a sequence for `entities`')
	}
	mut entities := []ecs.Entity{}
	for x in v as []json2.Any {
		entities << as_entity(x)!
	}
	mut parent := ?ecs.Entity(none)
	if p := obj['parent'] {
		if p !is json2.Null {
			parent = as_entity(p)!
		}
	}
	if pe := parent {
		if !w.contains(pe) {
			return entity_not_found_error(pe)
		}
		for e in entities {
			if e == pe {
				return BrpError{
					code:    self_reparent
					message: 'Cannot reparent Entity ${e} to itself'
				}
			}
			w.insert(e, ecs.ChildOf{pe}) or { return entity_not_found_error(e) }
		}
	} else {
		for e in entities {
			check_entity(w, e)!
			w.remove[ecs.ChildOf](e) or {}
		}
	}
	w.flush_commands()
	return json2.null
}

// ---- lists ----

// process_remote_list_components_request answers `world.list_components`:
// with `{entity}` the entity's components (type paths where registered,
// else the V type name), without params every reflected component type;
// sorted.
pub fn process_remote_list_components_request(params ?json2.Any, mut w ecs.World) !json2.Any {
	mut out := []string{}
	if p := params {
		obj := json_object(p, 'params')!
		e := field_entity(obj, 'entity')!
		ids := w.entity_component_ids(e) or { return entity_not_found_error(e) }
		for id in ids {
			if c := reflected_by_id(mut w, id) {
				out << c.path
			} else if info := w.components().get_info(id) {
				out << info.name
			}
		}
	} else {
		r := registry_of(mut w)
		for reg in r.iter() {
			if rc := reflect.data[ecs.ReflectComponent](reg) {
				if !rc.is_resource {
					out << reg.info.type_path
				}
			}
		}
	}
	out.sort()
	return json2.Any(out.map(json2.Any(it)))
}

// process_remote_list_resources_request answers `world.list_resources`:
// every reflected resource type, sorted.
pub fn process_remote_list_resources_request(_ ?json2.Any, mut w ecs.World) !json2.Any {
	mut out := []string{}
	r := registry_of(mut w)
	for reg in r.iter() {
		if rc := reflect.data[ecs.ReflectComponent](reg) {
			if rc.is_resource {
				out << reg.info.type_path
			}
		}
	}
	out.sort()
	return json2.Any(out.map(json2.Any(it)))
}

// ---- mutate ----

// set_by_path sets `path` of the value at `ptr` to `value` (Bevy's
// `reflect_path_mut().try_apply()`).
fn set_by_path(reg &reflect.TypeRegistration, ptr voidptr, path string, value json2.Any) ! {
	reflect.set_path_value(reg, ptr, path, json_to_value(value))!
}

// process_remote_mutate_components_request answers
// `world.mutate_components`: `{entity, component, path, value}` → `null`.
pub fn process_remote_mutate_components_request(params ?json2.Any, mut w ecs.World) !json2.Any {
	obj := params_object(params)!
	e := field_entity(obj, 'entity')!
	path := field_string(obj, 'component')!
	field_path := field_string(obj, 'path')!
	value := field(obj, 'value')!
	c := reflect_component(mut w, path)!
	check_entity(w, e)!
	id := c.rc.register(mut w)
	ptr := w.get_by_id(e, id) or {
		return component_error_msg('Cannot reflect component `${path}`')
	}
	set_by_path(c.reg, ptr, field_path, value) or { return component_error_msg(err.msg()) }
	w.mark_changed_by_id(e, id)
	return json2.null
}

// ---- resources ----

fn resource_ptr(mut w ecs.World, c ReflectedComponent, path string) !(ecs.Entity, ecs.ComponentId, voidptr) {
	id := c.rc.register(mut w)
	e := w.resource_entity_by_id(id) or {
		return BrpError{
			code:    resource_not_present
			message: 'Resource `${path}` not present in the world'
		}
	}
	ptr := w.get_by_id(e, id) or {
		return BrpError{
			code:    resource_not_present
			message: 'Resource `${path}` not present in the world'
		}
	}
	return e, id, ptr
}

// process_remote_get_resources_request answers `world.get_resources`:
// `{resource}` → `{value}`.
pub fn process_remote_get_resources_request(params ?json2.Any, mut w ecs.World) !json2.Any {
	obj := params_object(params)!
	path := field_string(obj, 'resource')!
	c := reflect_resource(mut w, path)!
	_, _, ptr := resource_ptr(mut w, c, path)!
	return json2.Any({
		'value': value_to_json(c.reg.to_value_fn(ptr))
	})
}

// process_remote_insert_resources_request answers `world.insert_resources`:
// `{resource, value}` → `null`.
pub fn process_remote_insert_resources_request(params ?json2.Any, mut w ecs.World) !json2.Any {
	obj := params_object(params)!
	path := field_string(obj, 'resource')!
	value := field(obj, 'value')!
	c := reflect_resource(mut w, path)!
	insert := c.rc.insert_resource or { return resource_error_msg("Resource `${path}` isn't reflectable") }
	insert(mut w, json_to_value(value)) or { return resource_error_msg(err.msg()) }
	w.flush_commands()
	return json2.null
}

// process_remote_remove_resources_request answers `world.remove_resources`:
// `{resource}` → `null`.
pub fn process_remote_remove_resources_request(params ?json2.Any, mut w ecs.World) !json2.Any {
	obj := params_object(params)!
	path := field_string(obj, 'resource')!
	c := reflect_resource(mut w, path)!
	id := c.rc.register(mut w)
	// The resource's entity stays, as `World::remove_resource` leaves it.
	if e := w.resource_entity_by_id(id) {
		c.rc.remove(mut w, e) or {}
		w.flush_commands()
	}
	return json2.null
}

// process_remote_mutate_resources_request answers `world.mutate_resources`:
// `{resource, path, value}` → `null`.
pub fn process_remote_mutate_resources_request(params ?json2.Any, mut w ecs.World) !json2.Any {
	obj := params_object(params)!
	path := field_string(obj, 'resource')!
	field_path := field_string(obj, 'path')!
	value := field(obj, 'value')!
	c := reflect_resource(mut w, path)!
	e, id, ptr := resource_ptr(mut w, c, path)!
	set_by_path(c.reg, ptr, field_path, value) or { return resource_error_msg(err.msg()) }
	w.mark_changed_by_id(e, id)
	return json2.null
}

// ---- events and messages ----

// ReflectEvent lets the remote protocol trigger event `E` from a value
// (Bevy's `ReflectEvent` type data); add it with `register_event[E]`.
pub struct ReflectEvent {
pub:
	trigger fn (mut w ecs.World, v reflect.Value) ! @[required]
	// observe adds an observer that records each event of `E` in `buffer`
	// (on `target` only, when given; Bevy's `create_observer`).
	observe fn (mut w ecs.World, target ?ecs.Entity, buffer &EventBuffer) @[required]
}

// ReflectMessage lets the remote protocol write message `M` from a value
// (Bevy's `ReflectMessage`); add it with `register_message[M]`.
pub struct ReflectMessage {
pub:
	write fn (mut w ecs.World, v reflect.Value) ! @[required]
}

// register_event registers event `E` for reflection with its
// `ReflectEvent` data (Bevy's `#[reflect(Event)]`).
pub fn register_event[E](mut a app.App) {
	mut w := a.world_mut()
	mut r := w.type_registry()
	mut reg := r.register[E]()
	reflect.insert_data(mut reg, &ReflectEvent{
		trigger: fn [E](mut w ecs.World, v reflect.Value) ! {
			ev := reflect.from_value[E](v)!
			w.trigger(ev)
		}
		observe: fn [E](mut w ecs.World, target ?ecs.Entity, buffer &EventBuffer) {
			cfg := ecs.observer(EventRecorder[E]{
				buffer: buffer
			})
			if t := target {
				w.observe(t, cfg)
			} else {
				w.add_observer(cfg)
			}
		}
	})
}

// register_message registers message `M` for reflection with its
// `ReflectMessage` data (Bevy's `#[reflect(Message)]`).
pub fn register_message[M](mut a app.App) {
	mut w := a.world_mut()
	mut r := w.type_registry()
	mut reg := r.register[M]()
	reflect.insert_data(mut reg, &ReflectMessage{
		write: fn [M](mut w ecs.World, v reflect.Value) ! {
			m := reflect.from_value[M](v)!
			w.write_message(m) or {}
		}
	})
}

fn payload(obj map[string]json2.Any) reflect.Value {
	v := obj['value'] or { return reflect.unit() }
	return json_to_value(v)
}

// process_remote_trigger_event_request answers `world.trigger_event`:
// `{event, value?}` → `null`.
pub fn process_remote_trigger_event_request(params ?json2.Any, mut w ecs.World) !json2.Any {
	obj := params_object(params)!
	path := field_string(obj, 'event')!
	r := registry_of(mut w)
	reg := r.get_with_type_path(path) or {
		return resource_error_msg('Unknown event type: `${path}`')
	}
	re := reflect.data[ReflectEvent](reg) or {
		return resource_error_msg('Event `${path}` is not reflectable')
	}
	re.trigger(mut w, payload(obj)) or { return resource_error_msg('${path} is invalid: ${err.msg()}') }
	w.flush_commands()
	return json2.null
}

// process_remote_write_message_request answers `world.write_message`:
// `{message, value?}` → `null`.
pub fn process_remote_write_message_request(params ?json2.Any, mut w ecs.World) !json2.Any {
	obj := params_object(params)!
	path := field_string(obj, 'message')!
	r := registry_of(mut w)
	reg := r.get_with_type_path(path) or {
		return resource_error_msg('Unknown message type: `${path}`')
	}
	rm := reflect.data[ReflectMessage](reg) or {
		return resource_error_msg('Message `${path}` is not reflectable')
	}
	rm.write(mut w, payload(obj)) or { return resource_error_msg('${path} is invalid: ${err.msg()}') }
	return json2.null
}
