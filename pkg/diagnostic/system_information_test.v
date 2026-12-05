module diagnostic

// Bodies are skipped in -d volery_no_sysinfo_plugin builds.

import time
import volery.pkg.app
import volery.internal.sysinfo

fn test_system_info_describes_the_machine() {
	$if !volery_no_sysinfo_plugin ? {
		info := SystemInfo.new()
		$if macos || linux || windows {
			assert info.memory.ends_with(' GiB')
			assert info.kernel != 'not available'
			assert info.cpu != 'not available'
			assert info.core_count.int() > 0
		}
		$if macos {
			assert info.os.starts_with('macOS ')
		}
		// DiagnosticsPlugin adds it.
		mut a := app.App.new()
		a.add_plugins(DiagnosticsPlugin{})
		assert a.world().contains_resource[SystemInfo]()
	}
}

fn test_cpu_usage_is_a_percentage() {
	$if !volery_no_sysinfo_plugin ? {
		before := sysinfo.cpu_times()!
		mut x := 0
		for i in 0 .. 5_000_000 {
			x += i % 7
		}
		time.sleep(20 * time.millisecond)
		after := sysinfo.cpu_times()!
		assert after.total >= before.total
		u := sysinfo.cpu_usage(before, after)
		assert u >= 0 && u <= 100, 'x=${x}'
		assert sysinfo.process_cpu_time()! > 0
		assert sysinfo.process_memory()! > 0
	}
}

// The sampler thread feeds the four diagnostics and stops at shutdown.
fn test_plugin_samples_and_stops() {
	$if !volery_no_sysinfo_plugin ? {
		mut a := app.App.new()
		a.add_plugins(SystemInformationDiagnosticsPlugin{})
		a.finish()
		a.cleanup()
		a.update() // Startup: diagnostics added, sampler started
		time.sleep(3 * sample_interval)
		a.update()
		store := a.world().resource[DiagnosticsStore]()
		for p in [system_cpu_usage, system_mem_usage, process_cpu_usage, process_mem_usage] {
			d := store.get(p)?
			assert d.history_len() > 0, p.path
		}
		mem := store.get(process_mem_usage)?.value()?
		assert mem > 0 && mem < 64
		sys_mem := store.get(system_mem_usage)?.value()?
		assert sys_mem > 0 && sys_mem <= 100
		a.shutdown()
		assert !a.world().resource[SysinfoTask]().running
	}
}
