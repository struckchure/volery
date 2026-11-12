// Fixture for log_test.v: installs the default stderr sink and logs one
// message per level, plus guarded debug work. log_test.v builds it with and
// without `-d volery_log_max_info` and with bad environment filters.
import volery.pkg.log as vlog

const log = vlog.target('fixture')

fn main() {
	vlog.install(level: .trace) or { panic(err) }
	log.error('m-error')
	log.warn('m-warn')
	log.info('m-info')
	log.debug('m-debug')
	log.trace('m-trace')
	if log.enabled(.debug) {
		println('debug-guard-ran')
	}
	println('max_info=${!log.enabled(.debug)}')
}
