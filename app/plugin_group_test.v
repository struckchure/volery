module app

// Ports of `bevy_app/src/plugin_group.rs` tests (T11a). Bevy compares
// `group.order` with `TypeId`s; the port compares plugin keys (type names).

struct GPluginA {}

fn (p GPluginA) build(mut _ App) {}

struct GPluginB {}

fn (p GPluginB) build(mut _ App) {}

struct GPluginC {}

fn (p GPluginC) build(mut _ App) {}

struct PluginWithData {
	v u32
}

fn (p PluginWithData) build(mut _ App) {}

fn order_of[T, U, W]() []string {
	return [T.name, U.name, W.name]
}

fn noop_group() PluginGroupBuilder {
	return PluginGroupBuilder.start[NoopPluginGroup]()
}

// plugin_group.rs:649
fn test_contains() {
	group := noop_group().add(GPluginA{}).add(GPluginB{})
	assert group.contains[GPluginA]()
	assert !group.contains[GPluginC]()
	group2 := group.disable[GPluginA]()
	assert group2.enabled[GPluginB]()
	assert !group2.enabled[GPluginA]()
}

// plugin_group.rs:664
fn test_basic_ordering() {
	group := noop_group().add(GPluginA{}).add(GPluginB{}).add(GPluginC{})
	assert group.order == order_of[GPluginA, GPluginB, GPluginC]()
}

// plugin_group.rs:681
fn test_add_before() {
	group := noop_group().add(GPluginA{}).add(GPluginB{}).add_before[GPluginB, GPluginC](GPluginC{})
	assert group.order == order_of[GPluginA, GPluginC, GPluginB]()
}

// plugin_group.rs:698
fn test_try_add_before() {
	group := noop_group().add(GPluginA{})
	group2 := group.try_add_before[GPluginA, GPluginC](GPluginC{}) or {
		panic("PluginA wasn't in group")
	}
	assert group2.order == [name_of[GPluginC](), name_of[GPluginA]()]
	if _ := group2.try_add_before[GPluginA, GPluginC](GPluginC{}) {
		assert false
	}
}

// plugin_group.rs:717. Bevy's `add_before` panics with this message.
fn test_add_before_nonexistent() {
	group := noop_group().add(GPluginA{})
	group.try_add_before_overwrite[GPluginB, GPluginC](GPluginC{}) or {
		assert err.msg() == 'Plugin does not exist in group: app.GPluginB.'
		return
	}
	assert false
}

// plugin_group.rs:724
fn test_add_after() {
	group := noop_group().add(GPluginA{}).add(GPluginB{}).add_after[GPluginA, GPluginC](GPluginC{})
	assert group.order == order_of[GPluginA, GPluginC, GPluginB]()
}

// plugin_group.rs:741
fn test_try_add_after() {
	group := noop_group().add(GPluginA{}).add(GPluginB{})
	group2 := group.try_add_after[GPluginA, GPluginC](GPluginC{}) or {
		panic("PluginA wasn't in group")
	}
	assert group2.order == order_of[GPluginA, GPluginC, GPluginB]()
	if _ := group2.try_add_after[GPluginA, GPluginC](GPluginC{}) {
		assert false
	}
}

// plugin_group.rs:766. Bevy's `add_after` panics with this message.
fn test_add_after_nonexistent() {
	group := noop_group().add(GPluginA{})
	group.try_add_after_overwrite[GPluginB, GPluginC](GPluginC{}) or {
		assert err.msg() == 'Plugin does not exist in group: app.GPluginB.'
		return
	}
	assert false
}

fn data_of(g PluginGroupBuilder) u32 {
	p := g.get[PluginWithData]() or { panic('no PluginWithData') }
	return p.v
}

// plugin_group.rs:773
fn test_add_overwrite() {
	group := noop_group().add(GPluginA{}).add(PluginWithData{0x0F}).add(GPluginC{})
	assert data_of(group) == 0x0F
	group2 := group.add(PluginWithData{0xA0})
	assert data_of(group2) == 0xA0
	assert group2.order == order_of[GPluginA, GPluginC, PluginWithData]()
	group3 := group2.try_add_before_overwrite[GPluginA, PluginWithData](PluginWithData{0x01}) or {
		panic("PluginA wasn't in group")
	}
	assert data_of(group3) == 0x01
	assert group3.order == order_of[PluginWithData, GPluginA, GPluginC]()
	group4 := group3.try_add_after_overwrite[GPluginA, PluginWithData](PluginWithData{0xdeadbeef}) or {
		panic("PluginA wasn't in group")
	}
	assert data_of(group4) == 0xdeadbeef
	assert group4.order == order_of[GPluginA, PluginWithData, GPluginC]()
	// The builder's methods return new builders; earlier ones are unchanged.
	assert data_of(group) == 0x0F
	assert group.order == order_of[GPluginA, PluginWithData, GPluginC]()
}

// plugin_group.rs:835
fn test_readd() {
	group := noop_group().add(GPluginA{}).add(GPluginB{}).add(GPluginC{}).add(GPluginB{})
	assert group.order == order_of[GPluginA, GPluginC, GPluginB]()
}

// plugin_group.rs:853
fn test_readd_before() {
	group := noop_group().add(GPluginA{}).add(GPluginB{}).add(GPluginC{}).add_before[GPluginB, GPluginC](GPluginC{})
	assert group.order == order_of[GPluginA, GPluginC, GPluginB]()
}

// plugin_group.rs:871
fn test_readd_after() {
	group := noop_group().add(GPluginA{}).add(GPluginB{}).add(GPluginC{}).add_after[GPluginA, GPluginC](GPluginC{})
	assert group.order == order_of[GPluginA, GPluginC, GPluginB]()
}

// plugin_group.rs:889
fn test_add_basic_subgroup() {
	group_a := noop_group().add(GPluginA{}).add(GPluginB{})
	group_b := noop_group().add_group(group_a).add(GPluginC{})
	assert group_b.order == order_of[GPluginA, GPluginB, GPluginC]()
}

// plugin_group.rs:909
fn test_add_conflicting_subgroup() {
	group_a := noop_group().add(GPluginA{}).add(GPluginC{})
	group_b := noop_group().add(GPluginB{}).add(GPluginC{})
	group := noop_group().add_group(group_a).add_group(group_b)
	assert group.order == order_of[GPluginA, GPluginB, GPluginC]()
}

// A custom group, added to an app; disabled plugins are skipped.
struct MyGroup {}

fn (g MyGroup) build() PluginGroupBuilder {
	return PluginGroupBuilder.start[MyGroup]().add(GPluginA{}).add(GPluginB{})
}

fn test_group_added_to_app() {
	mut a := App.new()
	a.add_plugins(MyGroup{})
	assert a.is_plugin_added[GPluginA]()
	assert a.is_plugin_added[GPluginB]()
	mut b := App.new()
	b.add_plugins(MyGroup{}.build().disable[GPluginA]().add(GPluginC{}))
	assert !b.is_plugin_added[GPluginA]()
	assert b.plugin_names().len == 3
}

fn test_set_replaces_a_plugin() {
	group := noop_group().add(PluginWithData{1}).set(PluginWithData{2})
	assert data_of(group) == 2
	noop_group().try_set(PluginWithData{3}) or {
		assert err.msg() == 'app.PluginWithData does not exist in this PluginGroup'
		return
	}
	assert false
}

fn name_of[T]() string {
	return T.name
}
