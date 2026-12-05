module remote

import net
import os
import time
import x.json2
import volery.pkg.app
import volery.pkg.math
import volery.pkg.reflect

fn test_json_float_matches_serde_json() {
	assert json_float(1.0) == '1.0'
	assert json_float(0.1) == '0.1'
	assert json_float(-2.5) == '-2.5'
	assert json_float(1e21) == '1e21'
	assert json_float(1e-7) == '1e-7'
	assert json_float(1.5e300) == '1.5e300'
	assert json_float(123456789012.0) == '123456789012.0'
	assert json_float(0.00001) == '0.00001'
	assert json_float(0) == '0.0'
	// f32 values are widened to f64 before printing (Bevy's lib.rs docs).
	assert json_float(f64(f32(-0.030063398))) == '-0.03006339818239212'
	assert json_float(f64(f32(0.1))) == '0.10000000149011612'
}

enum Mode {
	idle
	running
}

struct Sample {
	name     string
	position math.Vec3
	mode     Mode
	hp       ?int
	tags     []string
	big      u64
}

struct Marker {}

fn test_value_to_json_shapes() {
	s := Sample{
		name:     'a'
		position: math.vec3(1, 0.1, -2)
		mode:     .running
		hp:       none
		tags:     ['x']
		big:      18446744073709551615
	}
	text := encode(value_to_json(reflect.to_value(&s)))
	assert text == '{"name":"a","position":[1.0,0.10000000149011612,-2.0],"mode":"running","hp":null,"tags":["x"],"big":18446744073709551615}'
	assert encode(value_to_json(reflect.to_value(&Marker{}))) == 'null'
	with_hp := Sample{
		hp: 7
	}
	assert encode(value_to_json(reflect.to_value(&with_hp))).contains('"hp":7')
}

fn test_json_to_value_round_trip() {
	j := decode('{"name":"b","position":[3,4.5,6],"mode":"idle","hp":3,"tags":[],"big":5}')!
	s := reflect.from_value[Sample](json_to_value(j))!
	assert s.name == 'b'
	assert s.position == math.vec3(3, 4.5, 6)
	assert s.mode == .idle
	assert s.hp? == 3
	assert s.big == 5
	m := reflect.from_value[Marker](json_to_value(json2.Any(json2.null)))!
	_ = m
	// An object with one capitalised key is an enum variant.
	v := json_to_value(decode('{"Circle":{"radius":2}}')!)
	assert v.kind == .struct_ && v.name == 'Circle'
}

fn test_parse_request() {
	ok := parse_request(decode('{"jsonrpc":"2.0","method":"rpc.discover","id":1}')!)!
	assert ok.method == 'rpc.discover'
	assert ok.params == none
	for bad, msg in {
		'{"method":"x"}':                 'missing field `jsonrpc`'
		'{"jsonrpc":"2.0"}':              'missing field `method`'
		'{"jsonrpc":"1.0","method":"x"}': 'invalid value'
		'[1]':                            'invalid type'
	} {
		parse_request(decode(bad)!) or {
			assert (err as BrpError).code == invalid_request
			assert err.msg().contains(msg), '${bad}: ${err.msg()}'
			continue
		}
		assert false, bad
	}
	r := encode(response_json(json2.Any(i64(4)), BrpReply.err(BrpError{
		code:    method_not_found
		message: 'Method `x` not found'
	})))
	assert r == '{"jsonrpc":"2.0","id":4,"error":{"code":-32601,"message":"Method `x` not found"}}'
}

fn remote_app() &app.App {
	mut a := app.App.new()
	a.add_plugins(RemotePlugin{})
	return a
}

fn ask(mut a app.App, method string, params ?json2.Any) BrpReply {
	reply := chan BrpReply{cap: 1}
	a.world().resource[BrpMailbox]().ch <- BrpMessage{method, params, reply}
	a.update()
	mut r := BrpReply{}
	assert reply.try_pop(mut r) == .success
	return r
}

fn test_discover_and_unknown_method() {
	mut a := remote_app()
	r := ask(mut a, 'rpc.discover', none)
	assert r.ok
	text := encode(r.result)
	assert text.starts_with('{"openrpc":"1.3.2","info":{"title":"Volery Remote Protocol"')
	assert text.contains('{"name":"rpc.discover","params":[]}')
	assert text.ends_with('"servers":null}')
	bad := ask(mut a, 'no.such', none)
	assert !bad.ok && bad.error.code == method_not_found
	assert bad.error.message == 'Method `no.such` not found'
}

fn http_post(port int, body string) !string {
	mut c := net.dial_tcp('127.0.0.1:${port}')!
	defer {
		c.close() or {}
	}
	c.set_read_timeout(5 * time.second)
	c.write_string('POST / HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\nContent-Type: application/json\r\nContent-Length: ${body.len}\r\n\r\n${body}')!
	mut out := []u8{}
	mut buf := []u8{len: 4096}
	for {
		n := c.read(mut buf) or { break }
		if n <= 0 {
			break
		}
		out << buf[..n]
	}
	return out.bytestr()
}

fn test_http_round_trip() {
	port := 20000 + os.getpid() % 20000
	mut a := app.App.new()
	a.add_plugins(RemotePlugin{})
	a.add_plugins(RemoteHttpPlugin{
		port: port
	}.with_header('Access-Control-Allow-Origin', '*'))
	a.update() // Startup: the server starts
	done := chan string{cap: 1}
	spawn fn [port, done] () {
		single := http_post(port, '{"jsonrpc":"2.0","method":"rpc.discover","id":7}') or {
			err.msg()
		}
		batch := http_post(port, '[{"jsonrpc":"2.0","method":"rpc.discover","id":1},{"jsonrpc":"2.0","method":"x+watch","id":2}]') or {
			err.msg()
		}
		invalid := http_post(port, 'not json') or { err.msg() }
		done <- '${single}\n---\n${batch}\n---\n${invalid}'
	}()
	mut result := ''
	for _ in 0 .. 500 {
		a.update()
		if done.try_pop(mut result) == .success {
			break
		}
		time.sleep(5 * time.millisecond)
	}
	a.shutdown()
	parts := result.split('\n---\n')
	assert parts.len == 3, result
	assert parts[0].starts_with('HTTP/1.1 200 OK\r\nContent-Type: application/json\r\n')
	assert parts[0].contains('Access-Control-Allow-Origin: *')
	assert parts[0].contains('{"jsonrpc":"2.0","id":7,"result":{"openrpc":"1.3.2"')
	assert parts[0].contains('"servers":[{"name":"Server","url":"127.0.0.1:${port}"}]')
	body := parts[1].all_after('\r\n\r\n')
	assert body.starts_with('[{"jsonrpc":"2.0","id":1,"result":')
	assert body.ends_with('{"jsonrpc":"2.0","id":2,"error":{"code":-32600,"message":"Streaming can not be used in batch requests"}}]')
	assert parts[2].contains('{"jsonrpc":"2.0","error":{"code":-32600,"message":')
}

fn test_decode_keeps_integers() {
	v := decode('{"id":7,"neg":-3,"f":1.5,"big":18446744073709551615,"s":"a\\u00e9\\n","l":[true,null]}')!
	assert encode(v) == '{"id":7,"neg":-3,"f":1.5,"big":18446744073709551615,"s":"aé\\n","l":[true,null]}'
	decode('{"a":1') or {
		assert err.msg().contains('EOF')
		return
	}
	assert false
}

fn test_encode_pretty_and_app_exit() {
	assert encode_pretty(decode('{"a":[1,{"b":null}],"c":{}}')!) == '{\n  "a": [\n    1,\n    {\n      "b": null\n    }\n  ],\n  "c": {}\n}'
	mut a := remote_app()
	path := reflect.type_path[app.AppExit]()
	r := ask(mut a, 'world.write_message', decode('{"message":"${path}","value":"Success"}')!)
	assert r.ok, r.error.message
}
