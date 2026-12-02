module asset

// Keep handles hidden behind interface payloads visible to automatic tracking.
// This is an id, not a separately retained lease.
pub struct ExplicitDependency {
pub:
	id UntypedAssetId
}

// asset_dependency marks `ExplicitDependency` as AssetDependency; it is never called.
pub fn (_ ExplicitDependency) asset_dependency() {}

// dependency_id returns the explicit untyped id for automatic asset dependency tracking.
pub fn (dependency ExplicitDependency) dependency_id() UntypedAssetId {
	return dependency.id
}
