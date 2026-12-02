module feathers

import volery.pkg.app
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.feathers.palette
import volery.pkg.feathers.tokens
import volery.pkg.input
import volery.pkg.input_focus
import volery.pkg.math
import volery.pkg.picking
import volery.pkg.ui
import volery.pkg.ui_widgets
import volery.pkg.window

// Colour swatch grid tests (Bevy's Feathers has none).

fn swatch_grid_app() &app.App {
	mut a := app.App.new()
	a.add_plugins(input.InputPlugin{})
	a.add_plugins(input_focus.InputFocusPlugin{})
	a.add_plugins(input_focus.InputDispatchPlugin{})
	a.add_plugins(ui_widgets.UiWidgetsPlugins{})
	a.add_plugins(FeathersCorePlugin{})
	a.insert_resource(UiTheme{create_dark_theme()})
	a.init_resource[SwatchGridChanges]()
	mut w := a.world_mut()
	win := w.spawn(window.Window{})
	w.insert(win, window.PrimaryWindow{}) or { panic(err) }
	a.update()
	return a
}

struct SwatchGridChanges {
mut:
	colors []color.Color
}

struct RecordSwatchGridChange {
mut:
	ev      ecs.On[ui_widgets.ValueChange[color.Color]]
	changes ecs.ResMut[SwatchGridChanges]
}

fn (mut o RecordSwatchGridChange) run() ! {
	o.changes.get_mut().colors << o.ev.event().value
}

const grid_red = color.srgb(1, 0, 0)
const grid_green = color.srgb(0, 1, 0)
const grid_blue = color.srgb(0, 0, 1)

fn spawn_swatch_grid(mut a app.App, size math.UVec2) ecs.Entity {
	mut c := a.world_mut().commands()
	g := color_swatch_grid(mut c, size: size, opaque_color_percentage: 50)
		.observe(ecs.observer(RecordSwatchGridChange{}))
		.id()
	a.world_mut().flush_commands()
	return g
}

fn update_swatch_grid(mut a app.App, grid ecs.Entity, colors []color.Color, selected ?color.Color) {
	mut c := a.world_mut().commands()
	color_swatch_grid_update(mut c, grid, colors, selected)
	a.world_mut().flush_commands()
}

// cell_content returns the cell's content child (not its ring).
fn cell_content(w &ecs.World, cell ecs.Entity) ecs.Entity {
	return swatch_grid_content_child(w, cell) or { panic('no content') }
}

fn cell_color(w &ecs.World, cell ecs.Entity) ?color.Color {
	v := w.get[ColorSwatchValue](cell_content(w, cell))?
	return v.color
}

fn cell_ring(w &ecs.World, cell ecs.Entity) ecs.Entity {
	for child in w.children(cell) {
		if w.get[ColorSwatchGridCellRing](child) != none {
			return child
		}
	}
	panic('no ring')
}

fn is_checked(w &ecs.World, e ecs.Entity) bool {
	return w.get[ui.Checked](e) != none
}

fn is_disabled(w &ecs.World, e ecs.Entity) bool {
	return w.get[ui.InteractionDisabled](e) != none
}

fn test_swatch_grid_spawns_radio_group() {
	mut a := swatch_grid_app()
	g := spawn_swatch_grid(mut a, math.uvec2(4, 2))
	w := a.world()
	cfg := w.get[FeathersColorSwatchGrid](g)?
	assert cfg.size == math.uvec2(4, 2)
	assert cfg.opaque_color_percentage == 50
	assert w.get[ui_widgets.RadioGroup](g) != none
	assert w.get[input_focus.TabIndex](g) != none
	assert w.get[FocusIndicator](g) != none
	n := w.get[ui.Node](g)?
	assert n.display == .grid
	assert n.column_gap == ui.px(2) && n.row_gap == ui.px(2)
	assert n.grid_template_columns == [ui.repeated(4, [ui.grid_flex(1)])]
	assert n.grid_template_rows == [ui.repeated(2, [ui.grid_px(20)])]
	assert n.align_items == .stretch
	assert w.children(g).len == 0, 'cells come from ColorSwatchGridUpdate'
}

// `ColorSwatchGridUpdate` fills the cells: swatches for the colours, empty
// disabled placeholders after them, the selected colour checked.
fn test_swatch_grid_update_fills_cells() {
	mut a := swatch_grid_app()
	g := spawn_swatch_grid(mut a, math.uvec2(2, 2))
	update_swatch_grid(mut a, g, [grid_red, grid_green, grid_blue], grid_green)
	w := a.world()
	cells := w.children(g)
	assert cells.len == 4
	for cell in cells {
		assert w.get[FeathersColorSwatchGridCell](cell) != none
		assert w.get[ui_widgets.RadioButton](cell) != none
		assert w.children(cell).len == 2, 'the ring and the contents'
		ring := cell_ring(w, cell)
		assert w.get[ui.ZIndex](ring)?.z == 1
		assert w.get[picking.Pickable](ring)? == picking.pickable_ignore
	}
	assert cell_color(w, cells[0])? == grid_red
	assert cell_color(w, cells[1])? == grid_green
	assert cell_color(w, cells[2])? == grid_blue
	// Swatches fill their cell, with the grid's opaque part.
	sw := cell_content(w, cells[0])
	assert w.get[FeathersColorSwatch](sw) != none
	sn := w.get[ui.Node](sw)?
	assert sn.height == ui.percent(100) && sn.min_width == ui.px(0) && sn.flex_grow == 1
	assert sn.border_radius == RoundedCorners.all.to_border_radius(2)
	assert w.children(sw).len == 2
	// The fourth cell is an empty placeholder, disabled.
	empty := cell_content(w, cells[3])
	assert w.get[FeathersColorSwatchEmptyCell](empty) != none
	assert w.get[ThemeBorderColor](empty)?.token == tokens.button_bg
	assert w.get[ui.Node](empty)?.flex_grow == 1
	assert is_disabled(w, cells[3])
	cur := w.get[picking.EntityCursor](cells[3])?
	assert cur.eq_cursor_icon(window.CursorIcon(window.SystemCursorIcon.not_allowed))
	assert !is_disabled(w, cells[0])
	// Only the selected colour is checked.
	assert !is_checked(w, cells[0])
	assert is_checked(w, cells[1])
	assert !is_checked(w, cells[2])
	assert !is_checked(w, cells[3])
}

// The ring of the checked cell is drawn (Bevy's `update_cell_ring`).
fn test_swatch_grid_ring_follows_checked() {
	mut a := swatch_grid_app()
	g := spawn_swatch_grid(mut a, math.uvec2(2, 1))
	update_swatch_grid(mut a, g, [grid_red, grid_green], grid_red)
	a.update()
	cells := a.world().children(g)
	mut ring0 := cell_ring(a.world(), cells[0])
	ring1 := cell_ring(a.world(), cells[1])
	assert a.world().get[ui.BorderColor](ring0)? == ui.border_color_all(palette.black)
	assert a.world().get[ui.Outline](ring0)?.color == palette.white
	assert a.world().get[ui.BorderColor](ring1)? == ui.border_color_all(color.color_none)
	assert a.world().get[ui.Outline](ring1)?.color == color.color_none
	// Moving the selection moves the ring.
	update_swatch_grid(mut a, g, [grid_red, grid_green], grid_green)
	a.update()
	assert a.world().get[ui.BorderColor](ring0)? == ui.border_color_all(color.color_none)
	assert a.world().get[ui.BorderColor](ring1)? == ui.border_color_all(palette.black)
}

// Updating again patches cells in place: the cells, and swatches that stay
// swatches, are the same entities.
fn test_swatch_grid_update_patches_cells() {
	mut a := swatch_grid_app()
	g := spawn_swatch_grid(mut a, math.uvec2(2, 2))
	update_swatch_grid(mut a, g, [grid_red, grid_green, grid_blue], grid_green)
	cells := a.world().children(g)
	first := cell_content(a.world(), cells[0])
	update_swatch_grid(mut a, g, [grid_blue, grid_red], grid_red)
	w := a.world()
	assert w.children(g) == cells
	assert cell_content(w, cells[0]) == first, 'patched in place'
	assert cell_color(w, cells[0])? == grid_blue
	assert cell_color(w, cells[1])? == grid_red
	assert is_checked(w, cells[1])
	assert !is_checked(w, cells[0])
	// The third cell lost its colour: it is now an empty, disabled cell.
	assert w.get[FeathersColorSwatchEmptyCell](cell_content(w, cells[2])) != none
	assert w.children(cells[2]).len == 2
	assert is_disabled(w, cells[2])
	// An empty cell given a colour becomes a swatch again, enabled.
	update_swatch_grid(mut a, g, [grid_blue, grid_red, grid_green, grid_green], none)
	w2 := a.world()
	assert cell_color(w2, cells[3])? == grid_green
	assert !is_disabled(w2, cells[3])
	assert !is_checked(w2, cells[1])
	// A smaller grid despawns the excess cells.
	a.world_mut().insert(g, FeathersColorSwatchGrid{
		size: math.uvec2(1, 1)
	}) or { panic(err) }
	update_swatch_grid(mut a, g, [grid_blue], grid_blue)
	w3 := a.world()
	assert w3.children(g) == [cells[0]]
	assert !w3.contains(cells[3])
	assert is_checked(w3, cells[0])
}

// Selecting a cell (the radio group's `ValueChange[ecs.Entity]`) emits the
// cell's colour as `ValueChange[color.Color]` on the grid (Bevy's
// `swatch_grid_on_value_change`); empty cells can't be clicked.
fn test_swatch_grid_selection_emits_color() {
	mut a := swatch_grid_app()
	g := spawn_swatch_grid(mut a, math.uvec2(2, 2))
	update_swatch_grid(mut a, g, [grid_red, grid_green, grid_blue], none)
	mut w := a.world_mut()
	cells := w.children(g)
	w.trigger(ui_widgets.ValueChange[ecs.Entity]{
		entity:   g
		value:    cells[2]
		is_final: true
	})
	assert a.world().resource[SwatchGridChanges]().colors == [grid_blue]
	// A click on a cell goes through the radio group.
	w.trigger(picking.PointerClick{
		entity: cells[1]
	})
	assert a.world().resource[SwatchGridChanges]().colors == [grid_blue, grid_green]
	w.trigger(picking.PointerClick{
		entity: cells[3]
	})
	assert a.world().resource[SwatchGridChanges]().colors.len == 2
}
