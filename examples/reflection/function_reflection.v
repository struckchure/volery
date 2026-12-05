// function_reflection (Bevy's `examples/reflection/function_reflection.rs`):
// functions and closures called with reflected arguments through
// `DynamicFunction`, overloads, methods taking references, and a function
// built by hand from an `ArgList` and a `SignatureInfo`.
//
// Not as in Bevy: V cannot list a function value's parameters at compile
// time, so functions are wrapped by arity (`func.function2[A, B, R]`) where
// Rust calls `into_function()`; methods are wrapped as closures; a closure
// that changes the caller's state captures a pointer to it; the
// `Option<i32>` container is a struct; `println` stands in for `dbg!`.
import volery.pkg.reflect.func

fn add(left int, right int) int {
	return left + right
}

// stringify is Bevy's generic `stringify::<T>`.
fn stringify[T](value T) string {
	return value.str()
}

struct Data {
mut:
	value string
}

fn (mut d Data) set_value(value string) {
	d.value = value
}

fn (d &Data) get_value() &string {
	return &d.value
}

// Slot holds Bevy's `Option<i32>` (V generics take no pointer to an
// option, so the container is a struct).
struct Slot {
mut:
	value ?int
}

fn get_or_insert(value int, mut container Slot) int {
	if container.value == none {
		container.value = value
	}
	return container.value or { 0 }
}

fn main() {
	// Calling a function directly.
	assert add(2, 2) == 4

	// The same function as a `DynamicFunction`, called with an `ArgList`.
	function := func.function2[int, int, int](add).with_name('function_reflection::add')
	println(function)
	args := func.ArgList.new().with_owned(2).with_owned(2)
	return_value := function.call(args)!
	println(return_value)
	assert return_value.try_take[int]()! == 4

	// Closures capture their environment.
	minimum := 5
	clamp := func.function1[int, int](fn [minimum] (value int) int {
		return if value > minimum { value } else { minimum }
	})
	println(clamp)
	assert clamp.call(func.ArgList.new().with_owned(2))!.try_take[int]()! == 5

	// A closure that changes what it captured is a `DynamicFunctionMut`.
	mut count := 0
	count_ptr := &count
	increment := func.action1[int](fn [count_ptr] (amount int) {
		unsafe {
			*count_ptr += amount
		}
	})
	println(increment)
	println(increment.call_once(func.ArgList.new().with_owned(5))!)
	assert count == 5

	// Generic functions are wrapped per instance.
	stringify_int := func.function1[int, string](stringify[int])
	assert stringify_int.call(func.ArgList.new().with_owned(123))!.try_take[string]()! == '123'

	// Overloads: one function, several signatures.
	overloaded := stringify_int.with_overload(func.function1[f32, string](stringify[f32]))
	assert overloaded.call(func.ArgList.new().with_owned(f32(1.23)))!.try_take[string]()! == '1.23'
	sum := func.function0[int](fn () int {
		return 0
	}).with_overload(func.function1[int, int](fn (a int) int {
		return a
	})).with_overload(func.function2[int, int, int](fn (a int, b int) int {
		return a + b
	})).with_overload(func.function3[int, int, int, int](fn (a int, b int, c int) int {
		return a + b + c
	}))
	assert sum.call(func.ArgList.new().with_owned(1).with_owned(2).with_owned(3))!.try_take[int]()! == 6

	// Methods take their receiver as a (mutable) reference argument.
	mut data := Data{}
	set_value := func.method_mut1[Data, string](fn (mut d Data, value string) {
		d.set_value(value)
	})
	println(set_value)
	println(set_value.call(func.ArgList.new().with_mut(&data).with_owned('Hello, world!'))!)
	assert data.value == 'Hello, world!'
	get_value := func.method_ref0[Data, string](fn (d &Data) &string {
		return d.get_value()
	})
	println(get_value)
	value := get_value.call(func.ArgList.new().with_ref(&data))!.try_downcast_ref[string]() or {
		panic('expected a string')
	}
	assert *value == 'Hello, world!'

	// A function built by hand: its body takes the arguments from the list.
	get_or_insert_function := func.DynamicFunction.new(fn (mut args func.ArgList) !func.Return {
		value := args.take[int]()!
		mut container := args.take_mut[Slot]()!
		return func.Return.owned[int](get_or_insert(value, mut container))
	}, func.SignatureInfo.named('my_crate::get_or_insert').with_arg[int]('value', .owned).with_arg[Slot]('container',
		.ref_mut).with_return[int]())
	println(get_or_insert_function)
	mut container := Slot{}
	first := get_or_insert_function.call(func.ArgList.new().with_owned(5).with_mut(&container))!
	assert first.try_take[int]()! == 5
	second := get_or_insert_function.call(func.ArgList.new().with_owned(500).with_mut(&container))!
	assert second.try_take[int]()! == 5
	println('function_reflection: all calls returned what Bevy asserts')
}
