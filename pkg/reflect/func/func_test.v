module func

struct Data {
mut:
	value string
}

fn add(left int, right int) int {
	return left + right
}

fn test_functions() {
	f := function2[int, int, int](add).with_name('add')
	assert f.call(ArgList.new().with_owned(2).with_owned(2))!.try_take[int]()! == 4
	assert f.str() == 'DynamicFunction(fn add(i32, i32) -> i32)' || f.str().contains('fn add(')
	// Wrong types and counts fail.
	f.call(ArgList.new().with_owned(2).with_owned(f32(2))) or {
		assert err.msg().contains('no overload') || err.msg().contains('expected')
	}
	f.call(ArgList.new().with_owned(2)) or { assert err.msg().contains('expected 2 arguments') }

	// Overloads by count and type.
	o := function0[int](fn () int {
		return 0
	}).with_overload(function1[int, int](fn (a int) int {
		return a
	})).with_overload(function2[int, int, int](add)).with_overload(function1[f32, string](fn (a f32) string {
		return a.str()
	}))
	assert o.call(ArgList.new().with_owned(1).with_owned(2))!.try_take[int]()! == 3
	assert o.call(ArgList.new().with_owned(f32(1.5)))!.try_take[string]()! == '1.5'
	assert o.signatures().len == 4

	// A closure changing captured state.
	mut count := 0
	p := &count
	inc := action1[int](fn [p] (amount int) {
		unsafe {
			*p += amount
		}
	})
	assert inc.call_once(ArgList.new().with_owned(5))!.is_unit()
	assert count == 5

	// Methods with references.
	mut data := Data{}
	set := method_mut1[Data, string](fn (mut d Data, v string) {
		d.value = v
	})
	set.call(ArgList.new().with_mut(&data).with_owned('Hello, world!'))!
	assert data.value == 'Hello, world!'
	get := method_ref0[Data, string](fn (d &Data) &string {
		return &d.value
	})
	r := get.call(ArgList.new().with_ref(&data))!
	got := r.try_downcast_ref[string]()?
	assert *got == 'Hello, world!'
	// A mutable reference is required where the signature says so.
	set.call(ArgList.new().with_ref(&data).with_owned('x')) or {
		assert err.msg().contains('expected ref_mut')
	}

	mut reg := FunctionRegistry{}
	reg.register(f)!
	reg.register(f) or { assert err.msg().contains('already registered') }
	assert reg.call('add', ArgList.new().with_owned(3).with_owned(4))!.try_take[int]()! == 7
	assert reg.names() == ['add']
}
