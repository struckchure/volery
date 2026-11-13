module reflect

import volery.math

// Reflection tests (adapted from Bevy's `bevy_reflect` lib.rs, path and
// serde tests).

enum Mode {
	idle
	running
}

struct Inner {
	v f32 = 1.5
}

@[TypePath('my_game::Player')]
struct Player {
	name  string
	speed f32 = 5.0
	pos   math.Vec3
	mode  Mode
	tags  []string
	inner Inner
	opt   ?int
}

fn test_type_paths_and_registry() {
	mut r := TypeRegistry.new()
	reg := r.register[Player]()
	assert reg.info.type_path == 'my_game::Player'
	assert reg.info.short_path == 'Player'
	assert reg.info.kind == .struct_
	assert reg.info.fields.map(it.name) == ['name', 'speed', 'pos', 'mode', 'tags', 'inner', 'opt']
	assert r.get_by_path('Player')?.info.type_path == 'my_game::Player'
	assert r.get_by_path('i32')?.info.name == 'int'
	assert type_path[string]() == 'alloc::string::String'
}

fn test_round_trip_ron() {
	p := Player{
		name: 'joe'
		pos:  math.Vec3{1, 2, 3}
		mode: .running
		tags: ['a', 'b']
		opt:  7
	}
	text := to_value(&p).to_ron()
	assert text == '(
  name: "joe",
  speed: 5.0,
  pos: (1.0, 2.0, 3.0),
  mode: running,
  tags: [
    "a",
    "b",
  ],
  inner: (
    v: 1.5,
  ),
  opt: Some(7),
)'
	back := from_value[Player](parse_ron(text)!)!
	assert partial_eq(&p, &back)
}

fn test_missing_and_unknown_fields() {
	p := from_value[Player](parse_ron('(name: "x")')!)!
	assert p.speed == 5.0
	from_value[Player](parse_ron('(nope: 1)')!) or {
		assert err.msg().starts_with('unknown field `nope`')
		return
	}
	assert false
}

fn test_paths() {
	mut p := Player{}
	set_path(mut p, 'speed', f32(7.5))!
	assert p.speed == 7.5
	set_path(mut p, 'inner.v', f32(2))!
	assert p.inner.v == 2
	assert get_path[Player, f32](&p, 'pos.0')! == 0
	path := parse_path('a.b[2]#1.0')!
	assert path.accesses.len == 5
}

fn test_parse_bevy_meta() {
	src := '(
    meta_format_version: "1.0",
    asset: Load(
        loader: "bevy_image::image_loader::ImageLoader",
        settings: (
            format: FromExtension,
            is_srgb: true,
            sampler: Descriptor (ImageSamplerDescriptor(
                address_mode_u: ClampToEdge,
                lod_min_clamp: 0,
                lod_max_clamp: 32.0,
            )),
            asset_usage: RenderAssetUsages("RENDER_WORLD | MAIN_WORLD"),
        ),
    ),
)'
	v := parse_ron(src)!
	asset := v.field('asset')?
	assert asset.name == 'Load'
	assert asset.field('loader')?.text == 'bevy_image::image_loader::ImageLoader'
	sampler := asset.field('settings')?.field('sampler')?
	assert sampler.name == 'Descriptor'
	assert sampler.items[0].field('lod_min_clamp')?.as_f64()! == 0
}
