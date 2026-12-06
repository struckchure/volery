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
	c.check([...base, 'shell', 'am', 'start', '-W', '-n', '${a.id}/.VoleryActivity'],
		RunOpts{ timeout: 45 })!
	if c.dry_run {
		println('Would follow logcat for the app PID until exit or Ctrl-C')
		return 0
	}
	return follow_android(o, base, a.id)
}

fn follow_android(o Opts, base []string, package_id string) !int {
	status, output := capture([...base, 'shell', 'pidof', '-s', package_id])
	pid := output.trim_space()
	if status == 1 && pid == '' {
		println('The activity launched and exited before logcat attached.')
		return 0
	}
	if status != 0 || pid == '' || !pid.bytes().all(it.is_digit()) {
		return error('app did not stay running; inspect `adb logcat -d`')
	}
	exe := find_exe(base[0]) or { return error('adb not found') }
	mut log := os.new_process(exe)
	log.use_pgroup = true
	log.set_args([...base[1..], 'logcat', '--pid=${pid}'])
	log.run()
	defer {
		if log.is_alive() {
			log.signal_pgkill()
		}
		log.wait()
		log.close()
	}
	sw := time.new_stopwatch()
	for C.volery_interrupted() == 0 {
		if o.timeout > 0 && sw.elapsed() >= i64(o.timeout) * time.second {
			return 124
		}
		code, now := capture([...base, 'shell', 'pidof', '-s', package_id])
		if code != 0 || now.trim_space() != pid {
			return 0
		}
		if !log.is_alive() {
			return error('adb logcat stopped; check the device connection')
		}
		time.sleep(250 * time.millisecond)
	}
	return 130
}
