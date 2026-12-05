module remote

import x.json2
import volery.pkg.dev_tools.schedule_data
import volery.pkg.ecs
import volery.pkg.reflect

// `registry.schema`, `schedule.list` and `schedule.graph` (Bevy's
// `export_registry_types`, `schedule_list`, `schedule_graph`).

pub const registry_schema_method = 'registry.schema'
pub const schedule_list_method = 'schedule.list'
pub const schedule_graph_method = 'schedule.graph'

fn schema_methods() []NamedMethod {
	return [
		instant(registry_schema_method, export_registry_types),
		instant(schedule_list_method, process_remote_schedule_list_request),
		instant(schedule_graph_method, process_remote_schedule_graph_request),
	]
}

// reflect_types lists a registration's type data under Bevy's names
// (`SchemaTypesMetadata::default`): Component, Resource, Event, plus
// Default, Serialize and Deserialize, which every reflected V type has.
fn reflect_types(reg &reflect.TypeRegistration) []string {
	mut out := []string{}
	if rc := reflect.data[ecs.ReflectComponent](reg) {
		out << if rc.is_resource { 'Resource' } else { 'Component' }
	}
	if _ := reflect.data[ReflectEvent](reg) {
		out << 'Event'
	}
	out << ['Default', 'Serialize', 'Deserialize']
	return out
}

// primitive_schema_type maps a V primitive to Bevy's `SchemaType`
// (`map_json_type`); other opaque types are objects.
fn primitive_schema_type(name string) string {
	return match name {
		'bool' { 'boolean' }
		'u8', 'u16', 'u32', 'u64', 'usize' { 'uint' }
		'i8', 'i16', 'i32', 'int', 'i64', 'isize' { 'int' }
		'f32', 'f64' { 'float' }
		'string', 'rune' { 'string' }
		else { 'object' }
	}
}

// field_type_path is the `$ref` target of a field: the field type's
// registered path, else the path derived from its V name.
fn field_type_path(r &reflect.TypeRegistry, f reflect.FieldInfo) string {
	if reg := r.get_by_idx(f.type_idx) {
		return reg.info.type_path
	}
	name := f.type_name.trim_left('?&')
	return reflect.v_name_to_path(name)
}

fn ref_type(path string) json2.Any {
	return json2.Any({
		'type': json2.Any({
			r'$ref': json2.Any('#/\$defs/${path}')
		})
	})
}

fn str_list(xs []string) json2.Any {
	return json2.Any(xs.map(json2.Any(it)))
}

// type_schema is Bevy's `JsonSchemaBevyType` of a registration, with its
// camelCase keys in Bevy's field order and empty fields left out.
fn type_schema(mut w ecs.World, reg &reflect.TypeRegistration) json2.Any {
	r := registry_of(mut w)
	info := reg.info
	path := info.type_path
	mut obj := map[string]json2.Any{}
	obj['shortPath'] = json2.Any(info.short_path)
	obj['typePath'] = json2.Any(path)
	if path.contains('::') {
		obj['modulePath'] = json2.Any(path.all_before_last('::'))
		obj['crateName'] = json2.Any(path.all_before('::'))
	}
	obj['reflectTypes'] = str_list(reflect_types(reg))
	// The doc comment as JSON Schema's `description`, with
	// `-d volery_reflect_docs` (Bevy's schema has no docs; without the flag
	// the output is Bevy's).
	if info.docs != '' {
		obj['description'] = json2.Any(info.docs)
	}
	mut kind := 'Value'
	mut schema_type := primitive_schema_type(info.name)
	mut properties := map[string]json2.Any{}
	mut required := []string{}
	mut one_of := []json2.Any{}
	mut additional := ?bool(none)
	match info.kind {
		.struct_ {
			kind = 'Struct'
			schema_type = 'object'
			for f in info.fields {
				properties[f.name] = ref_type(field_type_path(r, f))
				if !f.type_name.starts_with('?') {
					required << f.name
				}
			}
			additional = false
		}
		.enum_ {
			kind = 'Enum'
			schema_type = 'string'
			one_of = info.variants.map(json2.Any(it))
		}
		.sum_type {
			kind = 'Enum'
			schema_type = 'object'
			for v in info.variants {
				one_of << json2.Any({
					'typePath':  json2.Any('${path}::${v}')
					'shortPath': json2.Any(v)
				})
			}
		}
		.list {
			kind = 'List'
			schema_type = 'array'
		}
		.array {
			kind = 'Array'
			schema_type = 'array'
		}
		.map {
			kind = 'Map'
			schema_type = 'object'
		}
		.option {
			kind = 'Enum'
			schema_type = 'object'
		}
		.opaque {}
	}
	obj['kind'] = json2.Any(kind)
	obj['type'] = json2.Any(schema_type)
	if a := additional {
		obj['additionalProperties'] = json2.Any(a)
	}
	if id := w.components().component_id_by_type_idx(info.type_idx) {
		if ci := w.components().get_info(id) {
			mut meta := map[string]json2.Any{}
			meta['mutable'] = json2.Any(!ci.immutable)
			meta['storageType'] = json2.Any(if ci.storage == .sparse_set {
				'SparseSet'
			} else {
				'Table'
			})
			meta['isSendAndSync'] = json2.Any(true)
			obj['componentInfo'] = json2.Any(meta)
		}
	}
	if properties.len > 0 {
		obj['properties'] = json2.Any(properties)
	}
	if required.len > 0 {
		obj['required'] = str_list(required)
	}
	if one_of.len > 0 {
		obj['oneOf'] = json2.Any(one_of)
	}
	return obj
}

// export_registry_types answers `registry.schema`: `{with_crates?,
// without_crates?, type_limit?: {with?, without?}}` → every matching
// registered type's schema, keyed by type path.
pub fn export_registry_types(params ?json2.Any, mut w ecs.World) !json2.Any {
	mut with_crates := []string{}
	mut without_crates := []string{}
	mut limit_with := []string{}
	mut limit_without := []string{}
	if p := params {
		obj := json_object(p, 'params')!
		with_crates = opt_string_list(obj, 'with_crates')!
		without_crates = opt_string_list(obj, 'without_crates')!
		if tl := obj['type_limit'] {
			tlo := json_object(tl, 'type_limit')!
			limit_with = opt_string_list(tlo, 'with')!
			limit_without = opt_string_list(tlo, 'without')!
		}
	}
	mut out := map[string]json2.Any{}
	r := registry_of(mut w)
	mut regs := r.iter()
	regs.sort(a.info.type_path < b.info.type_path)
	for reg in regs {
		path := reg.info.type_path
		if path.contains('::') {
			crate_name := path.all_before('::')
			if with_crates.len > 0 && crate_name !in with_crates {
				continue
			}
			if crate_name in without_crates {
				continue
			}
		}
		types := reflect_types(reg)
		if limit_with.len > 0 && !limit_with.any(it in types) {
			continue
		}
		if limit_without.any(it in types) {
			continue
		}
		out[path] = type_schema(mut w, reg)
	}
	return out
}

// process_remote_schedule_list_request answers `schedule.list`:
// `{schedule_labels, unavailable_schedule_labels, empty_schedule_labels}`.
// Volery never takes a schedule out while it runs, so none is unavailable.
pub fn process_remote_schedule_list_request(_ ?json2.Any, mut w ecs.World) !json2.Any {
	labels := w.schedule_labels()
	mut empty := []string{}
	for l in labels {
		if w.schedule_is_empty(l) {
			empty << l.name
		}
	}
	return json2.Any({
		'schedule_labels':             str_list(labels.map(it.name))
		'unavailable_schedule_labels': str_list([]string{})
		'empty_schedule_labels':       str_list(empty)
	})
}

// process_remote_schedule_graph_request answers `schedule.graph`:
// `{schedule_label}` → `{schedule_data}`, the schedule in
// `dev_tools.schedule_data`'s shape.
pub fn process_remote_schedule_graph_request(params ?json2.Any, mut w ecs.World) !json2.Any {
	obj := params_object(params)!
	name := field_string(obj, 'schedule_label')!
	label := w.schedule_labels().filter(it.name == name)[0] or {
		return resource_error_msg('Schedule with label=${name} not found. This may be because this schedule is currently running')
	}
	value := schedule_data.schedule_value_of(mut w, label) or {
		return BrpError{
			code:    internal_error
			message: 'Failed to collect the schedule data for ${name}: ${err.msg()}'
		}
	}
	mut data := value_to_json(value)
	unwrap_newtypes(mut data)
	return json2.Any({
		'schedule_data': data
	})
}

// unwrap_newtypes writes the hierarchy's `SystemSetIndex(n)` newtypes as
// `n` (serde_json writes newtype structs as their inner value; RON keeps
// the parentheses).
fn unwrap_newtypes(mut data json2.Any) {
	if mut data is map[string]json2.Any {
		if h := data['hierarchy'] {
			if h is []json2.Any {
				mut out := []json2.Any{}
				for pair in h {
					if pair is []json2.Any && pair.len == 2 {
						first := pair[0]
						if first is []json2.Any && first.len == 1 {
							out << json2.Any([first[0], pair[1]])
							continue
						}
					}
					out << pair
				}
				data['hierarchy'] = json2.Any(out)
			}
		}
	}
}
