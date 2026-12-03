module input_focus

import volery.pkg.ecs
import volery.pkg.math
import volery.pkg.math.ops

// Choosing a neighbour by geometry, ported from Bevy 0.20
// `bevy_input_focus/src/navigator.rs`. Positions are screen coordinates (y
// down), as UI nodes have them.

fn calculate_1d_overlap(origin_pos f32, origin_size f32, candidate_pos f32, candidate_size f32) f32 {
	origin_min := origin_pos - origin_size / 2
	origin_max := origin_pos + origin_size / 2
	cand_min := candidate_pos - candidate_size / 2
	cand_max := candidate_pos + candidate_size / 2
	overlap := f32_max(f32_min(origin_max, cand_max) - f32_max(origin_min, cand_min), 0)
	max_overlap := f32_min(origin_size, candidate_size)
	return if max_overlap > 0 { overlap / max_overlap } else { 0 }
}

fn calculate_overlap(origin_pos math.Vec2, origin_size math.Vec2, candidate_pos math.Vec2, candidate_size math.Vec2, octant math.CompassOctant) f32 {
	return match octant {
		.north, .south {
			calculate_1d_overlap(origin_pos.x, origin_size.x, candidate_pos.x, candidate_size.x)
		}
		.east, .west {
			calculate_1d_overlap(origin_pos.y, origin_size.y, candidate_pos.y, candidate_size.y)
		}
		else { 1 }
	}
}

fn score_candidate(origin_pos math.Vec2, origin_size math.Vec2, candidate_pos math.Vec2, candidate_size math.Vec2, octant math.CompassOctant, config &AutoNavigationConfig) f32 {
	d2 := octant.to_dir2().Vec2
	dir := math.vec2(d2.x, -d2.y)
	to_candidate := candidate_pos - origin_pos
	origin_math := math.vec2(origin_pos.x, -origin_pos.y)
	candidate_math := math.vec2(candidate_pos.x, -candidate_pos.y)
	if !octant.is_in_direction(origin_math, candidate_math) {
		return math.f32_infinity
	}
	overlap_factor := calculate_overlap(origin_pos, origin_size, candidate_pos, candidate_size,
		octant)
	if overlap_factor < config.min_alignment_factor {
		return math.f32_infinity
	}
	o := math.rect_from_center_size(origin_pos, origin_size)
	c := math.rect_from_center_size(candidate_pos, candidate_size)
	dx := f32_max(f32_max(c.min.x - o.max.x, o.min.x - c.max.x), 0)
	dy := f32_max(f32_max(c.min.y - o.max.y, o.min.y - c.max.y), 0)
	distance := ops.sqrt(dx * dx + dy * dy)
	if max_dist := config.max_search_distance {
		if distance > max_dist {
			return math.f32_infinity
		}
	}
	center_distance := to_candidate.length()
	alignment := if center_distance > 0 {
		f32_max(to_candidate.normalize().dot(dir), 0)
	} else {
		f32(1)
	}
	penalty := if config.prefer_aligned { (1 - alignment) * distance * 2 } else { f32(0) }
	return distance + penalty
}

// find_best_candidate returns the candidate with the lowest score in
// `direction` from `origin` (Bevy's `find_best_candidate`).
pub fn find_best_candidate(origin &FocusableArea, direction math.CompassOctant, candidates []FocusableArea, config &AutoNavigationConfig) ?ecs.Entity {
	mut best := ?ecs.Entity(none)
	mut best_score := math.f32_infinity
	for c in candidates {
		if c.entity == origin.entity {
			continue
		}
		score := score_candidate(origin.position, origin.size, c.position, c.size, direction,
			config)
		if score < best_score {
			best_score = score
			best = c.entity
		}
	}
	return best
}

fn f32_max(a f32, b f32) f32 {
	return if a > b { a } else { b }
}

fn f32_min(a f32, b f32) f32 {
	return if a < b { a } else { b }
}
