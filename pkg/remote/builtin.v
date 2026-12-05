module remote

import x.json2
import volery
import volery.pkg.ecs

// Method names (Bevy's `BRP_*_METHOD` constants).
pub const rpc_discover_method = 'rpc.discover'

// builtin_methods returns the methods every `RemotePlugin` has (Bevy's
// `RemotePlugin::default`).
pub fn builtin_methods() []NamedMethod {
	mut out := world_methods()
	out << watch_methods()
	out << schema_methods()
	out << NamedMethod{rpc_discover_method, RemoteMethod{
		instant: process_remote_list_methods_request
	}}
	return out
}

// process_remote_list_methods_request answers `rpc.discover` with an
// OpenRPC document listing the methods (Bevy's handler; its schema has no
// parameter descriptions either).
pub fn process_remote_list_methods_request(_ ?json2.Any, mut w ecs.World) !json2.Any {
	methods := w.resource[RemoteMethods]().methods()
	mut list := []json2.Any{cap: methods.len}
	for m in methods {
		list << json2.Any({
			'name':   json2.Any(m)
			'params': json2.Any([]json2.Any{})
		})
	}
	mut servers := json2.Any(json2.null)
	if w.contains_resource[HostAddress]() {
		addr := w.resource[HostAddress]().address
		url := if w.contains_resource[HostPort]() {
			'${addr}:${w.resource[HostPort]().port}'
		} else {
			addr
		}
		servers = json2.Any([
			json2.Any({
				'name': json2.Any('Server')
				'url':  json2.Any(url)
			}),
		])
	}
	mut doc := map[string]json2.Any{}
	doc['openrpc'] = json2.Any('1.3.2')
	doc['info'] = json2.Any({
		'title':   json2.Any('Volery Remote Protocol')
		'version': json2.Any(volery.version)
	})
	doc['methods'] = json2.Any(list)
	doc['servers'] = servers
	return doc
}
