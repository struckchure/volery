module mesh

import volery.pkg.asset
import volery.pkg.ecs
import volery.pkg.math

// max_joints is the most joints one skin may have (Bevy's `MAX_JOINTS`).
pub const max_joints = 256

// SkinnedMeshInverseBindposes are a skin's inverse bind matrices, one per
// joint (Bevy's asset).
pub struct SkinnedMeshInverseBindposes {
pub:
	bindposes []math.Mat4
}

// SkinnedMesh deforms an entity's mesh by its joints (Bevy's component):
// joint `i` moves vertices by `joint.global * inverse_bindposes[i]`.
pub struct SkinnedMesh {
pub:
	inverse_bindposes asset.Handle[SkinnedMeshInverseBindposes]
	joints            []ecs.Entity
}

// joint_matrices returns the skin's matrices for the joints' world
// matrices (Bevy's `extract_skins`: `joint.affine() * inverse_bindpose`);
// at most `max_joints`, missing bindposes count as identity.
pub fn joint_matrices(joint_world []math.Mat4, bindposes []math.Mat4) []math.Mat4 {
	n := if joint_world.len < max_joints { joint_world.len } else { max_joints }
	mut out := []math.Mat4{cap: n}
	for i in 0 .. n {
		ib := if i < bindposes.len { bindposes[i] } else { math.mat4_identity }
		out << joint_world[i].mul_mat4(ib)
	}
	return out
}
