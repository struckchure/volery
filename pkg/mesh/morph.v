module mesh

import volery.pkg.asset
import volery.pkg.ecs
import volery.pkg.math

// max_morph_texture_width is Bevy's `MAX_TEXTURE_WIDTH` for morph targets.
pub const max_morph_texture_width = 2048
// max_morph_weights is Bevy's `MAX_MORPH_WEIGHTS`.
pub const max_morph_weights = 256

// MorphWeights are the weights of an entity's morph targets, written by
// animation (Bevy's `MorphWeights`). Child mesh entities read them through
// `MeshMorphWeights`. `first_mesh` names a mesh whose target names apply.
pub struct MorphWeights {
pub mut:
	weights    []f32
	first_mesh ?asset.Handle[Mesh]
}

// MorphWeights.new checks the count (Bevy's `MorphBuildError::TooManyTargets`).
pub fn MorphWeights.new(weights []f32, first_mesh ?asset.Handle[Mesh]) !MorphWeights {
	if weights.len > max_morph_weights {
		return error('Bevy only supports up to ${max_morph_weights} morph targets (individual poses), tried to create a model with ${weights.len} morph targets')
	}
	return MorphWeights{weights, first_mesh}
}

// MeshMorphWeights gives a mesh entity its morph weights: its own values,
// or a reference to the entity holding `MorphWeights` (Bevy 0.20's enum
// `Value { weights } | Reference(Entity)`; `reference` set means the
// latter).
pub struct MeshMorphWeights {
pub mut:
	weights   []f32
	reference ?ecs.Entity
}

// MorphAttributes is one vertex's displacement in one morph target
// (Bevy's `MorphAttributes`, 48 bytes with padding).
pub struct MorphAttributes {
pub mut:
	position math.Vec3
	pad_a    f32
	normal   math.Vec3
	pad_b    f32
	tangent  math.Vec3
	pad_c    f32
}

// morph_component_count is Bevy's `MorphAttributes::COMPONENT_COUNT`.
pub const morph_component_count = 9

// morph_attributes builds the displacement of one vertex.
pub fn morph_attributes(position math.Vec3, normal math.Vec3, tangent math.Vec3) MorphAttributes {
	return MorphAttributes{
		position: position
		normal:   normal
		tangent:  tangent
	}
}
