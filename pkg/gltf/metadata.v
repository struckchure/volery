module gltf

import math
import x.json2

// GltfTextureTransform retains the extension's optional texCoord override.
// A tex_coord of -1 means use TextureInfo.tex_coord.
pub struct GltfTextureTransform {
pub mut:
	offset    []f32 = [f32(0), 0]
	rotation  f32
	scale     []f32 = [f32(1), 1]
	tex_coord int   = -1
}

// TextureInfo uses index -1 for an absent texture channel.
pub struct TextureInfo {
pub mut:
	index      int = -1
	tex_coord  int
	transform  GltfTextureTransform
	extras     ?json2.Any
	extensions ?json2.Any
}

// GltfMaterial contains glTF factors without renderer-specific conversions.
pub struct GltfMaterial {
pub mut:
	name                       string
	base_color_factor          []f32 = [f32(1), 1, 1, 1]
	base_color_texture         TextureInfo
	metallic_factor            f32 = 1
	roughness_factor           f32 = 1
	metallic_roughness_texture TextureInfo
	normal_texture             TextureInfo
	normal_scale               f32 = 1
	occlusion_texture          TextureInfo
	occlusion_strength         f32 = 1
	emissive_texture           TextureInfo
	emissive_factor            []f32  = [f32(0), 0, 0]
	alpha_mode                 string = 'OPAQUE'
	alpha_cutoff               f32    = 0.5
	double_sided               bool
	unlit                      bool
	emissive_strength          f32 = 1
	anisotropy                 ?GltfAnisotropy
	clearcoat                  ?GltfClearcoat
	specular                   ?GltfSpecular
	ior                        ?f32
	extras                     ?json2.Any
	extensions                 ?json2.Any
}

pub struct GltfSampler {
pub mut:
	name       string
	mag_filter int = -1
	min_filter int = -1
	wrap_s     int = 10497
	wrap_t     int = 10497
	extras     ?json2.Any
}

pub struct GltfTexture {
pub mut:
	name       string
	sampler    int = -1
	source     int = -1
	extras     ?json2.Any
	extensions ?json2.Any
}

pub struct GltfNode {
pub mut:
	name        string
	mesh        int = -1
	camera      int = -1
	skin        int = -1
	light       int = -1
	children    []int
	matrix      []f32
	translation []f32 = [f32(0), 0, 0]
	rotation    []f32 = [f32(0), 0, 0, 1]
	scale       []f32 = [f32(1), 1, 1]
	weights     []f32
	extras      ?json2.Any
	extensions  ?json2.Any
}

pub struct GltfScene {
pub mut:
	name   string
	nodes  []int
	extras ?json2.Any
}

// Camera parameters are in glTF units (radians for yfov).
// An absent perspective zfar/aspectRatio is represented by none.
pub struct GltfCamera {
pub mut:
	name         string
	type         string
	yfov         f32
	aspect_ratio ?f32
	znear        f32
	zfar         ?f32
	xmag         f32
	ymag         f32
	extras       ?json2.Any
}

pub struct GltfLight {
pub mut:
	name             string
	type             string
	color            []f32 = [f32(1), 1, 1]
	intensity        f32   = 1
	range            ?f32
	inner_cone_angle f32
	outer_cone_angle f32 = 0.7853981633974483
	extras           ?json2.Any
}

fn meta_object(value json2.Any, path string) !map[string]json2.Any {
	if value is map[string]json2.Any {
		return value
	}
	return error('${path}: expected object')
}

fn meta_array(obj map[string]json2.Any, key string) ![]json2.Any {
	if key !in obj {
		return []json2.Any{}
	}
	value := obj[key] or { return error('${key}: missing array') }
	if value is []json2.Any {
		return value
	}
	return error('${key}: expected array')
}

fn meta_obj(obj map[string]json2.Any, key string) !map[string]json2.Any {
	if key !in obj {
		return map[string]json2.Any{}
	}
	value := obj[key] or { return error('${key}: missing object') }
	return meta_object(value, key)
}

fn meta_number(value json2.Any, path string) !f64 {
	match value {
		f64, f32, i64, int, i32, i16, i8, u64, u32, u16, u8 {
			n := value.f64()
			if math.is_nan(n) || math.is_inf(n, 0) || math.abs(n) > 3.4028234663852886e38 {
				return error('${path}: expected finite f32 number')
			}
			return n
		}
		else { return error('${path}: expected number') }
	}
}

fn meta_float(obj map[string]json2.Any, key string, fallback f32) !f32 {
	if key !in obj {
		return fallback
	}
	value := obj[key] or { return fallback }
	return f32(meta_number(value, key)!)
}

fn meta_int_value(value json2.Any, path string) !int {
	n := meta_number(value, path)!
	if n < 0 || n > 2147483647 || n != math.floor(n) {
		return error('${path}: expected nonnegative integer')
	}
	return int(n)
}

fn meta_int(obj map[string]json2.Any, key string, fallback int) !int {
	if key !in obj {
		return fallback
	}
	value := obj[key] or { return fallback }
	return meta_int_value(value, key)
}

fn meta_string(obj map[string]json2.Any, key string, fallback string) !string {
	if key !in obj {
		return fallback
	}
	value := obj[key] or { return fallback }
	if value is string {
		return value
	}
	return error('${key}: expected string')
}

fn meta_bool(obj map[string]json2.Any, key string, fallback bool) !bool {
	if key !in obj {
		return fallback
	}
	value := obj[key] or { return fallback }
	if value is bool {
		return value
	}
	return error('${key}: expected boolean')
}

fn meta_optional(obj map[string]json2.Any, key string) ?json2.Any {
	if key in obj {
		return obj[key] or { return none }
	}
	return none
}

fn meta_vector(obj map[string]json2.Any, key string, fallback []f32, size int) ![]f32 {
	if key !in obj {
		return fallback.clone()
	}
	items := meta_array(obj, key)!
	if size >= 0 && items.len != size {
		return error('${key}: expected ${size} components')
	}
	mut result := []f32{cap: items.len}
	for item in items {
		result << f32(meta_number(item, key)!)
	}
	return result
}

fn meta_indices(obj map[string]json2.Any, key string, count int) ![]int {
	mut result := []int{}
	mut seen := map[int]bool{}
	for item in meta_array(obj, key)! {
		index := meta_int_value(item, key)!
		meta_ref(index, count, key)!
		if index in seen {
			return error('${key}: duplicate index ${index}')
		}
		seen[index] = true
		result << index
	}
	return result
}

fn meta_ref(index int, count int, path string) ! {
	if index < 0 || index >= count {
		return error('${path}: index ${index} out of range (${count})')
	}
}

fn meta_index(obj map[string]json2.Any, key string, count int) !int {
	if key !in obj {
		return -1
	}
	index := meta_int(obj, key, -1)!
	meta_ref(index, count, key)!
	return index
}

fn meta_unit(values []f32, path string) ! {
	for value in values {
		if value < 0 || value > 1 {
			return error('${path}: components must be in [0, 1]')
		}
	}
}

fn meta_nonnegative(value f32, path string) ! {
	if value < 0 {
		return error('${path}: must be nonnegative')
	}
}

fn meta_texture(obj map[string]json2.Any, key string, count int) !TextureInfo {
	if key !in obj {
		return TextureInfo{}
	}
	t := meta_obj(obj, key)!
	if 'index' !in t {
		return error('${key}: index is required')
	}
	mut info := TextureInfo{
		index:      meta_index(t, 'index', count)!
		tex_coord:  meta_int(t, 'texCoord', 0)!
		extras:     meta_optional(t, 'extras')
		extensions: meta_optional(t, 'extensions')
	}
	ext := meta_obj(t, 'extensions')!
	if 'KHR_texture_transform' in ext {
		transform := meta_obj(ext, 'KHR_texture_transform')!
		info.transform = GltfTextureTransform{
			offset:    meta_vector(transform, 'offset', [f32(0), 0], 2)!
			rotation:  meta_float(transform, 'rotation', 0)!
			scale:     meta_vector(transform, 'scale', [f32(1), 1], 2)!
			tex_coord: meta_int(transform, 'texCoord', -1)!
		}
	}
	return info
}

fn meta_material(obj map[string]json2.Any, texture_count int) !GltfMaterial {
	pbr := meta_obj(obj, 'pbrMetallicRoughness')!
	ext := meta_obj(obj, 'extensions')!
	mut material := GltfMaterial{
		name:                       meta_string(obj, 'name', '')!
		base_color_factor:          meta_vector(pbr, 'baseColorFactor', [f32(1), 1, 1, 1], 4)!
		base_color_texture:         meta_texture(pbr, 'baseColorTexture', texture_count)!
		metallic_factor:            meta_float(pbr, 'metallicFactor', 1)!
		roughness_factor:           meta_float(pbr, 'roughnessFactor', 1)!
		metallic_roughness_texture: meta_texture(pbr, 'metallicRoughnessTexture', texture_count)!
		normal_texture:             meta_texture(obj, 'normalTexture', texture_count)!
		normal_scale:               meta_float(meta_obj(obj, 'normalTexture')!, 'scale', 1)!
		occlusion_texture:          meta_texture(obj, 'occlusionTexture', texture_count)!
		occlusion_strength:         meta_float(meta_obj(obj, 'occlusionTexture')!, 'strength', 1)!
		emissive_texture:           meta_texture(obj, 'emissiveTexture', texture_count)!
		emissive_factor:            meta_vector(obj, 'emissiveFactor', [f32(0), 0, 0], 3)!
		alpha_mode:                 meta_string(obj, 'alphaMode', 'OPAQUE')!
		alpha_cutoff:               meta_float(obj, 'alphaCutoff', 0.5)!
		double_sided:               meta_bool(obj, 'doubleSided', false)!
		unlit:                      'KHR_materials_unlit' in ext
		extras:                     meta_optional(obj, 'extras')
		extensions:                 meta_optional(obj, 'extensions')
	}
	if material.unlit {
		meta_obj(ext, 'KHR_materials_unlit')!
	}
	if 'KHR_materials_emissive_strength' in ext {
		strength := meta_obj(ext, 'KHR_materials_emissive_strength')!
		material.emissive_strength = meta_float(strength, 'emissiveStrength', 1)!
	}
	meta_unit(material.base_color_factor, 'baseColorFactor')!
	meta_unit([material.metallic_factor, material.roughness_factor, material.occlusion_strength],
		'material factors')!
	meta_unit(material.emissive_factor, 'emissiveFactor')!
	meta_nonnegative(material.alpha_cutoff, 'alphaCutoff')!
	meta_nonnegative(material.emissive_strength, 'emissiveStrength')!
	if material.alpha_mode !in ['OPAQUE', 'MASK', 'BLEND'] {
		return error('alphaMode: unsupported value ${material.alpha_mode}')
	}
	read_material_extensions(ext, texture_count, mut material)!
	return material
}

fn meta_camera(obj map[string]json2.Any) !GltfCamera {
	kind := meta_string(obj, 'type', '')!
	mut camera := GltfCamera{
		name:   meta_string(obj, 'name', '')!
		type:   kind
		extras: meta_optional(obj, 'extras')
	}
	if kind == 'perspective' {
		if 'perspective' !in obj {
			return error('camera: perspective parameters required')
		}
		p := meta_obj(obj, 'perspective')!
		camera.yfov = meta_float(p, 'yfov', 0)!
		camera.znear = meta_float(p, 'znear', 0)!
		if camera.yfov <= 0 || camera.yfov >= math.pi || camera.znear <= 0 {
			return error('camera: yfov must be in (0, pi), znear must be positive')
		}
		if 'aspectRatio' in p {
			ratio := meta_float(p, 'aspectRatio', 0)!
			if ratio <= 0 {
				return error('camera: aspectRatio must be positive')
			}
			camera.aspect_ratio = ratio
		}
		if 'zfar' in p {
			far := meta_float(p, 'zfar', 0)!
			if far <= camera.znear {
				return error('camera: zfar must exceed znear')
			}
			camera.zfar = far
		}
	} else if kind == 'orthographic' {
		p := meta_obj(obj, 'orthographic')!
		if 'znear' !in p || 'zfar' !in p || 'xmag' !in p || 'ymag' !in p {
			return error('camera: orthographic xmag, ymag, znear and zfar required')
		}
		camera.xmag = meta_float(p, 'xmag', 0)!
		camera.ymag = meta_float(p, 'ymag', 0)!
		camera.znear = meta_float(p, 'znear', 0)!
		far := meta_float(p, 'zfar', 0)!
		if camera.xmag == 0 || camera.ymag == 0 || camera.znear < 0 || far <= camera.znear {
			return error('camera: invalid orthographic magnitudes or clipping planes')
		}
		camera.zfar = far
	} else {
		return error('camera: invalid type ${kind}')
	}
	return camera
}

fn meta_light(obj map[string]json2.Any) !GltfLight {
	mut light := GltfLight{
		name:      meta_string(obj, 'name', '')!
		type:      meta_string(obj, 'type', '')!
		color:     meta_vector(obj, 'color', [f32(1), 1, 1], 3)!
		intensity: meta_float(obj, 'intensity', 1)!
		extras:    meta_optional(obj, 'extras')
	}
	if light.type !in ['directional', 'point', 'spot'] {
		return error('light: invalid type ${light.type}')
	}
	meta_unit(light.color, 'light.color')!
	meta_nonnegative(light.intensity, 'light.intensity')!
	if 'range' in obj {
		if light.type == 'directional' {
			return error('light.range: directional lights have no range')
		}
		range := meta_float(obj, 'range', 0)!
		if range <= 0 {
			return error('light.range: must be positive')
		}
		light.range = range
	}
	if light.type == 'spot' && 'spot' !in obj {
		return error('light.spot: spot parameters are required')
	}
	if 'spot' in obj {
		if light.type != 'spot' {
			return error('light.spot: parameters require a spot light')
		}
		spot := meta_obj(obj, 'spot')!
		light.inner_cone_angle = meta_float(spot, 'innerConeAngle', 0)!
		light.outer_cone_angle = meta_float(spot, 'outerConeAngle', 0.7853981633974483)!
	}
	if light.inner_cone_angle < 0 || light.outer_cone_angle <= light.inner_cone_angle
		|| light.outer_cone_angle > math.pi / 2 {
		return error('light.spot: expected 0 <= innerConeAngle < outerConeAngle <= pi/2')
	}
	return light
}

// read_metadata runs after images and meshes have been loaded. All indices are
// retained in glTF index space; no renderer assets or transforms are constructed.
fn read_metadata(root map[string]json2.Any, mut out Gltf) ! {
	out.extras = meta_optional(root, 'extras')
	for value in meta_array(root, 'samplers')! {
		obj := meta_object(value, 'sampler')!
		sampler := GltfSampler{
			name:       meta_string(obj, 'name', '')!
			mag_filter: meta_int(obj, 'magFilter', -1)!
			min_filter: meta_int(obj, 'minFilter', -1)!
			wrap_s:     meta_int(obj, 'wrapS', 10497)!
			wrap_t:     meta_int(obj, 'wrapT', 10497)!
			extras:     meta_optional(obj, 'extras')
		}
		if sampler.mag_filter !in [-1, 9728, 9729]
			|| sampler.min_filter !in [-1, 9728, 9729, 9984, 9985, 9986, 9987]
			|| sampler.wrap_s !in [33071, 33648, 10497]
			|| sampler.wrap_t !in [33071, 33648, 10497] {
			return error('sampler: invalid filter or wrapping constant')
		}
		out.samplers << sampler
	}
	for value in meta_array(root, 'textures')! {
		obj := meta_object(value, 'texture')!
		out.textures << GltfTexture{
			name:       meta_string(obj, 'name', '')!
			sampler:    meta_index(obj, 'sampler', out.samplers.len)!
			source:     meta_index(obj, 'source', out.images.len)!
			extras:     meta_optional(obj, 'extras')
			extensions: meta_optional(obj, 'extensions')
		}
	}
	for value in meta_array(root, 'materials')! {
		out.materials << meta_material(meta_object(value, 'material')!, out.textures.len)!
	}
	for value in meta_array(root, 'cameras')! {
		out.cameras << meta_camera(meta_object(value, 'camera')!)!
	}
	extensions := meta_obj(root, 'extensions')!
	lights := meta_obj(extensions, 'KHR_lights_punctual')!
	for value in meta_array(lights, 'lights')! {
		out.lights << meta_light(meta_object(value, 'light')!)!
	}
	nodes := meta_array(root, 'nodes')!
	skins := meta_array(root, 'skins')!
	for value in nodes {
		obj := meta_object(value, 'node')!
		ext := meta_obj(obj, 'extensions')!
		light := meta_obj(ext, 'KHR_lights_punctual')!
		if 'KHR_lights_punctual' in ext && 'light' !in light {
			return error('node.KHR_lights_punctual: light required')
		}
		if 'matrix' in obj && ('translation' in obj || 'rotation' in obj || 'scale' in obj) {
			return error('node: matrix and TRS are mutually exclusive')
		}
		node := GltfNode{
			name:        meta_string(obj, 'name', '')!
			mesh:        meta_index(obj, 'mesh', out.meshes.len)!
			camera:      meta_index(obj, 'camera', out.cameras.len)!
			skin:        meta_index(obj, 'skin', skins.len)!
			light:       meta_index(light, 'light', out.lights.len)!
			children:    meta_indices(obj, 'children', nodes.len)!
			matrix:      meta_vector(obj, 'matrix', []f32{}, 16)!
			translation: meta_vector(obj, 'translation', [f32(0), 0, 0], 3)!
			rotation:    meta_vector(obj, 'rotation', [f32(0), 0, 0, 1], 4)!
			scale:       meta_vector(obj, 'scale', [f32(1), 1, 1], 3)!
			weights:     meta_vector(obj, 'weights', []f32{}, -1)!
			extras:      meta_optional(obj, 'extras')
			extensions:  meta_optional(obj, 'extensions')
		}
		mut norm := f32(0)
		for component in node.rotation {
			norm += component * component
		}
		if math.abs(norm - 1) > 0.0001 {
			return error('node.rotation: quaternion must be normalized')
		}
		if 'weights' in obj {
			if node.mesh == -1 || node.weights.len == 0 {
				return error('node.weights: nonempty weights require a mesh')
			}
			count := mesh_morph_count(out.meshes[node.mesh])!
			if node.weights.len != count {
				return error('node.weights: count must match mesh morph targets')
			}
		}
		out.nodes << node
	}
	for value in meta_array(root, 'scenes')! {
		obj := meta_object(value, 'scene')!
		out.scenes << GltfScene{
			name:   meta_string(obj, 'name', '')!
			nodes:  meta_indices(obj, 'nodes', out.nodes.len)!
			extras: meta_optional(obj, 'extras')
		}
	}
	meta_hierarchy(out.nodes, out.scenes)!
	out.default_scene = meta_index(root, 'scene', out.scenes.len)!
}

// Iterative traversal bounds work and stack usage even for hostile deep trees.
fn meta_hierarchy(nodes []GltfNode, scenes []GltfScene) ! {
	mut parents := []int{len: nodes.len, init: -1}
	for parent, node in nodes {
		for child in node.children {
			if parents[child] != -1 {
				return error('nodes: node ${child} has multiple parents')
			}
			parents[child] = parent
		}
	}
	mut queue := []int{}
	for index, parent in parents {
		if parent == -1 {
			queue << index
		}
	}
	mut cursor := 0
	for cursor < queue.len {
		queue << nodes[queue[cursor]].children
		cursor++
	}
	if queue.len != nodes.len {
		return error('nodes: hierarchy contains a cycle')
	}
	for scene in scenes {
		for root in scene.nodes {
			if parents[root] != -1 {
				return error('scene: node ${root} is not a hierarchy root')
			}
		}
	}
}
