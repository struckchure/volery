// Same, with the vlib module aliased.
module log

import log as stdlog

pub fn level() string {
	return stdlog.Level.info.str()
}
