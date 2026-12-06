module main

import net
import net.urllib
import os
import strconv
import time
import veb

fn web_content_type(path string) string {
	return match os.file_ext(path) {
		'.html' { 'text/html; charset=utf-8' }
		'.js' { 'text/javascript; charset=utf-8' }
		'.wasm' { 'application/wasm' }
		'.data' { 'application/octet-stream' }
		else { '' }
	}
}

// Register only flat, regular web artifacts, not intermediates or directories.
fn is_web_artifact(name string) bool {
	return !name.starts_with('.') && name.bytes().all(it.is_alnum() || it in [`_`, `-`, `.`])
		&& web_content_type(name) != ''
}

const web_worker_flag = '--internal-web-server'
const web_ready = 'volery: web server ready'

pub struct WebContext {
	veb.Context
}

struct WebServer {
	veb.StaticHandler
}

pub fn (mut app WebServer) before_accept_loop() {
	println(web_ready)
	flush_stdout()
}

fn run_web_worker(dir string, port int) ! {
	mut app := &WebServer{}
	for name in os.ls(dir)! {
		path := os.join_path(dir, name)
		if is_web_artifact(name) && os.is_file(path) && !os.is_link(path) {
			app.static_mime_types[os.file_ext(name)] = web_content_type(name)
			app.serve_static('/${name}', path)!
			if name == 'index.html' {
				app.serve_static('/', path)!
			}
		}
	}
	if '/' !in app.static_files {
		return error('no regular index.html in ${dir}')
	}
	veb.run_at[WebServer, WebContext](mut app,
		host:                  '127.0.0.1'
		family:                .ip
		port:                  port
		timeout_in_seconds:    3
		max_request_body_size: 4096
	)!
}

fn start_web_worker(dir string, port int) !&os.Process {
	mut p := supervised_process(os.executable(), [web_worker_flag, dir, port.str()], false)
	p.set_redirect_stdio_merged()
	// veb's port-conflict prompt must never read the user's terminal.
	p.set_stdin_path(if host_target() == 'windows' { 'NUL' } else { '/dev/null' })
	p.run()
	sw := time.new_stopwatch()
	mut output := ''
	for p.is_alive() && C.volery_interrupted() == 0 && sw.elapsed() < 5 * time.second {
		output += p.stdout_read()
		if output.contains(web_ready) {
			return p
		}
		time.sleep(20 * time.millisecond)
	}
	output += p.stdout_read()
	stop_web_worker(mut p)
	if C.volery_interrupted() != 0 {
		return error_with_code('web server interrupted', 130)
	}
	return error('could not start the web server on port ${port}:\n${output.trim_space()}')
}

fn stop_web_worker(mut p os.Process) {
	if p.is_alive() {
		stop_process_tree(mut p)
	}
	p.wait()
	p.close()
}

fn web_query(env map[string]string) string {
	mut keys := env.keys()
	keys.sort()
	mut pairs := []string{}
	for key in keys {
		pairs << '${urllib.query_escape(key)}=${urllib.query_escape(env[key])}'
	}
	return if pairs.len == 0 { '' } else { '?' + pairs.join('&') }
}

fn serve_web(dir string, o Opts, launch bool, dry bool) !int {
	headless := o.has('--headless')
	open := o.has('--open') && !o.has('--no-open')
	port_arg := o.value('--port')
	port := if port_arg == '' {
		if launch { 0 } else { 8000 }
	} else {
		strconv.atoi(port_arg) or { return error('--port must be in 0..65535') }
	}
	if port < 0 || port > 65535 {
		return error('--port must be in 0..65535')
	}
	if dry {
		println('Would serve ${dir} on 127.0.0.1:${if port == 0 {
			'<free port>'
		} else {
			port.str()
		}}')
		if headless {
			println('Would take a headless Chrome screenshot')
		} else if open {
			println('Would open the default browser')
		}
		return 0
	}
	if !os.is_file(os.join_path(dir, 'index.html')) {
		return error('no index.html in ${dir}; build with `volery build --target web`')
	}
	mut listener := net.listen_tcp(.ip, '127.0.0.1:${port}')!
	bound := listener.addr()!.port() or {
		listener.close() or {}
		return err
	}
	listener.close()!
	url := 'http://127.0.0.1:${bound}/${web_query(o.env_map())}'
	C.volery_watch_signals()
	mut server := start_web_worker(dir, bound) or {
		if err.code() == 130 {
			return 130
		}
		return err
	}
	defer {
		stop_web_worker(mut server)
	}
	println('Serving ${dir} at ${url} (Ctrl-C to stop)')
	ctx := Ctx{ root: dir, host: host_target() }
	if headless {
		screenshot := os.join_path(dir, 'screenshot.png')
		if os.is_file(screenshot) {
			os.rm(screenshot)!
		}
		chrome_screenshot(url, screenshot, if o.timeout > 0 { o.timeout } else { 60 }) or {
			if err.code() in [124, 130] {
				eprintln('volery: ${err}')
				return err.code()
			}
			return err
		}
		println('Screenshot: ${screenshot}')
		return 0
	}
	if open {
		args := match host_target() {
			'macos' { ['open', url] }
			'windows' { ['rundll32.exe', 'url.dll,FileProtocolHandler', url] }
			else { ['xdg-open', url] }
		}
		ctx.check(args, RunOpts{ quiet: true, timeout: 15, detach: true })!
	}
	sw := time.new_stopwatch()
	for C.volery_interrupted() == 0 {
		if !server.is_alive() {
			return error('the web server stopped unexpectedly')
		}
		if o.timeout > 0 && sw.elapsed() >= i64(o.timeout) * time.second {
			return 124
		}
		time.sleep(50 * time.millisecond)
	}
	return 130
}

fn cmd_serve(c &Ctx, o Opts) !int {
	arg := program_arg(o)!
	path := os.real_path(arg)
	dir := if arg != '' && os.is_file(os.join_path(path, 'index.html')) {
		path
	} else {
		output_dir(c, 'web', resolve_program(c, arg)!)
	}
	return serve_web(dir, o, false, c.dry_run)
}
