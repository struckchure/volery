module input_focus

import volery.pkg.ecs
import volery.pkg.math

// Ports of Bevy 0.20's `directional_navigation.rs` and `navigator.rs` tests.

fn ent(n u64) ecs.Entity {
	return ecs.Entity.from_bits(n)
}

fn auto_nb() NavNeighbor {
	return NavNeighbor{}
}

fn test_setting_and_getting_nav_neighbors() {
	mut n := NavNeighbors{}
	assert n.get(.south_east) == auto_nb()
	e := ent(5)
	n.set(.south_east, e)
	for o in compass_octants {
		if o == .south_east {
			assert n.get(o) == nav_set(e)
		} else {
			assert n.get(o) == auto_nb()
		}
	}
}

fn test_simple_set_and_symmetrical_edges() {
	a, b := ent(1), ent(2)
	mut m := DirectionalNavigationMap{}
	m.add_edge(a, b, .south_east)
	assert m.get_neighbor(a, .south_east) == nav_set(b)
	assert m.get_neighbor(b, math.CompassOctant.south_east.opposite()) == auto_nb()
	mut s := DirectionalNavigationMap{}
	s.add_symmetrical_edge(a, b, .north)
	assert s.get_neighbor(a, .north) == nav_set(b)
	assert s.get_neighbor(b, .south) == nav_set(a)
}

fn test_remove_nodes() {
	a, b, c := ent(1), ent(2), ent(3)
	mut m := DirectionalNavigationMap{}
	m.add_edge(a, b, .north)
	m.add_edge(b, a, .south)
	m.remove(b)
	assert m.get_neighbor(a, .north) == auto_nb()
	assert m.get_neighbor(b, .south) == auto_nb()
	mut m2 := DirectionalNavigationMap{}
	m2.add_edge(a, b, .north)
	m2.add_edge(b, a, .south)
	m2.add_edge(b, c, .east)
	m2.add_edge(c, b, .west)
	m2.remove_multiple([b, c])
	assert m2.get_neighbor(a, .north) == auto_nb()
	assert m2.get_neighbor(b, .south) == auto_nb()
	assert m2.get_neighbor(b, .east) == auto_nb()
	assert m2.get_neighbor(c, .west) == auto_nb()
}

fn test_edges_and_looping_edges() {
	a, b, c := ent(1), ent(2), ent(3)
	mut m := DirectionalNavigationMap{}
	m.add_edges([a, b, c], .east)
	assert m.get_neighbor(a, .east) == nav_set(b)
	assert m.get_neighbor(b, .east) == nav_set(c)
	assert m.get_neighbor(c, .east) == auto_nb()
	assert m.get_neighbor(a, .west) == auto_nb()
	assert m.get_neighbor(b, .west) == nav_set(a)
	assert m.get_neighbor(c, .west) == nav_set(b)
	mut l := DirectionalNavigationMap{}
	l.add_looping_edges([a, b, c], .east)
	assert l.get_neighbor(c, .east) == nav_set(a)
	assert l.get_neighbor(a, .west) == nav_set(c)
}

// Bevy's manual_nav_with_system_param.
fn test_manual_navigation_moves_the_focus() {
	a, b, c := ent(1), ent(2), ent(3)
	mut m := DirectionalNavigationMap{}
	m.add_looping_edges([a, b, c], .east)
	mut f := InputFocus.from_entity(a)
	assert directional_navigate(mut f, m, .east)! == b
	assert directional_navigate(mut f, m, .east)! == c
	assert directional_navigate(mut f, m, .east)! == a
	assert f.get()? == a
	directional_navigate(mut f, m, .north) or {
		assert (err as DirectionalNavigationError).kind == .no_neighbor_in_direction
	}
	m.block_edge(a, .north)
	directional_navigate(mut f, m, .north) or {
		assert (err as DirectionalNavigationError).kind == .blocked_navigation
	}
	mut none_f := InputFocus{}
	directional_navigate(mut none_f, m, .east) or {
		assert err.msg() == 'No focusable entity is currently set.'
		return
	}
	assert false
}

fn area(e ecs.Entity, x f32, y f32, w f32, h f32) FocusableArea {
	return FocusableArea{e, math.vec2(x, y), math.vec2(w, h)}
}

fn test_auto_generate_navigation_edges() {
	mut m := DirectionalNavigationMap{}
	a, b, c, d := ent(1), ent(2), ent(3), ent(4)
	nodes := [area(a, 0, 0, 50, 50), area(b, 100, 0, 50, 50), area(c, 0, 100, 50, 50),
		area(d, 100, 100, 50, 50)]
	auto_generate_navigation_edges(mut m, nodes, AutoNavigationConfig{})
	assert m.get_neighbor(a, .east) == nav_set(b)
	assert m.get_neighbor(b, .west) == nav_set(a)
	assert m.get_neighbor(a, .south) == nav_set(c)
	assert m.get_neighbor(c, .north) == nav_set(a)
	assert m.get_neighbor(a, .south_east) == nav_set(d)
}

fn test_auto_generate_respects_manual_edges_and_blocks() {
	a, b, c := ent(1), ent(2), ent(3)
	mut m := DirectionalNavigationMap{}
	m.add_edge(a, c, .east)
	auto_generate_navigation_edges(mut m, [area(a, 0, 0, 50, 50), area(b, 50, 0, 50, 50),
		area(c, 100, 0, 50, 50)], AutoNavigationConfig{})
	assert m.get_neighbor(a, .east) == nav_set(c), 'the manual edge is kept'
	mut m2 := DirectionalNavigationMap{}
	m2.block_edge(a, .east)
	auto_generate_navigation_edges(mut m2, [area(a, 0, 0, 50, 50), area(b, 50, 0, 50, 50),
		area(c, 0, 50, 50, 50)], AutoNavigationConfig{})
	assert m2.get_neighbor(a, .east).kind == .blocked
	assert m2.get_neighbor(a, .south) == nav_set(c)
}

fn test_edge_distance_vs_center_distance() {
	left, wide_top, bottom := ent(1), ent(2), ent(3)
	mut m := DirectionalNavigationMap{}
	auto_generate_navigation_edges(mut m, [area(left, 100, 200, 100, 100), area(wide_top,
		350, 150, 300, 80), area(bottom, 270, 300, 100, 80)], AutoNavigationConfig{})
	assert m.get_neighbor(left, .east) == nav_set(wide_top), "edge distance, not the centre's"
}

// navigator.rs tests.
fn test_is_in_direction() {
	o := math.vec2(100, 100)
	assert math.CompassOctant.north.is_in_direction(o, math.vec2(100, 150))
	assert !math.CompassOctant.south.is_in_direction(o, math.vec2(100, 150))
	assert math.CompassOctant.south.is_in_direction(o, math.vec2(100, 50))
	assert math.CompassOctant.east.is_in_direction(o, math.vec2(150, 100))
	assert math.CompassOctant.north_east.is_in_direction(o, math.vec2(150, 150))
	assert !math.CompassOctant.south_west.is_in_direction(o, math.vec2(150, 150))
}

fn test_calculate_overlap_horizontal() {
	o := math.vec2(100, 100)
	s := math.vec2(50, 50)
	assert calculate_overlap(o, s, math.vec2(100, 200), s, .north) == 1
	partial := calculate_overlap(o, s, math.vec2(110, 200), s, .north)
	assert partial > 0 && partial < 1
	assert calculate_overlap(o, s, math.vec2(200, 200), s, .north) == 0
}

fn test_score_candidate() {
	config := AutoNavigationConfig{}
	o := math.vec2(100, 100)
	s := math.vec2(50, 50)
	north := score_candidate(o, s, math.vec2(100, 0), s, .north, config)
	assert north < math.f32_infinity
	assert north < 150
	assert score_candidate(o, s, math.vec2(100, 200), s, .north, config) == math.f32_infinity
}
