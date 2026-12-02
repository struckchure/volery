// Module animation is Bevy 0.20's `bevy_animation`: clips of curves on
// animatable fields, animation graphs evaluated per target, players,
// transitions and animation events. Curves and evaluation follow D19: a
// closed curve sum type with a `CustomCurve` interface, evaluators keyed by
// integers, the graph a stack machine over a cached post-order list.
module animation

import crypto.blake3
import volery.pkg.curve
import volery.pkg.ecs

// animation_target_namespace is Bevy's `ANIMATION_TARGET_NAMESPACE`
// (UUID 3179f519-d927-4ff2-b596-6fd077023911), as bytes.
const animation_target_namespace = [u8(0x31), 0x79, 0xf5, 0x19, 0xd9, 0x27, 0x4f, 0xf2, 0xb5, 0x96,
	0x6f, 0xd0, 0x77, 0x02, 0x39, 0x11]!

// AnimationTargetId identifies an animated entity within a clip: a UUID
// derived from the names on the path from the animation root (Bevy's
// `AnimationTargetId(Uuid)`), stored big-endian as two u64.
pub struct AnimationTargetId {
pub:
	hi u64
	lo u64
}

// target_id_from_names hashes the names with blake3 exactly as Bevy does
// (namespace, then each name's length as a little-endian u64 and its
// bytes; the first 16 bytes made a version 5 UUID), so ids match Bevy's
// and Bevy's `.animgraph.ron` mask groups apply.
pub fn target_id_from_names(names []string) AnimationTargetId {
	mut d := blake3.Digest.new_hash() or { panic(err) }
	d.write(animation_target_namespace[..]) or { panic(err) }
	for name in names {
		mut len := []u8{len: 8}
		n := u64(name.len)
		for i in 0 .. 8 {
			len[i] = u8(n >> (8 * i))
		}
		d.write(len) or { panic(err) }
		d.write(name.bytes()) or { panic(err) }
	}
	mut b := d.checksum(32)[..16].clone()
	// uuid::Builder::from_sha1_bytes: version 5, RFC 4122 variant.
	b[6] = (b[6] & 0x0f) | 0x50
	b[8] = (b[8] & 0x3f) | 0x80
	mut hi := u64(0)
	mut lo := u64(0)
	for i in 0 .. 8 {
		hi = (hi << 8) | u64(b[i])
		lo = (lo << 8) | u64(b[8 + i])
	}
	return AnimationTargetId{hi, lo}
}

// target_id_from_name is `target_id_from_names([name])` (Bevy's
// `AnimationTargetId::from_name`).
pub fn target_id_from_name(name string) AnimationTargetId {
	return target_id_from_names([name])
}

// target_id_from_ecs_names takes `ecs.Name`s (Bevy's `from_names`).
pub fn target_id_from_ecs_names(names []ecs.Name) AnimationTargetId {
	return target_id_from_names(names.map(it.name))
}

// key is the id's map key, Bevy's hash `hi ^ lo`.
pub fn (id AnimationTargetId) key() u64 {
	return id.hi ^ id.lo
}

// str formats the id as a hyphenated UUID.
pub fn (id AnimationTargetId) str() string {
	h := '${id.hi:016x}${id.lo:016x}'
	return '${h[0..8]}-${h[8..12]}-${h[12..16]}-${h[16..20]}-${h[20..]}'
}

// AnimatedBy names the entity whose `AnimationPlayer` animates this
// target (Bevy's `AnimatedBy`).
pub struct AnimatedBy {
pub:
	entity ecs.Entity
}

// AnimationEventFn is a triggered event's action (Bevy's
// `AnimationEventFn`, an `Arc<dyn Fn>`; a plain V closure here):
// commands, the target entity, the event's time and the animation weight.
pub type AnimationEventFn = fn (mut commands ecs.Commands, entity ecs.Entity, time f32, weight f32)

// TimedAnimationEvent is an event at a time in a clip.
pub struct TimedAnimationEvent {
pub:
	time    f32
	trigger AnimationEventFn = unsafe { nil }
}

// TargetCurves are a target's curves in a clip.
pub struct TargetCurves {
pub:
	id AnimationTargetId
pub mut:
	curves []VariableCurve
}

// AnimationClip is a set of curves per target and timed events (Bevy's
// `AnimationClip` asset).
pub struct AnimationClip {
mut:
	curves        map[u64]TargetCurves
	root_events   []TimedAnimationEvent
	target_events map[u64][]TimedAnimationEvent
	duration      f32
}

// curves_for_target returns the target's curves, if any.
pub fn (c &AnimationClip) curves_for_target(id AnimationTargetId) ?[]VariableCurve {
	tc := c.curves[id.key()] or { return none }
	return tc.curves
}

// targets returns the ids the clip has curves for.
pub fn (c &AnimationClip) targets() []AnimationTargetId {
	mut out := []AnimationTargetId{cap: c.curves.len}
	for _, tc in c.curves {
		out << tc.id
	}
	return out
}

// duration is the clip's length in seconds.
pub fn (c &AnimationClip) duration() f32 {
	return c.duration
}

// set_duration sets the clip's length.
pub fn (mut c AnimationClip) set_duration(seconds f32) {
	c.duration = seconds
}

// add_curve_to_target adds a curve for `id`, extending the duration to the
// curve's end when finite (Bevy's `add_curve_to_target`).
pub fn (mut c AnimationClip) add_curve_to_target(id AnimationTargetId, vc VariableCurve) {
	end := vc.data.domain().end()
	if end == end && end < curve.interval_everywhere.end() && end > c.duration {
		c.duration = end
	}
	k := id.key()
	if k !in c.curves {
		c.curves[k] = TargetCurves{
			id: id
		}
	}
	unsafe {
		c.curves[k].curves << vc
	}
}

// sample_clamped samples the target's curve for `field` at `time`
// (Bevy's `AnimationClip::sample_clamped`).
pub fn (c &AnimationClip) sample_clamped(field AnimatedField, id AnimationTargetId, time f32) ?AnimValue {
	curves := c.curves_for_target(id)?
	key := field.evaluator_key()
	for vc in curves {
		if !vc.weights && vc.evaluator_key() == key {
			return vc.data.sample_clamped(time)
		}
	}
	return none
}

// add_event_fn adds an untargeted event, fired on the player's entity
// (Bevy's `add_event_fn`).
pub fn (mut c AnimationClip) add_event_fn(time f32, f AnimationEventFn) {
	if time > c.duration {
		c.duration = time
	}
	insert_event(mut c.root_events, time, f)
}

// add_event_fn_to_target adds an event fired on the target's entity.
pub fn (mut c AnimationClip) add_event_fn_to_target(id AnimationTargetId, time f32, f AnimationEventFn) {
	if time > c.duration {
		c.duration = time
	}
	k := id.key()
	mut list := c.target_events[k] or { []TimedAnimationEvent{} }
	insert_event(mut list, time, f)
	c.target_events[k] = list
}

// add_event triggers a copy of `ev` through observers at `time` (Bevy's
// `add_event`). If `E` has a field `entity ecs.Entity` it is set to the
// player's entity, so entity observers run too.
pub fn (mut c AnimationClip) add_event[E](time f32, ev E) {
	c.add_event_fn(time, event_trigger_fn[E](ev))
}

// add_event_to_target is `add_event` fired on the target's entity.
pub fn (mut c AnimationClip) add_event_to_target[E](id AnimationTargetId, time f32, ev E) {
	c.add_event_fn_to_target(id, time, event_trigger_fn[E](ev))
}

fn event_trigger_fn[E](ev E) AnimationEventFn {
	return fn [ev] [E](mut commands ecs.Commands, target ecs.Entity, _ f32, _ f32) {
		mut e := ev
		$for f in E.fields {
			$if f.typ is ecs.Entity {
				if f.name == 'entity' {
					e.$(f.name) = target
				}
			}
		}
		commands.trigger(e)
	}
}

// insert_event keeps events sorted by time; an event at an existing time
// goes before it (Bevy's `binary_search_by_key` then insert).
fn insert_event(mut list []TimedAnimationEvent, time f32, f AnimationEventFn) {
	mut lo := 0
	mut hi := list.len
	for lo < hi {
		mid := lo + (hi - lo) / 2
		if list[mid].time < time {
			lo = mid + 1
		} else if list[mid].time > time {
			hi = mid
		} else {
			lo = mid
			break
		}
	}
	list.insert(lo, TimedAnimationEvent{time, f})
}

// is_relevant_to_target reports whether the clip has curves or targeted
// events for `id`.
pub fn (c &AnimationClip) is_relevant_to_target(id AnimationTargetId) bool {
	k := id.key()
	if k in c.curves {
		return true
	}
	if list := c.target_events[k] {
		return list.len > 0
	}
	return false
}

// RepeatAnimation is how often an animation repeats (Bevy's enum;
// `count` uses `RepeatAnimation.count_of`).
pub enum RepeatAnimationKind {
	never
	count
	forever
}

// RepeatAnimation is Bevy's `RepeatAnimation::{Never, Count(n), Forever}`.
pub struct RepeatAnimation {
pub:
	kind  RepeatAnimationKind
	count u32
}

pub const repeat_never = RepeatAnimation{}
pub const repeat_forever = RepeatAnimation{
	kind: .forever
}

// repeat_count is `RepeatAnimation::Count(n)`.
pub fn repeat_count(n u32) RepeatAnimation {
	return RepeatAnimation{.count, n}
}

// ActiveAnimation is one playing animation of a player (Bevy's).
@[heap]
pub struct ActiveAnimation {
mut:
	weight         f32 = 1.0
	repeat         RepeatAnimation
	speed          f32 = 1.0
	elapsed        f32
	seek_time      f32
	last_seek_time ?f32
	completions    u32
	just_completed bool
	paused         bool
}

// is_finished reports whether the animation has run its repetitions.
pub fn (a &ActiveAnimation) is_finished() bool {
	return match a.repeat.kind {
		.forever { false }
		.never { a.completions >= 1 }
		.count { a.completions >= a.repeat.count }
	}
}

// update advances the animation by `delta` seconds (Bevy's
// `ActiveAnimation::update`, its wrap and completion rules exactly).
pub fn (mut a ActiveAnimation) update(delta f32, clip_duration f32) {
	a.just_completed = false
	a.last_seek_time = a.seek_time
	if a.is_finished() {
		return
	}
	a.elapsed += delta
	a.seek_time += delta * a.speed
	over_time := a.speed > 0.0 && a.seek_time >= clip_duration
	under_time := a.speed < 0.0 && a.seek_time < 0.0
	if over_time || under_time {
		a.just_completed = true
		a.completions++
	}
	if clip_duration == 0.0 {
		a.seek_time = 0.0
		return
	}
	if a.is_finished() {
		return
	}
	if a.seek_time >= clip_duration {
		a.seek_time = f32(fmod(a.seek_time, clip_duration))
	}
	if a.seek_time < 0.0 {
		a.seek_time += clip_duration
	}
}

// fmod is Rust's f32 `%` (C fmodf).
fn fmod(x f32, y f32) f32 {
	return C.fmodf(x, y)
}

fn C.fmodf(x f32, y f32) f32

// replay restarts the animation.
pub fn (mut a ActiveAnimation) replay() {
	a.just_completed = false
	a.completions = 0
	a.elapsed = 0.0
	a.last_seek_time = none
	a.seek_time = 0.0
}

// weight is the animation's blend weight.
pub fn (a &ActiveAnimation) weight() f32 {
	return a.weight
}

// set_weight sets the blend weight.
pub fn (mut a ActiveAnimation) set_weight(weight f32) &ActiveAnimation {
	a.weight = weight
	return a
}

// pause pauses the animation.
pub fn (mut a ActiveAnimation) pause() &ActiveAnimation {
	a.paused = true
	return a
}

// resume unpauses the animation.
pub fn (mut a ActiveAnimation) resume() &ActiveAnimation {
	a.paused = false
	return a
}

// is_paused reports whether the animation is paused.
pub fn (a &ActiveAnimation) is_paused() bool {
	return a.paused
}

// set_repeat sets the repeat mode.
pub fn (mut a ActiveAnimation) set_repeat(repeat RepeatAnimation) &ActiveAnimation {
	a.repeat = repeat
	return a
}

// repeat repeats forever.
pub fn (mut a ActiveAnimation) repeat() &ActiveAnimation {
	return a.set_repeat(repeat_forever)
}

// repeat_mode returns the repeat mode.
pub fn (a &ActiveAnimation) repeat_mode() RepeatAnimation {
	return a.repeat
}

// completions is how many times the animation completed.
pub fn (a &ActiveAnimation) completions() u32 {
	return a.completions
}

// is_playback_reversed reports a negative speed.
pub fn (a &ActiveAnimation) is_playback_reversed() bool {
	return a.speed < 0.0
}

// speed returns the playback speed.
pub fn (a &ActiveAnimation) speed() f32 {
	return a.speed
}

// set_speed sets the playback speed.
pub fn (mut a ActiveAnimation) set_speed(speed f32) &ActiveAnimation {
	a.speed = speed
	return a
}

// elapsed is the time played, ignoring speed.
pub fn (a &ActiveAnimation) elapsed() f32 {
	return a.elapsed
}

// last_seek_time is the seek time before the last update.
pub fn (a &ActiveAnimation) last_seek_time() ?f32 {
	return a.last_seek_time
}

// just_completed reports a completion in the last update.
pub fn (a &ActiveAnimation) just_completed() bool {
	return a.just_completed
}

// seek_time is the position in the clip.
pub fn (a &ActiveAnimation) seek_time() f32 {
	return a.seek_time
}

// set_seek_time jumps to `t` without firing events in between.
pub fn (mut a ActiveAnimation) set_seek_time(t f32) &ActiveAnimation {
	a.last_seek_time = t
	a.seek_time = t
	return a
}

// seek_to jumps to `t`; events between the old and new time fire.
pub fn (mut a ActiveAnimation) seek_to(t f32) &ActiveAnimation {
	a.last_seek_time = a.seek_time
	a.seek_time = t
	return a
}

// rewind goes back to the start.
pub fn (mut a ActiveAnimation) rewind() &ActiveAnimation {
	a.last_seek_time = a.seek_time
	a.seek_time = 0.0
	return a
}

// AnimationNodeIndex is a node of an `AnimationGraph` (Bevy's
// `NodeIndex<u32>`).
pub type AnimationNodeIndex = u32

// AnimationPlayer plays animations of the entity's `AnimationGraphHandle`
// (Bevy's component). Active animations are heap values so `play` can
// return one to chain on.
pub struct AnimationPlayer {
mut:
	active_animations map[u32]&ActiveAnimation
}

// start plays the node from the beginning.
pub fn (mut p AnimationPlayer) start(node AnimationNodeIndex) &ActiveAnimation {
	mut a := p.play(node)
	a.replay()
	return a
}

// play plays the node, keeping its state if already playing.
pub fn (mut p AnimationPlayer) play(node AnimationNodeIndex) &ActiveAnimation {
	if a := p.active_animations[u32(node)] {
		return a
	}
	a := &ActiveAnimation{}
	p.active_animations[u32(node)] = a
	return a
}

// stop stops the node.
pub fn (mut p AnimationPlayer) stop(node AnimationNodeIndex) {
	p.active_animations.delete(u32(node))
}

// stop_all stops every animation.
pub fn (mut p AnimationPlayer) stop_all() {
	p.active_animations.clear()
}

// playing_animations returns the playing nodes and their state.
pub fn (p &AnimationPlayer) playing_animations() map[u32]&ActiveAnimation {
	return p.active_animations
}

// is_playing_animation reports whether the node plays.
pub fn (p &AnimationPlayer) is_playing_animation(node AnimationNodeIndex) bool {
	return u32(node) in p.active_animations
}

// all_finished reports whether every animation finished.
pub fn (p &AnimationPlayer) all_finished() bool {
	for _, a in p.active_animations {
		if !a.is_finished() {
			return false
		}
	}
	return true
}

// all_paused reports whether every animation is paused.
pub fn (p &AnimationPlayer) all_paused() bool {
	for _, a in p.active_animations {
		if !a.paused {
			return false
		}
	}
	return true
}

// pause_all pauses every animation.
pub fn (mut p AnimationPlayer) pause_all() {
	for _, mut a in p.active_animations {
		a.pause()
	}
}

// resume_all resumes every animation.
pub fn (mut p AnimationPlayer) resume_all() {
	for _, mut a in p.active_animations {
		a.resume()
	}
}

// rewind_all rewinds every animation.
pub fn (mut p AnimationPlayer) rewind_all() {
	for _, mut a in p.active_animations {
		a.rewind()
	}
}

// adjust_speeds multiplies every speed by `factor`.
pub fn (mut p AnimationPlayer) adjust_speeds(factor f32) {
	for _, mut a in p.active_animations {
		a.set_speed(a.speed * factor)
	}
}

// seek_all_by moves every animation by `amount` seconds.
pub fn (mut p AnimationPlayer) seek_all_by(amount f32) {
	for _, mut a in p.active_animations {
		a.seek_to(a.seek_time + amount)
	}
}

// animation returns the node's state, if playing.
pub fn (p &AnimationPlayer) animation(node AnimationNodeIndex) ?&ActiveAnimation {
	return p.active_animations[u32(node)] or { return none }
}

// TriggeredEvents finds the events crossed by the last update (Bevy's
// `TriggeredEvents::from_animation`), in firing order.
fn triggered_events(events []TimedAnimationEvent, a &ActiveAnimation) []TimedAnimationEvent {
	if events.len == 0 {
		return []
	}
	reverse := a.is_playback_reversed()
	is_finished := a.is_finished()
	if is_finished && !a.just_completed {
		return []
	}
	looping := a.just_completed && !is_finished
	last_time := a.last_seek_time or { return [] }
	this_time := a.seek_time
	mut out := []TimedAnimationEvent{}
	if !reverse && !looping {
		start := partition(events, fn [last_time] (t f32) bool {
			return t < last_time
		})
		end := if is_finished {
			events.len
		} else {
			partition(events, fn [this_time] (t f32) bool {
				return t < this_time
			})
		}
		for i in start .. end {
			out << events[i]
		}
	} else if reverse && !looping {
		end := partition(events, fn [last_time] (t f32) bool {
			return t <= last_time
		})
		start := if is_finished {
			0
		} else {
			partition(events, fn [this_time] (t f32) bool {
				return t <= this_time
			})
		}
		for i := end - 1; i >= start; i-- {
			out << events[i]
		}
	} else if !reverse {
		upper_start := partition(events, fn [last_time] (t f32) bool {
			return t < last_time
		})
		lower_end := partition(events, fn [this_time] (t f32) bool {
			return t < this_time
		})
		for i in upper_start .. events.len {
			out << events[i]
		}
		for i in 0 .. lower_end {
			out << events[i]
		}
	} else {
		lower_end := partition(events, fn [last_time] (t f32) bool {
			return t <= last_time
		})
		upper_start := partition(events, fn [this_time] (t f32) bool {
			return t <= this_time
		})
		for i := lower_end - 1; i >= 0; i-- {
			out << events[i]
		}
		for i := events.len - 1; i >= upper_start; i-- {
			out << events[i]
		}
	}
	return out
}

// partition is Rust's `partition_point`.
fn partition(events []TimedAnimationEvent, pred fn (t f32) bool) int {
	mut lo := 0
	mut hi := events.len
	for lo < hi {
		mid := lo + (hi - lo) / 2
		if pred(events[mid].time) {
			lo = mid + 1
		} else {
			hi = mid
		}
	}
	return lo
}
