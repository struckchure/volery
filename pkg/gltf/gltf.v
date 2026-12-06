// Module gltf reads glTF 2.0 without a renderer or native glTF library.
module gltf

import os
import x.json2
import volery.pkg.asset
import volery.pkg.mesh
import volery.pkg.image

// Gltf owns decoded assets. Indices in metadata refer to these arrays, not
// renderer handles. Coordinates, winding and UVs remain in glTF convention.
pub struct Gltf {
pub mut:
	meshes        []GltfMesh
	images        []GltfImage
	materials     []GltfMaterial
	samplers      []GltfSampler
	textures      []GltfTexture
	nodes         []GltfNode
	scenes        []GltfScene
	cameras       []GltfCamera
	lights        []GltfLight
	default_scene int = -1
	extras        ?json2.Any
	// Skin and animation samples are decoded but not evaluated.
	skins           []GltfSkin
	animations      []GltfAnimation
	extensions_used []string
	// Populated only by AssetServer loaders; opaque scene integrations can
	// retain typed labels without importing engine/render modules into gltf.
	asset_dependencies []asset.ExplicitDependency
}

pub struct GltfMesh {
pub:
	name       string
	primitives []GltfPrimitive
	weights    []f32
	extras     ?json2.Any
}

pub struct GltfPrimitive {
pub:
	mesh     mesh.Mesh
	material int = -1
	extras   ?json2.Any
	// All source columns, including custom semantics and UV/joint sets beyond
	// the standard Mesh attributes, remain available to consumers.
	attributes map[string]AccessorData
	// Morph targets remain decoded accessor columns for animation integration.
	targets []map[string]AccessorData
}

pub struct GltfImage {
pub:
	name      string
	mime_type string
	// uri is the image's URI when it is a file beside the glTF (empty for
	// embedded images and `data:` URIs): loaders share such files as assets.
	uri   string
	bytes []u8
	// Pixels are decoded as linear storage. Material slots decide sRGB usage;
	// a single glTF image may be shared by colour and data textures.
	image  image.Image
	extras ?json2.Any
}

// parse reads JSON or GLB. External resources are supplied by exact URI key;
// data URIs and the GLB BIN chunk require no entries. No IO occurs here.
pub fn parse(bytes []u8, resources map[string][]u8) !Gltf {
	return parse_document(bytes, resources, [])
}

fn parse_document(bytes []u8, resources map[string][]u8, handlers []ExtensionHandler) !Gltf {
	root, bin := document(bytes)!
	version := text(object(root['asset'] or { return error('gltf: missing asset') })!, 'version', '')!
	if version != '2.0' {
		return error('gltf: expected asset.version 2.0')
	}
	asset_info := object(root['asset'] or { return error('gltf: missing asset') })!
	min_version := text(asset_info, 'minVersion', '2.0')!
	if min_version != '2.0' {
		return error('gltf: unsupported minVersion ${min_version}')
	}
	supported := extension_names(handlers)!
	used := extension_declarations(root, 'extensionsUsed')!
	required := extension_declarations(root, 'extensionsRequired')!
	for ext in required {
		if ext !in used {
			return error('gltf: required extension ${ext} is missing from extensionsUsed')
		}
		if ext !in supported {
			return error('gltf: unsupported required extension ${ext}')
		}
	}
	mut reader := Reader{}
	for i, item in json_array(root, 'buffers')! {
		b := object(item)!
		length := integer(b, 'byteLength', -1)!
		if length < 1 {
			return error('gltf: buffer ${i} has invalid byteLength')
		}
		uri := text(b, 'uri', '')!
		data := if uri == '' {
			if i != 0 || bin.len == 0 {
				return error('gltf: only GLB buffer 0 may omit uri')
			}
			bin
		} else {
			resource(uri, resources)!
		}
		if data.len < length || (uri == '' && data.len - length > 3) {
			return error('gltf: buffer ${i} byteLength mismatch')
		}
		reader.buffers << data[..length].clone()
	}
	for item in json_array(root, 'bufferViews')! {
		v := object(item)!
		buffer := integer(v, 'buffer', -1)!
		offset := integer(v, 'byteOffset', 0)!
		length := integer(v, 'byteLength', -1)!
		stride := integer(v, 'byteStride', 0)!
		target := integer(v, 'target', 0)!
		if target !in [0, 34962, 34963] {
			return error('gltf: invalid bufferView target')
		}
		check_index(buffer, reader.buffers.len, 'bufferView.buffer')!
		if length < 1 || offset < 0 || i64(offset) + length > reader.buffers[buffer].len
			|| (stride != 0 && (stride < 4 || stride > 252 || stride > length || stride % 4 != 0)) {
			return error('gltf: invalid bufferView range or stride')
		}
		reader.views << BufferView{buffer, offset, length, stride}
	}
	reader.accessors = json_array(root, 'accessors')!
	// Bound the whole document before allocating implicit-zero columns. Decode
	// once so reused mesh/skin/animation references do not expand this budget.
	mut total_values := i64(0)
	for raw in reader.accessors {
		a := object(raw)!
		columns, rows := dimensions(text(a, 'type', '')!)!
		count := integer(a, 'count', 0)!
		total_values += i64(count) * columns * rows
		if total_values > 16777216 {
			return error('gltf: document exceeds decoded accessor value budget')
		}
	}
	for i in 0 .. reader.accessors.len {
		reader.decoded << reader.read_accessor(i)!
	}
	mut out := Gltf{}
	out.extensions_used = used
	for item in json_array(root, 'images')! {
		im := object(item)!
		uri := text(im, 'uri', '')!
		view := integer(im, 'bufferView', -1)!
		if (uri == '') == (view == -1) {
			return error('gltf: image requires exactly one of uri or bufferView')
		}
		data := if uri != '' { resource(uri, resources)! } else { reader.view_bytes(view)! }
		if view != -1 && reader.views[view].stride != 0 {
			return error('gltf: image bufferViews must not have byteStride')
		}
		mut mime := text(im, 'mimeType', '')!
		if mime == '' && uri.starts_with('data:') {
			mime = uri.all_after('data:').all_before(';').all_before(',')
		}
		if mime == '' {
			mime = infer_image_mime(uri, data)!
		}
		format := match mime {
			'image/png' { image.ImageFormat.png }
			'image/jpeg' { image.ImageFormat.jpeg }
			else { return error('gltf: unsupported image MIME type `${mime}`') }
		}
		pixels := image.decode(data, format, false)!
		out.images << GltfImage{
			name:      text(im, 'name', '')!
			mime_type: mime
			uri:       if uri.starts_with('data:') { '' } else { uri }
			bytes:     data
			image:     pixels
			extras:    meta_optional(im, 'extras')
		}
	}
	material_count := json_array(root, 'materials')!.len
	out.meshes = reader.read_meshes(root, material_count)!
	read_metadata(root, mut out)!
	reader.read_deformation(root, mut out)!
	for handler in handlers {
		handler.process(root, mut out)!
	}
	return out
}

fn infer_image_mime(uri string, data []u8) !string {
	// URI escapes apply to the filename too, not just the resource read.
	filename := percent_decode(uri)!.bytestr().all_before('?').all_before('#').to_lower()
	if filename.ends_with('.png') {
		return 'image/png'
	}
	if filename.ends_with('.jpg') || filename.ends_with('.jpeg') {
		return 'image/jpeg'
	}
	if data.len >= 8 && data[..8] == [u8(0x89), `P`, `N`, `G`, 13, 10, 26, 10] {
		return 'image/png'
	}
	if data.len >= 3 && data[0] == 0xff && data[1] == 0xd8 && data[2] == 0xff {
		return 'image/jpeg'
	}
	return ''
}

// load reads a local glTF and its relative resources. Network URLs, absolute
// paths and traversal outside its directory are deliberately not accepted.
pub fn load(path string) !Gltf {
	bytes := os.read_bytes(path)!
	root, _ := document(bytes)!
	mut resources := map[string][]u8{}
	for uri in external_uris(root)! {
		resources[uri] = os.read_bytes(os.join_path(os.dir(path), local_uri(uri)!))!
	}
	return parse(bytes, resources)!
}

fn external_uris(root map[string]json2.Any) ![]string {
	mut out := []string{}
	for key in ['buffers', 'images'] {
		for item in json_array(root, key)! {
			o := object(item)!
			uri := text(o, 'uri', '')!
			if uri != '' && !uri.starts_with('data:') && uri !in out {
				out << uri
			}
		}
	}
	return out
}

fn check_index(index int, length int, label string) ! {
	if index < 0 || index >= length {
		return error('gltf: ${label} index ${index} outside 0..${length}')
	}
}

fn object(v json2.Any) !map[string]json2.Any {
	if v is map[string]json2.Any {
		return v
	}
	return error('gltf: expected object')
}

fn json_array(o map[string]json2.Any, key string) ![]json2.Any {
	v := o[key] or { return []json2.Any{} }
	if v is []json2.Any {
		return v
	}
	return error('gltf: ${key} must be an array')
}

fn text(o map[string]json2.Any, key string, default_value string) !string {
	v := o[key] or { return default_value }
	if v is string {
		return v
	}
	return error('gltf: ${key} must be a string')
}

fn integer(o map[string]json2.Any, key string, default_value int) !int {
	v := o[key] or { return default_value }
	return int_value(v)
}

fn int_value(v json2.Any) !int {
	// JSON numbers may be represented as any of json2's numeric variants.
	n := v.str().f64()
	match v {
		int, i64, u64, f64, f32, i32, i16, i8, u32, u16, u8 {
			if n >= 0 && n <= 2147483647 && n == f64(int(n)) {
				return int(n)
			}
		}
		else {}
	}
	return error('gltf: expected nonnegative integer')
}
