// Fixture module: includes vlib's sokol_gfx.h directly, with no V
// declarations, so it reaches the C file before Volery's header.
module rawsokol

#flag -I @VEXEROOT/thirdparty/sokol
#include "sokol_gfx.h"

// touch exists so the importer uses the module.
pub fn touch() int {
	return 1
}
