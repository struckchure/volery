module asset

import crypto.blake3
import volery.pkg.reflect

// `.meta` files (Bevy's `meta.rs`): what to do with an asset (load it with a
// loader, process it with a processor, or ignore it), the settings for that,
// and, for processed assets, the hashes the processor compares to skip work.

// meta_format_version is written into every `.meta` file (Bevy's
// `META_FORMAT_VERSION`).
pub const meta_format_version = '1.0'

// AssetActionKind is what a `.meta` file asks for (Bevy's `AssetAction`).
pub enum AssetActionKind {
	load
	process
	ignore
}

// AssetHash is a blake3 hash (Bevy's `AssetHash`, `[u8; 32]`).
pub type AssetHash = [32]u8

// ProcessDependencyInfo records a dependency of a processed asset (Bevy's
// struct).
pub struct ProcessDependencyInfo {
pub:
	full_hash AssetHash
	path      string
}

// ProcessedInfo is the processor's record of an asset (Bevy's struct).
pub struct ProcessedInfo {
pub mut:
	hash                 AssetHash
	full_hash            AssetHash
	process_dependencies []ProcessDependencyInfo
}

// AssetMeta is a parsed `.meta` file (Bevy's `AssetMeta`, with the settings
// kept as a reflected value until the loader or processor reads them).
pub struct AssetMeta {
pub mut:
	meta_format_version string = meta_format_version
	processed_info      ?ProcessedInfo
	action              AssetActionKind
	// loader is the loader's type path (`Load`).
	loader string
	// processor is the processor's type path (`Process`).
	processor string
	// settings are the loader's or the processor's settings.
	settings reflect.Value = reflect.unit()
}

// AssetMeta.load returns the meta of loading with `loader` and `settings`.
pub fn AssetMeta.load(loader string, settings reflect.Value) AssetMeta {
	return AssetMeta{
		action:   .load
		loader:   loader
		settings: settings
	}
}

// AssetMeta.process returns the meta of processing with `processor`.
pub fn AssetMeta.process(processor string, settings reflect.Value) AssetMeta {
	return AssetMeta{
		action:    .process
		processor: processor
		settings:  settings
	}
}

// AssetMeta.parse reads a `.meta` file (Bevy reads `AssetMetaMinimal`
// first, then the typed meta; here the settings stay a value).
pub fn AssetMeta.parse(text string) !AssetMeta {
	v := reflect.parse_ron(text)!
	mut m := AssetMeta{}
	if fv := v.field('meta_format_version') {
		m.meta_format_version = fv.text
	}
	if pi := v.field('processed_info') {
		if !(pi.kind == .ident && pi.text == 'None') {
			inner := if pi.kind == .tuple && pi.name == 'Some' && pi.items.len == 1 {
				pi.items[0]
			} else {
				pi
			}
			m.processed_info = parse_processed_info(inner)!
		}
	}
	a := v.field('asset') or { return error('missing field `asset`') }
	match a.name + a.text {
		'Load' {
			m.action = .load
			m.loader = (a.field('loader') or { return error('missing field `loader`') }).text
			m.settings = a.field('settings') or { reflect.unit() }
		}
		'Process' {
			m.action = .process
			m.processor = (a.field('processor') or { return error('missing field `processor`') }).text
			m.settings = a.field('settings') or { reflect.unit() }
		}
		'Ignore' {
			m.action = .ignore
		}
		else {
			return error('unknown variant `${a.name}${a.text}`, expected one of `Load`, `Process`, `Ignore`')
		}
	}
	return m
}

fn parse_hash(v reflect.Value) !AssetHash {
	if v.items.len != 32 {
		return error('expected an array of length 32')
	}
	mut h := AssetHash{}
	for i, x in v.items {
		h[i] = u8(x.as_i64()!)
	}
	return h
}

fn parse_processed_info(v reflect.Value) !ProcessedInfo {
	mut info := ProcessedInfo{
		hash:      parse_hash(v.field('hash') or { return error('missing field `hash`') })!
		full_hash: parse_hash(v.field('full_hash') or { return error('missing field `full_hash`') })!
	}
	if deps := v.field('process_dependencies') {
		for d in deps.items {
			info.process_dependencies << ProcessDependencyInfo{
				full_hash: parse_hash(d.field('full_hash') or { return error('missing field `full_hash`') })!
				path:      (d.field('path') or { return error('missing field `path`') }).text
			}
		}
	}
	return info
}

fn hash_value(h AssetHash) reflect.Value {
	mut items := []reflect.Value{cap: 32}
	for b in h {
		items << reflect.number(b.str())
	}
	return reflect.tuple_value('', items)
}

// to_value returns the meta as Bevy serialises it: `processed_info` only
// when present, the action externally tagged.
pub fn (m AssetMeta) to_value() reflect.Value {
	mut fields := [reflect.Field{'meta_format_version', reflect.str_value(m.meta_format_version)}]
	if pi := m.processed_info {
		deps := pi.process_dependencies.map(reflect.struct_value('', [
			reflect.Field{'full_hash', hash_value(it.full_hash)},
			reflect.Field{'path', reflect.str_value(it.path)},
		]))
		fields << reflect.Field{'processed_info', reflect.tuple_value('Some', [
			reflect.struct_value('', [
				reflect.Field{'hash', hash_value(pi.hash)},
				reflect.Field{'full_hash', hash_value(pi.full_hash)},
				reflect.Field{'process_dependencies', reflect.list_value(deps)},
			]),
		])}
	}
	action := match m.action {
		.load {
			reflect.struct_value('Load', [
				reflect.Field{'loader', reflect.str_value(m.loader)},
				reflect.Field{'settings', m.settings},
			])
		}
		.process {
			reflect.struct_value('Process', [
				reflect.Field{'processor', reflect.str_value(m.processor)},
				reflect.Field{'settings', m.settings},
			])
		}
		.ignore {
			reflect.ident('Ignore')
		}
	}
	fields << reflect.Field{'asset', action}
	return reflect.struct_value('', fields)
}

// serialize writes the meta as Bevy does (`ron` pretty, four-space indent).
pub fn (m AssetMeta) serialize() string {
	return m.to_value().to_ron_with('    ')
}

// get_asset_hash hashes an asset's meta bytes, then its bytes (Bevy's
// `get_asset_hash`).
pub fn get_asset_hash(meta_bytes []u8, asset_bytes []u8) AssetHash {
	mut h := blake3.Digest.new_hash() or { panic(err) }
	h.write(meta_bytes) or {}
	h.write(asset_bytes) or {}
	return to_hash(h.checksum(32))
}

// get_full_asset_hash hashes an asset's hash, then its dependencies' full
// hashes in order (Bevy's `get_full_asset_hash`). Build `dependency_hashes`
// with `<<`: on the pinned V an array literal of these fixed-size arrays
// (`[h]`) reaches the callee with garbage in it.
pub fn get_full_asset_hash(asset_hash AssetHash, dependency_hashes []AssetHash) AssetHash {
	mut bytes := []u8{cap: 32 * (dependency_hashes.len + 1)}
	for b in asset_hash {
		bytes << b
	}
	for d in dependency_hashes {
		for b in d {
			bytes << b
		}
	}
	return to_hash(blake3.sum256(bytes))
}

fn to_hash(b []u8) AssetHash {
	mut out := AssetHash{}
	for i in 0 .. 32 {
		out[i] = b[i]
	}
	return out
}
