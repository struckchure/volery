// client (Bevy's `examples/remote/client.rs`): queries a running
// `remote/server.v` over the remote protocol (the main world on port 15702,
// then the render world on 15703) and finally asks it to exit by writing an
// `AppExit` message.
import net.http
import x.json2
import volery.pkg.remote

fn post(url string, req json2.Any) !string {
	resp := http.post_json(url, remote.encode(req))!
	return remote.encode_pretty(remote.decode(resp.body)!)
}

fn request(method string, params json2.Any) json2.Any {
	return json2.Any({
		'jsonrpc': json2.Any('2.0')
		'method':  json2.Any(method)
		'id':      json2.Any(i64(1))
		'params':  params
	})
}

fn query(components []string, option json2.Any, without []string) json2.Any {
	return json2.Any({
		'data':   json2.Any({
			'components': json2.Any(components.map(json2.Any(it)))
			'option':     option
			'has':        json2.Any([]json2.Any{})
		})
		'strict': json2.Any(false)
		'filter': json2.Any({
			'without': json2.Any(without.map(json2.Any(it)))
			'with':    json2.Any([]json2.Any{})
		})
	})
}

fn run_transform_only_query(url string) ! {
	req := request(remote.query_method, query(['transform::Transform'], json2.Any([]json2.Any{}),
		[]))
	println('transform request: ${remote.encode_pretty(req)}')
	println(post(url, req)!)
}

fn run_query_root_entities(url string) ! {
	req := request(remote.query_method, query([], json2.Any('all'), ['ecs::ChildOf']))
	println('root entities request: ${remote.encode_pretty(req)}')
	println(post(url, req)!)
}

fn run_query_all_components_and_entities(url string) ! {
	req := request(remote.query_method, query([], json2.Any('all'), []))
	println('query_all req: ${remote.encode_pretty(req)}')
	println(post(url, req)!)
}

fn send_app_exit(url string) ! {
	req := request(remote.write_message_method, json2.Any({
		'message': json2.Any('app::AppExit')
		'value':   json2.Any('Success')
	}))
	println('write message request: ${remote.encode_pretty(req)}')
	println(post(url, req)!)
}

fn main() {
	url := 'http://${remote.default_address}:${remote.default_port}/'
	run_transform_only_query(url) or { panic(err) }
	run_query_root_entities(url) or { panic(err) }
	run_query_all_components_and_entities(url) or { panic(err) }
	url2 := 'http://${remote.default_address}:${remote.default_render_port}/'
	run_transform_only_query(url2) or { panic(err) }
	run_query_root_entities(url2) or { panic(err) }
	run_query_all_components_and_entities(url2) or { panic(err) }
	send_app_exit(url) or { panic(err) }
}
