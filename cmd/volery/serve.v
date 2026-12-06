module main

import io
import net
import net.urllib
import os
import strconv
import time
import rand

fn web_content_type(path string) string {
	return match os.file_ext(path) {
		'.html' { 'text/html; charset=utf-8' }
		'.js' { 'text/javascript; charset=utf-8' }
		'.wasm' { 'application/wasm' }
		'.data' { 'application/octet-stream' }
		else { '' }
	}
}

// Serve only the flat build artifacts, not C sources, build files or directory
// listings. Do not decode the path or follow symlinks out of the build.
fn web_file(request string) ?string {
	fields := request.all_before('\r\n').fields()
	if fields.len != 3 || fields[0] !in ['GET', 'HEAD'] || !fields[1].starts_with('/') {
		return none
	}
	path := fields[1].all_before('?')[1..]
	if path == '' {
		return 'index.html'
	}
	if path.starts_with('.') || path.bytes().any(!it.is_alnum() && it !in [`_`, `-`, `.`])
		|| web_content_type(path) == '' {
		return none
	}
	return path
}

fn reply_web(mut client net.TcpConn, dir string) ! {
	mut buf := []u8{len: 8192}
	mut len := 0
	mut request := ''
	client.set_read_deadline(time.now().add_seconds(2))
	client.set_write_timeout(2 * time.second)
	for len < buf.len {
		n := client.read(mut buf[len..])!
		if n == 0 {
			return
		}
		len += n
		request = buf[..len].bytestr()
		if request.contains('\r\n\r\n') {
			break
		}
	}
	if !request.contains('\r\n\r\n') {
		return
	}
	file := web_file(request) or { '' }
	path := os.join_path(dir, file)
	if file == '' || !os.is_file(path) || os.is_link(path) {
		client.write_string('HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\nConnection: close\r\n\r\n')!
		return
	}
	mut src := os.open(path)!
	defer {
		src.close()
	}
	client.write_string('HTTP/1.1 200 OK\r\nContent-Type: ${web_content_type(file)}\r\nContent-Length: ${os.file_size(path)}\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n')!
	if !request.starts_with('HEAD ') {
		io.copy(mut client, mut src)!
	}
}

fn web_loop(mut listener net.TcpListener, dir string, stop chan bool) {
	listener.set_accept_timeout(100 * time.millisecond)
	for {
		select {
			_ := <-stop {
				return
			}
			else {
			}
		}
		mut client := listener.accept() or { continue }
		reply_web(mut client, dir) or {}
		client.close() or {}
	}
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

fn chrome_path() ?string {
	for bin in [os.getenv('VOLERY_CHROME'), 'google-chrome', 'chromium', 'chromium-browser',
		'/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
		'/Applications/Chromium.app/Contents/MacOS/Chromium',
		os.join_path(os.getenv('ProgramFiles'), 'Google', 'Chrome', 'Application', 'chrome.exe')] {
		if bin != '' {
			if exe := find_exe(bin) {
				return exe
			}
		}
	}
	return none
}

fn serve_web(dir string, o Opts, launch bool, dry bool) !int {
	headless := o.has('--headless')
	open := !o.has('--no-open') && (launch || o.has('--open'))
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
	defer {
		listener.close() or {}
	}
	bound := listener.addr()!.port()!
	url := 'http://127.0.0.1:${bound}/${web_query(o.env_map())}'
	C.volery_watch_signals()
	stop := chan bool{cap: 1}
	server := spawn web_loop(mut listener, dir, stop)
	defer {
		stop <- true
		server.wait()
	}
	println('Serving ${dir} at ${url} (Ctrl-C to stop)')
	ctx := Ctx{ root: dir, host: host_target() }
	if headless {
		chrome := chrome_path() or { return error('Chrome not found; set VOLERY_CHROME to the browser executable') }
		profile := os.join_path(os.temp_dir(), 'volery-chrome-${rand.uuid_v4()}')
		os.mkdir(profile)!
		defer {
			os.rmdir_all(profile) or {}
		}
		screenshot := os.join_path(dir, 'screenshot.png')
		if os.is_file(screenshot) {
			os.rm(screenshot)!
		}
		code := ctx.run([chrome, '--headless', '--user-data-dir=${profile}', '--no-first-run',
			'--no-default-browser-check', '--use-gl=angle', '--use-angle=swiftshader',
			'--enable-unsafe-swiftshader', '--window-size=1280,720', '--virtual-time-budget=1000',
			'--screenshot=${screenshot}', url], RunOpts{
			quiet:   true
			timeout: if o.timeout > 0 { o.timeout } else { 60 }
		})!
		if code == 0 && !os.is_file(screenshot) {
			return error('Chrome did not write ${screenshot}')
		}
		if code == 0 {
			println('Screenshot: ${screenshot}')
		}
		return code
	}
	if open {
		args := match host_target() {
			'macos' { ['open', url] }
			'windows' { ['rundll32.exe', 'url.dll,FileProtocolHandler', url] }
			else { ['xdg-open', url] }
		}
		ctx.check(args, RunOpts{ quiet: true, timeout: 15 })!
	}
	sw := time.new_stopwatch()
	for C.volery_interrupted() == 0 {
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
