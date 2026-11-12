module ecs

// SystemAccessKind says how much of the world a system touches (Bevy's
// `SystemAccess` variants).
pub enum SystemAccessKind {
	none      // no params with data access yet
	shared    // the union of its params' accesses
	exclusive // the whole world, mutably (`ecs.WorldAccess` in `mut:`)
}

// SystemAccess is a system's access (Bevy's system/access.rs): none,
// shared (a `FilteredAccessSet`), or exclusive.
pub struct SystemAccess {
pub mut:
	kind SystemAccessKind
	set  FilteredAccessSet
}

// SystemAccess.shared returns shared access with `set`.
pub fn SystemAccess.shared(set FilteredAccessSet) SystemAccess {
	return SystemAccess{
		kind: .shared
		set:  set
	}
}

// SystemAccess.exclusive returns exclusive access.
pub fn SystemAccess.exclusive() SystemAccess {
	return SystemAccess{
		kind: .exclusive
	}
}

// is_none reports whether the system has no access.
pub fn (a &SystemAccess) is_none() bool {
	return a.kind == .none
}

// is_shared reports whether the system has shared access.
pub fn (a &SystemAccess) is_shared() bool {
	return a.kind == .shared
}

// is_exclusive reports whether the system has exclusive access.
pub fn (a &SystemAccess) is_exclusive() bool {
	return a.kind == .exclusive
}

// is_compatible reports whether two systems can run at the same time.
pub fn (a &SystemAccess) is_compatible(other &SystemAccess) bool {
	if a.kind == .none || other.kind == .none {
		return true
	}
	if a.kind == .shared && other.kind == .shared {
		return a.set.is_compatible(&other.set)
	}
	return false
}

// get_conflicts_single returns what `f` conflicts on with this access.
pub fn (a &SystemAccess) get_conflicts_single(f &FilteredAccess) AccessConflicts {
	return match a.kind {
		.none {
			AccessConflicts{}
		}
		.shared {
			a.set.get_conflicts_single(f)
		}
		.exclusive {
			AccessConflicts{
				all: true
			}
		}
	}
}

// get_conflicts returns what two systems conflict on.
pub fn (a &SystemAccess) get_conflicts(other &SystemAccess) AccessConflicts {
	if a.kind == .none || other.kind == .none {
		return AccessConflicts{}
	}
	if a.kind == .shared && other.kind == .shared {
		return a.set.get_conflicts(&other.set)
	}
	return AccessConflicts{
		all: true
	}
}

// to_filtered_access_set returns the access as a set; exclusive access is
// one write-all access.
pub fn (a &SystemAccess) to_filtered_access_set() FilteredAccessSet {
	return match a.kind {
		.none {
			FilteredAccessSet{}
		}
		.shared {
			a.set
		}
		.exclusive {
			mut set := FilteredAccessSet{}
			mut f := FilteredAccess{}
			f.write_all()
			set.add(f)
			set
		}
	}
}

// require_shared_access turns no access into shared access; it fails, with
// Bevy's B0002 message, when the system is already exclusive.
pub fn (mut a SystemAccess) require_shared_access(param string, system string) ! {
	match a.kind {
		.none {
			a.kind = .shared
		}
		.shared {}
		.exclusive {
			return EcsError{
				message: 'error[B0002]: ${param} in system ${system} conflicts with a previous system parameter.'
			}
		}
	}
}

// require_exclusive_access makes the access exclusive; it fails, with
// Bevy's B0002 message, when the system already has any access.
pub fn (mut a SystemAccess) require_exclusive_access(param string, system string) ! {
	if a.kind != .none {
		return EcsError{
			message: 'error[B0002]: ${param} in system ${system} conflicts with a previous system parameter.'
		}
	}
	a.kind = .exclusive
}

// try_add adds `f`, returning its conflicts with the access so far as an
// error (the access is added either way, as Bevy's `try_add`).
pub fn (mut a SystemAccess) try_add(f FilteredAccess) ! {
	conflicts := a.get_conflicts_single(&f)
	a.ensure_filtered_access(f)
	if !conflicts.is_empty() {
		return AccessConflictError{
			conflicts: conflicts
		}
	}
}

// ensure_filtered_access adds `f` to shared access (exclusive access
// already covers it).
pub fn (mut a SystemAccess) ensure_filtered_access(f FilteredAccess) {
	a.ensure_metadata_access()
	if a.kind == .shared {
		a.set.add(f)
	}
}

// ensure_metadata_access turns no access into shared access.
pub fn (mut a SystemAccess) ensure_metadata_access() {
	if a.kind == .none {
		a.kind = .shared
	}
}

// extend adds another system's access (a param group's).
pub fn (mut a SystemAccess) extend(other SystemAccess) {
	if other.kind == .none || a.kind == .exclusive {
		return
	}
	if other.kind == .exclusive {
		a.kind = .exclusive
		a.set = FilteredAccessSet{}
		return
	}
	if a.kind == .none {
		a.kind = .shared
		a.set = other.set
		return
	}
	a.set.extend(other.set)
}

// == compares kinds and, for shared access, the sets.
pub fn (a SystemAccess) == (b SystemAccess) bool {
	if a.kind != b.kind {
		return false
	}
	return a.kind != .shared || a.set == b.set
}

// AccessConflictError carries the conflicts `try_add` found.
pub struct AccessConflictError {
	Error
pub:
	conflicts AccessConflicts
}

// msg lists the conflicts.
pub fn (e AccessConflictError) msg() string {
	if e.conflicts.all {
		return 'conflicts with all access'
	}
	return 'conflicts on ${e.conflicts.ids}'
}

// write_all gives the access write access to everything.
pub fn (mut f FilteredAccess) write_all() {
	f.access.write_all()
}

// read_all gives the access read access to everything.
pub fn (mut f FilteredAccess) read_all() {
	f.access.read_all()
}

// extend adds every access of `other` (Bevy's `FilteredAccessSet::extend`).
pub fn (mut s FilteredAccessSet) extend(other FilteredAccessSet) {
	s.combined.extend(other.combined)
	s.filtered_accesses << other.filtered_accesses
}

// is_compatible reports whether two sets can run at the same time.
pub fn (s &FilteredAccessSet) is_compatible(other &FilteredAccessSet) bool {
	if s.combined.is_compatible(&other.combined) {
		return true
	}
	for a in s.filtered_accesses {
		for b in other.filtered_accesses {
			if !a.is_compatible(&b) {
				return false
			}
		}
	}
	return true
}

// get_conflicts returns what two sets conflict on.
pub fn (s &FilteredAccessSet) get_conflicts(other &FilteredAccessSet) AccessConflicts {
	if s.combined.is_compatible(&other.combined) {
		return AccessConflicts{}
	}
	mut ids := ComponentIdSet{}
	for a in s.filtered_accesses {
		for b in other.filtered_accesses {
			c := a.get_conflicts(&b)
			if c.all {
				return c
			}
			for id in c.ids {
				ids.insert(id)
			}
		}
	}
	return AccessConflicts{
		ids: ids.iter()
	}
}

// == compares the combined access and each filtered access in order.
pub fn (a FilteredAccessSet) == (b FilteredAccessSet) bool {
	if a.filtered_accesses.len != b.filtered_accesses.len {
		return false
	}
	ca := FilteredAccess{
		access: a.combined
	}
	cb := FilteredAccess{
		access: b.combined
	}
	if ca != cb {
		return false
	}
	for i, f in a.filtered_accesses {
		if f != b.filtered_accesses[i] {
			return false
		}
	}
	return true
}
