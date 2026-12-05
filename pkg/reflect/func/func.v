// Package func is Bevy's `bevy_reflect::func`: functions called with
// reflected arguments. A `DynamicFunction` takes an `ArgList` (owned values,
// references and mutable references, each with its type) and gives a
// `Return`; it may hold several overloads, picked by argument count and
// types. `FunctionRegistry` keeps functions by name.
//
// Not as in Bevy: V cannot list a function value's parameters at compile
// time, so functions are wrapped by arity (`function2[A, B, R](f)`) instead
// of Rust's `into_function`; their names are given with `with_name`. Types
// are checked by V type index and named by `reflect.type_path`.
module func

import volery.pkg.app
import volery.pkg.reflect

// Ownership is how an argument or return value is passed (Bevy's enum).
pub enum Ownership {
	owned
	ref
	ref_mut
}

// Arg is one argument: a pointer to the value and its type.
pub struct Arg {
pub:
	ownership Ownership
	type_idx  int
	type_path string
	ptr       voidptr
}

// ArgList is a function's arguments, taken in order (Bevy's `ArgList`).
pub struct ArgList {
mut:
	args []Arg
	next int
}

// ArgList.new returns an empty list.
pub fn ArgList.new() ArgList {
	return ArgList{}
}

fn owned_ptr[T](v T) voidptr {
	return unsafe { memdup(&v, int(sizeof(T))) }
}

// with_owned appends an owned value.
pub fn (l ArgList) with_owned[T](v T) ArgList {
	mut out := l
	out.args << Arg{.owned, typeof[T]().idx, reflect.type_path[T](), owned_ptr[T](v)}
	return out
}

// with_ref appends a reference.
pub fn (l ArgList) with_ref[T](v &T) ArgList {
	mut out := l
	out.args << Arg{.ref, typeof[T]().idx, reflect.type_path[T](), voidptr(v)}
	return out
}

// with_mut appends a mutable reference.
pub fn (l ArgList) with_mut[T](v &T) ArgList {
	mut out := l
	out.args << Arg{.ref_mut, typeof[T]().idx, reflect.type_path[T](), voidptr(v)}
	return out
}

// len returns the number of arguments.
pub fn (l &ArgList) len() int {
	return l.args.len
}

fn (mut l ArgList) next_arg[T](want Ownership) !Arg {
	if l.next >= l.args.len {
		return error('expected at least ${l.next + 1} arguments but received ${l.args.len}')
	}
	a := l.args[l.next]
	if a.type_idx != typeof[T]().idx {
		return error('expected `${reflect.type_path[T]()}` but received `${a.type_path}` (argument index ${l.next})')
	}
	ok := match want {
		.owned { a.ownership == .owned }
		.ref { a.ownership in [.ref, .ref_mut] }
		.ref_mut { a.ownership == .ref_mut }
	}
	if !ok {
		return error('expected ${want} value but received ${a.ownership} value (argument index ${l.next})')
	}
	l.next++
	return a
}

// take returns the next argument, owned (Bevy's `take_owned`).
pub fn (mut l ArgList) take[T]() !T {
	a := l.next_arg[T](.owned)!
	return unsafe { *(&T(a.ptr)) }
}

// take_ref returns the next argument as a reference.
pub fn (mut l ArgList) take_ref[T]() !&T {
	a := l.next_arg[T](.ref)!
	return unsafe { &T(a.ptr) }
}

// take_mut returns the next argument as a mutable reference.
pub fn (mut l ArgList) take_mut[T]() !&T {
	a := l.next_arg[T](.ref_mut)!
	return unsafe { &T(a.ptr) }
}

// ReturnKind is what a function gave back.
pub enum ReturnKind {
	unit
	owned
	ref
	ref_mut
}

// Return is a function's result (Bevy's `Return`).
pub struct Return {
pub:
	kind      ReturnKind
	type_idx  int
	type_path string
	ptr       voidptr
}

// Return.unit is the result of a function returning nothing.
pub fn Return.unit() Return {
	return Return{
		kind:      .unit
		type_path: '()'
	}
}

// Return.owned wraps an owned value.
pub fn Return.owned[T](v T) Return {
	return Return{.owned, typeof[T]().idx, reflect.type_path[T](), owned_ptr[T](v)}
}

// Return.ref wraps a reference.
pub fn Return.ref[T](v &T) Return {
	return Return{.ref, typeof[T]().idx, reflect.type_path[T](), voidptr(v)}
}

// is_unit reports whether nothing was returned.
pub fn (r Return) is_unit() bool {
	return r.kind == .unit
}

// try_take returns an owned value of type `T` (Bevy's
// `unwrap_owned().try_take::<T>()`).
pub fn (r Return) try_take[T]() !T {
	if r.kind != .owned {
		return error('expected an owned value but the function returned ${r.kind}')
	}
	if r.type_idx != typeof[T]().idx {
		return error('expected `${reflect.type_path[T]()}` but the function returned `${r.type_path}`')
	}
	return unsafe { *(&T(r.ptr)) }
}

// try_downcast_ref returns a returned reference (or owned value) as `&T`.
pub fn (r Return) try_downcast_ref[T]() ?&T {
	if r.kind == .unit || r.type_idx != typeof[T]().idx {
		return none
	}
	return unsafe { &T(r.ptr) }
}

pub fn (r Return) str() string {
	return match r.kind {
		.unit { 'Unit' }
		.owned { 'Owned(${r.type_path})' }
		.ref { 'Ref(${r.type_path})' }
		.ref_mut { 'Mut(${r.type_path})' }
	}
}

// ArgInfo describes one parameter (Bevy's struct).
pub struct ArgInfo {
pub:
	index     int
	name      string
	ownership Ownership
	type_idx  int
	type_path string
}

// SignatureInfo describes one signature (Bevy's struct).
pub struct SignatureInfo {
pub mut:
	name        string
	args        []ArgInfo
	return_path string = '()'
}

// SignatureInfo.named returns an empty signature named `name`.
pub fn SignatureInfo.named(name string) SignatureInfo {
	return SignatureInfo{
		name: name
	}
}

// with_name renames the signature.
pub fn (s SignatureInfo) with_name(name string) SignatureInfo {
	return SignatureInfo{
		...s
		name: name
	}
}

// with_arg adds a parameter of type `T`.
pub fn (s SignatureInfo) with_arg[T](name string, ownership Ownership) SignatureInfo {
	mut out := s
	out.args << ArgInfo{s.args.len, name, ownership, typeof[T]().idx, reflect.type_path[T]()}
	return out
}

// with_return sets the return type.
pub fn (s SignatureInfo) with_return[T]() SignatureInfo {
	return SignatureInfo{
		...s
		return_path: reflect.type_path[T]()
	}
}

pub fn (s SignatureInfo) str() string {
	args := s.args.map(match it.ownership {
		.owned { it.type_path }
		.ref { '&${it.type_path}' }
		.ref_mut { '&mut ${it.type_path}' }
	}).join(', ')
	return 'fn ${if s.name == '' { '_' } else { s.name }}(${args}) -> ${s.return_path}'
}

fn (s &SignatureInfo) accepts(l &ArgList) bool {
	if s.args.len != l.args.len {
		return false
	}
	for i, a in s.args {
		if a.type_idx != l.args[i].type_idx {
			return false
		}
	}
	return true
}

// FunctionBody is a wrapped function: it takes its arguments from the list.
pub type FunctionBody = fn (mut args ArgList) !Return

struct Overload {
	info SignatureInfo
	body FunctionBody = unsafe { nil }
}

// DynamicFunction is a function called with reflected arguments (Bevy's
// `DynamicFunction`); several overloads make it one function with several
// signatures.
pub struct DynamicFunction {
pub:
	name string
mut:
	overloads []Overload
}

// DynamicFunction.new wraps `body` with signature `info` (Bevy's `new`).
pub fn DynamicFunction.new(body FunctionBody, info SignatureInfo) DynamicFunction {
	return DynamicFunction{
		name:      info.name
		overloads: [Overload{info, body}]
	}
}

// with_name names the function (and its first signature when unnamed).
pub fn (f DynamicFunction) with_name(name string) DynamicFunction {
	mut overloads := f.overloads.clone()
	if overloads.len > 0 && overloads[0].info.name == '' {
		overloads[0] = Overload{overloads[0].info.with_name(name), overloads[0].body}
	}
	return DynamicFunction{
		name:      name
		overloads: overloads
	}
}

// with_overload adds the signatures of `other` (Bevy's `with_overload`).
pub fn (f DynamicFunction) with_overload(other DynamicFunction) DynamicFunction {
	mut overloads := f.overloads.clone()
	overloads << other.overloads
	return DynamicFunction{
		name:      f.name
		overloads: overloads
	}
}

// signatures returns every overload's signature (Bevy's `FunctionInfo`).
pub fn (f &DynamicFunction) signatures() []SignatureInfo {
	return f.overloads.map(it.info)
}

// call calls the overload that takes these arguments.
pub fn (f &DynamicFunction) call(args ArgList) !Return {
	for o in f.overloads {
		if o.info.accepts(&args) {
			mut l := args
			return o.body(mut l)
		}
	}
	got := args.args.map(it.type_path).join(', ')
	if f.overloads.len == 1 {
		o := f.overloads[0]
		if o.info.args.len != args.args.len {
			return error('expected ${o.info.args.len} arguments but received ${args.args.len}')
		}
	}
	return error('no overload of `${f.name}` takes (${got})')
}

pub fn (f DynamicFunction) str() string {
	sigs := f.overloads.map(it.info.str()).join(' | ')
	return 'DynamicFunction(${sigs})'
}

// DynamicFunctionMut is a function that may change what it captured
// (Bevy's `DynamicFunctionMut`): V closures capture by value, so a closure
// that changes the caller's state captures a pointer to it.
pub struct DynamicFunctionMut {
	inner DynamicFunction
}

// DynamicFunctionMut.new wraps `body`.
pub fn DynamicFunctionMut.new(body FunctionBody, info SignatureInfo) DynamicFunctionMut {
	return DynamicFunctionMut{DynamicFunction.new(body, info)}
}

// call_once calls the function (Bevy's `call_once`).
pub fn (f DynamicFunctionMut) call_once(args ArgList) !Return {
	return f.inner.call(args)
}

pub fn (f DynamicFunctionMut) str() string {
	return 'DynamicFunctionMut(${f.inner.overloads.map(it.info.str()).join(' | ')})'
}

// Arity helpers (Rust's `IntoFunction`): owned arguments, an owned result.

// function0 wraps `fn () R`.
pub fn function0[R](f fn () R) DynamicFunction {
	return DynamicFunction.new(fn [f] [R](mut _ ArgList) !Return {
		return Return.owned[R](f())
	}, SignatureInfo{}.with_return[R]())
}

// function1 wraps `fn (A) R`.
pub fn function1[A, R](f fn (A) R) DynamicFunction {
	return DynamicFunction.new(fn [f] [A, R](mut l ArgList) !Return {
		a := l.take[A]()!
		return Return.owned[R](f(a))
	}, SignatureInfo{}.with_arg[A]('arg0', .owned).with_return[R]())
}

// function2 wraps `fn (A, B) R`.
pub fn function2[A, B, R](f fn (A, B) R) DynamicFunction {
	return DynamicFunction.new(fn [f] [A, B, R](mut l ArgList) !Return {
		a := l.take[A]()!
		b := l.take[B]()!
		return Return.owned[R](f(a, b))
	}, SignatureInfo{}.with_arg[A]('arg0', .owned).with_arg[B]('arg1', .owned).with_return[R]())
}

// function3 wraps `fn (A, B, C) R`.
pub fn function3[A, B, C, R](f fn (A, B, C) R) DynamicFunction {
	return DynamicFunction.new(fn [f] [A, B, C, R](mut l ArgList) !Return {
		a := l.take[A]()!
		b := l.take[B]()!
		c := l.take[C]()!
		return Return.owned[R](f(a, b, c))
	}, SignatureInfo{}.with_arg[A]('arg0', .owned).with_arg[B]('arg1', .owned).with_arg[C]('arg2',
		.owned).with_return[R]())
}

// action1 wraps a closure `fn (A)` that changes captured state (Rust's
// `IntoFunctionMut`).
pub fn action1[A](f fn (A)) DynamicFunctionMut {
	return DynamicFunctionMut.new(fn [f] [A](mut l ArgList) !Return {
		a := l.take[A]()!
		f(a)
		return Return.unit()
	}, SignatureInfo{}.with_arg[A]('arg0', .owned))
}

// method_mut1 wraps a method taking `&mut T` and an owned `A`, returning
// nothing (`Data::set_value`).
pub fn method_mut1[T, A](f fn (mut T, A)) DynamicFunction {
	return DynamicFunction.new(fn [f] [T, A](mut l ArgList) !Return {
		mut receiver := l.take_mut[T]()!
		a := l.take[A]()!
		f(mut receiver, a)
		return Return.unit()
	}, SignatureInfo{}.with_arg[T]('self', .ref_mut).with_arg[A]('arg0', .owned))
}

// method_ref0 wraps a method taking `&T` and returning a reference
// (`Data::get_value`).
pub fn method_ref0[T, R](f fn (&T) &R) DynamicFunction {
	return DynamicFunction.new(fn [f] [T, R](mut l ArgList) !Return {
		receiver := l.take_ref[T]()!
		return Return.ref[R](f(receiver))
	}, SignatureInfo{}.with_arg[T]('self', .ref).with_return[R]())
}

// FunctionRegistry keeps functions by name (Bevy's `FunctionRegistry`).
@[heap]
pub struct FunctionRegistry {
mut:
	functions map[string]DynamicFunction
}

// register adds a named function; a name already taken fails (Bevy's
// `FunctionRegistrationError::DuplicateName`).
pub fn (mut r FunctionRegistry) register(f DynamicFunction) ! {
	if f.name == '' {
		return error('function has no name; register it with `with_name`')
	}
	if f.name in r.functions {
		return error('a function named `${f.name}` is already registered')
	}
	r.functions[f.name] = f
}

// overwrite_registration adds or replaces a named function.
pub fn (mut r FunctionRegistry) overwrite_registration(f DynamicFunction) {
	r.functions[f.name] = f
}

// get returns the function named `name`.
pub fn (r &FunctionRegistry) get(name string) ?DynamicFunction {
	return r.functions[name] or { return none }
}

// call calls the function named `name`.
pub fn (r &FunctionRegistry) call(name string, args ArgList) !Return {
	f := r.get(name) or { return error('no function named `${name}`') }
	return f.call(args)
}

// names lists the registered functions, sorted.
pub fn (r &FunctionRegistry) names() []string {
	mut out := r.functions.keys()
	out.sort()
	return out
}

// AppFunctionRegistry is the app's function registry resource (Bevy's).
pub struct AppFunctionRegistry {
pub mut:
	registry &FunctionRegistry = &FunctionRegistry{}
}

// register_function adds `f` to the app's registry (Bevy's
// `App::register_function`).
pub fn register_function(mut a app.App, f DynamicFunction) ! {
	if !a.world().contains_resource[AppFunctionRegistry]() {
		a.insert_resource(AppFunctionRegistry{})
	}
	mut res := a.world().resource[AppFunctionRegistry]()
	res.registry.register(f)!
}
