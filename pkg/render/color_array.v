module render

import volery.internal.sokol_gfx as sg

// ColorArray is a sampleable 2D-array colour texture with an attachment view
// for each layer of each mip, so that passes can draw into any one of them
// (Bevy writes array layers and mips through per-layer texture views; sokol
// makes an attachment view per slice and mip). It owns the texture.
pub struct ColorArray {
pub:
	texture Texture
	// views holds the attachment of layer `l` at mip `m` at m * layers + l.
	views []sg.View
}

// create_color_array allocates a `layers`-deep, `mips`-level array of
// `format` with an attachment view per layer and mip.
pub fn create_color_array(label string, width int, height int, layers int, mips int, format TextureFormat) !ColorArray {
	if width <= 0 || height <= 0 || layers <= 0 || mips <= 0 || format.is_depth() {
		return error('render: color array `${label}` needs positive dimensions and a colour format')
	}
	texture := create_texture(TextureDescriptor{
		label:      label
		width:      width
		height:     height
		layers:     layers
		mip_levels: mips
		format:     format
		dimension:  .d2_array
		usage:      TextureUsages{
			texture_binding:   true
			render_attachment: true
		}
	}, [])!
	mut views := []sg.View{cap: layers * mips}
	for mip in 0 .. mips {
		for layer in 0 .. layers {
			view := sg.make_view(&sg.ViewDesc{
				color_attachment: C.sg_image_view_desc{
					image:     texture.image
					mip_level: mip
					slice:     layer
				}
			})
			if sg.query_view_state(view) != .valid {
				sg.destroy_view(view)
				for previous in views {
					sg.destroy_view(previous)
				}
				texture.destroy()
				return error('render: color array `${label}` attachment allocation failed')
			}
			views << view
		}
	}
	return ColorArray{texture, views}
}

// destroy releases the attachments and the texture; call while the device
// is alive.
pub fn (a &ColorArray) destroy() {
	for view in a.views {
		sg.destroy_view(view)
	}
	a.texture.destroy()
}

// begin_layer opens a pass over layer `layer` of mip `mip`, its contents
// undefined until drawn (outside any active pass, e.g. a BeforeViewHook);
// the caller ends it.
pub fn (a &ColorArray) begin_layer(layer int, mip int) !TrackedRenderPass {
	d := a.texture.descriptor
	if layer < 0 || layer >= d.layers || mip < 0 || mip >= d.mip_levels {
		return error('render: color array layer ${layer} mip ${mip} outside ${d.layers} layers, ${d.mip_levels} mips')
	}
	mut descriptor := sg.Pass{}
	descriptor.attachments.colors[0] = a.views[mip * d.layers + layer]
	descriptor.action.colors[0].load_action = .dontcare
	descriptor.action.colors[0].store_action = .store
	w := mip_extent(d.width, mip)
	h := mip_extent(d.height, mip)
	mut pass := TrackedRenderPass.begin(&descriptor)
	pass.set_viewport(0, 0, w, h)
	pass.set_scissor_rect(0, 0, w, h)
	return pass
}

// mip_extent is a dimension at mip `mip` (at least 1).
pub fn mip_extent(size int, mip int) int {
	e := size >> mip
	return if e < 1 { 1 } else { e }
}
