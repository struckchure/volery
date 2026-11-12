// An attribute schema declared in one module and used from another.
module ecs

@[attribute]
pub struct Bundle {}

pub fn is_bundle[T]() bool {
	$for a in T.attributes {
		$if a is Bundle {
			return true
		}
	}
	return false
}
