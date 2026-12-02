// scroll (Bevy's `examples/ui/scroll_and_overflow/scroll.rs`): horizontally,
// vertically, bidirectionally and nested scrolling lists, and a grid with sticky
// header rows and columns (`IgnoreScroll`). The mouse wheel scrolls the hovered
// list (Ctrl swaps the axes); the scroll goes to the innermost hovered node that
// can still scroll in that direction (Bevy's propagating `Scroll` event).
// Clicking an item of the horizontal list removes it.
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.color.palettes.css
import volery.pkg.dev_tools.ci_testing
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.input
import volery.pkg.picking
import volery.pkg.math
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.text
import volery.pkg.ui
import volery.pkg.ui_render
import volery.pkg.window

const line_height = f32(21)
const font_size = text.FontSize.px(20)

fn main() {
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{})
		.add_plugins(input.InputPlugin{})
	a.add_plugins(asset.AssetPlugin{})
		.add_plugins(image.ImagePlugin{})
		.add_plugins(camera.CameraPlugin{})
		.add_plugins(render.RenderPlugin{})
	a.add_plugins(text.TextPlugin{})
		.add_plugins(ui.UiPlugin{})
		.add_plugins(picking.DefaultPickingPlugins{})
		.add_plugins(ui_render.UiRenderPlugin{})
	a.add_plugins(sdl.SdlPlugin{})
		.add_plugins(ci_testing.CiTestingPlugin{})
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(SendScroll{}))
		.run()
}

// HorizontalItem is an item of the horizontal list (clicking removes it).
struct HorizontalItem {}

struct Setup {
mut:
	commands ecs.Commands
	server   ecs.Res[asset.AssetServer]
	font     asset.Handle[text.Font]
}

fn (mut s Setup) run() ! {
	s.commands.spawn(camera.Camera2d{}).insert(ui.IsDefaultUiCamera{})
	s.font = s.server.get().load[text.Font]('fonts/FiraSans-Bold.ttf')
	root := s.commands.spawn(ui.Node{
		width:           ui.percent(100)
		height:          ui.percent(100)
		justify_content: .space_between
		flex_direction:  .column
	}).id()
	top := s.commands.spawn(ui.Node{
		width:          ui.percent(100)
		flex_direction: .column
	})
		.insert(ecs.ChildOf{root})
		.id()
	s.heading(top, 'Horizontally Scrolling list (Ctrl + MouseWheel)')
	hlist := s.commands.spawn(ui.Node{
		width:          ui.percent(80)
		margin:         ui.ui_rect_all(ui.px(10))
		flex_direction: .row
		overflow:       ui.Overflow{.scroll, .visible}
	})
		.insert(ui.BackgroundColor{color.srgb(0.10, 0.10, 0.10)})
		.insert(ecs.ChildOf{top})
		.id()
	for i in 0 .. 100 {
		s.item('Item ${i}', hlist)
			.insert(ui.Node{
				min_width:     ui.px(200)
				align_content: .center
			})
			.insert(picking.Hovered{})
			.insert(HorizontalItem{})
			.observe(ecs.observer(RemoveOnPress{}))
	}
	lists := s.commands.spawn(ui.Node{
		width:           ui.percent(100)
		height:          ui.percent(100)
		flex_direction:  .row
		justify_content: .space_between
	})
		.insert(ecs.ChildOf{root})
		.id()
	s.vertical(lists)
	s.bidirectional(lists)
	s.sticky(lists)
	s.nested(lists)
}

fn (mut s Setup) item(caption string, parent ecs.Entity) ecs.EntityCommands {
	return s.commands.spawn(ui.Text{caption})
		.insert(text.TextFont{
			font: text.font(s.font)
		})
		.insert(ecs.ChildOf{parent})
}

fn (mut s Setup) heading(parent ecs.Entity, caption string) {
	s.commands.spawn(ui.Text{caption})
		.insert(text.TextFont{
			font:      text.font(s.font)
			font_size: font_size
		})
		.insert(ecs.ChildOf{parent})
}

fn (mut s Setup) column(parent ecs.Entity, caption string) ecs.Entity {
	col := s.commands.spawn(ui.Node{
		flex_direction:  .column
		justify_content: .center
		align_items:     .center
		width:           ui.px(200)
	})
		.insert(ecs.ChildOf{parent})
		.id()
	s.heading(col, caption)
	return col
}

fn (mut s Setup) vertical(parent ecs.Entity) {
	col := s.column(parent, 'Vertically Scrolling List')
	list := s.commands.spawn(ui.Node{
		flex_direction:  .column
		align_self:      .stretch
		height:          ui.percent(50)
		overflow:        ui.overflow_scroll_y()
		scrollbar_width: 20
	})
		.insert(ui.BackgroundColor{color.srgb(0.10, 0.10, 0.10)})
		.insert(ecs.ChildOf{col})
		.id()
	for i in 0 .. 25 {
		row := s.commands.spawn(ui.Node{
			min_height: ui.px(line_height)
			max_height: ui.px(line_height)
		})
			.insert(ecs.ChildOf{list})
			.id()
		s.item('Item ${i}', row)
	}
}

fn (mut s Setup) bidirectional(parent ecs.Entity) {
	col := s.column(parent, 'Bidirectionally Scrolling List')
	list := s.commands.spawn(ui.Node{
		flex_direction: .column
		align_self:     .stretch
		height:         ui.percent(50)
		overflow:       ui.Overflow{.scroll, .scroll}
	})
		.insert(ui.BackgroundColor{color.srgb(0.10, 0.10, 0.10)})
		.insert(ecs.ChildOf{col})
		.id()
	for oi in 0 .. 25 {
		row := s.commands.spawn(ui.Node{
			flex_direction: .row
		})
			.insert(ecs.ChildOf{list})
			.id()
		for i in 0 .. 10 {
			s.item('Item ${oi * 10 + i}', row)
		}
	}
}

fn (mut s Setup) sticky(parent ecs.Entity) {
	col := s.column(parent, 'Bidirectionally Scrolling List With Sticky Nodes')
	grid := s.commands.spawn(ui.Node{
		display:               .grid
		align_self:            .stretch
		height:                ui.percent(50)
		overflow:              ui.Overflow{.scroll, .scroll}
		grid_template_columns: [ui.repeated(30, [ui.grid_auto()])]
	})
		.insert(ecs.ChildOf{col})
		.id()
	for y in 0 .. 30 {
		for x in 0 .. 30 {
			z, bg := match true {
				x == 0 && y == 0 { 2, color.Color(css.red) }
				x == 0 || y == 0 { 1, color.Color(css.blue) }
				else { 0, color.Color(css.black) }
			}
			s.item('|${y},${x}|', grid)
				.insert(text.TextLayout.no_wrap())
				.insert(ui.IgnoreScroll{x == 0, y == 0})
				.insert(ui.ZIndex{z})
				.insert(ui.BackgroundColor{bg})
		}
	}
}

fn (mut s Setup) nested(parent ecs.Entity) {
	col := s.column(parent, 'Nested Scrolling Lists')
	outer := s.commands.spawn(ui.Node{
		column_gap:     ui.px(20)
		flex_direction: .row
		align_self:     .stretch
		height:         ui.percent(50)
		overflow:       ui.Overflow{.scroll, .scroll}
	})
		.insert(ui.BackgroundColor{color.srgb(0.10, 0.10, 0.10)})
		.insert(ecs.ChildOf{col})
		.id()
	for oi in 0 .. 5 {
		inner := s.commands.spawn(ui.Node{
			flex_direction: .column
			align_self:     .stretch
			height:         ui.percent(200.0 / 5.0 * f32(oi + 1))
			overflow:       ui.overflow_scroll_y()
		})
			.insert(ui.BackgroundColor{color.srgb(0.05, 0.05, 0.05)})
			.insert(ecs.ChildOf{outer})
			.id()
		for i in 0 .. 20 {
			s.item('Item ${oi * 20 + i}', inner)
		}
	}
}

// SendScroll applies the mouse wheel to the entities picking hovers, innermost
// first (Bevy's `send_scroll_events` and `on_scroll_handler`).
struct SendScroll {
mut:
	world ecs.WorldAccess
}

fn (mut s SendScroll) run() ! {
	mut w := s.world.get_mut()
	acc := w.get_resource[input.AccumulatedMouseScroll]() or { return }
	if acc.delta == math.Vec2{} {
		return
	}
	mut delta := math.Vec2{-acc.delta.x, -acc.delta.y}
	if acc.unit == .line {
		delta = math.Vec2{delta.x * line_height, delta.y * line_height}
	}
	if keys := w.get_resource[input.ButtonInput[input.KeyCode]]() {
		if keys.any_pressed([input.KeyCode.control_left, .control_right]) {
			delta = math.Vec2{delta.y, delta.x}
		}
	}
	hover := w.get_resource[picking.HoverMap]() or { return }
	mut starts := []ecs.Entity{}
	for _, ph in hover.map {
		starts << ph.entities()
	}
	for start in starts {
		scroll_from(mut w, start, delta)
	}
}

// scroll_from scrolls `start` and its ancestors until the delta is used up (the
// propagation of Bevy's `Scroll` event).
fn scroll_from(mut w ecs.World, start ecs.Entity, d math.Vec2) {
	mut delta := d
	mut cur := start
	for {
		if node := w.get[ui.Node](cur) {
			if computed := w.get[ui.ComputedNode](cur) {
				inv := computed.inverse_scale_factor
				max_x := (computed.content_size.x - computed.size.x) * inv
				max_y := (computed.content_size.y - computed.size.y) * inv
				mut sp := w.get_mut[ui.ScrollPosition](cur) or { break }
				mut pos := sp.get_mut()
				if node.overflow.x == .scroll && delta.x != 0 {
					at_end := if delta.x > 0 { pos.offset.x >= max_x } else { pos.offset.x <= 0 }
					if !at_end {
						pos.offset.x += delta.x
						delta.x = 0
					}
				}
				if node.overflow.y == .scroll && delta.y != 0 {
					at_end := if delta.y > 0 { pos.offset.y >= max_y } else { pos.offset.y <= 0 }
					if !at_end {
						pos.offset.y += delta.y
						delta.y = 0
					}
				}
			}
		}
		if delta == math.Vec2{} {
			break
		}
		cur = w.parent(cur) or { break }
	}
}

// RemoveOnPress despawns an item when it is pressed with the primary button
// (Bevy's `.observe(|press: On<PointerPress>, …|)`).
struct RemoveOnPress {
mut:
	ev       ecs.On[picking.PointerPress]
	commands ecs.Commands
}

fn (mut o RemoveOnPress) run() ! {
	if o.ev.event().button == .primary {
		o.commands.entity(o.ev.entity()).despawn()
	}
}
