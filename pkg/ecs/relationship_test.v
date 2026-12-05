module ecs

// Relationship and hierarchy tests (adapted from Bevy's `hierarchy.rs` and
// `relationship/mod.rs`).

struct Hx {
	v int
}

fn test_child_of_maintains_children() {
	mut w := World.new()
	p := w.spawn(Hx{0})
	a := w.spawn(ChildOf{p})
	b := w.spawn(ChildOf{p})
	assert w.children(p) == [a, b]
	w.remove[ChildOf](a)!
	assert w.children(p) == [b]
	p2 := w.spawn(Hx{1})
	w.insert(b, ChildOf{p2})!
	assert w.get[Children](p) == none
	assert w.children(p2) == [b]
	assert w.parent(b)? == p2
}

fn test_despawn_parent_despawns_descendants() {
	mut w := World.new()
	root := w.spawn(Hx{0})
	mut child := entity_placeholder
	w.entity(root).with_children(fn [mut child] (mut s ChildSpawner) {
		_ = s.spawn(Hx{1})
	})
	child = w.children(root)[0]
	grandchild := w.spawn(ChildOf{child})
	assert w.descendants(root) == [child, grandchild]
	assert w.ancestors(grandchild) == [child, root]
	assert w.root_ancestor(grandchild) == root
	w.despawn(root)
	assert !w.contains(child)
	assert !w.contains(grandchild)
}

fn test_removing_children_detaches() {
	mut w := World.new()
	p := w.spawn(Hx{0})
	a := w.spawn(ChildOf{p})
	w.remove[Children](p)!
	assert w.contains(a)
	assert w.get[ChildOf](a) == none
}

fn test_self_relationship_removed() {
	mut w := World.new()
	e := w.spawn(Hx{0})
	w.insert(e, ChildOf{e})!
	assert w.get[ChildOf](e) == none
}

struct Likes {
	target Entity
}

fn (l Likes) relationship_target() LikedBy {
	return LikedBy{}
}

struct LikedBy {
mut:
	fans []Entity
}

fn (l LikedBy) relationship() Likes {
	return Likes{}
}

fn test_custom_relationship_not_linked() {
	mut w := World.new()
	star := w.spawn(Hx{0})
	fan := w.spawn(Likes{star})
	assert w.get[LikedBy](star)?.fans == [fan]
	w.despawn(star)
	assert w.contains(fan)
	assert w.get[Likes](fan) == none
}

struct SpawnKids {
mut:
	commands Commands
}

fn (mut s SpawnKids) run() ! {
	s.commands.spawn(Hx{0}).with_children(fn (mut c ChildSpawner) {
		c.spawn(Hx{1})
		c.spawn(Hx{2})
	})
}

struct KidItem {
	c &ChildOf
}

fn test_commands_with_children() {
	mut w := World.new()
	w.run_system_once(SpawnKids{})!
	mut q := w.query[KidItem]()
	assert q.count(w) == 2
}

// Removing an only child's ChildOf and inserting it again in one batch of
// commands (moving it to the end of its parent's children, as the
// diagnostics overlay's bring-to-front does) keeps it a child: the emptied
// Children's removal must not detach the re-added child.
struct ReparentAgain {
	child  Entity
	parent Entity
mut:
	commands Commands
}

fn (mut s ReparentAgain) run() ! {
	s.commands.entity(s.child).remove[ChildOf]().insert(ChildOf{s.parent})
}

fn test_reparent_only_child_in_one_batch() {
	mut w := World.new()
	parent := w.spawn(Name{'parent'})
	child := w.spawn(ChildOf{parent})
	w.flush_commands()
	w.run_system_once(ReparentAgain{
		child:  child
		parent: parent
	}) or { panic(err) }
	w.flush_commands()
	assert (w.get[ChildOf](child) or { panic('detached') }).parent == parent
	assert (w.get[Children](parent) or { panic('no children') }).entities == [child]
}
