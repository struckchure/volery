module feathers

import volery.pkg.app
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.feathers.palette
import volery.pkg.feathers.tokens
import volery.pkg.input_focus
import volery.pkg.math
import volery.pkg.picking
import volery.pkg.ui
import volery.pkg.ui_widgets

// The Feathers colour swatch grid, ported from Bevy 0.20
// `bevy_feathers/src/controls/color_swatch_grid.rs`.
//
// Bevy's `ColorSwatchGridUpdate` system param is a command here
// (`ColorSwatchGridUpdate{grid, colors, selected}`, queued with
// `commands.queue_command(...)` or `color_swatch_grid_update`), which reads
// the grid from the world when it applies.

// FeathersColorSwatchGrid is a rectangular grid of colour swatches, one of
// which can be selected (Bevy's `FeathersColorSwatchGrid`). Cells are filled
// by `ColorSwatchGridUpdate`; cells past the end of the colour list show an
// empty placeholder.
//
// It emits `ui_widgets.ValueChange[color.Color]` when a swatch is selected.
// The widget doesn't record the selection itself: pass the new colour back
// through `ColorSwatchGridUpdate` to move the selection ring.
pub struct FeathersColorSwatchGrid {
pub:
	// opaque_color_percentage is the percentage of each swatch showing the
	// opaque version of its colour.
	opaque_color_percentage f32
	size                    math.UVec2 // the size of the grid in cells
}

// ColorSwatchGridProps are the props of `color_swatch_grid` (Bevy sets the
// fields of `FeathersColorSwatchGrid` in the scene).
@[params]
pub struct ColorSwatchGridProps {
pub:
	opaque_color_percentage f32        // see `FeathersColorSwatchGrid`
	size                    math.UVec2 // the size of the grid in cells
}

// color_swatch_grid spawns an empty swatch grid (Bevy's
// `FeathersColorSwatchGrid` scene): a radio group laid out as a grid of
// `size.x` flexible columns and `size.y` rows of 20 pixels (Bevy's
// `swatch_grid_ready`).
pub fn color_swatch_grid(mut c ecs.Commands, props ColorSwatchGridProps) ecs.EntityCommands {
	return c.spawn(ui.Node{
		display:               .grid
		column_gap:            ui.px(2)
		row_gap:               ui.px(2)
		grid_template_columns: [
			ui.repeated(int(props.size.x), [ui.grid_flex(1)]),
		]
		grid_template_rows:    [ui.repeated(int(props.size.y), [ui.grid_px(20)])]
		align_items:           .stretch
	})
		.insert(FeathersColorSwatchGrid{
			opaque_color_percentage: props.opaque_color_percentage
			size:                    props.size
		})
		.insert(ui_widgets.RadioGroup{})
		.insert(input_focus.TabIndex{0})
		.insert(FocusIndicator{})
		.observe(ecs.observer(SwatchGridOnValueChange{}))
}

// FeathersColorSwatchGridCell is a cell of a swatch grid (Bevy's
// `FeathersColorSwatchGridCell`). The cell is a stable entity holding the
// grid position and the selection state; its children are the visual, a
// colour swatch or an empty placeholder, and a `ColorSwatchGridCellRing`.
// Cells without a colour are `ui.InteractionDisabled`, which excludes them
// from keyboard navigation and clicks.
pub struct FeathersColorSwatchGridCell {}

// color_swatch_grid_cell spawns a grid cell with its ring (Bevy's
// `FeathersColorSwatchGridCell` scene).
pub fn color_swatch_grid_cell(mut c ecs.Commands) ecs.EntityCommands {
	cell := c.spawn(ui.Node{
		display: .flex
	})
		.insert(FeathersColorSwatchGridCell{})
		.insert(ui_widgets.RadioButton{})
	color_swatch_grid_cell_ring(mut c).insert(ecs.ChildOf{cell.id()})
	return cell
}

// ColorSwatchGridCellRing draws the selection ring of a grid cell, as a
// separate, absolutely positioned entity (Bevy's `ColorSwatchGridCellRing`).
pub struct ColorSwatchGridCellRing {}

// color_swatch_grid_cell_ring spawns a cell's ring (Bevy's
// `ColorSwatchGridCellRing` scene).
pub fn color_swatch_grid_cell_ring(mut c ecs.Commands) ecs.EntityCommands {
	return c.spawn(ui.Node{
		position_type: .absolute
		left:          ui.px(0)
		top:           ui.px(0)
		right:         ui.px(0)
		bottom:        ui.px(0)
		border:        ui.ui_rect_all(ui.px(2))
		border_radius: ui.border_radius_all(ui.px(2))
	})
		.insert(ColorSwatchGridCellRing{})
		.insert(
		// Dark against the swatch, light against the popup background, so
		// that one edge of the ring stays visible whatever the swatch colour.
		ui.border_color_all(color.color_none))
		.insert(ui.Outline{
			width:  ui.px(1)
			offset: ui.px(0)
			color:  color.color_none
		})
		.insert(ui.ZIndex{1})
		.insert(picking.pickable_ignore)
}

// FeathersColorSwatchEmptyCell is the placeholder of an unoccupied cell,
// deliberately square-cornered: rounded corners are for cells holding a
// colour (Bevy's `FeathersColorSwatchEmptyCell`).
pub struct FeathersColorSwatchEmptyCell {}

// color_swatch_empty_cell spawns an empty cell placeholder (Bevy's
// `FeathersColorSwatchEmptyCell` scene).
pub fn color_swatch_empty_cell(mut c ecs.Commands) ecs.EntityCommands {
	return c.spawn(ui.Node{
		display: .flex
		border:  ui.ui_rect_all(ui.px(1))
	})
		.insert(FeathersColorSwatchEmptyCell{})
		.insert(ThemeBorderColor{tokens.button_bg})
}

struct SwatchGridCellChildren {
	children &ecs.Children
	cell     ecs.With[FeathersColorSwatchGridCell]
}

struct SwatchGridContentItem {
	value &ColorSwatchValue
}

// SwatchGridOnValueChange translates the radio group's selection of a cell
// into the cell's colour (Bevy's `swatch_grid_on_value_change`).
struct SwatchGridOnValueChange {
mut:
	ev         ecs.On[ui_widgets.ValueChange[ecs.Entity]]
	q_cells    ecs.Query[SwatchGridCellChildren]
	q_contents ecs.Query[SwatchGridContentItem]
	commands   ecs.Commands
}

fn (mut o SwatchGridOnValueChange) run() ! {
	change := o.ev.event()
	cell := o.q_cells.get(change.value) or { return }
	for child in cell.children.entities {
		content := o.q_contents.get(child) or { continue }
		o.commands.trigger(ui_widgets.ValueChange[color.Color]{
			entity:   change.entity
			value:    content.value.color
			is_final: true
		})
		return
	}
}

// ColorSwatchGridUpdate updates a swatch grid from a list of colours,
// checking the cell holding `selected` (Bevy's `ColorSwatchGridUpdate::update`,
// a command here). Cells are stable entities: only their contents are
// replaced. Queue it with `commands.queue_command(ColorSwatchGridUpdate{…})`
// or `color_swatch_grid_update`.
pub struct ColorSwatchGridUpdate {
pub:
	grid     ecs.Entity
	colors   []color.Color
	selected ?color.Color
}

// color_swatch_grid_update queues a `ColorSwatchGridUpdate` of `grid`.
pub fn color_swatch_grid_update(mut c ecs.Commands, grid ecs.Entity, colors []color.Color, selected ?color.Color) {
	c.queue_command(ColorSwatchGridUpdate{
		grid:     grid
		colors:   colors
		selected: selected
	})
}

// apply patches the grid's cells, spawns the missing ones and despawns the
// excess ones (if the grid shrank).
pub fn (mut u ColorSwatchGridUpdate) apply(mut w ecs.World) ! {
	cfg := w.get[FeathersColorSwatchGrid](u.grid) or { return }
	cell_count := int(cfg.size.x * cfg.size.y)
	opaque_pct := cfg.opaque_color_percentage
	children := w.children(u.grid)
	mut queue := ecs.CommandQueue{}
	mut c := ecs.Commands.new(mut queue, w)
	// Patch the cells we already have.
	for i, cell_id in children {
		if i >= cell_count {
			break
		}
		swatch_grid_update_cell(w, mut c, cell_id, u.color_at(i), u.selected, opaque_pct)
	}
	// Spawn any cells we're missing.
	for i in children.len .. cell_count {
		col := u.color_at(i)
		cell_id := color_swatch_grid_cell(mut c).insert(ecs.ChildOf{u.grid}).id()
		swatch_grid_set_content(w, mut c, cell_id, col, opaque_pct)
		swatch_grid_set_checked(mut c, cell_id, swatch_grid_is_selected(col, u.selected))
		swatch_grid_set_disabled(mut c, cell_id, col == none)
	}
	// Despawn excess cells. This only happens if the grid shrank.
	for i in cell_count .. children.len {
		c.entity(children[i]).despawn()
	}
	queue.apply(mut w)
}

fn (u &ColorSwatchGridUpdate) color_at(i int) ?color.Color {
	return if i < u.colors.len { u.colors[i] } else { none }
}

fn swatch_grid_is_selected(col ?color.Color, selected ?color.Color) bool {
	a := col or { return false }
	b := selected or { return false }
	return a == b
}

// swatch_grid_content_child returns the cell's content child, as distinct
// from its permanent ring overlay.
fn swatch_grid_content_child(w &ecs.World, cell_id ecs.Entity) ?ecs.Entity {
	for child in w.children(cell_id) {
		if w.get[ColorSwatchGridCellRing](child) == none {
			return child
		}
	}
	return none
}

// swatch_grid_update_cell brings an existing cell in line with the colour it
// ought to show (Bevy's `update_cell`).
fn swatch_grid_update_cell(w &ecs.World, mut c ecs.Commands, cell_id ecs.Entity, col ?color.Color, selected ?color.Color, opaque_pct f32) {
	if w.get[FeathersColorSwatchGridCell](cell_id) == none {
		return
	}
	is_checked := w.get[ui.Checked](cell_id) != none
	is_disabled := w.get[ui.InteractionDisabled](cell_id) != none
	inner := swatch_grid_content_child(w, cell_id)
	mut current_swatch := ?color.Color(none)
	mut is_empty := false
	if e := inner {
		if v := w.get[ColorSwatchValue](e) {
			current_swatch = v.color
		} else if w.get[FeathersColorSwatchEmptyCell](e) != none {
			is_empty = true
		}
	}
	if want := col {
		if cur := current_swatch {
			if cur != want {
				// Already a swatch, so patch the colour in place.
				if e := inner {
					c.entity(e).insert(ColorSwatchValue{want})
				}
			}
		} else {
			// Showing the wrong kind of thing, so rebuild the contents.
			swatch_grid_set_content(w, mut c, cell_id, col, opaque_pct)
		}
	} else if !is_empty {
		swatch_grid_set_content(w, mut c, cell_id, col, opaque_pct)
	}
	should_be_checked := swatch_grid_is_selected(col, selected)
	if is_checked != should_be_checked {
		swatch_grid_set_checked(mut c, cell_id, should_be_checked)
	}
	if is_disabled != (col == none) {
		swatch_grid_set_disabled(mut c, cell_id, col == none)
	}
}

// swatch_grid_set_content replaces a cell's contents with a swatch showing
// `col`, or with an empty placeholder when `col` is `none` (Bevy's
// `set_content`).
fn swatch_grid_set_content(w &ecs.World, mut c ecs.Commands, cell_id ecs.Entity, col ?color.Color, opaque_pct f32) {
	if existing := swatch_grid_content_child(w, cell_id) {
		c.entity(existing).despawn()
	}
	if value := col {
		// Override the hard-coded swatch height.
		patch_node(color_swatch(mut c,
			border_radius:           2
			opaque_color_percentage: opaque_pct
		), fn (n ui.Node) ui.Node {
			return ui.Node{
				...n
				height:    ui.percent(100)
				min_width: ui.px(0)
				flex_grow: 1
			}
		}).insert(ColorSwatchValue{value}).insert(ecs.ChildOf{cell_id})
	} else {
		patch_node(color_swatch_empty_cell(mut c), fn (n ui.Node) ui.Node {
			return ui.Node{
				...n
				flex_grow: 1
			}
		}).insert(ecs.ChildOf{cell_id})
	}
}

// swatch_grid_set_checked sets or clears a cell's `ui.Checked`; the ring
// follows through `UpdateCellRing` (Bevy's `set_checked`).
fn swatch_grid_set_checked(mut c ecs.Commands, cell_id ecs.Entity, checked bool) {
	if checked {
		c.entity(cell_id).insert(ui.Checked{})
	} else {
		c.entity(cell_id).remove[ui.Checked]()
	}
}

// swatch_grid_set_disabled disables empty cells, which excludes them from
// keyboard navigation and clicks (Bevy's `set_disabled`).
fn swatch_grid_set_disabled(mut c ecs.Commands, cell_id ecs.Entity, disabled bool) {
	cell := c.entity(cell_id)
	cell.insert(disabled_cursor(disabled))
	if disabled {
		cell.insert(ui.InteractionDisabled{})
	} else {
		cell.remove[ui.InteractionDisabled]()
	}
}

struct CellRingCellItem {
	children &ecs.Children
	checked  ecs.Has[ui.Checked]
	cell     ecs.With[FeathersColorSwatchGridCell]
}

struct CellRingItem {
	ring ecs.With[ColorSwatchGridCellRing]
mut:
	border  ecs.Mut[ui.BorderColor]
	outline ecs.Mut[ui.Outline]
}

// UpdateCellRing syncs each cell's ring to its `ui.Checked` state; reading
// the state every frame avoids detecting the removal of `Checked` (Bevy's
// `update_cell_ring`).
struct UpdateCellRing {
mut:
	q_cells ecs.Query[CellRingCellItem]
	q_rings ecs.Query[CellRingItem]
}

fn (mut s UpdateCellRing) run() ! {
	for it in s.q_cells.iter() {
		mut border := color.color_none
		mut outline := color.color_none
		if it.checked.value {
			border = palette.black
			outline = palette.white
		}
		for child in it.children.entities {
			mut r := s.q_rings.get_mut(child) or { continue }
			want := ui.border_color_all(border)
			if *r.border.get() != want {
				mut dst := r.border.get_mut()
				unsafe {
					*dst = want
				}
			}
			if r.outline.get().color != outline {
				r.outline.get_mut().color = outline
			}
		}
	}
}

// ColorSwatchGridPlugin adds the cell ring system (Bevy's
// `ColorSwatchGridPlugin`).
pub struct ColorSwatchGridPlugin {}

// build adds `UpdateCellRing` to PostUpdate.
pub fn (p ColorSwatchGridPlugin) build(mut a app.App) {
	a.add_systems(app.post_update, ecs.system(UpdateCellRing{}))
}
