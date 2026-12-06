module main

import encoding.base64
import json2
import os
import time

struct Simulator {
	name  string
	udid  string
	state string
}

struct SimulatorList {
	devices map[string][]Simulator
}

fn select_simulator(output string, requested string) !Simulator {
	list := json2.decode[SimulatorList](output)!
	mut matches := []Simulator{}
	for runtime, devices in list.devices {
		if !runtime.contains('.iOS-') {
			continue
		}
		for d in devices {
			if (requested == '' && d.state == 'Booted') || (requested != ''
				&& requested in [d.name, d.udid]) {
				matches << d
			}
		}
	}
	if matches.len == 1 {
		return matches[0]
	}
	if matches.len == 0 {
		return error(if requested == '' {
			'no booted iOS simulator; boot one in Xcode or use --simulator <name|udid>'
		} else {
			'no available iOS simulator matching `${requested}`'
		})
	}
	return error('more than one iOS simulator matches; pass --simulator <udid>: ' +
		matches.map('${it.name} (${it.udid})').join(', '))
}

fn prefixed_env(prefix string, env map[string]string) map[string]string {
	mut out := map[string]string{}
	for key, value in env {
		out[prefix + key] = value
	}
	return out
}

fn run_ios(c &Ctx, o Opts, dir string, a Artifact) !int {
	app := os.join_path(dir, a.path)
	if o.has('--device') {
		udid := o.value('--udid')
		if udid == '' {
			return error('pass --udid <id> for a physical device (`xcrun devicectl list devices`)')
		}
		if !c.dry_run && !a.signed {
			return error('the iOS app is unsigned; set VOLERY_IOS_SIGN_IDENTITY and VOLERY_IOS_PROFILE')
		}
		c.check(['xcrun', 'devicectl', 'device', 'install', 'app', '--device', udid, app],
			RunOpts{ timeout: 120 })!
		return c.run(['xcrun', 'devicectl', 'device', 'process', 'launch', '--device', udid, '--console',
			'--terminate-existing', a.id], RunOpts{
			env:     prefixed_env('DEVICECTL_CHILD_', o.env_map())
			timeout: o.timeout
		})
	}
	requested := o.value('--simulator')
	sim := if c.dry_run {
		Simulator{ udid: if requested == '' { 'booted' } else { requested }, state: 'Booted' }
	} else {
		code, result := capture(['xcrun', 'simctl', 'list', 'devices', 'available', '--json'])
		if code != 0 {
			return error('cannot list iOS simulators:\n${result}')
		}
		select_simulator(result, requested)!
	}
	started := sim.state == 'Shutdown'
	defer {
		if started {
			c.run(['xcrun', 'simctl', 'shutdown', sim.udid], RunOpts{
				timeout: 30
				cleanup: true
				quiet:   true
			}) or {}
		}
	}
	if started {
		c.check(['xcrun', 'simctl', 'boot', sim.udid], RunOpts{ timeout: 60 })!
	}
	if sim.state != 'Booted' {
		c.check(['xcrun', 'simctl', 'bootstatus', sim.udid], RunOpts{ timeout: 180 })!
	}
	c.check(['xcrun', 'simctl', 'install', sim.udid, app], RunOpts{ timeout: 120 })!
	mut app_exited := false
	defer {
		if !app_exited {
			c.run(['xcrun', 'simctl', 'terminate', sim.udid, a.id], RunOpts{
				timeout: 15
				cleanup: true
				quiet:   true
			}) or {}
		}
	}
	code := c.run(['xcrun', 'simctl', 'launch', '--console', '--terminate-running-process', sim.udid,
		a.id], RunOpts{
		env:     prefixed_env('SIMCTL_CHILD_', o.env_map())
		timeout: o.timeout
	})!
	app_exited = code == 0
	return code
}

fn android_serial(output string, requested string) !string {
	mut matches := []string{}
	for line in output.split_into_lines() {
		fields := line.fields()
		if fields.len >= 2 && fields[1] == 'device' && (requested == '' || fields[0] == requested) {
			matches << fields[0]
		}
	}
	if matches.len == 1 {
		return matches[0]
	}
	if matches.len == 0 {
		return error('no matching Android device online; boot an arm64 emulator or enable USB debugging and check `adb devices`')
	}
	return error('multiple Android devices; choose one with --serial (${matches.join(', ')})')
}

fn run_android(c &Ctx, o Opts, dir string, a Artifact) !int {
	adb := android_tool('adb', 'platform-tools')
	requested := o.value('--serial')
	serial := if c.dry_run {
		if requested == '' { '<serial>' } else { requested }
	} else {
		status, devices := capture([adb, 'devices'])
		if status != 0 {
			return error('adb devices failed:\n${devices}')
		}
		android_serial(devices, requested)!
	}
	base := [adb, '-s', serial]
	if !c.dry_run {
		if a.id == '' || a.id.bytes().any(!it.is_alnum() && it !in [`_`, `.`]) {
			return error('invalid Android package in build artifact')
		}
		status, abi := capture([...base, 'shell', 'getprop', 'ro.product.cpu.abilist'])
		if status != 0 || 'arm64-v8a' !in abi.trim_space().split(',') {
			return error('the selected device does not support arm64-v8a')
		}
	}
	install := c.run([...base, 'install', '-r', os.join_path(dir, a.path)], RunOpts{ timeout: 180 })!
	if install != 0 {
		if install != 124 && install != 130 {
			eprintln('If Android reports a different signing key, reuse the original keystore or rebuild with a different --package. Volery did not uninstall the existing app.')
		}
		return install
	}
	c.check([...base, 'shell', 'am', 'force-stop', a.id], RunOpts{ timeout: 15 })!
	defer {
		c.run([...base, 'shell', 'am', 'force-stop', a.id], RunOpts{
			timeout: 15
			cleanup: true
			quiet:   true
		}) or {}
		if o.env.len > 0 && !c.dry_run {
			c.run([...base, 'shell', 'run-as', a.id, 'rm', '-f', 'files/.volery-env'],
				RunOpts{ timeout: 15, cleanup: true, quiet: true }) or {}
		}
	}
	if o.env.len > 0 {
		payload := base64.encode(json2.encode(o.env_map(), escape_unicode: true, time_as_unix: true).bytes())
		if payload.len > 8192 {
			return error('Android launch environment is too large')
		}
		// run-as only works on the package's debug build. Don't use extras on
		// the exported launcher activity, where other apps could set env.
		if c.dry_run {
			println('Would pass launch environment through adb run-as (values hidden)')
		} else {
			c.check([...base, 'shell', 'run-as', a.id, 'sh', '-c',
				"'umask 077; mkdir -p files && printf %s ${payload} > files/.volery-env'"],
				RunOpts{ quiet: true, timeout: 15 }) or {
				return error('could not set launch environment with adb run-as')
			}
		}
	}
	launch := [...base, 'shell', 'am', 'start', '-W', '-n', '${a.id}/.VoleryActivity']
	if c.dry_run {
		c.check(launch, RunOpts{ timeout: 45 })!
		println('Would follow logcat for the app PID until exit or Ctrl-C')
		return 0
	}
	before_status, before := capture_with_timeout(android_exit_info(base, a.id), 3 * time.second)
	println('\$ ${command_line(launch, {})}')
	status, output := capture_with_timeout(launch, 45 * time.second)
	print(output)
	if status in [124, 130] {
		return status
	}
	if status != 0 || !output.split_into_lines().any(it.trim_space() == 'Status: ok') {
		return error('Android did not launch ${a.id}; see adb output above')
	}
	return follow_android(o, base, a.id, if before_status == 0 { before } else { '' },
		before_status == 0)
}

fn android_exit_info(base []string, package_id string) []string {
	return [...base, 'shell', 'dumpsys', 'activity', 'exit-info', package_id]
}

struct AndroidExit {
	key    string
	pid    string
	reason string
	status string
}

// Use the numeric reason/status, not the translated reason label. Unsupported
// Android versions or unrecognized output never imply a successful exit.
fn android_exits(output string, package_id string) []AndroidExit {
	mut exits := []AndroidExit{}
	blocks := output.split('ApplicationExitInfo ')
	for i in 1 .. blocks.len {
		block := blocks[i]
		lines := block.split_into_lines()
		if lines.len < 3 {
			continue
		}
		info := lines[1].fields()
		result := lines[2].fields()
		pid := info.filter(it.starts_with('pid='))[0] or { continue }
		reason := result.filter(it.starts_with('reason='))[0] or { continue }
		status := result.filter(it.starts_with('status='))[0] or { continue }
		if 'process=${package_id}' in result && pid[4..].bytes().all(it.is_digit()) && pid.len > 4 {
			exits << AndroidExit{lines[1].trim_space(), pid[4..], reason[7..], status[7..]}
		}
	}
	return exits
}

fn android_exit_result(base []string, package_id string, pid string, before string, have_before bool) !int {
	if pid == '' && !have_before {
		android_exit_logs(base, package_id, '')
		return error('Android app disappeared before logcat attached and no exit history was available; inspect adb logcat')
	}
	old := android_exits(before, package_id).map(it.key)
	for _ in 0 .. 4 {
		code, output := capture_with_timeout(android_exit_info(base, package_id), 3 * time.second)
		if code == 130 {
			return 130
		}
		for report in android_exits(output, package_id) {
			if (pid != '' && pid != report.pid) || report.key in old {
				continue
			}
			if report.reason == '1' && report.status == '0' {
				return 0
			}
			android_exit_logs(base, package_id, report.pid)
			return error('Android app exited unexpectedly (PID ${report.pid}, reason ${report.reason}, status ${report.status})')
		}
		time.sleep(150 * time.millisecond)
	}
	android_exit_logs(base, package_id, pid)
	return error('Android app disappeared without a confirmed exit; inspect adb logcat and check the device connection')
}

fn android_exit_logs(base []string, package_id string, pid string) {
	mut args := base.clone()
	args << ['logcat', '-d', '-t', '80']
	if pid == '' {
		args << ['-b', 'crash']
	} else {
		args << '--pid=${pid}'
	}
	code, output := capture_with_timeout(args, 3 * time.second)
	if code != 0 {
		return
	}
	logs := if pid == '' {
		// Without a PID, do not dump other apps' crash logs.
		output.split_into_lines().filter(it.contains('Process: ${package_id},')
			|| it.contains('>>> ${package_id} <<<')).join('\n')
	} else {
		output.trim_space()
	}
	if logs != '' {
		eprintln(logs)
	}
}

fn android_pid(base []string, package_id string) !string {
	code, output := capture_with_timeout([...base, 'shell', 'pidof', '-s', package_id], 3 * time.second)
	pid := output.trim_space()
	if code == 1 && pid == '' {
		return ''
	}
	if code == 130 {
		return error_with_code('Android run interrupted', 130)
	}
	if code != 0 || pid == '' || !pid.bytes().all(it.is_digit()) {
		return error('cannot query the Android app PID; check the device connection: ${pid}')
	}
	return pid
}

fn follow_android(o Opts, base []string, package_id string, before string, have_before bool) !int {
	pid := android_pid(base, package_id) or {
		if err.code() == 130 { return 130 }
		return err
	}
	if pid == '' {
		return android_exit_result(base, package_id, '', before, have_before)
	}
	exe := find_exe(base[0]) or { return error('adb not found') }
	mut log := supervised_process(exe, [...base[1..], 'logcat', '--pid=${pid}'], false)
	log.run()
	defer {
		if log.is_alive() {
			stop_process_tree(mut log)
		}
		log.wait()
		log.close()
	}
	sw := time.new_stopwatch()
	for C.volery_interrupted() == 0 {
		if o.timeout > 0 && sw.elapsed() >= i64(o.timeout) * time.second {
			return 124
		}
		now := android_pid(base, package_id) or {
			if err.code() == 130 { return 130 }
			return err
		}
		if now == '' {
			return android_exit_result(base, package_id, pid, before, have_before)
		}
		if now != pid {
			return error('Android restarted the app (PID ${pid} → ${now})')
		}
		if !log.is_alive() {
			return error('adb logcat stopped; check the device connection')
		}
		time.sleep(250 * time.millisecond)
	}
	return 130
}
