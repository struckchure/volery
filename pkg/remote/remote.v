// Module remote is Bevy's `bevy_remote`: the Bevy Remote Protocol (BRP),
// JSON-RPC 2.0 requests that read and change a running app's world.
//
// Requests arrive over a transport (`RemoteHttpPlugin`) on other threads and
// reach the world through a channel; `RemoteLast`, a schedule after `Last`,
// answers them. Watching methods (`+watch`) are run again every frame and
// send a result whenever they have one, until the client goes away.
//
// Volery: Bevy registers each method as a system; here a method is a plain
// function given the world (the handler runs exclusively in `RemoteLast`
// either way). Type paths in requests and results are Volery's
// (`transform::Transform`), with Bevy's JSON shapes (see json.v).
module remote

import x.json2
import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.reflect

// remote_last is the schedule that answers requests, after `Last` (Bevy's
// `RemoteLast`).
pub const remote_last = ecs.schedule_label('RemoteLast')

// JSON-RPC and BRP error codes (Bevy's `error_codes`).
pub const parse_error = -32700
pub const invalid_request = -32600
pub const method_not_found = -32601
pub const invalid_params = -32602
pub const internal_error = -32603
pub const entity_not_found = -23401
pub const component_error = -23402
pub const component_not_present = -23403
pub const self_reparent = -23404
pub const resource_error = -23501
pub const resource_not_present = -23502

// BrpError is an error answer (Bevy's `BrpError`); handlers return it as
// their error, other errors become `internal_error`.
pub struct BrpError {
pub:
	code    int
	message string
	data    ?json2.Any
}

// msg returns the message.
pub fn (e BrpError) msg() string {
	return e.message
}

// code returns the error code.
pub fn (e BrpError) code() int {
	return e.code
}

// to_json returns the error object: `{"code", "message", "data"?}`.
pub fn (e BrpError) to_json() json2.Any {
	mut obj := map[string]json2.Any{}
	obj['code'] = json2.Any(i64(e.code))
	obj['message'] = json2.Any(e.message)
	if d := e.data {
		obj['data'] = d
	}
	return obj
}

// brp_error turns any error into a `BrpError`.
pub fn brp_error(err IError) BrpError {
	if err is BrpError {
		return err
	}
	return BrpError{
		code:    internal_error
		message: err.msg()
	}
}

// InstantHandler answers a request once (Bevy's instant method system).
pub type InstantHandler = fn (params ?json2.Any, mut w ecs.World) !json2.Any

// WatchingHandler is run every frame for a `+watch` request; it returns a
// result to send, or `watch_nothing()` when nothing changed (Bevy's
// watching method system, which returns `Option<Value>`).
pub type WatchingHandler = fn (params ?json2.Any, mut w ecs.World, mut st WatchState) !WatchResult

// WatchState is a watching request's own state between frames (Bevy's
// handler system `Local`s and last-run tick): `last_run` is the change tick
// of the previous run (0 before the first), `cursors` are removal cursors
// by component id, `data` is free for handlers.
pub struct WatchState {
pub mut:
	last_run u32
	this_run u32
	cursors  map[int]u64
	data     map[string]string
}

// WatchResult is a watching handler's outcome.
pub struct WatchResult {
pub:
	send  bool
	value json2.Any = json2.null
}

// watch_send returns a result to send.
pub fn watch_send(v json2.Any) WatchResult {
	return WatchResult{true, v}
}

// watch_nothing returns "nothing new this frame".
pub fn watch_nothing() WatchResult {
	return WatchResult{}
}

// RemoteMethod is one registered method.
pub struct RemoteMethod {
pub:
	instant  ?InstantHandler
	watching ?WatchingHandler
}

// RemoteMethods holds the methods by name (Bevy's resource).
pub struct RemoteMethods {
pub mut:
	methods map[string]RemoteMethod
	order   []string
}

// insert adds or replaces a method.
pub fn (mut m RemoteMethods) insert(name string, method RemoteMethod) {
	if name !in m.methods {
		m.order << name
	}
	m.methods[name] = method
}

// get returns the method `name`.
pub fn (m &RemoteMethods) get(name string) ?RemoteMethod {
	return m.methods[name] or { return none }
}

// methods returns the method names in registration order.
pub fn (m &RemoteMethods) methods() []string {
	return m.order.clone()
}

// BrpReply is a handler's answer, sent back to the transport.
pub struct BrpReply {
pub:
	ok     bool
	result json2.Any = json2.null
	error  BrpError
}

// BrpReply.from returns the reply of a handler's outcome.
pub fn BrpReply.ok(result json2.Any) BrpReply {
	return BrpReply{
		ok:     true
		result: result
	}
}

// BrpReply.err returns an error reply.
pub fn BrpReply.err(e BrpError) BrpReply {
	return BrpReply{
		error: e
	}
}

// BrpMessage is a request on its way to the world (Bevy's `BrpMessage`);
// answers go to `reply`, which the transport closes when the client is gone.
pub struct BrpMessage {
pub:
	method string
	params ?json2.Any
	reply  chan BrpReply
}

// BrpMailbox is the channel transports push requests into (Bevy's
// `BrpSender` and `BrpReceiver`, one resource here).
pub struct BrpMailbox {
pub:
	ch chan BrpMessage
}

// NamedMethod is a method `RemotePlugin` adds.
pub struct NamedMethod {
pub:
	name   string
	method RemoteMethod
}

// RemotePlugin adds the protocol: the built-in methods, any extra ones, the
// mailbox and `RemoteLast` (Bevy's `RemotePlugin`). Add a transport such as
// `RemoteHttpPlugin` to reach it.
pub struct RemotePlugin {
pub:
	methods []NamedMethod
}

// with_method adds an instant method (Bevy's `with_method`).
pub fn (p RemotePlugin) with_method(name string, h InstantHandler) RemotePlugin {
	mut methods := p.methods.clone()
	methods << NamedMethod{name, RemoteMethod{
		instant: h
	}}
	return RemotePlugin{
		methods: methods
	}
}

// with_watching_method adds a watching method (Bevy's
// `with_watching_method`); its name should end in `+watch`.
pub fn (p RemotePlugin) with_watching_method(name string, h WatchingHandler) RemotePlugin {
	mut methods := p.methods.clone()
	methods << NamedMethod{name, RemoteMethod{
		watching: h
	}}
	return RemotePlugin{
		methods: methods
	}
}

// build adds the methods, the mailbox and the request systems.
pub fn (p RemotePlugin) build(mut a app.App) {
	mut methods := RemoteMethods{}
	for nm in builtin_methods() {
		methods.insert(nm.name, nm.method)
	}
	for nm in p.methods {
		methods.insert(nm.name, nm.method)
	}
	a.insert_resource(methods)
	register_app_exit(mut a)
	a.insert_resource(BrpMailbox{
		ch: chan BrpMessage{cap: 256}
	})
	a.init_resource[RemoteWatchingRequests]()
	mut w := a.world_mut()
	{
		mut res := w.resource_mut[app.MainScheduleOrder]()
		mut order := res.get_mut()
		if remote_last !in order.labels {
			order.insert_after(app.last, remote_last)
		}
	}
	a.add_systems(remote_last, ecs.chain([ecs.system(ProcessRemoteRequests{}),
		ecs.system(ProcessOngoingWatchingRequests{}), ecs.system(RemoveClosedWatchingRequests{})]))
	// The render world answers its own requests at the end of its schedule
	// (Bevy adds the same systems to the render app).
	if a.get_sub_app(render_app_label) != none {
		mut sub := a.sub_app_mut(render_app_label)
		mut render_methods := RemoteMethods{}
		for nm in builtin_methods() {
			render_methods.insert(nm.name, nm.method)
		}
		sub.insert_resource(render_methods)
		sub.insert_resource(BrpMailbox{
			ch: chan BrpMessage{cap: 256}
		})
		sub.insert_resource(RemoteWatchingRequests{})
		sub.add_systems(render_schedule_label, ecs.chain([
			ecs.system(ProcessRemoteRequests{}),
			ecs.system(ProcessOngoingWatchingRequests{}),
			ecs.system(RemoveClosedWatchingRequests{}),
		]))
	}
}

// render_app_label and render_schedule_label name the render sub-app and its
// schedule (`render.render_app`, `render.render_schedule`; written out so
// this module does not pull in the renderer).
pub const render_app_label = app.app_label('RenderApp')
pub const render_schedule_label = ecs.schedule_label('Render')

// register_app_exit makes `AppExit` writable through `world.write_message`
// in Bevy's JSON forms: `"Success"`, or `{"Error": code}` (Bevy registers
// `AppExit` as a reflected message in `bevy_app`).
fn register_app_exit(mut a app.App) {
	mut w := a.world_mut()
	mut r := w.type_registry()
	mut reg := r.register[app.AppExit]()
	if _ := reflect.data[ReflectMessage](reg) {
		return
	}
	reflect.insert_data(mut reg, &ReflectMessage{
		write: fn (mut w ecs.World, v reflect.Value) ! {
			exit := match true {
				v.kind in [.str, .ident] && v.text == 'Success' {
					app.AppExit.success()
				}
				v.kind in [.tuple, .struct_] && v.name == 'Error' {
					code := if v.items.len > 0 { u8(v.items[0].as_i64()!) } else { u8(1) }
					app.AppExit.from_code(code)
				}
				else {
					reflect.from_value[app.AppExit](v)!
				}
			}
			w.write_message(exit) or {}
		}
	})
}

// RemoteWatchingRequests are the open `+watch` requests (Bevy's resource).
pub struct RemoteWatchingRequests {
mut:
	requests []WatchingRequest
}

struct WatchingRequest {
	message BrpMessage
	handler WatchingHandler @[required]
mut:
	closed bool
	state  &WatchState = &WatchState{}
}

struct ProcessRemoteRequests {
mut:
	world ecs.WorldAccess
}

// run answers every queued request (Bevy's `process_remote_requests`).
fn (mut s ProcessRemoteRequests) run() ! {
	mut w := s.world.get_mut()
	if !w.contains_resource[BrpMailbox]() {
		return
	}
	mailbox := w.resource[BrpMailbox]().ch
	for {
		mut msg := BrpMessage{}
		if mailbox.try_pop(mut msg) != .success {
			break
		}
		method := w.resource[RemoteMethods]().get(msg.method) or {
			msg.reply.try_push(BrpReply.err(BrpError{
				code:    method_not_found
				message: 'Method `${msg.method}` not found'
			}))
			continue
		}
		if h := method.instant {
			reply := if result := h(msg.params, mut w) {
				BrpReply.ok(result)
			} else {
				BrpReply.err(brp_error(err))
			}
			msg.reply.try_push(reply)
		} else if h := method.watching {
			mut res := w.resource_mut[RemoteWatchingRequests]()
			res.get_mut().requests << WatchingRequest{
				message: msg
				handler: h
			}
		}
	}
}

struct ProcessOngoingWatchingRequests {
mut:
	world ecs.WorldAccess
}

// run runs every watching request and sends what it returns (Bevy's
// `process_ongoing_watching_requests`).
fn (mut s ProcessOngoingWatchingRequests) run() ! {
	mut w := s.world.get_mut()
	mut res := w.resource_mut[RemoteWatchingRequests]()
	mut requests := res.get_mut().requests.clone()
	for mut r in requests {
		if r.closed {
			continue
		}
		mut st := r.state
		st.this_run = w.change_tick()
		mut send := true
		reply := if result := r.handler(r.message.params, mut w, mut st) {
			send = result.send
			BrpReply.ok(result.value)
		} else {
			BrpReply.err(brp_error(err))
		}
		// Like a system run: the next run sees changes after this one.
		st.last_run = st.this_run
		w.increment_change_tick()
		if !send {
			continue
		}
		if r.message.reply.try_push(reply) != .success {
			// Full or closed: the client is not keeping up or is gone, so
			// the stream ends (Bevy closes the sender on any send error).
			r.closed = true
			r.message.reply.close()
		}
	}
	mut after := w.resource_mut[RemoteWatchingRequests]()
	after.get_mut().requests = requests
}

struct RemoveClosedWatchingRequests {
mut:
	requests ecs.ResMut[RemoteWatchingRequests]
}

// run drops watching requests whose client is gone (Bevy's
// `remove_closed_watching_requests`).
fn (mut s RemoveClosedWatchingRequests) run() ! {
	mut r := s.requests.get_mut()
	r.requests = r.requests.filter(!it.closed && !it.message.reply.closed)
}
