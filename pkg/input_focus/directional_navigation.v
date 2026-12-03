module input_focus

import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.math

// Directional navigation, ported from Bevy 0.20
// `bevy_input_focus/src/directional_navigation.rs`: a map of neighbours in the
// eight compass directions, set by hand or generated from positions, moved
// through with arrow keys or a gamepad stick.

// DirectionalNavigationPlugin adds the map and the auto-navigation settings
// (Bevy's `DirectionalNavigationPlugin`).
pub struct DirectionalNavigationPlugin {}

// build adds the resources.
pub fn (p DirectionalNavigationPlugin) build(mut a app.App) {
	a.init_resource[DirectionalNavigationMap]()
	a.init_resource[AutoNavigationConfig]()
}

// AutoNavigationConfig tunes automatic neighbours (Bevy's
// `AutoNavigationConfig`).
pub struct AutoNavigationConfig {
pub mut:
	min_alignment_factor f32
	max_search_distance  ?f32
	prefer_aligned       bool = true
}

// NavNeighborKind is the kind of a neighbour slot (Bevy's `NavNeighbor`).
pub enum NavNeighborKind {
	auto
	blocked
	set
}

// NavNeighbor is one direction's neighbour: automatic, blocked or an entity
// (Bevy's `NavNeighbor`).
pub struct NavNeighbor {
pub:
	kind   NavNeighborKind
	entity ecs.Entity
}

// nav_set returns a neighbour set to `e` (`NavNeighbor::Set`).
pub fn nav_set(e ecs.Entity) NavNeighbor {
	return NavNeighbor{.set, e}
}

// get returns the neighbour entity, if set.
pub fn (n NavNeighbor) get() ?ecs.Entity {
	return if n.kind == .set { n.entity } else { none }
}

// == compares kinds, and entities of set neighbours.
pub fn (a NavNeighbor) == (b NavNeighbor) bool {
	return a.kind == b.kind && (a.kind != .set || a.entity == b.entity)
}

// NavNeighbors are an entity's neighbours by octant (Bevy's `NavNeighbors`).
pub struct NavNeighbors {
pub mut:
	neighbors [8]NavNeighbor
}

// get returns the neighbour in `octant`.
pub fn (n &NavNeighbors) get(octant math.CompassOctant) NavNeighbor {
	return n.neighbors[octant.to_index()]
}

// set sets the neighbour in `octant`.
pub fn (mut n NavNeighbors) set(octant math.CompassOctant, e ecs.Entity) {
	n.neighbors[octant.to_index()] = nav_set(e)
}

// block blocks `octant`.
pub fn (mut n NavNeighbors) block(octant math.CompassOctant) {
	n.neighbors[octant.to_index()] = NavNeighbor{
		kind: .blocked
	}
}

// DirectionalNavigationMap holds the neighbours of each entity, keyed by
// entity bits (Bevy's `DirectionalNavigationMap`).
pub struct DirectionalNavigationMap {
pub mut:
	neighbors map[u64]NavNeighbors
}

// remove forgets `e` and resets edges pointing to it to automatic.
pub fn (mut m DirectionalNavigationMap) remove(e ecs.Entity) {
	m.remove_multiple([e])
}

// remove_multiple forgets `entities` and resets edges pointing to them.
pub fn (mut m DirectionalNavigationMap) remove_multiple(entities []ecs.Entity) {
	mut gone := map[u64]bool{}
	for e in entities {
		gone[e.to_bits()] = true
		m.neighbors.delete(e.to_bits())
	}
	for k, mut n in m.neighbors {
		_ = k
		for i in 0 .. 8 {
			nb := n.neighbors[i]
			if nb.kind == .set && nb.entity.to_bits() in gone {
				n.neighbors[i] = NavNeighbor{}
			}
		}
	}
}

// clear forgets every edge.
pub fn (mut m DirectionalNavigationMap) clear() {
	m.neighbors.clear()
}

fn (mut m DirectionalNavigationMap) entry(a ecs.Entity) &NavNeighbors {
	k := a.to_bits()
	if k !in m.neighbors {
		m.neighbors[k] = NavNeighbors{}
	}
	return unsafe { &m.neighbors[k] }
}

// add_edge makes `b` the neighbour of `a` in `direction` (one way).
pub fn (mut m DirectionalNavigationMap) add_edge(a ecs.Entity, b ecs.Entity, direction math.CompassOctant) {
	mut n := m.entry(a)
	n.set(direction, b)
}

// block_edge blocks `direction` from `a`.
pub fn (mut m DirectionalNavigationMap) block_edge(a ecs.Entity, direction math.CompassOctant) {
	mut n := m.entry(a)
	n.block(direction)
}

// add_symmetrical_edge adds `a` → `b` in `direction` and `b` → `a` back.
pub fn (mut m DirectionalNavigationMap) add_symmetrical_edge(a ecs.Entity, b ecs.Entity, direction math.CompassOctant) {
	m.add_edge(a, b, direction)
	m.add_edge(b, a, direction.opposite())
}

// block_symmetrical_edge blocks `direction` from `a` and back from `b`.
pub fn (mut m DirectionalNavigationMap) block_symmetrical_edge(a ecs.Entity, b ecs.Entity, direction math.CompassOctant) {
	m.block_edge(a, direction)
	m.block_edge(b, direction.opposite())
}

// add_edges links consecutive entities symmetrically in `direction`.
pub fn (mut m DirectionalNavigationMap) add_edges(entities []ecs.Entity, direction math.CompassOctant) {
	for i in 0 .. entities.len - 1 {
		m.add_symmetrical_edge(entities[i], entities[i + 1], direction)
	}
}

// add_looping_edges links consecutive entities and the last back to the first.
pub fn (mut m DirectionalNavigationMap) add_looping_edges(entities []ecs.Entity, direction math.CompassOctant) {
	m.add_edges(entities, direction)
	if entities.len > 1 {
		m.add_symmetrical_edge(entities[entities.len - 1], entities[0], direction)
	}
}

// get_neighbor returns `focus`'s neighbour in `octant` (automatic if unset).
pub fn (m &DirectionalNavigationMap) get_neighbor(focus ecs.Entity, octant math.CompassOctant) NavNeighbor {
	n := m.neighbors[focus.to_bits()] or { return NavNeighbor{} }
	return n.get(octant)
}

// get_neighbors returns `e`'s neighbours, if any were set.
pub fn (m &DirectionalNavigationMap) get_neighbors(e ecs.Entity) ?NavNeighbors {
	return m.neighbors[e.to_bits()] or { return none }
}

// DirectionalNavigationErrorKind is why navigation failed (Bevy's
// `DirectionalNavigationError` variants).
pub enum DirectionalNavigationErrorKind {
	no_focus
	no_neighbor_in_direction
	blocked_navigation
}

// DirectionalNavigationError is a failed move (Bevy's
// `DirectionalNavigationError`).
pub struct DirectionalNavigationError {
	Error
pub:
	kind          DirectionalNavigationErrorKind
	current_focus ecs.Entity
	direction     math.CompassOctant
}

// msg prints Bevy's message.
pub fn (e DirectionalNavigationError) msg() string {
	return match e.kind {
		.no_focus { 'No focusable entity is currently set.' }
		.no_neighbor_in_direction {
			'No neighbor from ${e.current_focus} in the ${e.direction} direction.'
		}
		.blocked_navigation {
			'Navigation explicitly blocked from ${e.current_focus} in the ${e.direction} direction.'
		}
	}
}

// directional_navigate moves the focus to the neighbour in `direction` (Bevy's
// `DirectionalNavigation::navigate`; its system param is the focus and the map).
pub fn directional_navigate(mut focus InputFocus, m &DirectionalNavigationMap, direction math.CompassOctant) !ecs.Entity {
	current := focus.get() or {
		return DirectionalNavigationError{
			kind: .no_focus
		}
	}
	nb := m.get_neighbor(current, direction)
	match nb.kind {
		.auto {
			return DirectionalNavigationError{
				kind:          .no_neighbor_in_direction
				current_focus: current
				direction:     direction
			}
		}
		.blocked {
			return DirectionalNavigationError{
				kind:          .blocked_navigation
				current_focus: current
				direction:     direction
			}
		}
		.set {
			focus.set(nb.entity, .navigated)
			return nb.entity
		}
	}
}

// FocusableArea is an entity's centre and size on screen (Bevy's
// `FocusableArea`).
pub struct FocusableArea {
pub:
	entity   ecs.Entity
	position math.Vec2
	size     math.Vec2
}

// compass_octants lists the octants in Bevy's order.
pub const compass_octants = [math.CompassOctant.north, .north_east, .east, .south_east, .south,
	.south_west, .west, .north_west]

// auto_generate_navigation_edges fills unset neighbours of `nodes` with the
// best candidate by geometry, keeping set and blocked ones (Bevy's
// `auto_generate_navigation_edges`).
pub fn auto_generate_navigation_edges(mut nav_map DirectionalNavigationMap, nodes []FocusableArea, config &AutoNavigationConfig) {
	for origin in nodes {
		for octant in compass_octants {
			if n := nav_map.get_neighbors(origin.entity) {
				if n.get(octant).kind != .auto {
					continue
				}
			}
			if best := find_best_candidate(origin, octant, nodes, config) {
				nav_map.add_edge(origin.entity, best, octant)
			}
		}
	}
}
