// tilemap_chunk: a 64x64 tile chunk whose tiles change at random every 0.1 s,
// with two red "players" drawn over it, one sliding along the bottom row
// (Bevy's 2d/tilemap_chunk). Volery's `TilemapChunk` is a sparse grid of
// tiles with source rectangles in one image, drawn as batched sprites; Bevy's
// is one mesh over an array texture, so this is the same scene on a
// different draw path. The tileset is Bevy's own `textures/array_texture.png`
// (four stacked 64x64 tiles), read here as one image with four source
// rectangles. V's `rand` replaces ChaCha8, so the random layout differs, and
// changed tiles take one of the four tiles (Bevy also draws index 4, which
// its tileset does not have).
// Bounded run: two captures 1.5 s apart must each show every tile the chunk
// held at that moment, the chunk must have changed in between, and both
// players must be where the systems put them.
import os
import rand
import time
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.color.palettes.tailwind
import volery.pkg.dev_tools.ci_testing
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.input
import volery.pkg.log as vlog
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.shape
import volery.pkg.sprite_render
import volery.pkg.time as vtime
import volery.pkg.transform
import volery.pkg.window

const log = vlog.target('tilemap_chunk')

const chunk_size = 64 // tiles on each side

const tile_display_size = f32(8)

const tile_source_size = f32(64) // one tile in the tileset image

const tileset_tiles = 4

const window_width = 1280

const window_height = 720

const captures = ['build/tilemap_chunk-a.png', 'build/tilemap_chunk-b.png']

const capture_frames = [40, 130]

// UpdateTimer paces the random tile changes.
struct UpdateTimer {
mut:
	timer vtime.Timer
}

// SeededRng is seeded so the example does the same thing on every run.
struct SeededRng {
mut:
	rng &rand.PRNG = unsafe { nil }
}

// LoggedTile is the tileset index last logged for the watched tile.
struct LoggedTile {
mut:
	index int = -1
}

// MovePlayer marks the player that slides along the bottom row.
struct MovePlayer {}

struct Probe {
mut:
	tiles   [][]int // at each capture: every cell's tileset index, -1 if empty
	players []f32   // at each capture: the moving player's x
}

fn main() {
	os.mkdir_all('build') or { panic(err) }
	for path in captures {
		os.rm(path) or {}
	}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:        'tilemap_chunk'
				resolution:   window.WindowResolution.new(window_width, window_height)
				present_mode: if os.getenv('VOLERY_PROBE_NO_VSYNC') == '1' {
					.immediate
				} else {
					.auto_vsync
				}
			}
		})
		.add_plugins(input.InputPlugin{})
	a.add_plugins(asset.AssetPlugin{})
		.add_plugins(image.ImagePlugin{})
		.add_plugins(mesh.MeshPlugin{})
		.add_plugins(camera.CameraPlugin{})
		.add_plugins(render.RenderPlugin{})
		.add_plugins(ci_testing.CiTestingPlugin{})
	a.add_plugins(sprite_render.SpriteRenderPlugin{})
		.add_plugins(sprite_render.TilemapChunkPlugin{})
		.add_plugins(sprite_render.ColorMaterialPlugin{})
		.add_plugins(sdl.SdlPlugin{})
		.insert_resource(Probe{})
		.insert_resource(LoggedTile{})
		.insert_resource(SeededRng{ rng: rand.new_default(seed_: [u32(42), 0]) })
	if !sdl.interactive() {
		// One frame is 1/60 s whatever the display does, so the run is exact.
		a.insert_resource(vtime.TimeUpdateStrategy(vtime.ManualDuration{time.second / 60}))
	}
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.chain([ecs.system(UpdateTilemap{}),
			ecs.system(MovePlayerSystem{}), ecs.system(LogTile{}), ecs.system(Capture{})]))
	if a.run().is_error() {
		eprintln('tilemap_chunk exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check(a.world().resource[Probe]()) or {
		eprintln('tilemap_chunk: ${err}')
		exit(1)
	}
	println('TILEMAP_CHUNK_PASS: both captures show every tile of the changing chunk and both players')
}

// tile is the tile that shows tileset entry `index`.
fn tile(index int) sprite_render.Tile {
	top := f32(index) * tile_source_size
	return sprite_render.Tile{
		source: math.rect(0, top, tile_source_size, top + tile_source_size)
	}
}

// tile_index is the tileset entry a tile shows.
fn tile_index(t sprite_render.Tile) int {
	return int(t.source.min.y / tile_source_size)
}

// tile_center is the world position of a tile's centre; the chunk is centred
// on the origin (Bevy's `TilemapChunk::calculate_tile_transform`).
fn tile_center(x int, y int) math.Vec3 {
	half := tile_display_size * chunk_size / 2
	return math.Vec3{f32(x) * tile_display_size + tile_display_size / 2 - half, f32(y) * tile_display_size + tile_display_size / 2 - half, 0}
}

struct Setup {
mut:
	commands  ecs.Commands
	server    ecs.Res[asset.AssetServer]
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[sprite_render.ColorMaterial]]
	rng       ecs.ResMut[SeededRng]
}

fn (mut s Setup) run() ! {
	mut rng := s.rng.get_mut().rng
	// Nearest filtering for the tileset. Bevy sets it for every image with
	// `ImagePlugin::default_nearest()`; Volery's `ImagePlugin.default_sampler`
	// is not read by the renderer yet, so the load asks for it.
	tileset := s.server.get().load_with_settings[image.Image, image.ImageLoaderSettings]('textures/array_texture.png',
		fn (mut settings image.ImageLoaderSettings) {
			settings.sampler = image.ImageSampler{
				is_default: false
			}
		})
	mut chunk := sprite_render.TilemapChunk.new(tileset, chunk_size, chunk_size, math.Vec2{tile_display_size, tile_display_size})!
	// One cell in five starts empty.
	for y in 0 .. chunk_size {
		for x in 0 .. chunk_size {
			i := rng.intn(tileset_tiles + 1)!
			if i > 0 {
				chunk.set(x, y, tile(i - 1))!
			}
		}
	}
	// The chunk's own origin is its bottom-left corner.
	half := tile_display_size * chunk_size / 2
	s.commands.spawn(chunk)
		.insert(transform.from_xyz(-half, -half, 0))
		.insert(UpdateTimer{ timer: vtime.timer_from_seconds(0.1, .repeating) })
	s.commands.spawn(camera.Camera2d{}).insert(render.Tonemapping.none)

	// The fake players: 8x8 red squares one step in front of the tiles.
	square := s.meshes.get_mut().add(mesh.rectangle(shape.rectangle(8, 8)))
	red := s.materials.get_mut().add(sprite_render.ColorMaterial.from_color(color.Color(tailwind.red_400)))
	mut moving := tile_center(0, 0)
	moving.z = 1
	s.commands.spawn(mesh.Mesh2d{square})
		.insert(sprite_render.MeshMaterial2d{red})
		.insert(transform.Transform{ translation: moving })
		.insert(MovePlayer{})
	// A second player to show a position other than the corner.
	mut fixed := tile_center(5, 6)
	fixed.z = 1
	s.commands.spawn(mesh.Mesh2d{square})
		.insert(sprite_render.MeshMaterial2d{red})
		.insert(transform.Transform{ translation: fixed })
}

struct ChunkItem {
mut:
	chunk &sprite_render.TilemapChunk
	timer &UpdateTimer
}

struct UpdateTilemap {
mut:
	t   ecs.Res[vtime.Time[vtime.Empty]]
	q   ecs.Query[ChunkItem]
	rng ecs.ResMut[SeededRng]
}

// run gives 50 random cells a random tile every time the timer fires.
fn (mut s UpdateTilemap) run() ! {
	mut rng := s.rng.get_mut().rng
	for mut item in s.q.iter_mut() {
		item.timer.timer.tick(s.t.get().delta())
		if item.timer.timer.just_finished() {
			for _ in 0 .. 50 {
				cell := rng.intn(chunk_size * chunk_size)!
				item.chunk.set(cell % chunk_size, cell / chunk_size, tile(rng.intn(tileset_tiles)!))!
			}
		}
	}
}

struct PlayerItem {
mut:
	pose &transform.Transform
	_    ecs.With[MovePlayer]
}

struct MovePlayerSystem {
mut:
	t ecs.Res[vtime.Time[vtime.Empty]]
	q ecs.Query[PlayerItem]
}

// run slides the player between the two ends of the bottom row.
fn (mut s MovePlayerSystem) run() ! {
	t := (math.sin(s.t.get().elapsed_secs()) + 1) / 2
	origin := tile_center(0, 0).x
	destination := tile_center(chunk_size - 1, 0).x
	for mut p in s.q.iter_mut() {
		p.pose.translation.x = origin + (destination - origin) * t
	}
}

struct ChunkRead {
	chunk &sprite_render.TilemapChunk
}

struct LogTile {
mut:
	q      ecs.Query[ChunkRead]
	logged ecs.ResMut[LoggedTile]
}

// run logs the tile at (3, 4) whenever it changes.
fn (mut s LogTile) run() ! {
	for item in s.q.iter() {
		t := item.chunk.tile(3, 4) or { continue }
		index := tile_index(t)
		if index != s.logged.get().index {
			log.info('tile_data changed: tile (3, 4) shows tileset index ${index}')
			s.logged.get_mut().index = index
		}
	}
}

struct Capture {
mut:
	commands ecs.Commands
	frames   ecs.Res[app.FrameCount]
	chunks   ecs.Query[ChunkRead]
	players  ecs.Query[PlayerItem]
	probe    ecs.ResMut[Probe]
	exit     ecs.MessageWriter[app.AppExit]
}

fn (mut s Capture) run() ! {
	if sdl.interactive() {
		return
	}
	n := int(s.frames.get().count)
	i := capture_frames.index(n)
	if i >= 0 {
		mut p := s.probe.get_mut()
		for item in s.chunks.iter() {
			mut cells := []int{cap: chunk_size * chunk_size}
			for y in 0 .. chunk_size {
				for x in 0 .. chunk_size {
					if t := item.chunk.tile(x, y) {
						cells << tile_index(t)
					} else {
						cells << -1
					}
				}
			}
			p.tiles << cells
		}
		for player in s.players.iter_mut() {
			p.players << player.pose.translation.x
		}
		s.commands.spawn(render.Screenshot{ path: captures[i] })
	}
	if n >= capture_frames.last() + 6 {
		s.exit.write(app.AppExit.success())
	}
}

// world_pixel is the captured pixel at a world position.
fn world_pixel(img &image.Image, x f32, y f32) [4]u8 {
	px := (x + f32(window_width) / 2) / f32(window_width) * f32(img.width)
	py := (f32(window_height) / 2 - y) / f32(window_height) * f32(img.height)
	return img.pixel_rgba8(u32(px), u32(py))
}

// classify names what a pixel shows: a tileset index (0 red, 1 green, 2 blue,
// 3 yellow), -1 for the background, -2 for a tile's white line.
fn classify(p [4]u8) int {
	r, g, b := int(p[0]), int(p[1]), int(p[2])
	if r > 190 && g > 190 && b > 190 {
		return -2
	}
	if r < 90 && g < 90 && b < 90 {
		return -1
	}
	if b > r + 30 && b > g + 30 {
		return 2
	}
	if g > r + 30 && g > b + 30 {
		return 1
	}
	if r > g + 60 && r > b + 30 {
		return 0
	}
	return 3
}

// shown is what most of nine points inside a tile show.
fn shown(img &image.Image, x int, y int) int {
	c := tile_center(x, y)
	mut votes := map[int]int{}
	for dy in [f32(-2), 0, 2] {
		for dx in [f32(-2), 0, 2] {
			kind := classify(world_pixel(img, c.x + dx, c.y + dy))
			if kind != -2 {
				votes[kind]++
			}
		}
	}
	mut best := -2
	mut most := 0
	for kind, count in votes {
		if count > most {
			best = kind
			most = count
		}
	}
	return best
}

fn check(p &Probe) ! {
	if p.tiles.len != captures.len || p.players.len != captures.len {
		return error('${p.tiles.len} chunk states and ${p.players.len} player positions, want ${captures.len} of each')
	}
	for i, path in captures {
		img := image.decode(os.read_bytes(path)!, .png, false)!
		// The players cover their own cells: the moving one somewhere on row 0.
		mut drawn := 0
		for y in 1 .. chunk_size {
			for x in 0 .. chunk_size {
				if x == 5 && y == 6 {
					continue
				}
				want := p.tiles[i][y * chunk_size + x]
				got := shown(&img, x, y)
				if got != want {
					return error('${path}: tile (${x}, ${y}) shows ${got}, the chunk holds ${want}')
				}
				if want >= 0 {
					drawn++
				}
			}
		}
		if drawn < chunk_size * chunk_size / 2 {
			return error('${path}: only ${drawn} tiles drawn')
		}
		for at in [math.Vec3{p.players[i], tile_center(0, 0).y, 0}, tile_center(5, 6)] {
			px := world_pixel(&img, at.x, at.y)
			if px[0] < 236 || px[1] < 101 || px[1] > 125 || px[2] < 101 || px[2] > 125 {
				return error('${path}: pixel at the player (${at.x}, ${at.y}) is ${px}, want red_400 (248, 113, 113)')
			}
		}
	}
	mut changed := 0
	for k in 0 .. p.tiles[0].len {
		if p.tiles[0][k] != p.tiles[1][k] {
			changed++
		}
	}
	if changed < 100 {
		return error('only ${changed} tiles changed between the captures')
	}
	if math.abs(p.players[0] - p.players[1]) < 50 {
		return error('the player did not move between the captures (${p.players})')
	}
}
