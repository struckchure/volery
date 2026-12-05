module remote

import net
import os
import time
import x.json2
import volery.pkg.app
import volery.pkg.ecs

@[volery.reflect.TypePath: 'test::Speed']
struct Speed {
	v int
}

@[volery.reflect.TypePath: 'test::Tag']
struct Tag {}

@[volery.reflect.TypePath: 'test::Boom']
struct Boom {
	power int
}

fn watch_app() &app.App {
	mut a := app.App.new()
	a.add_plugins(RemotePlugin{})
	mut w := a.world_mut()
	w.register_reflect[Speed]()
	w.register_reflect[Tag]()
	register_event[Boom](mut a)
	return a
}

fn open_watch(mut a app.App, method string, params string) chan BrpReply {
	reply := chan BrpReply{cap: 8}
	p := decode(params) or { panic(err) }
	a.world().resource[BrpMailbox]().ch <- BrpMessage{method, p, reply}
	return reply
}

fn next(ch chan BrpReply) ?string {
	mut r := BrpReply{}
	if ch.try_pop(mut r) != .success {
		return none
	}
	return if r.ok { encode(r.result) } else { 'error ${r.error.code}: ${r.error.message}' }
}

fn test_get_components_watch() {
	mut a := watch_app()
	mut w := a.world_mut()
	e := w.spawn(Speed{1})
	ch := open_watch(mut a, 'world.get_components+watch', '{"entity":${e.to_bits()},"components":["test::Speed","test::Tag","no::Such"]}')
	a.update()
	// The first run reports the current values.
	assert next(ch)? == '{"components":{"test::Speed":{"v":1}},"removed":[],"errors":{"test::Tag":{"code":-23402,"message":"Unknown component: `test::Tag`"},"no::Such":{"code":-23402,"message":"Unknown component type: `no::Such`"}}}'
	a.update()
	assert next(ch) == none
	w.insert(e, Speed{2}) or { panic(err) }
	a.update()
	assert next(ch)?.starts_with('{"components":{"test::Speed":{"v":2}},"removed":[]')
	w.remove[Speed](e) or { panic(err) }
	a.update()
	assert next(ch)?.starts_with('{"components":{},"removed":["test::Speed"]')
	a.update()
	assert next(ch) == none
}

fn test_list_components_watch() {
	mut a := watch_app()
	mut w := a.world_mut()
	e := w.spawn(Speed{1})
	ch := open_watch(mut a, 'world.list_components+watch', '{"entity":${e.to_bits()}}')
	a.update()
	assert next(ch)? == '{"added":["test::Speed"],"removed":[]}'
	a.update()
	assert next(ch) == none
	w.insert(e, Tag{}) or { panic(err) }
	w.remove[Speed](e) or { panic(err) }
	a.update()
	assert next(ch)? == '{"added":["test::Tag"],"removed":["test::Speed"]}'
}

fn test_observe_watch() {
	mut a := watch_app()
	ch := open_watch(mut a, 'world.observe+watch', '{"event":"test::Boom"}')
	a.update() // adds the observer
	assert next(ch) == none
	mut w := a.world_mut()
	w.trigger(Boom{3})
	w.trigger(Boom{4})
	a.update()
	assert next(ch)? == '[{"power":3},{"power":4}]'
	a.update()
	assert next(ch) == none
	bad := open_watch(mut a, 'world.observe+watch', '{"event":"no::Such"}')
	a.update()
	assert next(bad)? == 'error -23501: Unknown event type: `no::Such`'
}

fn test_watch_over_sse() {
	port := 20000 + (os.getpid() + 7) % 20000
	mut a := watch_app()
	a.add_plugins(RemoteHttpPlugin{
		port: port
	})
	a.update()
	mut w := a.world_mut()
	e := w.spawn(Speed{5})
	done := chan string{cap: 1}
	spawn fn [port, e, done] () {
		mut c := net.dial_tcp('127.0.0.1:${port}') or {
			done <- err.msg()
			return
		}
		c.set_read_timeout(5 * time.second)
		body := '{"jsonrpc":"2.0","method":"world.get_components+watch","id":"w","params":{"entity":${e.to_bits()},"components":["test::Speed"],"strict":true}}'
		c.write_string('POST / HTTP/1.1\r\nContent-Length: ${body.len}\r\n\r\n${body}') or {}
		mut got := []u8{}
		mut buf := []u8{len: 4096}
		for !got.bytestr().contains('\n\n\r\n') {
			n := c.read(mut buf) or { break }
			if n <= 0 {
				break
			}
			got << buf[..n]
		}
		c.close() or {}
		done <- got.bytestr()
	}()
	mut text := ''
	for _ in 0 .. 500 {
		a.update()
		if done.try_pop(mut text) == .success {
			break
		}
		time.sleep(5 * time.millisecond)
	}
	// Let the server notice the closed client, then stop.
	for _ in 0 .. 20 {
		a.update()
		time.sleep(5 * time.millisecond)
	}
	a.shutdown()
	assert text.starts_with('HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\nTransfer-Encoding: chunked'), text
	assert text.contains('data: {"jsonrpc":"2.0","id":"w","result":{"components":{"test::Speed":{"v":5}},"removed":[]}}\n\n')
	_ = json2.null
	_ = ecs.Entity{}
}
