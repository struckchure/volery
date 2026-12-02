module quads

import math as stdmath
import volery.pkg.app
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.math
import volery.pkg.sprite
import volery.pkg.text
import volery.pkg.ui

// Clipping tests ported from Bevy 0.20 `bevy_ui_render/src/clipping.rs`, plus
// extraction and batching tests.

fn quad() []ClipVertex {
	return [
		ClipVertex{math.vec2(-1, -1), math.vec2(-1, -1), math.vec2(-1, -1)},
		ClipVertex{math.vec2(1, -1), math.vec2(1, -1), math.vec2(1, -1)},
		ClipVertex{math.vec2(1, 1), math.vec2(1, 1), math.vec2(1, 1)},
		ClipVertex{math.vec2(-1, 1), math.vec2(-1, 1), math.vec2(-1, 1)},
	]
}

fn clip_of(rects []ui.CalculatedClipRect) ?ui.CalculatedClip {
	return ui.CalculatedClip{
		rects: rects
	}
}

fn test_unclipped_quad_returns_all_vertices() {
	assert clip_polygon(none, quad()).len == 4
}

fn test_fully_clipped_returns_empty_vertices_list() {
	assert clip_polygon(ui.CalculatedClip{ fully_clipped: true }, quad()).len == 0
}

fn test_trim_quad_with_axis_aligned_clip() {
	clipped := clip_polygon(clip_of([
		ui.CalculatedClipRect{
			rect: math.rect(0, -0.5, 0.5, 0.5)
		},
	]), quad())
	assert clipped.len == 4
	for v in clipped {
		assert v.pos.x >= 0 && v.pos.x <= 0.5
		assert v.pos.y >= -0.5 && v.pos.y <= 0.5
		// Attributes are interpolated with the position
		assert v.uv == v.pos
	}
}

fn test_nested_clip_rects_compose() {
	rot := math.affine2_from_angle(0.3).inverse()
	vertices := clip_polygon(clip_of([
		ui.CalculatedClipRect{
			rect: math.rect(-0.75, -0.75, 0.75, 0.75)
		},
		ui.CalculatedClipRect{
			rect:                math.rect(-0.25, -1, 0.25, 1)
			world_to_clip_local: rot
		},
	]), quad())
	assert vertices.len > 0
	for v in vertices {
		assert v.pos.x >= -0.75 && v.pos.x <= 0.75
	}
}

fn test_quad_outside_clip_rect_returns_empty_vertices_list() {
	assert clip_polygon(clip_of([
		ui.CalculatedClipRect{
			rect: math.rect(2, 2, 3, 3)
		},
	]), quad()).len == 0
}

fn camera_entity() ecs.Entity {
	return ecs.Entity.from_bits(1)
}

fn test_batches_break_only_on_image_change() {
	mut nodes := []ExtractedUiNode{}
	for i in 0 .. 3 {
		nodes << ExtractedUiNode{
			z_order: f32(i)
			camera:  camera_entity()
			size:    math.vec2(10, 10)
		}
	}
	nodes << ExtractedUiNode{
		z_order:   3
		camera:    camera_entity()
		size:      math.vec2(10, 10)
		image_key: 'a'
	}
	nodes << ExtractedUiNode{
		z_order:   4
		camera:    camera_entity()
		size:      math.vec2(10, 10)
		image_key: 'a'
	}
	nodes << ExtractedUiNode{
		z_order: 5
		camera:  camera_entity()
		size:    math.vec2(10, 10)
	}
	m := build_ui_mesh(nodes)
	assert m.batches.len == 3
	assert m.batches[0].index_count == 18
	assert m.batches[1].image_key == 'a'
	assert m.batches[1].index_count == 12
	assert m.batches[2].image_key == ''
	assert m.vertices.len == 6 * 4 * vertex_floats
	assert m.indices.len == 36
}

fn test_quads_are_sorted_by_z_order_stably() {
	nodes := [
		ExtractedUiNode{
			z_order: 2
			camera:  camera_entity()
			size:    math.vec2(1, 1)
			color:   [f32(2), 0, 0, 0]!
		},
		ExtractedUiNode{
			z_order: 1
			camera:  camera_entity()
			size:    math.vec2(1, 1)
			color:   [f32(1), 0, 0, 0]!
		},
		ExtractedUiNode{
			z_order: 1
			camera:  camera_entity()
			size:    math.vec2(1, 1)
			color:   [f32(1.5), 0, 0, 0]!
		},
	]
	m := build_ui_mesh(nodes)
	// The colour's red channel is float 8 of each vertex
	assert m.vertices[8] == 1
	assert m.vertices[4 * vertex_floats + 8] == 1.5
	assert m.vertices[8 * vertex_floats + 8] == 2
}

fn test_clipped_and_rotated_quad_vertices() {
	n := ExtractedUiNode{
		camera:    camera_entity()
		size:      math.vec2(20, 20)
		transform: math.affine2_from_angle(f32(stdmath.pi / 4))
		clip:      ui.CalculatedClip{
			rects: [
				ui.CalculatedClipRect{
					rect: math.rect(-100, -100, 100, 0)
				},
			]
		}
	}
	m := build_ui_mesh([n])
	assert m.batches.len == 1
	for i := 0; i < m.vertices.len; i += vertex_floats {
		assert m.vertices[i + 1] <= 0.0001
	}
	// Half of a diamond: a triangle (the side corners lie on the clip edge, so the
	// clipper may emit them twice, as Bevy's does)
	n_vertices := m.vertices.len / vertex_floats
	assert n_vertices >= 3
	assert m.indices.len == (n_vertices - 2) * 3
	fully := ExtractedUiNode{
		camera: camera_entity()
		size:   math.vec2(20, 20)
		clip:   ui.CalculatedClip{
			fully_clipped: true
		}
	}
	assert build_ui_mesh([fully]).batches.len == 0
}

fn ui_test_app() &app.App {
	mut a := app.App.new()
	a.add_plugins(ui.UiPlugin{})
	a.add_plugins(UiExtractPlugin{})
	a.add_systems(app.post_update, ecs.system(camera.VisibilityPropagate{}).in_set(ecs.set(camera.VisibilitySystems.visibility_propagate)))
	mut w := a.world_mut()
	w.spawn(camera.Camera{
		computed: camera.ComputedCameraValues{
			target_info: camera.RenderTargetInfo{
				physical_size: math.UVec2{200, 100}
				scale_factor:  1
			}
		}
	})
	return a
}

fn test_extraction_produces_background_border_and_outline_in_stack_order() ! {
	mut a := ui_test_app()
	mut w := a.world_mut()
	parent := w.spawn(ui.Node{
		width:  ui.px(100)
		height: ui.px(50)
		border: ui.ui_rect_all(ui.px(2))
	})
	w.insert(parent, ui.BackgroundColor{color.color_white})!
	w.insert(parent, ui.border_color_all(color.color_black))!
	w.insert(parent, ui.Outline{
		width: ui.px(3)
		color: color.color_white
	})!
	child := w.spawn(ui.Node{
		width:  ui.px(10)
		height: ui.px(10)
	})
	w.insert(child, ui.BackgroundColor{color.color_black})!
	w.insert(child, ecs.ChildOf{parent})!
	a.update()
	nodes := w.resource_ptr[ExtractedUiNodes]().nodes
	// parent: background, border, outline; child: background
	assert nodes.len == 4
	assert nodes[0].z_order == 0 && nodes[0].flags == 0
	assert nodes[0].border == [f32(2), 2, 2, 2]!
	assert nodes[1].flags == flag_border_any
	assert nodes[2].flags == flag_border_any && nodes[2].size == math.vec2(106, 56)
	assert nodes[3].z_order == 1
	m := w.resource_ptr[ExtractedUiNodes]()
	mesh := build_ui_mesh(m.nodes)
	assert mesh.batches.len == 1
	assert mesh.indices.len == 4 * 6
}

fn test_extraction_of_shadow_gradient_and_sliced_image() ! {
	mut a := ui_test_app()
	mut w := a.world_mut()
	e := w.spawn(ui.Node{
		width:  ui.px(60)
		height: ui.px(40)
	})
	w.insert(e, ui.box_shadow(color.color_black, ui.px(5), ui.px(5), ui.px(0), ui.px(4)))!
	w.insert(e, ui.BackgroundGradient{[
		ui.Gradient(ui.LinearGradient{
			stops: [ui.color_stop(color.color_white, ui.val_auto),
				ui.color_stop(color.color_black, ui.percent(50)),
				ui.color_stop(color.color_white, ui.val_auto)]
		}),
	]})!
	a.update()
	nodes := w.resource_ptr[ExtractedUiNodes]().nodes
	shadows := nodes.filter(it.flags & flag_shadow != 0)
	assert shadows.len == 1
	assert shadows[0].z_order < 0
	assert shadows[0].params[2] == 4
	grads := nodes.filter(it.flags & flag_gradient_linear != 0)
	assert grads.len == 2
	assert grads[0].range == [f32(0), 0.5]!
	assert grads[1].range == [f32(0.5), 1]!
	assert grads[0].flags & flag_gradient_first != 0
	assert grads[1].flags & flag_gradient_last != 0
}

fn test_debug_overlay_outlines_every_node() ! {
	mut a := ui_test_app()
	mut w := a.world_mut()
	w.spawn(ui.Node{
		width:  ui.px(10)
		height: ui.px(10)
	})
	w.spawn(ui.Node{
		width:  ui.px(20)
		height: ui.px(10)
	})
	mut d := w.resource_mut[UiDebugOptions]()
	d.get_mut().enabled = true
	a.update()
	nodes := w.resource_ptr[ExtractedUiNodes]().nodes
	assert nodes.len == 2
	for n in nodes {
		assert n.flags == flag_border_any
	}
}

fn test_extraction_of_sliced_and_tiled_images() ! {
	mut a := ui_test_app()
	mut w := a.world_mut()
	sliced := w.spawn(ui.Node{
		width:  ui.px(60)
		height: ui.px(40)
	})
	w.insert(sliced, ui.ImageNode{
		rect:       math.rect(0, 0, 30, 30)
		image_mode: ui.NodeImageMode{
			kind:   .sliced
			slicer: sprite.TextureSlicer{
				border: sprite.BorderRect{10, 10, 10, 10}
			}
		}
	})!
	tiled := w.spawn(ui.Node{
		width:  ui.px(25)
		height: ui.px(10)
	})
	w.insert(tiled, ui.ImageNode{
		rect:       math.rect(0, 0, 10, 10)
		image_mode: ui.NodeImageMode{
			kind:   .tiled
			tile_x: true
		}
	})!
	a.update()
	nodes := w.resource_ptr[ExtractedUiNodes]().nodes.filter(it.flags & flag_textured != 0)
	assert nodes.len == 9 + 3
	widths := nodes[9..].map(it.size.x)
	assert widths == [f32(10), 10, 5]
	mesh := build_ui_mesh(w.resource_ptr[ExtractedUiNodes]().nodes)
	// One image: one batch
	assert mesh.batches.len == 1
}

fn test_text_extracts_glyph_shadow_and_underline_quads() ! {
	mut a := app.App.new()
	a.add_plugins(text.TextPlugin{})
	a.add_plugins(ui.UiPlugin{})
	a.add_plugins(UiExtractPlugin{})
	a.add_systems(app.post_update, ecs.system(camera.VisibilityPropagate{}).in_set(ecs.set(camera.VisibilitySystems.visibility_propagate)))
	mut w := a.world_mut()
	w.spawn(camera.Camera{
		computed: camera.ComputedCameraValues{
			target_info: camera.RenderTargetInfo{
				physical_size: math.UVec2{200, 100}
				scale_factor:  1
			}
		}
	})
	e := w.spawn(ui.Text{'Hi'})
	w.insert(e, ui.Node{
		padding: ui.ui_rect_all(ui.px(5))
	})!
	w.insert(e, ui.TextShadow{})!
	w.insert(e, text.Underline{})!
	w.insert(e, text.TextColor{color.srgb(1, 0, 0)})!
	a.update()
	a.update()
	nodes := w.get_resource[ExtractedUiNodes]() or { return error('no nodes') }.nodes
	glyphs := nodes.filter(it.flags == flag_textured && it.z_order == z_text)
	shadows := nodes.filter(it.flags == flag_textured && it.z_order == z_text_shadow)
	lines := nodes.filter(it.flags == 0 && it.z_order == z_text_decoration)
	assert glyphs.len == 2
	assert shadows.len == 2
	assert lines.len == 1
	assert glyphs[0].color[0] > 0.9 && glyphs[0].color[1] < 0.01
	// Glyphs start inside the padding
	assert glyphs[0].transform.translation.x - glyphs[0].size.x / 2 >= 5
	assert shadows[0].transform.translation.x > glyphs[0].transform.translation.x
}

// A node without `ui.Node` (a scrollbar thumb, whose computed node the
// scrollbar sets) is extracted with its background and border radius, above
// its parent.
fn test_extraction_of_a_node_without_node() ! {
	mut a := ui_test_app()
	mut w := a.world_mut()
	parent := w.spawn(ui.Node{
		width:  ui.px(100)
		height: ui.px(50)
	})
	thumb := w.spawn(ui.ComputedNode{
		size:          math.vec2(6, 20)
		border_radius: ui.ResolvedBorderRadius{
			top_left:     math.vec2(3, 3)
			top_right:    math.vec2(3, 3)
			bottom_left:  math.vec2(3, 3)
			bottom_right: math.vec2(3, 3)
		}
	})
	w.insert(thumb, ui.ComputedStackIndex{})!
	w.insert(thumb, ui.UiGlobalTransform{})!
	w.insert(thumb, camera.Visibility.inherited)!
	w.insert(thumb, ui.BackgroundColor{color.color_white})!
	w.insert(thumb, ecs.ChildOf{parent})!
	a.update()
	nodes := w.resource_ptr[ExtractedUiNodes]().nodes
	assert nodes.len == 1
	assert nodes[0].z_order == 1
	assert nodes[0].size == math.vec2(6, 20)
	assert nodes[0].radius_x == [f32(3), 3, 3, 3]!
}
