module main

import encoding.base64
import json2
import net.http
import net.websocket
import os
import rand
import time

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

struct ChromePage {
	url    string
	socket string @[json: 'webSocketDebuggerUrl']
}

struct ChromeValue {
	value bool
}

struct ChromeResult {
	result ChromeValue
	data   string
}

struct ChromeMessage {
	id     int
	result ChromeResult
}

const chrome_ready = '{"id":1,"method":"Runtime.evaluate","params":{"expression":"document.readyState === \'complete\' && !document.getElementById(\'status\')?.textContent","returnByValue":true}}'
const chrome_capture = '{"id":2,"method":"Page.captureScreenshot","params":{"format":"png"}}'

@[heap]
struct Shot {
	path     string
	watch    time.StopWatch
	deadline time.Duration
mut:
	done bool
}

fn (s &Shot) check_time() ! {
	if C.volery_interrupted() != 0 {
		return error_with_code('headless Chrome interrupted', 130)
	}
	if s.watch.elapsed() >= s.deadline {
		return error_with_code('headless Chrome did not capture a frame in time', 124)
	}
}

// CDP captures a real frame after the runtime is ready. Chrome's standalone
// --screenshot with virtual time can stall indefinitely in SDL's render loop.
fn chrome_screenshot(url string, path string, seconds int) ! {
	chrome := chrome_path() or { return error('Chrome not found; set VOLERY_CHROME to the browser executable') }
	profile := os.join_path(os.temp_dir(), 'volery-chrome-${rand.uuid_v4()}')
	os.mkdir(profile)!
	defer {
		os.rmdir_all(profile) or {}
	}
	mut p := os.new_process(chrome)
	p.use_pgroup = true
	p.set_args(['--headless', '--user-data-dir=${profile}', '--no-first-run',
		'--no-default-browser-check', '--use-gl=angle', '--use-angle=swiftshader',
		'--enable-unsafe-swiftshader', '--window-size=1280,720', '--remote-debugging-address=127.0.0.1',
		'--remote-debugging-port=0', url])
	p.run()
	defer {
		if p.is_alive() {
			p.signal_pgkill()
		}
		p.wait()
		p.close()
	}
	mut shot := &Shot{
		path:     path
		watch:    time.new_stopwatch()
		deadline: i64(seconds) * time.second
	}
	mut socket := ''
	for socket == '' {
		shot.check_time()!
		if !p.is_alive() {
			return error('headless Chrome stopped before opening the page')
		}
		time.sleep(100 * time.millisecond)
		port := (os.read_file(os.join_path(profile, 'DevToolsActivePort')) or { continue }).all_before('\n')
		if port == '' || !port.bytes().all(it.is_digit()) {
			continue
		}
		resp := http.fetch(
			url:            'http://127.0.0.1:${port}/json/list'
			read_timeout:   time.second
			write_timeout:  time.second
			max_retries:    1
			allow_redirect: false
		) or { continue }
		pages := json2.decode[[]ChromePage](resp.body) or { continue }
		for page in pages {
			if page.url == url && page.socket.starts_with('ws://127.0.0.1:${port}/devtools/page/') {
				socket = page.socket
				break
			}
		}
	}
	mut ws := websocket.new_client(socket,
		read_timeout:  3 * time.second
		write_timeout: time.second
	)!
	defer {
		ws.dispose()
	}
	ws.connect()!
	ws.on_message_ref(chrome_message, shot)
	ws.write_string(chrome_ready)!
	ws.listen() or {
		shot.check_time()!
		return error('Chrome screenshot connection failed: ${err}')
	}
	shot.check_time()!
	if !shot.done {
		return error('Chrome did not return a screenshot')
	}
}

fn chrome_message(mut ws websocket.Client, msg &websocket.Message, ptr voidptr) ! {
	mut shot := unsafe { &Shot(ptr) }
	shot.check_time() or {
		ws.close(1000, '') or {}
		return
	}
	reply := json2.decode[ChromeMessage](msg.payload.bytestr())!
	match reply.id {
		1 {
			time.sleep(150 * time.millisecond)
			ws.write_string(if reply.result.result.value { chrome_capture } else { chrome_ready })!
		}
		2 {
			if reply.result.data != '' {
				os.write_file_array(shot.path, base64.decode(reply.result.data))!
				shot.done = true
			}
			ws.close(1000, '') or {}
		}
		else {}
	}
}
