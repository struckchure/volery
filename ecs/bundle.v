module ecs

import log

// Bundles (D10). A bundle is a struct marked `@[ecs.Bundle]`; its fields
// are components or nested bundles (named or embedded), flattened by
// comptime recursion into a list of (component id, byte offset, size). A
// field marked `@[ecs.Ignore]` is left out. The list is built once per
// bundle type and cached; the archetype a bundle leads to is cached as an
// archetype edge, so a repeated spawn is a lookup plus one copy per
// component. A struct without `@[ecs.Bundle]` is one component, and gets a
// one-part bundle of its own so it uses the same edges.

// BundlePart is one component inside a bundle value.
pub struct BundlePart {
pub:
	id     ComponentId
	offset int // byte offset in the bundle value
	size   int
}

// BundleInfo is the flattened, cached description of a bundle type.
pub struct BundleInfo {
pub:
	id     int          // dense bundle id, the key of archetype edges
	name   string       // the bundle's V type name
	parts  []BundlePart // in field order
	sorted []ComponentId
}

// component_ids returns the bundle's components in field order (Bevy's
// `Bundle::component_ids`).
pub fn (b &BundleInfo) component_ids() []ComponentId {
	return b.parts.map(it.id)
}

// Bundles caches bundle infos per type.
pub struct Bundles {
mut:
	infos   []BundleInfo
	by_type map[int]int
}

// get returns the info of bundle `id`.
pub fn (bs &Bundles) get(id int) &BundleInfo {
	return &bs.infos[id]
}

// len returns the number of cached bundle types.
pub fn (bs &Bundles) len() int {
	return bs.infos.len
}

// is_bundle reports whether `T` is marked `@[ecs.Bundle]`.
pub fn is_bundle[T]() bool {
	$for a in T.attributes {
		$if a is Bundle {
			return true
		}
	}
	return false
}

fn bundle_parts[T](mut w World, b &T, base u64, mut parts []BundlePart) {
	$for f in T.fields {
		mut ignored := false
		for attr in f.attrs {
			if attr == 'ecs.Ignore' || attr == 'Ignore' {
				ignored = true
			}
		}
		if !ignored {
			bundle_field(mut w, unsafe { &b.$(f.name) }, base, mut parts)
		}
	}
}

fn bundle_field[T](mut w World, v &T, base u64, mut parts []BundlePart) {
	$for a in T.attributes {
		$if a is Bundle {
			bundle_parts(mut w, v, base, mut parts)
			return
		}
	}
	id := w.components.register_component[T]()
	parts << BundlePart{
		id:     id
		offset: int(u64(voidptr(v)) - base)
		size:   w.components.info(id).size
	}
}

// bundle_info returns the cached info of `T` (a bundle or a single
// component), building it on first use from the value `b`. A component that
// appears twice is an error here: V cannot compare two field types at
// compile time, so the check runs once per bundle type, at its first use.
pub fn (mut w World) bundle_info[T](b &T) !&BundleInfo {
	idx := typeof[T]().idx
	if id := w.bundles.by_type[idx] {
		return &w.bundles.infos[id]
	}
	mut parts := []BundlePart{}
	if is_bundle[T]() {
		bundle_parts(mut w, b, u64(voidptr(b)), mut parts)
	} else {
		w.warn_unmarked_bundle(b)
		id := w.components.register_component[T]()
		parts << BundlePart{
			id:   id
			size: w.components.info(id).size
		}
	}
	return w.register_bundle(T.name, idx, parts)
}

// register_bundle caches a flattened bundle (the non-generic part of
// `bundle_info`).
fn (mut w World) register_bundle(name string, type_idx int, parts []BundlePart) !&BundleInfo {
	mut sorted := parts.map(it.id)
	sorted.sort()
	for i in 1 .. sorted.len {
		if sorted[i] == sorted[i - 1] {
			return EcsError{
				message: 'Bundle ${name} has duplicate components: ${w.components.info(sorted[i]).name}'
			}
		}
	}
	id := w.bundles.infos.len
	w.bundles.infos << BundleInfo{
		id:     id
		name:   name
		parts:  parts
		sorted: sorted
	}
	w.bundles.by_type[type_idx] = id
	return &w.bundles.infos[id]
}

// warn_unmarked_bundle warns once per type, in debug and test builds only,
// when a struct spawned as one component looks like a bundle: two or more
// fields, all registered component types. A forgotten `@[ecs.Bundle]`
// otherwise fails silently (D10).
fn (mut w World) warn_unmarked_bundle[T](v &T) {
	$if debug || test {
		idx := typeof[T]().idx
		if idx in w.warned {
			return
		}
		w.warned[idx] = true
		mut fields := 0
		mut registered := 0
		$for f in T.fields {
			fields++
			if field_type_idx(unsafe { &v.$(f.name) }) in w.components.by_type {
				registered++
			}
		}
		if fields >= 2 && registered == fields {
			msg := '${T.name} is spawned as one component, but all its fields are components; did you forget @[ecs.Bundle]?'
			w.warnings << msg
			log.warn(msg)
		}
	}
}

fn field_type_idx[T](_ &T) int {
	return typeof[T]().idx
}
