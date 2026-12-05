// volery.internal.spirv_cross: SPIR-V to MSL, HLSL and GLSL with
// SPIRV-Cross (vendor/SPIRV-Cross, KhronosGroup, Apache-2.0), through its C
// API, plus volery_spirv_cross.cc for the one query that API lacks. Only
// `shader` may import this module (docs/modules.md allowlist).
//
// The static libraries and the glue object are built by
// `v run tools/deps.vsh --spirv` into vendor/bin/spirv/<id>/
// (vendor/README.md); keep the directory below in step with `spirv_libs`
// in tools/deps.vsh. They are C++: programs that import this module link
// the C++ runtime.
//
// Ownership: a Context owns everything made from it (parsed IR, compilers,
// resource lists, strings) until `free`. One context is used by one thread
// at a time; separate contexts may run on separate threads.
module spirv_cross

#flag -I @DIR
#flag -I @DIR/../../vendor/bin/spirv/144a88fb/include
#flag @DIR/../../vendor/bin/spirv/144a88fb/volery_spirv_cross.o
#flag @DIR/../../vendor/bin/spirv/144a88fb/lib/libspirv-cross-c.a
#flag @DIR/../../vendor/bin/spirv/144a88fb/lib/libspirv-cross-msl.a
#flag @DIR/../../vendor/bin/spirv/144a88fb/lib/libspirv-cross-hlsl.a
#flag @DIR/../../vendor/bin/spirv/144a88fb/lib/libspirv-cross-glsl.a
#flag @DIR/../../vendor/bin/spirv/144a88fb/lib/libspirv-cross-core.a
#flag darwin -lc++
#flag ios -lc++
#flag linux -lstdc++ -lm
#flag windows -lstdc++

#include "spirv_cross/spirv_cross_c.h"
#include "volery_spirv_cross.h"

pub struct C.spvc_context_s {}

pub struct C.spvc_parsed_ir_s {}

pub struct C.spvc_compiler_s {}

pub struct C.spvc_compiler_options_s {}

pub struct C.spvc_resources_s {}

pub struct C.spvc_type_s {}

@[typedef]
pub struct C.spvc_reflected_resource {
pub:
	id           u32
	base_type_id u32
	type_id      u32
	name         &char
}

@[typedef]
pub struct C.spvc_combined_image_sampler {
pub:
	combined_id u32
	image_id    u32
	sampler_id  u32
}

@[typedef]
pub struct C.spvc_entry_point {
pub:
	execution_model int
	name            &char
}

fn C.spvc_context_create(ctx &&C.spvc_context_s) int
fn C.spvc_context_destroy(ctx &C.spvc_context_s)
fn C.spvc_context_get_last_error_string(ctx &C.spvc_context_s) &char
fn C.spvc_context_parse_spirv(ctx &C.spvc_context_s, words &u32, n uint, ir &&C.spvc_parsed_ir_s) int
fn C.spvc_context_create_compiler(ctx &C.spvc_context_s, backend int, ir &C.spvc_parsed_ir_s, mode int, out &&C.spvc_compiler_s) int
fn C.spvc_compiler_create_compiler_options(c &C.spvc_compiler_s, out &&C.spvc_compiler_options_s) int
fn C.spvc_compiler_options_set_bool(o &C.spvc_compiler_options_s, option int, value bool) int
fn C.spvc_compiler_options_set_uint(o &C.spvc_compiler_options_s, option int, value u32) int
fn C.spvc_compiler_install_compiler_options(c &C.spvc_compiler_s, o &C.spvc_compiler_options_s) int
fn C.spvc_compiler_compile(c &C.spvc_compiler_s, source &&char) int
fn C.spvc_compiler_flatten_buffer_block(c &C.spvc_compiler_s, id u32) int
fn C.spvc_compiler_create_shader_resources(c &C.spvc_compiler_s, out &&C.spvc_resources_s) int
fn C.spvc_resources_get_resource_list_for_type(r &C.spvc_resources_s, typ int, list &&C.spvc_reflected_resource, count &uint) int
fn C.spvc_compiler_set_decoration(c &C.spvc_compiler_s, id u32, decoration int, arg u32)
fn C.spvc_compiler_get_decoration(c &C.spvc_compiler_s, id u32, decoration int) u32
fn C.spvc_compiler_has_decoration(c &C.spvc_compiler_s, id u32, decoration int) bool
fn C.spvc_compiler_set_name(c &C.spvc_compiler_s, id u32, name &char)
fn C.spvc_compiler_get_name(c &C.spvc_compiler_s, id u32) &char
fn C.spvc_compiler_get_member_name(c &C.spvc_compiler_s, id u32, index u32) &char
fn C.spvc_compiler_get_entry_points(c &C.spvc_compiler_s, list &&C.spvc_entry_point, count &uint) int
fn C.spvc_compiler_get_execution_model(c &C.spvc_compiler_s) int
fn C.spvc_compiler_get_execution_mode_argument_by_index(c &C.spvc_compiler_s, mode int, index u32) u32
fn C.spvc_compiler_get_buffer_block_decorations(c &C.spvc_compiler_s, id u32, decorations &&i32, count &uint) int
fn C.spvc_compiler_build_combined_image_samplers(c &C.spvc_compiler_s) int
fn C.spvc_compiler_get_combined_image_samplers(c &C.spvc_compiler_s, list &&C.spvc_combined_image_sampler, count &uint) int
fn C.spvc_compiler_get_type_handle(c &C.spvc_compiler_s, id u32) &C.spvc_type_s
fn C.spvc_type_get_basetype(t &C.spvc_type_s) int
fn C.spvc_type_get_vector_size(t &C.spvc_type_s) u32
fn C.spvc_type_get_columns(t &C.spvc_type_s) u32
fn C.spvc_type_get_num_array_dimensions(t &C.spvc_type_s) u32
fn C.spvc_type_get_array_dimension(t &C.spvc_type_s, dim u32) u32
fn C.spvc_type_get_num_member_types(t &C.spvc_type_s) u32
fn C.spvc_type_get_member_type(t &C.spvc_type_s, index u32) u32
fn C.spvc_type_get_image_sampled_type(t &C.spvc_type_s) u32
fn C.spvc_type_get_image_dimension(t &C.spvc_type_s) int
fn C.spvc_type_get_image_is_depth(t &C.spvc_type_s) bool
fn C.spvc_type_get_image_arrayed(t &C.spvc_type_s) bool
fn C.spvc_type_get_image_multisampled(t &C.spvc_type_s) bool
fn C.spvc_type_get_image_storage_format(t &C.spvc_type_s) int
fn C.spvc_compiler_get_declared_struct_size_runtime_array(c &C.spvc_compiler_s, t &C.spvc_type_s, array_size uint, size &uint) int
fn C.spvc_compiler_get_declared_struct_member_size(c &C.spvc_compiler_s, t &C.spvc_type_s, index u32, size &uint) int
fn C.spvc_compiler_type_struct_member_offset(c &C.spvc_compiler_s, t &C.spvc_type_s, index u32, offset &u32) int
fn C.spvc_compiler_type_struct_member_array_stride(c &C.spvc_compiler_s, t &C.spvc_type_s, index u32, stride &u32) int
fn C.spvc_compiler_type_struct_member_matrix_stride(c &C.spvc_compiler_s, t &C.spvc_type_s, index u32, stride &u32) int
fn C.volery_spvc_comparison_ids(words &u32, n uint, out &u32, max int, err &char, err_len uint) int

// Backend is a SPIRV-Cross output language (spvc_backend).
pub enum Backend {
	glsl = 1
	hlsl = 2
	msl  = 3
}

// ResourceType is a kind of shader resource (spvc_resource_type).
pub enum ResourceType {
	uniform_buffer   = 1
	storage_buffer   = 2
	stage_input      = 3
	stage_output     = 4
	storage_image    = 6
	sampled_image    = 7
	separate_image   = 10
	separate_sampler = 11
}

// BaseType is a type's scalar or opaque kind (spvc_basetype).
pub enum BaseType {
	unknown        = 0
	void           = 1
	boolean        = 2
	int8           = 3
	uint8          = 4
	int16          = 5
	uint16         = 6
	int32          = 7
	uint32         = 8
	int64          = 9
	uint64         = 10
	atomic_counter = 11
	fp16           = 12
	fp32           = 13
	fp64           = 14
	struct         = 15
	image          = 16
	sampled_image  = 17
	sampler        = 18
}

// Compiler options used by volery (spvc_compiler_option).
pub const option_emit_line_directives = 37 | 0x1000000

pub const option_glsl_version = 8 | 0x2000000

pub const option_glsl_es = 9 | 0x2000000

pub const option_glsl_vulkan_semantics = 10 | 0x2000000

pub const option_glsl_es_default_float_precision_highp = 11 | 0x2000000

pub const option_glsl_es_default_int_precision_highp = 12 | 0x2000000

pub const option_glsl_enable_420pack = 7 | 0x2000000

pub const option_glsl_support_nonzero_base_instance = 5 | 0x2000000

pub const option_glsl_emit_ubo_as_plain_uniforms = 35 | 0x2000000

pub const option_hlsl_shader_model = 13 | 0x4000000

pub const option_hlsl_point_size_compat = 14 | 0x4000000

pub const option_hlsl_support_nonzero_base = 16 | 0x4000000

pub const option_msl_version = 17 | 0x8000000

pub const option_msl_platform = 31 | 0x8000000

pub const option_msl_argument_buffers = 32 | 0x8000000

pub const option_msl_argument_buffers_tier = 84 | 0x8000000

pub const option_msl_enable_decoration_binding = 49 | 0x8000000

// SPIR-V enum values used by volery.
pub const decoration_binding = 33

pub const decoration_descriptor_set = 34

pub const decoration_location = 30

pub const decoration_non_writable = 24

pub const decoration_non_readable = 25

pub const execution_model_vertex = 0

pub const execution_model_fragment = 4

pub const execution_model_glcompute = 5

// execution_mode_local_size is SpvExecutionModeLocalSize.
pub const execution_mode_local_size = 17

pub const dim_2d = 1

pub const dim_3d = 2

pub const dim_cube = 3

pub const msl_platform_ios = 0

pub const msl_platform_macos = 1

// Context is a SPIRV-Cross context and everything allocated from it.
pub struct Context {
mut:
	ctx &C.spvc_context_s = unsafe { nil }
}

// Compiler is one backend compiler over a parsed module.
pub struct Compiler {
	ctx &C.spvc_context_s  = unsafe { nil }
	c   &C.spvc_compiler_s = unsafe { nil }
}

// Resource is a reflected resource (variable id, its types, its name).
pub struct Resource {
pub:
	id           u32
	base_type_id u32
	type_id      u32
	name         string
}

// Type is a SPIR-V type handle owned by its compiler.
pub struct Type {
	c &C.spvc_compiler_s = unsafe { nil }
	t &C.spvc_type_s     = unsafe { nil }
}

// CombinedSampler is a combined image-sampler SPIRV-Cross created.
pub struct CombinedSampler {
pub:
	combined_id u32
	image_id    u32
	sampler_id  u32
}

// new_context makes a context.
pub fn new_context() !Context {
	mut ctx := &C.spvc_context_s(unsafe { nil })
	if C.spvc_context_create(&ctx) != 0 {
		return error('spirv_cross: spvc_context_create failed')
	}
	return Context{
		ctx: ctx
	}
}

// free releases the context and everything made from it.
pub fn (mut x Context) free() {
	if x.ctx != unsafe { nil } {
		C.spvc_context_destroy(x.ctx)
		x.ctx = unsafe { nil }
	}
}

fn (x Context) err(what string) IError {
	return error('spirv_cross: ${what}: ${unsafe { cstring_to_vstring(C.spvc_context_get_last_error_string(x.ctx)) }}')
}

// compiler parses `words` and makes a `backend` compiler over them.
pub fn (x Context) compiler(words []u32, backend Backend) !Compiler {
	mut ir := &C.spvc_parsed_ir_s(unsafe { nil })
	if C.spvc_context_parse_spirv(x.ctx, words.data, uint(words.len), &ir) != 0 {
		return x.err('parse')
	}
	mut c := &C.spvc_compiler_s(unsafe { nil })
	// 1 = SPVC_CAPTURE_MODE_TAKE_OWNERSHIP: each IR is parsed for one compiler.
	if C.spvc_context_create_compiler(x.ctx, int(backend), ir, 1, &c) != 0 {
		return x.err('create compiler')
	}
	return Compiler{
		ctx: x.ctx
		c:   c
	}
}

fn (c Compiler) err(what string) IError {
	return Context{
		ctx: c.ctx
	}.err(what)
}

// Option is one compiler option: a bool or uint value.
pub struct Option {
pub:
	option int
	value  u32
	is_int bool
}

// set_options installs `opts` over the compiler's current options.
pub fn (c Compiler) set_options(opts []Option) ! {
	mut o := &C.spvc_compiler_options_s(unsafe { nil })
	if C.spvc_compiler_create_compiler_options(c.c, &o) != 0 {
		return c.err('create options')
	}
	for opt in opts {
		r := if opt.is_int {
			C.spvc_compiler_options_set_uint(o, opt.option, opt.value)
		} else {
			C.spvc_compiler_options_set_bool(o, opt.option, opt.value != 0)
		}
		if r != 0 {
			return c.err('set option ${opt.option:x}')
		}
	}
	if C.spvc_compiler_install_compiler_options(c.c, o) != 0 {
		return c.err('install options')
	}
}

// compile returns the compiled source.
pub fn (c Compiler) compile() !string {
	mut src := &char(unsafe { nil })
	if C.spvc_compiler_compile(c.c, &src) != 0 {
		return c.err('compile')
	}
	return unsafe { cstring_to_vstring(src) }
}

// resources lists the shader's resources of `typ`, in SPIRV-Cross's order.
pub fn (c Compiler) resources(typ ResourceType) ![]Resource {
	mut r := &C.spvc_resources_s(unsafe { nil })
	if C.spvc_compiler_create_shader_resources(c.c, &r) != 0 {
		return c.err('shader resources')
	}
	mut list := &C.spvc_reflected_resource(unsafe { nil })
	mut n := uint(0)
	if C.spvc_resources_get_resource_list_for_type(r, int(typ), &list, &n) != 0 {
		return c.err('resource list')
	}
	mut out := []Resource{cap: int(n)}
	for i in 0 .. int(n) {
		e := unsafe { list[i] }
		out << Resource{
			id:           e.id
			base_type_id: e.base_type_id
			type_id:      e.type_id
			name:         unsafe { cstring_to_vstring(e.name) }
		}
	}
	return out
}

// flatten_buffer_block flattens a uniform block into one array (GL plain uniforms).
pub fn (c Compiler) flatten_buffer_block(id u32) ! {
	if C.spvc_compiler_flatten_buffer_block(c.c, id) != 0 {
		return c.err('flatten buffer block')
	}
}

// set_decoration sets a decoration of `id`.
pub fn (c Compiler) set_decoration(id u32, decoration int, arg u32) {
	C.spvc_compiler_set_decoration(c.c, id, decoration, arg)
}

// decoration returns a decoration of `id` (0 when unset).
pub fn (c Compiler) decoration(id u32, decoration int) u32 {
	return C.spvc_compiler_get_decoration(c.c, id, decoration)
}

// has_decoration reports whether `id` has `decoration`.
pub fn (c Compiler) has_decoration(id u32, decoration int) bool {
	return C.spvc_compiler_has_decoration(c.c, id, decoration)
}

// set_name renames `id` in the output.
pub fn (c Compiler) set_name(id u32, name string) {
	C.spvc_compiler_set_name(c.c, id, &char(name.str))
}

// name is the id's name, '' when it has none.
pub fn (c Compiler) name(id u32) string {
	return unsafe { cstring_to_vstring(C.spvc_compiler_get_name(c.c, id)) }
}

// fallback_name is SPIRV-Cross's name for an unnamed id (`_<id>`).
pub fn fallback_name(id u32) string {
	return '_${id}'
}

// member_name is the name of member `index` of struct type `type_id`.
pub fn (c Compiler) member_name(type_id u32, index u32) string {
	return unsafe { cstring_to_vstring(C.spvc_compiler_get_member_name(c.c, type_id, index)) }
}

// execution_model is the stage (a SPIR-V execution model) of the entry point.
pub fn (c Compiler) execution_model() int {
	return C.spvc_compiler_get_execution_model(c.c)
}

// local_size returns a compute shader's workgroup size (the `LocalSize`
// execution mode's x, y, z).
pub fn (c Compiler) local_size() [3]int {
	return [
		int(C.spvc_compiler_get_execution_mode_argument_by_index(c.c, execution_mode_local_size, 0)),
		int(C.spvc_compiler_get_execution_mode_argument_by_index(c.c, execution_mode_local_size, 1)),
		int(C.spvc_compiler_get_execution_mode_argument_by_index(c.c, execution_mode_local_size, 2)),
	]!
}

// entry_point is the name of the entry point of the compiler's execution
// model (the first such, as sokol-shdc takes it).
pub fn (c Compiler) entry_point() !string {
	mut list := &C.spvc_entry_point(unsafe { nil })
	mut n := uint(0)
	if C.spvc_compiler_get_entry_points(c.c, &list, &n) != 0 {
		return c.err('entry points')
	}
	model := c.execution_model()
	for i in 0 .. int(n) {
		e := unsafe { list[i] }
		if e.execution_model == model {
			return unsafe { cstring_to_vstring(e.name) }
		}
	}
	return ''
}

// buffer_block_has reports whether a buffer block's flags include
// `decoration` (get_buffer_block_flags in the C++ API).
pub fn (c Compiler) buffer_block_has(id u32, decoration int) !bool {
	mut list := &i32(unsafe { nil })
	mut n := uint(0)
	if C.spvc_compiler_get_buffer_block_decorations(c.c, id, &list, &n) != 0 {
		return c.err('buffer block decorations')
	}
	for i in 0 .. int(n) {
		if unsafe { list[i] } == decoration {
			return true
		}
	}
	return false
}

// build_combined_image_samplers creates a combined image-sampler for each texture and sampler used together.
pub fn (c Compiler) build_combined_image_samplers() ! {
	if C.spvc_compiler_build_combined_image_samplers(c.c) != 0 {
		return c.err('build combined image samplers')
	}
}

// combined_image_samplers lists the combined image-samplers built by `build_combined_image_samplers`.
pub fn (c Compiler) combined_image_samplers() ![]CombinedSampler {
	mut list := &C.spvc_combined_image_sampler(unsafe { nil })
	mut n := uint(0)
	if C.spvc_compiler_get_combined_image_samplers(c.c, &list, &n) != 0 {
		return c.err('combined image samplers')
	}
	mut out := []CombinedSampler{cap: int(n)}
	for i in 0 .. int(n) {
		e := unsafe { list[i] }
		out << CombinedSampler{e.combined_id, e.image_id, e.sampler_id}
	}
	return out
}

// type_of returns the type with id `id`.
pub fn (c Compiler) type_of(id u32) Type {
	return Type{
		c: c.c
		t: C.spvc_compiler_get_type_handle(c.c, id)
	}
}

// base_type is the scalar or opaque kind.
pub fn (t Type) base_type() BaseType {
	return unsafe { BaseType(C.spvc_type_get_basetype(t.t)) }
}

// vector_size is the number of vector components (1 for scalars).
pub fn (t Type) vector_size() u32 {
	return C.spvc_type_get_vector_size(t.t)
}

// columns is the number of matrix columns (1 for vectors).
pub fn (t Type) columns() u32 {
	return C.spvc_type_get_columns(t.t)
}

// array lists the array dimensions (0 for a runtime array).
pub fn (t Type) array() []u32 {
	n := C.spvc_type_get_num_array_dimensions(t.t)
	mut out := []u32{cap: int(n)}
	for i in 0 .. n {
		out << C.spvc_type_get_array_dimension(t.t, i)
	}
	return out
}

// member_types lists a struct's member type ids.
pub fn (t Type) member_types() []u32 {
	n := C.spvc_type_get_num_member_types(t.t)
	mut out := []u32{cap: int(n)}
	for i in 0 .. n {
		out << C.spvc_type_get_member_type(t.t, i)
	}
	return out
}

// image_sampled_type is the scalar type id an image samples to.
pub fn (t Type) image_sampled_type() u32 {
	return C.spvc_type_get_image_sampled_type(t.t)
}

// image_dim is an image's SPIR-V dimension (`dim_2d`, `dim_3d`, `dim_cube`).
pub fn (t Type) image_dim() int {
	return C.spvc_type_get_image_dimension(t.t)
}

// image_is_depth reports whether an image is declared as a depth image.
pub fn (t Type) image_is_depth() bool {
	return C.spvc_type_get_image_is_depth(t.t)
}

// image_arrayed reports whether an image is an array.
pub fn (t Type) image_arrayed() bool {
	return C.spvc_type_get_image_arrayed(t.t)
}

// image_multisampled reports whether an image is multisampled.
pub fn (t Type) image_multisampled() bool {
	return C.spvc_type_get_image_multisampled(t.t)
}

// image_format is a storage image's SPIR-V image format.
pub fn (t Type) image_format() int {
	return C.spvc_type_get_image_storage_format(t.t)
}

// struct_size_runtime_array is a struct's declared size with a trailing runtime array of `array_size` elements.
pub fn (c Compiler) struct_size_runtime_array(t Type, array_size int) !int {
	mut n := uint(0)
	if C.spvc_compiler_get_declared_struct_size_runtime_array(c.c, t.t, uint(array_size), &n) != 0 {
		return c.err('declared struct size')
	}
	return int(n)
}

// struct_member_size is the declared size of member `index`.
pub fn (c Compiler) struct_member_size(t Type, index int) !int {
	mut n := uint(0)
	if C.spvc_compiler_get_declared_struct_member_size(c.c, t.t, u32(index), &n) != 0 {
		return c.err('declared struct member size')
	}
	return int(n)
}

// struct_member_offset is the byte offset of member `index`.
pub fn (c Compiler) struct_member_offset(t Type, index int) !int {
	mut n := u32(0)
	if C.spvc_compiler_type_struct_member_offset(c.c, t.t, u32(index), &n) != 0 {
		return c.err('struct member offset')
	}
	return int(n)
}

// struct_member_array_stride is the array stride of member `index`.
pub fn (c Compiler) struct_member_array_stride(t Type, index int) !int {
	mut n := u32(0)
	if C.spvc_compiler_type_struct_member_array_stride(c.c, t.t, u32(index), &n) != 0 {
		return c.err('struct member array stride')
	}
	return int(n)
}

// struct_member_matrix_stride is the matrix stride of member `index`.
pub fn (c Compiler) struct_member_matrix_stride(t Type, index int) !int {
	mut n := u32(0)
	if C.spvc_compiler_type_struct_member_matrix_stride(c.c, t.t, u32(index), &n) != 0 {
		return c.err('struct member matrix stride')
	}
	return int(n)
}

// comparison_ids returns the image and sampler ids SPIRV-Cross finds used
// for depth comparison, set up as sokol-shdc's reflection compiler is
// (volery_spirv_cross.h).
pub fn comparison_ids(words []u32) ![]u32 {
	mut buf := []u32{len: 64}
	mut err := []u8{len: 512}
	mut n := C.volery_spvc_comparison_ids(words.data, uint(words.len), buf.data, buf.len,
		&char(err.data), uint(err.len))
	if n > buf.len {
		buf = []u32{len: n}
		n = C.volery_spvc_comparison_ids(words.data, uint(words.len), buf.data, buf.len,
			&char(err.data), uint(err.len))
	}
	if n < 0 {
		return error('spirv_cross: ${unsafe { cstring_to_vstring(&char(err.data)) }}')
	}
	return buf[..n].clone()
}
