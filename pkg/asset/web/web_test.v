module web

import net
import os
import time
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.reflect

// A local HTTP server: `/hello.txt` and `/hello.txt.meta`, a 500 at
// `/broken.txt`, 404 for the rest.
fn serve(mut l net.TcpListener) {
	for {
		mut c := l.accept() or { return }
		c.set_read_timeout(2 * time.second)
		mut buf := []u8{len: 4096}
		n := c.read(mut buf) or { 0 }
		line := buf[..n].bytestr().all_before('\r\n')
		path := line.split(' ')[1] or { '/' }
		status, body := match path {
			'/hello.txt' { '200 OK', 'hello from the web' }
			'/hello.txt.meta' {
				'200 OK', asset.AssetMeta.load(reflect.type_path[WTextLoader](),
					reflect.to_value(&WTextSettings{'!'})).serialize()
			}
			'/broken.txt' { '500 Internal Server Error', 'oops' }
			else { '404 Not Found', 'not found' }
		}
		c.write_string('HTTP/1.1 ${status}\r\nContent-Length: ${body.len}\r\nConnection: close\r\n\r\n${body}') or {}
		c.close() or {}
	}
}

fn start_server() !(&net.TcpListener, string) {
	mut l := net.listen_tcp(.ip, '127.0.0.1:0')!
	port := l.addr()!.port()!
	spawn serve(mut l)
	return l, '127.0.0.1:${port}'
}

struct WText {
	text string
}

struct WTextSettings {
pub mut:
	suffix string
}

struct WTextLoader {}

fn (l &WTextLoader) extensions() []string {
	return ['txt']
}

fn (l &WTextLoader) load(bytes []u8, s &WTextSettings, mut _ asset.LoadContext) !WText {
	return WText{bytes.bytestr() + s.suffix}
}

fn test_reader() {
	mut l, host := start_server()!
	defer {
		l.close() or {}
	}
	r := WebAssetReader{.http}
	assert r.read('${host}/hello.txt')!.bytestr() == 'hello from the web'
	assert r.read_meta('${host}/hello.txt')!.bytestr().contains('WTextLoader')
	r.read('${host}/missing.txt') or {
		assert err.msg() == 'Path not found: http://${host}/missing.txt'
	}
	r.read('${host}/broken.txt') or {
		assert err.msg() == 'Encountered HTTP status 500 when loading asset'
		return
	}
	assert false, 'a 500 must fail'
}

fn test_load_over_http() {
	mut l, host := start_server()!
	defer {
		l.close() or {}
	}
	mut a := app.App.new()
	a.add_plugins(app.TaskPoolPlugin{})
	register(mut a, .http)
	a.add_plugins(asset.AssetPlugin{})
	asset.init_asset[WText](mut a)
	asset.register_loader[WTextLoader, WText, WTextSettings](mut a, WTextLoader{})
	server := a.world().resource[asset.AssetServer]()
	h := server.load[WText]('http://${host}/hello.txt')
	server.pin(h.id)!
	for _ in 0 .. 1000 {
		a.update()
		if server.load_state('http://${host}/hello.txt') in [.loaded, .failed] {
			break
		}
		time.sleep(2 * time.millisecond)
	}
	// The `.meta` next to it on the server applies its settings.
	assert a.world().resource[asset.Assets[WText]]().get_handle(h)?.text == 'hello from the web!'
	a.shutdown()
}

fn test_cache() {
	dir := os.join_path(os.temp_dir(), 'volery_web_cache_${os.getpid()}')
	defer {
		os.rmdir_all(dir) or {}
	}
	url := 'https://example.com/a.png'
	assert try_load_from_cache(dir, url) == none
	save_to_cache(dir, url, [u8(1), 2, 3])!
	assert try_load_from_cache(dir, url)? == [u8(1), 2, 3]
	assert try_load_from_cache(dir, 'https://example.com/b.png') == none
	assert url_to_hash(url) == url_to_hash(url) && url_to_hash(url).len == 16
}
