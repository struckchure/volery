module gltf

import x.json2

// ExtensionHandler runs after core validation and before any assets are
// published. The raw document includes payloads on every glTF object; the
// mutable typed document is the output. Errors abort parsing/loading.
// A registered name also opts into accepting that required extension. Handlers
// must validate its payload and implement its semantics, not merely observe it.
pub interface ExtensionHandler {
	name() string
	process(document map[string]json2.Any, mut output Gltf) !
}

// parse_with_handlers invokes each registered handler once, in registration
// order (even when absent, so handlers can implement document-wide policy).
// Built-in extension names cannot be overridden.
pub fn parse_with_handlers(bytes []u8, resources map[string][]u8, handlers []ExtensionHandler) !Gltf {
	return parse_document(bytes, resources, handlers)
}

fn extension_declarations(root map[string]json2.Any, key string) ![]string {
	mut names := []string{}
	values := json_array(root, key)!
	if key in root && values.len == 0 {
		return error('gltf: ${key} must not be empty when present')
	}
	for value in values {
		if value !is string || value.str() == '' {
			return error('gltf: ${key} must contain nonempty extension names')
		}
		name := value.str()
		if name in names {
			return error('gltf: duplicate extension ${name} in ${key}')
		}
		names << name
	}
	return names
}

const builtin_extensions = ['KHR_texture_transform', 'KHR_materials_unlit',
	'KHR_materials_emissive_strength', 'KHR_lights_punctual', 'KHR_materials_anisotropy',
	'KHR_materials_clearcoat', 'KHR_materials_specular', 'KHR_materials_ior']!

fn extension_names(handlers []ExtensionHandler) ![]string {
	mut names := builtin_extensions[..].clone()
	for handler in handlers {
		name := handler.name()
		if name == '' || name in names {
			return error('gltf: empty or duplicate extension handler `${name}`')
		}
		names << name
	}
	return names
}
