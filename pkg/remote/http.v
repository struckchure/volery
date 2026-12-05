module remote

import net
import strings
import sync.stdatomic
import time
import x.json2
import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.log as vlog

const logger = vlog.target('volery.remote')

// default_address and default_port are where the server listens (Bevy's
// `DEFAULT_ADDR` and `DEFAULT_PORT`); the render world's server uses
// `default_render_port`.
pub const default_address = '127.0.0.1'
pub const default_port = 15702
pub const default_render_port = 15703

// Headers are extra HTTP headers added to every response, e.g. for CORS
// (Bevy's `Headers`).
pub struct Headers {
pub mut:
	headers map[string]string
}

// insert returns the headers with `name: value` added.
pub fn (h Headers) insert(name string, value string) Headers {
	mut out := h.headers.clone()
	out[name] = value
	return Headers{out}
}

// HostAddress is the address the server listens on (Bevy's resource).
pub struct HostAddress {
pub:
	address string
}

// HostPort is the port the server listens on (Bevy's resource).
pub struct HostPort {
pub:
	port int
}

// RemoteHttpPlugin serves the remote protocol over HTTP (Bevy's
// `RemoteHttpPlugin`): JSON-RPC requests in POST bodies (single or batched),
// `+watch` methods as server-sent events. It needs `RemotePlugin`.
pub struct RemoteHttpPlugin {
pub:
	address     string = default_address
	port        int    = default_port
	render_port int    = default_render_port
	headers     Headers
}

// with_address returns the plugin listening on `address`.
pub fn (p RemoteHttpPlugin) with_address(address string) RemoteHttpPlugin {
	return RemoteHttpPlugin{
		...p
		address: address
	}
}

// with_port returns the plugin listening on `port`.
pub fn (p RemoteHttpPlugin) with_port(port int) RemoteHttpPlugin {
	return RemoteHttpPlugin{
		...p
		port: port
	}
}

// with_headers returns the plugin adding `headers` to responses.
pub fn (p RemoteHttpPlugin) with_headers(headers Headers) RemoteHttpPlugin {
	return RemoteHttpPlugin{
		...p
		headers: headers
	}
}

// with_header returns the plugin adding `name: value` to responses.
pub fn (p RemoteHttpPlugin) with_header(name string, value string) RemoteHttpPlugin {
	return p.with_headers(p.headers.insert(name, value))
}

// HttpServer is a running server; `stop` ends its threads.
@[heap]
pub struct HttpServer {
mut:
	listener &net.TcpListener = unsafe { nil }
	stopped  u64
}

// stop closes the listener; connection threads end with their clients.
pub fn (mut s HttpServer) stop() {
	stdatomic.store_u64(&s.stopped, 1)
	if s.listener != unsafe { nil } {
		s.listener.close() or {}
	}
}

fn (s &HttpServer) is_stopped() bool {
	return stdatomic.load_u64(&s.stopped) != 0
}

// HttpServerHandle is the main world's running server (resource).
pub struct HttpServerHandle {
pub:
	server &HttpServer = unsafe { nil }
}

// build records the address and starts the server in `Startup`.
pub fn (p RemoteHttpPlugin) build(mut a app.App) {
	a.insert_resource(HostAddress{p.address})
	a.insert_resource(HostPort{p.port})
	server := &HttpServer{}
	a.insert_resource(HttpServerHandle{server})
	a.add_systems(app.startup, ecs.system(StartHttpServer{
		address: p.address
		port:    p.port
		headers: p.headers
	}))
	mut servers := [server]
	// The render world gets its own server, on `render_port` (Bevy's
	// render-app half of `RemoteHttpPlugin`).
	if a.get_sub_app(render_app_label) != none {
		sub := a.sub_app(render_app_label)
		rw := sub.world()
		if rw.contains_resource[BrpMailbox]() {
			mailbox := rw.resource[BrpMailbox]().ch
			mut render_server := &HttpServer{}
			start_server(mut render_server, p.address, p.render_port, mailbox, p.headers) or {
				logger.error('could not start the render world remote server on ${p.address}:${p.render_port}: ${err.msg()}')
			}
			servers << render_server
		}
	}
	a.add_shutdown_hook('volery.remote.http', fn [servers] (mut _ app.App) {
		for server in servers {
			mut s := unsafe { server }
			s.stop()
		}
	}) or {}
}

struct StartHttpServer {
	address string
	port    int
	headers Headers
mut:
	mailbox ecs.Res[BrpMailbox]
	handle  ecs.Res[HttpServerHandle]
}

fn (mut s StartHttpServer) run() ! {
	mut server := unsafe { s.handle.get().server }
	start_server(mut server, s.address, s.port, s.mailbox.get().ch, s.headers) or {
		logger.error('could not start the remote server on ${s.address}:${s.port}: ${err.msg()}')
		return
	}
	logger.info('remote protocol listening on http://${s.address}:${s.port}')
}

// start_server listens on `address:port` and serves requests into
// `mailbox` from its own threads.
pub fn start_server(mut server HttpServer, address string, port int, mailbox chan BrpMessage, headers Headers) ! {
	mut l := net.listen_tcp(.ip, '${address}:${port}')!
	l.set_accept_timeout(200 * time.millisecond)
	server.listener = l
	spawn accept_loop(server, mailbox, headers)
}

fn accept_loop(server &HttpServer, mailbox chan BrpMessage, headers Headers) {
	mut s := unsafe { server }
	for !s.is_stopped() {
		mut conn := s.listener.accept() or { continue }
		spawn serve_connection(conn, server, mailbox, headers)
	}
}

// HttpRequest is one parsed HTTP request.
struct HttpRequest {
	method     string
	keep_alive bool
	body       string
}

// read_request reads one request: the head up to the blank line, then
// `Content-Length` bytes of body. Bytes past it stay in `pending`.
fn read_request(mut conn net.TcpConn, mut pending []u8) !HttpRequest {
	mut buf := []u8{len: 8192}
	for {
		head_end := find_head_end(pending)
		if head_end >= 0 {
			head_text := pending[..head_end].bytestr()
			lines := head_text.split('\r\n')
			parts := lines[0].split(' ')
			mut length := 0
			mut keep_alive := !lines[0].ends_with('HTTP/1.0')
			for line in lines[1..] {
				name := line.all_before(':').trim_space().to_lower()
				value := line.all_after(':').trim_space()
				if name == 'content-length' {
					length = value.int()
				} else if name == 'connection' {
					keep_alive = value.to_lower() != 'close'
				}
			}
			start := head_end + 4
			for pending.len < start + length {
				n := conn.read(mut buf)!
				if n <= 0 {
					return error('connection closed')
				}
				pending << buf[..n]
			}
			body := pending[start..start + length].bytestr()
			pending = pending[start + length..].clone()
			return HttpRequest{
				method:     if parts.len > 0 { parts[0] } else { '' }
				keep_alive: keep_alive
				body:       body
			}
		}
		n := conn.read(mut buf)!
		if n <= 0 {
			return error('connection closed')
		}
		pending << buf[..n]
	}
	return error('unreachable')
}

fn find_head_end(b []u8) int {
	if b.len < 4 {
		return -1
	}
	for i in 0 .. b.len - 3 {
		if b[i] == `\r` && b[i + 1] == `\n` && b[i + 2] == `\r` && b[i + 3] == `\n` {
			return i
		}
	}
	return -1
}

fn serve_connection(c &net.TcpConn, server &HttpServer, mailbox chan BrpMessage, headers Headers) {
	mut conn := unsafe { c }
	defer {
		conn.close() or {}
	}
	conn.set_read_timeout(60 * time.second)
	mut pending := []u8{}
	for !server.is_stopped() {
		req := read_request(mut conn, mut pending) or { return }
		keep := handle_request(mut conn, req.body, server, mailbox, headers) or { return }
		if !keep || !req.keep_alive {
			return
		}
	}
}

fn head(status string, content_type string, extra string, headers Headers) string {
	mut sb := strings.new_builder(256)
	sb.write_string('HTTP/1.1 ${status}\r\nContent-Type: ${content_type}\r\n')
	sb.write_string(extra)
	for k, v in headers.headers {
		sb.write_string('${k}: ${v}\r\n')
	}
	sb.write_string('\r\n')
	return sb.str()
}

// handle_request answers one HTTP request body; it returns whether the
// connection can take another request (not after a stream).
fn handle_request(mut conn net.TcpConn, body string, server &HttpServer, mailbox chan BrpMessage, headers Headers) !bool {
	parsed := decode(body) or {
		resp := response_json(none, BrpReply.err(BrpError{
			code:    invalid_request
			message: err.msg()
		}))
		write_json_response(mut conn, encode(resp), headers)!
		return true
	}
	if parsed is []json2.Any {
		mut out := []json2.Any{}
		for item in parsed {
			req := parse_request(item) or {
				out << response_json(request_id(item), BrpReply.err(brp_error(err)))
				continue
			}
			if req.method.contains('+watch') {
				out << response_json(req.id, BrpReply.err(BrpError{
					code:    invalid_request
					message: 'Streaming can not be used in batch requests'
				}))
				continue
			}
			out << response_json(req.id, call_once(req, server, mailbox))
		}
		write_json_response(mut conn, encode(json2.Any(out)), headers)!
		return true
	}
	req := parse_request(parsed) or {
		write_json_response(mut conn, encode(response_json(request_id(parsed), BrpReply.err(brp_error(err)))),
			headers)!
		return true
	}
	if req.method.contains('+watch') {
		stream(mut conn, req, server, mailbox, headers)
		return false
	}
	write_json_response(mut conn, encode(response_json(req.id, call_once(req, server,
		mailbox))), headers)!
	return true
}

fn write_json_response(mut conn net.TcpConn, body string, headers Headers) ! {
	conn.write_string(head('200 OK', 'application/json', 'Content-Length: ${body.len}\r\n',
		headers) + body)!
}

// BrpRequest is a parsed request (Bevy's `BrpRequest`).
pub struct BrpRequest {
pub:
	method string
	id     ?json2.Any
	params ?json2.Any
}

fn request_id(v json2.Any) ?json2.Any {
	if v is map[string]json2.Any {
		if id := v['id'] {
			if id !is json2.Null {
				return id
			}
		}
	}
	return none
}

// parse_request checks a request object as Bevy's deserializer does:
// `jsonrpc` must be `"2.0"`, `method` a string; `id` and `params` are
// optional.
pub fn parse_request(v json2.Any) !BrpRequest {
	if v !is map[string]json2.Any {
		return BrpError{
			code:    invalid_request
			message: 'invalid type: expected struct BrpRequest'
		}
	}
	obj := v as map[string]json2.Any
	version := obj['jsonrpc'] or {
		return BrpError{
			code:    invalid_request
			message: 'missing field `jsonrpc`'
		}
	}
	if version.str() != '2.0' {
		return BrpError{
			code:    invalid_request
			message: 'invalid value: string "${version.str()}", expected 2.0'
		}
	}
	method := obj['method'] or {
		return BrpError{
			code:    invalid_request
			message: 'missing field `method`'
		}
	}
	if method !is string {
		return BrpError{
			code:    invalid_request
			message: 'invalid type: expected a string for `method`'
		}
	}
	mut params := ?json2.Any(none)
	if p := obj['params'] {
		if p !is json2.Null {
			params = p
		}
	}
	return BrpRequest{
		method: method as string
		id:     request_id(v)
		params: params
	}
}

// response_json is a response object (Bevy's `BrpResponse`):
// `{"jsonrpc": "2.0", "id"?, "result" | "error"}`.
pub fn response_json(id ?json2.Any, reply BrpReply) json2.Any {
	mut obj := map[string]json2.Any{}
	obj['jsonrpc'] = json2.Any('2.0')
	if i := id {
		obj['id'] = i
	}
	if reply.ok {
		obj['result'] = reply.result
	} else {
		obj['error'] = reply.error.to_json()
	}
	return obj
}

// call_once sends a request to the world and waits for its answer.
fn call_once(req BrpRequest, server &HttpServer, mailbox chan BrpMessage) BrpReply {
	reply := chan BrpReply{cap: 1}
	mailbox <- BrpMessage{req.method, req.params, reply}
	for !server.is_stopped() {
		mut r := BrpReply{}
		if reply.try_pop(mut r) == .success {
			return r
		}
		time.sleep(time.millisecond)
	}
	return BrpReply.err(BrpError{
		code:    internal_error
		message: 'the server is shutting down'
	})
}

// stream answers a `+watch` request with server-sent events, one
// `data: {response}` frame per result, until the client or the app goes
// away.
fn stream(mut conn net.TcpConn, req BrpRequest, server &HttpServer, mailbox chan BrpMessage, headers Headers) {
	reply := chan BrpReply{cap: 8}
	defer {
		reply.close()
	}
	mailbox <- BrpMessage{req.method, req.params, reply}
	conn.write_string(head('200 OK', 'text/event-stream', 'Transfer-Encoding: chunked\r\nCache-Control: no-cache\r\n',
		headers)) or { return }
	for !server.is_stopped() {
		mut r := BrpReply{}
		state := reply.try_pop(mut r)
		if state == .success {
			frame := 'data: ${encode(response_json(req.id, r))}\n\n'
			conn.write_string('${frame.len:x}\r\n${frame}\r\n') or { return }
			continue
		}
		if state == .closed {
			break
		}
		time.sleep(time.millisecond)
	}
	conn.write_string('0\r\n\r\n') or {}
}
