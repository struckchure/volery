module asset

import crypto.blake3
import volery.pkg.reflect

// Bevy's `examples/asset/processing/assets/a.cool.ron.meta`.
const process_meta = '(
    meta_format_version: "1.0",
    asset: Process(
        processor: "LoadTransformAndSave<CoolTextLoader, CoolTextTransformer, CoolTextSaver>",
        settings: ( loader_settings: (), transformer_settings: ( appended: "X" ), saver_settings: () ),
    ),
)'

fn test_parse_actions() {
	m := AssetMeta.parse(process_meta)!
	assert m.action == .process
	assert m.processor == 'LoadTransformAndSave<CoolTextLoader, CoolTextTransformer, CoolTextSaver>'
	assert (m.settings.field('transformer_settings')?.field('appended')?).text == 'X'
	assert m.processed_info == none
	ig := AssetMeta.parse('(meta_format_version: "1.0", asset: Ignore)')!
	assert ig.action == .ignore
	AssetMeta.parse('(meta_format_version: "1.0", asset: Frob)') or {
		assert err.msg().contains('unknown variant `Frob`')
		return
	}
	assert false
}

fn test_serialize_round_trip() {
	m := AssetMeta.load('image::ImageLoader', reflect.struct_value('', [
		reflect.Field{'is_srgb', reflect.boolean(true)},
	]))
	text := m.serialize()
	assert text == '(\n    meta_format_version: "1.0",\n    asset: Load(\n        loader: "image::ImageLoader",\n        settings: (\n            is_srgb: true,\n        ),\n    ),\n)'
	back := AssetMeta.parse(text)!
	assert back.action == .load && back.loader == 'image::ImageLoader'
	mut withinfo := back
	withinfo.processed_info = ProcessedInfo{
		hash:                 get_asset_hash('m'.bytes(), 'a'.bytes())
		full_hash:            get_full_asset_hash(get_asset_hash('m'.bytes(), 'a'.bytes()),
			[])
		process_dependencies: [ProcessDependencyInfo{
			full_hash: get_asset_hash([]u8{}, []u8{})
			path:      'dep.txt'
		}]
	}
	again := AssetMeta.parse(withinfo.serialize())!
	pi := again.processed_info?
	assert pi.hash == withinfo.processed_info?.hash
	assert pi.process_dependencies[0].path == 'dep.txt'
}

// Bevy hashes the meta bytes, then the asset bytes; the full hash adds the
// dependencies' full hashes.
fn test_hashes_follow_bevy() {
	h := get_asset_hash('meta'.bytes(), 'asset'.bytes())
	want := blake3.sum256('metaasset'.bytes())
	assert h[..] == want
	mut cat := h[..].clone()
	cat << want
	// `[h]` miscompiles on the pinned V (see get_full_asset_hash).
	mut deps := []AssetHash{}
	deps << h
	assert get_full_asset_hash(h, deps)[..] == blake3.sum256(cat)
}
