module light

import volery.pkg.asset
import volery.pkg.image

// ClusteredDecal projects images onto the surfaces within its bounds (Bevy's
// `bevy_light::ClusteredDecal`). The bounds are the unit cube (1×1×1)
// centred on the origin, transformed by the entity's transform; the images
// project along -Z (`Transform.looking_at` helps aim them).
//
// Each decal may project a base colour image, a normal map, a
// metallic-roughness map and an emissive image; all are optional. `tag` is
// an application value the renderer does not use, readable from custom
// shaders through the decal iterator (`pbr::decal::clustered`).
//
// The images become layers of one array per view (Volery's D16 in place of
// Bevy's binding array): they are resampled to the largest one's size, so
// give a view's decals images of one size. Clustered decals need more image
// units than macOS GL 4.1 has and are off there, as Bevy's are on WebGL 2.
// Give the entity a `transform.Transform` (Bevy requires one).
pub struct ClusteredDecal {
pub mut:
	// base_color_texture is blended over the surface's base colour by its
	// alpha.
	base_color_texture ?asset.Handle[image.Image]
	// normal_map_texture is combined with the surface's normal (Bevy's
	// Whiteout blending). Three channels, OpenGL convention (green up).
	normal_map_texture ?asset.Handle[image.Image]
	// metallic_roughness_texture holds metallic in blue and roughness in
	// green (glTF's), blended by the base colour's alpha.
	metallic_roughness_texture ?asset.Handle[image.Image]
	// emissive_texture adds light, by its alpha.
	emissive_texture ?asset.Handle[image.Image]
	// tag is an application-specific value for custom shaders.
	tag u32
}
