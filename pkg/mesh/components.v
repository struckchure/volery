module mesh

import volery.pkg.app
import volery.pkg.asset
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.transform

fn image_default_usage() image.RenderAssetUsages {
	return image.RenderAssetUsages{}
}

// Mesh2d draws a mesh in 2D (Bevy's `Mesh2d`); it requires a `Transform`.
pub struct Mesh2d {
pub:
	handle asset.Handle[Mesh]
}

// required returns the components `Mesh2d` requires.
pub fn (m Mesh2d) required() []ecs.Required {
	return [ecs.require(transform.Transform{})]
}

// Mesh3d draws a mesh in 3D (Bevy's `Mesh3d`); it requires a `Transform`.
// `volery.camera` adds the visibility components.
pub struct Mesh3d {
pub:
	handle asset.Handle[Mesh]
}

// required returns the components `Mesh3d` requires.
pub fn (m Mesh3d) required() []ecs.Required {
	return [ecs.require(transform.Transform{})]
}

// MeshTag is a user index for a mesh instance, which shaders read with
// `get_tag` (Bevy's `MeshTag`), e.g. to look up external per-instance data.
pub struct MeshTag {
pub:
	value u32
}

// MeshPlugin registers the `Mesh` asset and the layout interner (Bevy's
// `MeshPlugin`).
pub struct MeshPlugin {}

// build registers the asset and resource.
pub fn (p MeshPlugin) build(mut a app.App) {
	asset.init_asset[Mesh](mut a)
	asset.init_asset[SkinnedMeshInverseBindposes](mut a)
	a.init_resource[MeshVertexBufferLayouts]()
}
