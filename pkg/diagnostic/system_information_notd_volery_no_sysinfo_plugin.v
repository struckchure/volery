module diagnostic

import sync.stdatomic
import time
import volery.pkg.app
import volery.pkg.ecs
import volery.internal.sysinfo

// Bevy's `sysinfo_plugin` feature, on by default; `-d
// volery_no_sysinfo_plugin` swaps this file for
// system_information_d_volery_no_sysinfo_plugin.v.

const bytes_to_gib = 1.0 / 1024.0 / 1024.0 / 1024.0

// sample_interval is how often the sampler measures (sysinfo's
// `MINIMUM_CPU_UPDATE_INTERVAL`).
const sample_interval = 200 * time.millisecond

// SystemInfo describes the machine (Bevy's resource of the same name),
// added by `DiagnosticsPlugin` and logged once.
pub struct SystemInfo {
pub:
	os         string
	kernel     string
	cpu        string
	core_count string
	memory     string
}

// SystemInfo.new reads the machine's description; missing values are
// `not available`, as in Bevy.
pub fn SystemInfo.new() SystemInfo {
	na := 'not available'
	memory := if total := sysinfo.total_memory() {
		'${f64(total) * bytes_to_gib:.1f} GiB'
	} else {
		na
	}
	return SystemInfo{
		os:         sysinfo.os_version() or { na }
		kernel:     sysinfo.kernel_version() or { na }
		cpu:        sysinfo.cpu_brand() or { na }
		core_count: if n := sysinfo.physical_core_count() { n.str() } else { na }
		memory:     memory
	}
}

// str returns Bevy's `{:?}` form, on one line.
pub fn (i SystemInfo) str() string {
	return 'SystemInfo { os: "${i.os}", kernel: "${i.kernel}", cpu: "${i.cpu}", core_count: "${i.core_count}", memory: "${i.memory}" }'
}

fn init_system_info(mut a app.App) {
	if a.world().contains_resource[SystemInfo]() {
		return
	}
	info := SystemInfo.new()
	logger.info('${info}')
	a.insert_resource(info)
}

// SystemInformationDiagnosticsPlugin measures system and process CPU and
// memory use (Bevy's plugin of the same name). A thread samples every
// 200 ms; `Update` moves the samples into the diagnostics.
pub struct SystemInformationDiagnosticsPlugin {}

// Paths of the system-information diagnostics (Bevy's constants).
pub const system_cpu_usage = DiagnosticPath{'system/cpu_usage'}
pub const system_mem_usage = DiagnosticPath{'system/mem_usage'}
pub const process_cpu_usage = DiagnosticPath{'process/cpu_usage'}
pub const process_mem_usage = DiagnosticPath{'process/mem_usage'}

// build adds the setup and reading systems and stops the sampler when the
// app shuts down.
pub fn (p SystemInformationDiagnosticsPlugin) build(mut a app.App) {
	ensure_store(mut a)
	a.add_systems(app.startup, ecs.system(SetupSysinfo{}))
	a.add_systems(app.update, ecs.system(ReadSysinfo{}))
	a.add_shutdown_hook('volery.diagnostic.sysinfo', fn (mut a app.App) {
		mut w := a.world()
		if w.contains_resource[SysinfoTask]() {
			mut res := w.resource_mut[SysinfoTask]()
			mut task := res.bypass()
			task.stop()
		}
	}) or {}
}

// SysinfoRefreshData is one sample.
struct SysinfoRefreshData {
	system_cpu_usage  f64
	system_mem_usage  f64
	process_cpu_usage f64
	process_mem_usage f64
}

// SysinfoTask is the sampler's channel and flags (Bevy's `SysinfoTask`).
// The thread itself is not kept: a `thread` field would reach the ECS's
// compile-time walk over resource fields, which cannot visit it. `stop`
// sets `stopped` and waits, at most a second, for the sampler to set
// `done`.
struct SysinfoTask {
mut:
	samples chan SysinfoRefreshData
	stopped &u64 = unsafe { nil }
	done    &u64 = unsafe { nil }
	running bool
}

fn (mut t SysinfoTask) stop() {
	if !t.running {
		return
	}
	t.running = false
	stdatomic.store_u64(t.stopped, 1)
	deadline := time.sys_mono_now() + u64(time.second)
	for stdatomic.load_u64(t.done) == 0 && time.sys_mono_now() < deadline {
		time.sleep(5 * time.millisecond)
	}
	t.samples.close()
}

fn new_flag() &u64 {
	f := &u64(unsafe { malloc(8) })
	unsafe {
		*f = 0
	}
	return f
}

struct SetupSysinfo {
mut:
	store    ecs.ResMut[DiagnosticsStore]
	commands ecs.Commands
}

fn (mut s SetupSysinfo) run() ! {
	mut st := s.store.get_mut()
	st.add(Diagnostic.new(system_cpu_usage).with_suffix('%'))
	st.add(Diagnostic.new(system_mem_usage).with_suffix('%'))
	st.add(Diagnostic.new(process_cpu_usage).with_suffix('%'))
	st.add(Diagnostic.new(process_mem_usage).with_suffix('GiB'))
	samples := chan SysinfoRefreshData{cap: 8}
	stopped := new_flag()
	done := new_flag()
	spawn sample_loop(samples, stopped, done)
	s.commands.insert_resource(SysinfoTask{
		samples: samples
		stopped: stopped
		done:    done
		running: true
	})
}

// sample_loop measures every `sample_interval` until stopped, dropping
// samples the app has not read (the channel holds 8), and sets `done` when
// it returns.
fn sample_loop(samples chan SysinfoRefreshData, stopped &u64, done &u64) {
	defer {
		stdatomic.store_u64(done, 1)
	}
	mut cpu := sysinfo.cpu_times() or { sysinfo.CpuTimes{} }
	mut proc := sysinfo.process_cpu_time() or { 0 }
	mut last := time.sys_mono_now()
	cpus := f64(sysinfo.cpu_count())
	for stdatomic.load_u64(stopped) == 0 {
		time.sleep(sample_interval)
		if stdatomic.load_u64(stopped) != 0 {
			break
		}
		now_cpu := sysinfo.cpu_times() or { cpu }
		now_proc := sysinfo.process_cpu_time() or { proc }
		now := time.sys_mono_now()
		wall := f64(now - last)
		total := sysinfo.total_memory() or { 0 }
		used := sysinfo.used_memory() or { 0 }
		data := SysinfoRefreshData{
			system_cpu_usage:  sysinfo.cpu_usage(cpu, now_cpu)
			system_mem_usage:  if total > 0 { f64(used) / f64(total) * 100.0 } else { 0 }
			process_cpu_usage: if wall > 0 { f64(now_proc - proc) / wall * 100.0 / cpus } else { 0 }
			process_mem_usage: f64(sysinfo.process_memory() or { 0 }) * bytes_to_gib
		}
		cpu, proc, last = now_cpu, now_proc, now
		samples.try_push(data)
	}
}

struct ReadSysinfo {
mut:
	diagnostics Diagnostics
	task        ecs.ResMut[SysinfoTask] @[optional]
}

fn (mut s ReadSysinfo) run() ! {
	mut task := s.task.opt() or { return }
	for {
		mut data := SysinfoRefreshData{}
		if task.samples.try_pop(mut data) != .success {
			break
		}
		s.diagnostics.add_measurement(system_cpu_usage, data.system_cpu_usage)
		s.diagnostics.add_measurement(system_mem_usage, data.system_mem_usage)
		s.diagnostics.add_measurement(process_cpu_usage, data.process_cpu_usage)
		s.diagnostics.add_measurement(process_mem_usage, data.process_mem_usage)
	}
}
