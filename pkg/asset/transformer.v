module asset

// Transformers (Bevy's `transformer.rs`): change a loaded asset into
// another before it is saved, in the processor's `LoadTransformAndSave`.

// TransformedAsset is an asset going through a transformer, with the
// labelled sub-assets its loader produced (Bevy's `TransformedAsset`).
pub struct TransformedAsset[A] {
pub mut:
	value   A
	labeled map[string]voidptr
}

// TransformedAsset.new wraps `value`.
pub fn TransformedAsset.new[A](value A) TransformedAsset[A] {
	return TransformedAsset[A]{
		value: value
	}
}

// replace_asset returns the transformed asset with `value` in place of
// this one's, keeping the labelled sub-assets (Bevy's `replace_asset`).
pub fn (t TransformedAsset[A]) replace_asset[B](value B) TransformedAsset[B] {
	return TransformedAsset[B]{
		value:   value
		labeled: t.labeled
	}
}

// AssetTransformer is implemented by transformers from `A` to `B` with
// settings `S`:
//
//	fn (t &MyTransformer) transform(asset TransformedAsset[A], settings &S) !TransformedAsset[B]
//
// (Bevy's trait; read at compile time like loaders and savers.)

// IdentityAssetTransformer passes an `A` through unchanged (Bevy's
// `IdentityAssetTransformer<A>`), for processors that only load and save.
pub struct IdentityAssetTransformer[A] {}

// IdentitySettings are the identity transformer's (empty) settings.
pub struct IdentitySettings {}

pub fn (t &IdentityAssetTransformer[A]) transform(asset TransformedAsset[A], _ &IdentitySettings) !TransformedAsset[A] {
	return asset
}
