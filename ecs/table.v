module ecs

// TableId identifies a table in `Tables`. Table 0 is the empty table.
pub type TableId = u32

// table_id_empty is the table with no columns, shared by every archetype
// whose components are all sparse (Bevy's `TableId::empty()`).
pub const table_id_empty = TableId(0)

// Table stores the table components of entities that share a set of them,
// struct-of-arrays: one `Column` per component, sorted by id, rows parallel
// to `entities` (Bevy's storage/table/mod.rs). Several archetypes share a
// table when they differ only in sparse-set components. Tables live on the
// heap so references to them stay valid while new tables are added.
@[heap]
pub struct Table {
pub:
	id TableId
mut:
	columns  []Column
	entities []Entity
	cap      int
}

// entity_count returns the number of rows.
pub fn (t &Table) entity_count() u32 {
	return u32(t.entities.len)
}

// entity_capacity returns how many rows fit before the table grows.
pub fn (t &Table) entity_capacity() int {
	return t.cap
}

// entities returns the entity of each row.
pub fn (t &Table) entities() []Entity {
	return t.entities
}

// column_index returns the position of a component's column, or -1.
pub fn (t &Table) column_index(id ComponentId) int {
	mut lo := 0
	mut hi := t.columns.len
	for lo < hi {
		mid := (lo + hi) / 2
		c := t.columns[mid].id
		if c == id {
			return mid
		}
		if c < id {
			lo = mid + 1
		} else {
			hi = mid
		}
	}
	return -1
}

// has_column reports whether the table stores component `id`.
pub fn (t &Table) has_column(id ComponentId) bool {
	return t.column_index(id) >= 0
}

// get_column returns the column of component `id`.
pub fn (t &Table) get_column(id ComponentId) ?&Column {
	i := t.column_index(id)
	if i < 0 {
		return none
	}
	return &t.columns[i]
}

// component_ids returns the ids of the table's columns, sorted.
pub fn (t &Table) component_ids() []ComponentId {
	return t.columns.map(it.id)
}

// grow_to makes room for at least `needed` rows. Capacity follows Rust's
// `Vec` growth, which Bevy's tables inherit from their `entities` vector:
// 4 rows first, then doubling (200 entities give 256 rows).
fn (mut t Table) grow_to(needed int) {
	if needed <= t.cap {
		return
	}
	mut new_cap := if t.cap == 0 { 4 } else { t.cap * 2 }
	for new_cap < needed {
		new_cap *= 2
	}
	for mut c in t.columns {
		c.realloc(t.entities.len, new_cap)
	}
	t.cap = new_cap
}

// reserve makes room for `additional` more rows.
pub fn (mut t Table) reserve(additional int) {
	t.grow_to(t.entities.len + additional)
}

// allocate adds a row for `e` and returns it. The caller must initialise
// every column of the row before anything reads it.
pub fn (mut t Table) allocate(e Entity) u32 {
	t.grow_to(t.entities.len + 1)
	t.entities << e
	return u32(t.entities.len - 1)
}

// swap_remove removes `row` by moving the last row into it, and returns the
// entity that moved into `row`, if any, so the caller can update its
// location.
pub fn (mut t Table) swap_remove(row u32) ?Entity {
	last := u32(t.entities.len - 1)
	for mut c in t.columns {
		c.swap_remove_row(row, last)
	}
	if row == last {
		t.entities.delete_last()
		return none
	}
	moved := t.entities[last]
	t.entities[row] = moved
	t.entities.delete_last()
	return moved
}

// TableMoveResult is where a moved row landed and which entity filled the
// row it left.
pub struct TableMoveResult {
pub:
	new_row     u32
	swapped_in  Entity
	has_swapped bool
}

// move_to moves `row` into table `dst`: columns both tables have are copied
// (ticks included), columns `dst` lacks are dropped, and columns only `dst`
// has are left for the caller to initialise (Bevy's
// `move_to_and_drop_missing_unchecked` / `move_to_superset_unchecked`).
pub fn (mut t Table) move_to(row u32, mut dst Table) TableMoveResult {
	e := t.entities[row]
	new_row := dst.allocate(e)
	for c in t.columns {
		di := dst.column_index(c.id)
		if di >= 0 {
			dst.columns[di].copy_row(new_row, &c, row)
		}
	}
	if swapped := t.swap_remove(row) {
		return TableMoveResult{
			new_row:     new_row
			swapped_in:  swapped
			has_swapped: true
		}
	}
	return TableMoveResult{
		new_row: new_row
	}
}

// clear removes every row.
pub fn (mut t Table) clear() {
	for mut c in t.columns {
		if c.scanned && t.entities.len > 0 {
			unsafe { vmemset(c.data, 0, t.entities.len * c.size) }
		}
	}
	t.entities.clear()
}

// Tables holds every table of a world; table 0 is the empty table.
pub struct Tables {
mut:
	tables []&Table
	by_ids map[string]TableId
}

// Tables.new returns the tables of a new world: just the empty table.
pub fn Tables.new() Tables {
	mut ts := Tables{}
	ts.tables << &Table{
		id: table_id_empty
	}
	ts.by_ids[''] = table_id_empty
	return ts
}

// len returns the number of tables.
pub fn (ts &Tables) len() int {
	return ts.tables.len
}

// get returns table `id`.
pub fn (ts &Tables) get(id TableId) &Table {
	return ts.tables[id]
}

// get_mut returns table `id` for writing.
pub fn (mut ts Tables) get_mut(id TableId) &Table {
	return ts.tables[id]
}

// ids_key turns a sorted id list into a map key.
fn ids_key(ids []ComponentId) string {
	return ids.map(it.str()).join(',')
}

// get_id_or_insert returns the table for exactly the (sorted) table
// components `ids`, creating it on first use.
pub fn (mut ts Tables) get_id_or_insert(ids []ComponentId, components &Components) TableId {
	key := ids_key(ids)
	if id := ts.by_ids[key] {
		return id
	}
	id := TableId(ts.tables.len)
	mut t := &Table{
		id: id
	}
	for cid in ids {
		t.columns << new_column(components.info(cid))
	}
	ts.tables << t
	ts.by_ids[key] = id
	return id
}

// two_mut returns two distinct tables for writing, for moving rows between
// them.
pub fn (mut ts Tables) two_mut(a TableId, b TableId) (&Table, &Table) {
	if a == b {
		panic('ecs: two_mut needs two different tables')
	}
	return ts.tables[a], ts.tables[b]
}

// clear removes every row of every table.
pub fn (mut ts Tables) clear() {
	for mut t in ts.tables {
		t.clear()
	}
}
