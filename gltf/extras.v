module gltf

import x.json2

// GltfExtras is the authored JSON extras value on an instantiated glTF node.
// Missing extras means no component; explicit JSON null is a present value.
pub struct GltfExtras {
pub mut:
	value json2.Any
}

// GltfExtras.new copies JSON containers recursively so scene instances can edit extras
// without changing source metadata or another instance's extras.
pub fn GltfExtras.new(value json2.Any) GltfExtras {
	return GltfExtras{ value: copy_extras(value) }
}

fn copy_extras(value json2.Any) json2.Any {
	match value {
		map[string]json2.Any {
			mut result := map[string]json2.Any{}
			for key, item in value {
				result[key] = copy_extras(item)
			}
			return result
		}
		[]json2.Any {
			mut result := []json2.Any{cap: value.len}
			for item in value {
				result << copy_extras(item)
			}
			return result
		}
		else {
			return value
		}
	}
}
