module render

import volery.pkg.app
import volery.pkg.image
import volery.pkg.mesh

// GpuMesh is a mesh in GPU buffers (Bevy's `RenderMesh` with its
// allocation). Each mesh has its own vertex and index buffer for now;
// Bevy's slab allocator that packs meshes into shared buffers is deferred
// (benchmark.md): with sokol's immutable buffers a slab must be rebuilt to
// grow, so it only pays off once draw batching needs shared buffers.
pub struct GpuMesh {
pub:
	vertex_buffer GpuBuffer
	index_buffer  ?GpuBuffer
	index_format  mesh.IndexFormat
	vertex_count  int
	index_count   int
	topology      mesh.PrimitiveTopology
	layout        mesh.MeshVertexBufferLayout
	// morph_targets holds the mesh's morph target displacements, if any.
	morph_targets ?GpuMorphTargets
}

// element_count returns how many elements a draw covers: indices when
// indexed, vertices otherwise.
pub fn (m &GpuMesh) element_count() int {
	return if m.index_buffer != none { m.index_count } else { m.vertex_count }
}

// prepare_mesh uploads a mesh.
pub fn prepare_mesh(m &mesh.Mesh, mut _ RenderContext) !GpuMesh {
	data := m.get_vertex_buffer_data()
	vb := create_buffer_with_data(.vertex, data, 'mesh_vertex_buffer')!
	mut ib := ?GpuBuffer(none)
	mut fmt := mesh.IndexFormat.uint32
	mut count := 0
	if idx := m.indices() {
		fmt = idx.format
		count = idx.len()
		ib = create_buffer_with_data(.index, idx.get_bytes(), 'mesh_index_buffer') or {
			vb.destroy()
			return err
		}
	}
	mut morph := ?GpuMorphTargets(none)
	if has_gpu_morph_targets(m) {
		morph = prepare_morph_targets(m) or {
			vb.destroy()
			if b := ib {
				b.destroy()
			}
			return err
		}
	}
	return GpuMesh{
		morph_targets: morph
		vertex_buffer: vb
		index_buffer:  ib
		index_format:  fmt
		vertex_count:  m.count_vertices()
		index_count:   count
		topology:      m.primitive_topology
		layout:        m.get_mesh_vertex_buffer_layout()
	}
}

// GpuImage is an image as a texture with its sampler (Bevy's `GpuImage`).
pub struct GpuImage {
pub:
	texture Texture
	sampler Sampler
	width   int
	height  int
	// Render-attachment replacements borrow their texture from image_targets.
	owns_texture bool = true
	// Default samplers belong to RenderContext, not the image.
	owns_sampler bool
}

// prepare_image uploads an image; images with the default sampler use the
// context's default sampler.
pub fn prepare_image(img &image.Image, mut ctx RenderContext) !GpuImage {
	t := create_texture(TextureDescriptor{
		label:     'image'
		width:     int(img.width)
		height:    int(img.height)
		layers:    if img.dimension == .d3 { int(img.depth) } else { 1 }
		dimension: if img.dimension == .d3 { TextureDimension.d3 } else { TextureDimension.d2 }
		format:    TextureFormat.from_image(img.format)
	}, img.data)!
	s := if img.sampler.is_default {
		ctx.default_sampler() or {
			t.destroy()
			return err
		}
	} else {
		create_sampler(SamplerDescriptor.from_image(img.sampler.descriptor)) or {
			t.destroy()
			return err
		}
	}
	return GpuImage{
		texture:      t
		sampler:      s
		width:        int(img.width)
		height:       int(img.height)
		owns_sampler: !img.sampler.is_default
	}
}

// MeshRenderAssetPlugin prepares meshes (Bevy's
// `RenderAssetPlugin::<RenderMesh>` from `MeshRenderPlugin`).
pub struct MeshRenderAssetPlugin {}

// build adds the render asset plugin for meshes.
pub fn (p MeshRenderAssetPlugin) build(mut a app.App) {
	a.add_plugins(RenderAssetPlugin[mesh.Mesh, GpuMesh]{
		prepare: prepare_mesh
		destroy: destroy_mesh
	})
}

// ImageRenderAssetPlugin prepares images (Bevy's
// `RenderAssetPlugin::<GpuImage>`).
pub struct ImageRenderAssetPlugin {}

// build adds the render asset plugin for images.
pub fn (p ImageRenderAssetPlugin) build(mut a app.App) {
	a.add_plugins(RenderAssetPlugin[image.Image, GpuImage]{
		prepare: prepare_image
		destroy: destroy_image
	})
}

fn destroy_mesh(g &GpuMesh) {
	g.vertex_buffer.destroy()
	if buffer := g.index_buffer {
		buffer.destroy()
	}
	if m := g.morph_targets {
		destroy_storage_view(m.view)
		m.buffer.destroy()
	}
}

fn destroy_image(g &GpuImage) {
	if g.owns_texture {
		g.texture.destroy()
	}
	if g.owns_sampler {
		g.sampler.destroy()
	}
}
