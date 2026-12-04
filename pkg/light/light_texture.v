module light

import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.image

// PointLightTexture masks a point light with a packed cubemap image (Bevy's
// `PointLightTexture`, `pbr_light_textures`). Only the R channel is read.
// Add it to an entity with a PointLight.
pub struct PointLightTexture {
pub mut:
	image          asset.Handle[image.Image]
	cubemap_layout camera.CubemapLayout
}

// SpotLightTexture masks a spot light with an image projected along the
// cone (Bevy's `SpotLightTexture`). Only the R channel is read; the image's
// border should be black so no light leaks past it.
pub struct SpotLightTexture {
pub mut:
	image asset.Handle[image.Image]
}

// DirectionalLightTexture masks a directional light with an image projected
// along the light, one world unit per image at the light's scale (Bevy's
// `DirectionalLightTexture`). tiled repeats it; otherwise one tile centred
// at the light's translation lights and the rest is dark.
pub struct DirectionalLightTexture {
pub mut:
	image asset.Handle[image.Image]
	tiled bool
}
