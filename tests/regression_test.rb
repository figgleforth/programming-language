require 'minitest/autorun'
require_relative '../ruby/main'
require_relative 'base_test'

class Regression_Test < Base_Test
	def test_greater_equals_regression
		out = Code.interp '2+1 >= 1'
		assert out
	end

	def test_precedence_operation_regression
		src = Code.interp '1 + 2 / 3 - 4 * 5'
		ref = Code.interp '(1 + (2 / 3)) - (4 * 5)'
		assert_equal ref, src
		assert_equal -19, src
	end

	def test_infixes_regression
		Code::COMPOUND_OPERATORS.each do |operator|
			code = "left #{operator} right"
			out  = Code.parse(code)
			assert_kind_of Code::Infix_Expr, out.first
		end
	end

	def test_self_scope_write_outside_instance_raises_regression
		assert_raises Code::Cannot_Use_Instance_Scope_Operator_Outside_Instance do
			Code.interp 'self.x := 123'
		end
		assert_raises Code::Cannot_Use_Type_Scope_Operator_Outside_Type do
			Code.interp 'Self.x := 123'
		end
	end

	def test_global_declared_then_read_bare_regression
		out = Code.interp 'Global.x := 456
		x'
		assert_equal 456, out
	end

	def test_global_declared_then_read_with_operator_regression
		out = Code.interp 'Global.y := 789
		Global.y'
		assert_equal 789, out
	end

	def test_self_scope_operator_survives_infix_lhs_regression
		# `self.x,` (nil-init) desugars the identifier and tags it with the keyword; the tag must survive
		# being the left side of the synthesized `=`.
		out = Code.parse 'self.x? ,'
		assert_kind_of Code::Nil_Init_Expr, out.first
		assert_equal 'self', out.first.left.scope_operator.value
		assert_equal 'x?', out.first.left.value
	end

	def test_assigning_false_value_regression
		out = Code.interp 'how := false
		how'
		assert_equal false, out
	end

	def test_identifier_lookup_regression
		out = Code.interp 'Backend {}, Backend'
		assert_instance_of Type, out
	end

	def test_instance_does_not_have_self_function_regression
		out = Code.interp '
		Atom {
			Self (;)
		}
		Atom()'
		refute out.has? :Self
	end

	# `Type.Self()` is deliberately not construction sugar -- it's an ordinary call to whatever `Self` resolves to (the type's own raw constructor Func), not `Type()`. No Instance is ever built, so `self.count = num` inside it has nowhere real to write.
	def test_dot_self_call_is_not_construction_sugar_regression
		assert_raises Code::Cannot_Use_Instance_Scope_Operator_Outside_Instance do
			Code.interp 'Widget {
				count := 8

				Self ( num;
					self.count = num
				)
			}
			Widget.Self(15)'
		end
	end

	def test_calling_member_functions
		out = Code.interp '
		Widget {
			count := -100

			Self ( num;
				self.count = num
			)
		}
		x := Widget(4)
		x.count'
		assert_equal 4, out
	end

	def test_self_member_assignment_in_constructor_regression
		out = Code.interp '
		Box {
			kind := "NONE"

			Self ( new_kind;
				self.kind = new_kind
			)

			to_s (;
				"`kind`-box"
			)
		}

		b1 := Box("Big")
		s1 := b1.to_s()
		b2 := Box("Small")
		s2 := b2.to_s()
		<b1, s1, b2, s2>
		'
		assert_instance_of Code::Instance, out.values[0]
		assert_equal "Big-box", out.values[1]
		assert_equal "Small-box", out.values[3]
	end

	def test_identifier_lookup_regression
		out = Code.interp "x := 123
		funk (;
			Global.x + 2
		)
		funk()"
		assert_equal 125, out

		out = Code.interp "y := 0
		add ( amount_to_add := 1;
			Global.y + amount_to_add
		)
		(a := add(4))

		<a, add(a * 2)>"
		assert_equal [4, 8], out.values

		out = Code.interp "y := 0
		add ( amount_to_add := 1;
			y += amount_to_add
		)
		a := add(4)

		<y, a>"
		assert_equal [4, 4], out.values

		refute_raises Code::Undeclared_Identifier do
			out = Code.interp "
			Thing {
				id,
				name := 'Thingy'

				Self ( new_name := '', id := 123;
					self.name = new_name
					self.id = id
				)
			}

			t1 := Thing()
			t2 := Thing('Thingus', 456)

			<t1.id, t1.name, t2.id, t2.name>"
			assert_equal [123, "", 456, "Thingus"], out.values
		end

		assert_raises Code::Missing_Argument do
			out = Code.interp "
			Thing {
				id,
				name := 'Thingy',

				Self ( new_name, id;
					self.name = new_name
					self.id = id
				)
			}

			t := Thing() # This will raise
			<t.id, t.name>"
			assert_equal [456, "Thingus"], out.values
		end

		assert_raises Code::Missing_Argument do
			Code.interp "
	        funk ( it;
				it == true
			)
			funk() # This will raise
			"
		end

		refute_raises Code::Undeclared_Identifier do
			Code.interp "
			funk ( it;
				it == true
			)
			funk(true), funk(false)
			"
		end

		refute_raises Code::Undeclared_Identifier do
			Code.interp "
			funk ( it := \"true\";
				it == true
			)
			funk(true), funk()
			"
		end

		refute_raises Code::Undeclared_Identifier do
			Code.interp "
			funk ( it := \"false\";
				it == true
			)
			funk(true), funk()
			"
		end

		refute_raises Code::Undeclared_Identifier do
			Code.interp "
			funk ( it := true;
				it == true
			)
			funk(true), funk()
			"
		end

		refute_raises Code::Undeclared_Identifier do
			Code.interp "
			funk ( funkit := false;
				funkit == true
			)
			funk(true), funk()
			"
		end

		refute_raises Code::Undeclared_Identifier do
			Code.interp "
			funk ( it := nil;
				it == true
			)
			funk(true), funk()
			"
		end
	end

	def test_lexer_operator_quote_regression
		# #eat_operator was consuming quotes as symbols, creating invalid operators like ="
		# This caused { :b="two" } to fail lexing when = was immediately followed by "
		out = Code.interp '{ :a=1, :b="two", :c = :three }.values()'
		assert_equal [1, "two", :three], out.values
	end

	def test_nested_type_declaration_shadowing_regression
		# When creating an instance of an inner Type (like Title) inside an outer Type's render function (like Layout), declarations in the inner Type's body (like `title,`) were incorrectly being assigned to the outer Type's instance if it had the same identifier name. This test ensures each Type/Instance has its own namespace.
		out = Code.interp <<~CODE
		    Outer {
		    	name,

		    	Self ( name;
		    		self.name = name
		    	)

		    	make_inner (;
		    		Inner("inner_value")
		    	)
		    }

		    Inner {
		    	name,

		    	Self ( name;
		    		self.name = name
		    	)

		    	get_name (;
		    		name
		    	)
		    }

		    outer := Outer("outer_value")
		    inner := outer.make_inner()
		    <outer.name, inner.get_name()>
		CODE
		assert_equal "outer_value", out.values[0]
		assert_equal "inner_value", out.values[1]
	end

	def test_self_inside_for_loop
		# note: `@push_scope Array` extends or overrides the behavior of Array. Notice how `values` is accessible despite being declared on the original Array type.
		without_prefix = <<~CODE
		    @push_scope Array
		    each ( func;
		    	for values
		    		func(it)
		    	end
		    )
		    @pop_scope Array
		CODE

		with_prefix = <<~CODE
		    @push_scope Array
		    each ( func;
		    	for self.values
		    		func(it)
		    	end
		    )
		    @pop_scope Array
		CODE

		out = Code.interp <<~CODE
		    #{without_prefix}
		    values := Array([1,2,3])
		    values2 := []
		    values.each((it;
		    	values2.push(it)
		    ))
		    values2
		CODE
		assert_equal [1, 2, 3], out.values

		out = Code.interp <<~CODE
		    #{with_prefix}
		    values := Array([1,2,3])
		    values2 := []
		    values.each((it;
		    	values2.push(it)
		    ))
		    values2
		CODE
		assert_equal [1, 2, 3], out.values
	end

	def test_broken_static_declarations
		refute_raises Code::Missing_Ruby_Proxy_Declaration do
			Code.interp <<~CODE
			    Thing {
			    	Self.abc,
			    	Self.def (;)
			    }

			    Thing.abc
			CODE
		end

		assert_raises Code::Database_Not_Set_For_Table_Instance do
			Code.interp <<~CODE
			    @load 'lang/table.code'

			    Table().find(1)
			CODE
		end
	end

	def test_commented_closing_brace_causing_infinite_loop
		Code.interp <<~CODE
		    Thing {
		    #}
		    }
		CODE
	end

	def test_accessing_dictionary_keys_with_dot
		out = Code.interp <<~CODE
		    x := 123
		    {:x = x, :y = 456, :z = 789}.z # `.z` reads the Symbol key :z
		CODE
		assert_equal 789, out
	end

	def test_dictionary_values_pick_up_existing_variables
		out = Code.interp <<~CODE
		    x := 4815
		    {:x = x, :y = 23, :z = 42}
		CODE
		assert_equal [4815, 23, 42], out.hash.values
	end

	# Only `=` entries make a Dictionary, so `{x}` is a block that reads x.
	def test_curly_braces_with_a_bare_identifier_is_a_block
		out = Code.interp <<~CODE
		    x := 4
		    {x}
		CODE
		assert_equal 4, out
	end

	def test_curly_braces_with_inline_declaration_becomes_inline_scope
		out = Code.interp <<~CODE
		    {x := 8}
		CODE
		assert_kind_of ::Integer, out
		assert_equal 8, out # inline scopes just evaluate expressions as if there was no scope, so the result is returned.
	end

	def test_parsing_bug_from_issue_80
		assert_instance_of Code::String_Expr, Code.parse("'{'").first
		assert_instance_of Code::String_Expr, Code.parse("'('").first
		assert_instance_of Code::String_Expr, Code.parse("'['").first
	end

	def test_ranges_with_expression
		assert_instance_of Code::Range, Code.interp("x:=1, 0..x")
		assert_instance_of Code::Range, Code.interp("x:=1, y:=2, 0..(x + y)")
	end

	# The base range operator moved from `...` to `..` so `...` is free for variadic params. Both must
	# coexist in one program with no ambiguity: `..` is a range, `...` is the argument tail.
	def test_two_dot_range_and_three_dot_variadic_coexist
		out = Code.interp <<~CODE
		    total ( nums...;
		    	acc := 0
		    	for nums  acc += it  end
		    	acc
		    )
		    total(1, 2, 3) + (10..12).sum()
		CODE
		assert_equal 39, out # 6 + 33

		assert_equal [2, 3, 4], Code.interp('(1>..<5).to_a()').values
		assert_equal '1..5', Code.interp('(1..5).to_s()')
	end

	# Regression: types loaded via `variable = @load 'file.code'` were missing enclosing_scope in interp_type
	def test_use_with_variable_can_reference_sibling_types
		out = Code.interp <<~CODE
		    lib := @load 'tests/fixtures/use_with_variable_sibling_types.code'
		    m := lib.Main_Type()
		    m.get_sibling_value()
		CODE
		assert_equal 42, out
	end

	# Regression: sibling types should also be accessible from within functions (not just type body)
	def test_use_with_variable_can_reference_sibling_types_in_function
		out = Code.interp <<~CODE
		    lib := @load 'tests/fixtures/use_with_variable_sibling_types.code'
		    m := lib.Main_Type()
		    m.create_sibling_in_func()
		CODE
		assert_equal 42, out
	end

	# Regression: a bare `@load` of a file already loaded into the same scope used to re-run the file's
	# top level a second time (double-incrementing `counter`), and separately, that second @load's own
	# result was silently `nil` instead of what the file actually produced -- both from
	# Interpreter#load_file_into_scope not tracking loads per-scope at all.
	def test_double_load_into_same_scope_only_runs_once
		out = Code.interp <<~CODE
		    counter := 0
		    @load 'tests/fixtures/increment_counter.code'
		    @load 'tests/fixtures/increment_counter.code'
		CODE
		# 1, not 2 -- the second @load must not re-run the file (which would increment `counter` again).
		# 1, not nil -- the second @load's own result must still be what the file produced, not nil, even
		# though it didn't actually re-run it.
		assert_equal 1, out
	end

	# Regression: subscript should bind after dot, so a.b[c] parses as (a.b)[c] not a.(b[c])
	def test_subscript_precedence_with_dot_access
		# Parser test: verify AST structure
		ast = Code.parse('a.b[0]').first
		assert_instance_of Code::Subscript_Expr, ast
		assert_instance_of Code::Infix_Expr, ast.receiver
		assert_equal '.', ast.receiver.operator.value

		# Interpreter test: chained dot + subscript read
		out = Code.interp <<~CODE
		    Box {
		        items := [10, 20, 30]
		    }
		    b := Box()
		    b.items[1]
		CODE
		assert_equal 20, out

		# Interpreter test: chained dot + subscript assignment
		out = Code.interp <<~CODE
		    Box {
		        data := {:x = 1, :y = 2}
		    }
		    b := Box()
		    b.data[:z] = 3
		    b.data[:z]
		CODE
		assert_equal 3, out

		# Deeper chain: a.b.c[d]
		out = Code.interp <<~CODE
		    Inner {
		        values := [100, 200]
		    }
		    Outer {
		        inner := Inner()
		    }
		    o := Outer()
		    o.inner.values[0]
		CODE
		assert_equal 100, out
	end

	# Regression: interp_func_body used to push the single, shared Func object (registered once at declaration time) as the call frame for every invocation. Two calls to the same function overlapping in time (e.g. tree recursion, where a function calls itself twice and combines the results) stomped on each other's param bindings, since they were all declaring onto the same shared scope. Each call now gets a fresh scope, so recursive calls stay isolated.
	def test_tree_recursion_does_not_share_call_frame
		out = Code.interp <<~CODE
		    fib ( n;
		        if n <= 1
		            n
		        else
		            fib(n - 1) + fib(n - 2)
		        end
		    )
		    [fib(0), fib(1), fib(2), fib(3), fib(4), fib(5), fib(10)]
		CODE
		assert_equal [0, 1, 1, 2, 3, 5, 55], out.values
	end

	# Same bug, but through an instance method, which pushes an extra type/instance scope around the (previously) shared Func frame.
	def test_tree_recursion_does_not_share_call_frame_on_instance_method
		out = Code.interp <<~CODE
		    Counter {
		        n,

		        Self ( n;
					self.n = n
				)

		        fib (;
		            if n <= 1
		                n
		            else
		                Counter(n - 1).fib() + Counter(n - 2).fib()
		            end
		        )
		    }
		    Counter(10).fib()
		CODE
		assert_equal 55, out
	end

	# The comment string value was being returned by the Interpreter lol.
	def test_comment_as_last_expression_bug
		out = Code.interp "
			add ( a, b;
				a + b # sum me
			)
			add(4, 8)"
		refute_kind_of Code::String_Expr, out
	end

	# `=` used to swallow an adjacent `[` with no space between them, lexing as a single bad operator token `=[` instead of `=` followed by a delimiter.
	def test_operator_does_not_absorb_adjacent_bracket_regression
		out = Code.lex 'a=[1,2]'
		assert_equal %i(identifier operator delimiter number delimiter number delimiter), out.map(&:type)
		assert_equal '=', out[1].value

		out = Code.lex 'a]=b'
		assert_equal %i(identifier delimiter operator identifier), out.map(&:type)
		assert_equal '=', out[2].value
	end

	# Operators must never absorb ' " { } ( ) [ ] at all, not just at their start/end.
	def test_operator_does_not_absorb_quotes_or_braces_regression
		out = Code.lex "5+'hello'"
		assert_equal %i(number operator string), out.map(&:type)
		assert_equal '+', out[1].value

		out = Code.lex 'x=={y:1}'
		assert_equal '==', out[1].value

		out = Code.lex '!(b)'
		assert_equal '!', out[0].value
	end

	def test_operator_overload_with_omitted_precedence_falls_back_to_default_regression
		out = Code.interp '
			@operator <+> @infix ( left, right;
				left + right
			)
			2 <+> 3 + 1
		'
		assert_equal 6, out

		# A real, explicit precedence must still work exactly as before.
		out = Code.interp '
			@operator <-> @infix 500 ( left, right;
				left - right
			)
			10 <-> 4
		'
		assert_equal 6, out
	end

	def test_bare_return_with_no_expression_yields_nil_regression
		out = Code.interp '
			foo (;
				return
			)
			foo()
		'
		assert_nil out
	end

	def test_safe_navigation_swallows_missing_member_on_every_receiver_kind_regression
		assert_nil Code.interp 'Array().?missing'
		assert_nil Code.interp '[].?missing'
		assert_nil Code.interp '{}.?missing'
		assert_nil Code.interp '(1..5).?missing'
		assert_nil Code.interp 'Array.?uniq'

		# Real member access must still work, and plain `.` must still raise.
		assert_equal 3, Code.interp('[1,2,3].?length()')
		assert_raises(Code::Undeclared_Identifier) { Code.interp '[].missing' }
		assert_raises(Code::Cannot_Call_Instance_Member_On_Type) { Code.interp 'Array.uniq' }
	end

	def test_range_dot_access_raises_for_undeclared_members_regression
		assert_raises(Code::Undeclared_Identifier) { Code.interp '(1..5).missing' }

		# `.each` must still work through the normal (non-fallback) path.
		out = Code.interp '
			sum := 0
			for (1..3)
				sum += it
			end
			sum
		'
		assert_equal 6, out
	end

	def test_not_equal_derives_from_custom_equality_overload_regression
		src = <<~CODE
		    Point {
		    	x,
		    	y,

		    	Self ( x, y;
		    		self.x = x
		    		self.y = y
		    	)

		    	@operator == @infix 500 ( left, right;
		    		left.x == right.x and left.y == right.y
		    	)
		    }

		    a := Point(1, 2)
		    b := Point(1, 2)
		    c := Point(9, 9)
		    <(a != b), (a != c)>
		CODE
		out = Code.interp src
		assert_equal false, out.values[0]
		assert_equal true, out.values[1]

		# Types with no `==` overload at all are unaffected -- still plain Ruby `!=` on primitives.
		refute Code.interp '5 != 5'
		assert Code.interp '5 != 9'
	end

	def test_calling_a_bare_struct_literal_constructs_an_instance_regression
		out = Code.interp <<~CODE
		    @load 'lang/struct.code'
		    s := <name: String, age: Number>('Alice', 30)
		    s.@members.0.value.value
		CODE
		assert_equal 'Alice', out

		# Also works with no matching `Struct` type loaded (bare Code::Struct fallback).
		refute_raises do
			Code.interp '<id: Number>(5)'
		end
	end

	def test_string_interpolation_calls_declared_to_s_regression
		out = Code.interp <<~CODE
		    Thing {
		    	x,
		    	Self ( x; self.x = x )
		    	to_s (; "Thing(`x`)" )
		    }
		    t := Thing(5)
		    "value: `t`"
		CODE
		assert_equal 'value: Thing(5)', out

		# A type with no to_s still falls back to the raw dump -- no change there.
		out = Code.interp <<~CODE
		    Bare { x, Self ( x; self.x = x ) }
		    b := Bare(5)
		    "value: `b`"
		CODE
		assert_includes out, 'Code::Instance'

		# Primitives unaffected.
		assert_equal 'n: 8', Code.interp('x := 5+3
			"n: `x`"')
	end

	def test_stringify_for_display_finds_to_s_on_shorthand_constructed_literals_regression
		interpreter = Code::Interpreter.new
		result      = interpreter.run '[1, 2, 3]'
		assert_equal '[1, 2, 3]', interpreter.stringify_for_display(result)

		# @puts and bin/prog's `-p` both go through this same path.
		assert_equal '[1, 2, 3]', Code.interp('[1,2,3].to_s()')
	end

	def test_nested_array_to_s_regression
		interpreter = Code::Interpreter.new
		result      = interpreter.run '[].push([1,2,3])'
		assert_equal '[[1, 2, 3]]', interpreter.stringify_for_display(result)

		# String had no to_s(;) at all until this fix -- an array of strings would have raised Undeclared_Identifier trying to call .to_s() on each element. Single-quoted (String#to_string), so no longer indistinguishable from Symbols/identifiers in display.
		assert_equal "['a', 'b', 'c']", Code.interp("['a',\"b\",'c'].to_s()")
	end

	def test_array_of_symbols_to_s_regression
		out = Code.interp <<~CODE
		    d := {:x = 1, :y = 2}
		    d.keys().to_s()
		CODE
		assert_equal '[:x, :y]', out
	end

	def test_a_symbol_prints_with_its_colon_but_interpolates_bare
		assert_equal '[:a, :b]', Code.interp('%sym(a b).to_s()')
		assert_equal 'Set{:a}', Code.interp('Set([:a]).to_s()')
		assert_equal '<k: Symbol = :v, :w>', Code.interp('<k := :v, :w>.to_s()')
		assert_equal 'a', Code.interp('"`:a`"')
		assert_output(":a\n") { Code.interp '@puts :a' }
	end

	def test_dictionary_and_struct_literals_find_declared_to_s_regression
		assert_equal "{:x = 1, y = 'two', 'two words' = 2, 3 = :three}", Code.interp("{:x = 1, y = 'two', 'two words' = 2, 3 = :three}.to_s()")
		assert_equal '<1, 2, 3>', Code.interp('<1, 2, 3>.to_s()')
	end

	def test_nil_and_bool_find_declared_to_s_and_truthiness_regression
		assert_equal 'nil', Code.interp('nil.to_s()')
		assert_equal 'true', Code.interp('true.to_s()')
		assert_equal 'false', Code.interp('false.to_s()')
	end

	def test_composition_chain_without_a_body_does_not_hang_the_parser_regression
		refute_raises { Code.parse 'A & B' }
		refute_raises { Code.parse 'A | B | C' }
	end

	def test_anonymous_composition_regression
		src = <<~CODE
		    A { x := 1, shared (; 'from A' ) }
		    B { y := 2, shared (; 'from B' ) }

		    union      := (A + B)()
		    difference := (A - B)()

		    <union.x, union.y, union.shared(), difference.x>
		CODE
		out = Code.interp src
		assert_equal [1, 2, 'from A', 1], out.values

		# Difference correctly DOESN'T keep what it's supposed to drop.
		assert_raises(Code::Undeclared_Identifier) { Code.interp "#{src}\ndifference.shared()" }

		# Comparable with the existing Type comparison operators, same as any named composed type.
		out = Code.interp <<~CODE
		    Flying { can_fly := true }
		    Swimming { can_swim := true }
		    Duck + Flying + Swimming { name := 'duck' }

		    <(Duck =>= (Flying + Swimming)), ((Flying + Swimming) =>= Duck)>
		CODE
		assert_equal [true, false], out.values
	end

	def test_bare_global_keyword_is_the_global_scope
		# `Global` alone evaluates to the global scope object, usable as a value; the newline after it
		# is not swallowed (a bare scope keyword used to corrupt parsing here).
		assert_kind_of Code::Scope, Code.interp("x := Global\ny := 1\nx")
		assert_equal 5, Code.interp("Global\n5")
		assert_kind_of Code::Scope, Code.interp('Global')

		# `Global.x := v` declares on the global scope, reachable bare from anywhere after.
		assert_equal 7, Code.interp("Global.total := 7\ntotal")
	end

	# `name: value` was once a second spelling of `name := value` in a call. Now `:` after a name starts a type annotation, so a call with it raises, for a function and for a constructor.
	def test_colon_named_call_arguments_raise
		assert_raises(Code::Colon_Named_Argument) { Code.parse "send_greeting(person: 42)" }
		assert_raises(Code::Colon_Named_Argument) { Code.parse "Point(x: 3, y: 4)" }
		assert_raises(Code::Colon_Named_Argument) { Code.parse "send_greeting(person: Int)" }
		assert_raises(Code::Colon_Named_Argument) { Code.parse "@out person: 'x'" }
		refute_raises { Code.parse "send_greeting(person := 42)" }
	end

	def test_circumfix_elements_do_not_swallow_nil_init_regression
		# The actual bug: an undeclared non-last element used to silently become nil.
		assert_raises(Code::Undeclared_Identifier) do
			Code.interp 'foo ( a, b; a + b )
				foo(undeclared_var, 5)'
		end
		assert_raises(Code::Undeclared_Identifier) do
			Code.interp 'x := 1
				[undeclared_var, x]'
		end
		assert_raises(Code::Undeclared_Identifier) do
			Code.interp 'x := 1
				<undeclared_var, x>'
		end

		# Already-declared identifiers still pass through as plain references, not fresh
		# shadow-declarations, for calls, arrays, and structs alike.
		out = Code.interp 'foo ( a, b; a + b )
			x := 5
			y := 8
			foo(x, y)'
		assert_equal 13, out

		out = Code.interp 'x := 1
			y := 2
			[x, y]'
		assert_equal [1, 2], out.values

		out = Code.interp 'x := 1
			y := 2
			<x, y>'
		assert_equal [1, 2], out.values
	end

	def test_postfix_unless_and_until_regression
		assert_nil Code.interp('5 unless true')
		assert_equal 5, Code.interp('5 unless false')

		out = Code.interp('x := 0
			x += 1 until x >= 3
			x')
		assert_equal 3, out
	end

	def test_string_literal_matching_a_prefix_symbol_regression
		assert_equal true, Code.interp('"hi!".end_with?("!")')
		assert_equal 1, Code.interp("'!'.length")
		assert_equal 1, Code.interp("'-'.length")
		assert_equal 6, Code.interp("'return'.length")

		# Real prefix operators are unaffected.
		assert_equal false, Code.interp('!true')
		assert_equal(-5, Code.interp('-5'))
	end

	def test_comparing_two_type_objects_does_not_dispatch_instance_operator_overload_regression
		out = Code.interp <<~CODE
		    @load 'lang/struct.code'
		    a := Member('id', nil, String)
		    b := Member('id', nil, String)
		    a == b
		CODE
		assert_equal true, out

		out = Code.interp <<~CODE
		    @load 'lang/struct.code'
		    sa := <name: String, age: Number>('Alice', 30)
		    sb := <name: String, age: Number>('Alice', 30)
		    sc := <name: String, age: Number>('Alice', 99)
		    <(sa == sb), (sa == sc)>
		CODE
		assert_equal [true, false], out.values
	end

	def test_compound_assignment_on_dot_member_target_regression
		# `instance.member += value` used to silently no-op: #interp_compound_infix resolved its assignment target via #scope_for_identifier, which only understands plain Identifier_Exprs -- a dot-target fell through to `stack.last` and declared a bogus `nil`-named identifier there instead of touching the actual member. Found via examples/aoc/2015/3b.code computing the wrong answer (Vec2 members mutated with `+=` inside nested if/elif never actually moved).
		out = Code.interp <<~CODE
		    Vec2 {
		        x,
		        y,
		        Self ( x, y;
		            self.x = x
		            self.y = y
		        )
		    }
		    v := Vec2(0, 0)
		    v.y += 1
		    v.y += 1
		    v.x -= 1
		    <v.x, v.y>
		CODE
		assert_equal [-1, 2], out.values
	end

	def test_dot_index_out_of_bounds_regression
		# `.N`/`.N.M...` dot-index access silently returned nil past the collection's length, and silently truncated a non-integer index -- e.g. `.0.1` lexes as the single float 0.1, which Ruby's own Array#[] truncates to index 0, so `<[], true>.0.1`/`.0.2`/`.0.3`... all silently returned the same first element instead of erroring past the actual length.
		assert_raises Code::Invalid_Array_Index do
			Code.interp '<[], true>.0.1'
		end

		assert_raises Code::Invalid_Array_Index do
			Code.interp '<1, 2, 3>.5'
		end

		assert_equal 2, Code.interp('<1, 2, 3>.1')
		assert_equal 3, Code.interp('<1, 2, 3>.-1')
	end

	def test_spaceship_on_custom_instance_with_no_overload_raises_regression
		# `<=>` on a custom Instance with no @operator overload used to fall through to Ruby's own Kernel#<=> (every Object gets a trivial, identity-based default), silently returning nil instead of raising -- respond_to?(:<=>) can't tell the trivial default apart from a real one.
		assert_raises Code::Undeclared_Infix_Operator do
			Code.interp <<~CODE
			    Point { x, Self ( x; self.x = x ) }
			    Point(1) <=> Point(2)
			CODE
		end

		# Numbers/Strings still work (they decay to plain Ruby values with a real <=>).
		assert_equal 1, Code.interp('5 <=> 3')

		out = Code.interp <<~CODE
		    Point { x, Self ( x; self.x = x )
		        @operator <=> @infix ( left, right; left.x <=> right.x )
		    }
		    Point(1) <=> Point(2)
		CODE
		assert_equal -1, out
	end

	def test_struct_include_uses_predicate_correctly_regression
		# `Struct#include?` called `Array#include?` (equality-only, `it == item`) with a predicate function instead of `Array#any?` (which actually invokes it) -- always silently returned false. No test exercised it until now.
		assert_equal true, Code.interp("<name: String, age: Number>.include?('name')")
		assert_equal false, Code.interp("<name: String, age: Number>.include?('missing')")
	end

	def test_for_loop_closures_capture_own_iteration_regression
		# `for` used to allocate one Scope for the whole loop and mutate it in place each iteration -- a closure built inside the body (e.g. a Statement literal capturing `it`) saw whatever the final iteration left behind, not its own value, once called later. Repro: all three Statements below used to return 3 instead of 1, 2, 3.
		out = Code.interp <<~CODE
		    stmts := []
		    for [1, 2, 3]
		        stmts.push(`it`)
		    end
		    results := []
		    for stmts
		        results.push(it())
		    end
		    results
		CODE
		assert_equal [1, 2, 3], out.values
	end

	def test_array_string_dictionary_proxies_wrap_their_results_regression
		# `Array#first`/`#last`/`#slice`/`#reverse`/`#sort`/`#uniq`, `String#split`/`#chars`, `Dictionary#keys`/`#values`/`#merge`, and `for x by n` stride chunks all returned a raw Ruby Array/Hash instead of Code::Array/Code::Dictionary -- dot-index access (`it.0`) worked by accident via #maybe_instance, but `==` against a literal silently failed. No test exercised any of these at the value level until now.
		out = Code.interp <<~CODE
		    pairs := []
		    for ['red', 'blue', 'green', 'yellow'] by 2
		        pairs.push(it)
		    end
		    pairs
		CODE
		assert_equal [['red', 'blue'], ['green', 'yellow']], out.values.map(&:values)

		assert_equal [1, 2], Code.interp("[1, 2, 3, 4].first(2)").values
		assert_equal [3, 2, 1], Code.interp("[1, 2, 3].reverse()").values
		assert_equal ['he', '', 'o'], Code.interp("'hello'.split('l')").values
		assert_equal [:x, :y], Code.interp("{:x = 1, :y = 2}.keys()").values
		assert_equal({ x: 1, y: 2 }, Code.interp("{:x = 1}.merge({:y = 2})").hash)
	end

	def test_member_to_s_on_unnamed_type_only_member_does_not_crash_regression
		# `<String, Number>` (a schema-only struct with bare, unnamed type members) has `value == type` for its String member -- the bare String Type object itself, not an actual instance. `Member#to_s` unconditionally called `.to_string()` on it whenever `type.?name == 'String'`, assuming `value` was a real String instance -- raised `Cannot_Call_Instance_Member_On_Type` instead, since `to_string` is an instance-only method. `.?to_string()` (nil-safe) fixes it.
		refute_raises Code::Cannot_Call_Instance_Member_On_Type do
			Code.interp("<String, Number>.@members.0.to_s()")
		end
	end

	def test_capitalized_identifier_comparison_does_not_get_parsed_as_a_tagged_type_reference_regression
		# `X < Y` (X/Y capitalized variables, not types) looks identical up to `TYPE_IDENTIFIER '<'` to `Ident <...>` -- #begin_expression always committed to #parse_struct on sight of that shape, which then ran out of tokens hunting for a `>` that was never coming (Code::Out_Of_Tokens) instead of falling through to an ordinary `<` comparison. #try_parse_struct now actually attempts the real parse and rewinds on any syntax error instead of guessing via lookahead.
		assert_equal true, Code.interp(<<~CODE)
		    X := 1
		    Y := 2
		    X < Y
		CODE

		# A capitalized comparison as the last expression in a block, with no trailing newline before the closing `}`, took the same wrong path for a different reason (a naive lookahead bounded only by newline would've kept scanning past `}` too).
		assert_equal true, Code.interp(<<~CODE)
		    compute ( x, y; x < y)
		    compute(1, 2)
		CODE

		# A real tagged-type declaration/reference on one line still works, comma-separated members included -- confirms the fix didn't just move the false negative onto legitimate `Abc\<Number>` usage.
		assert_equal true, Code.interp(<<~CODE)
		    Dictionary_Like\\<String, Number> {}
		    z := Dictionary_Like\\<String, Number>()
		    z.@tag.@types.length() == 2
		CODE

		# A struct member's own default value can legitimately contain delimiters (`(`/`)`, `[`/`]`, nested `{`/`}`) before the real closing `>` -- must not be mistaken for the statement's own boundary.
		assert_equal true, Code.interp(<<~CODE)
		    mk (; 5 )
		    Abc\\<id := mk(), items := [1,2], dict := {:x = 1}> {}
		    z := Abc\\<mk(), [1,2], {:x = 1}>()
		    z =/= nil
		CODE
	end

	def test_capitalized_function_param_raises_a_real_error_instead_of_crashing_regression
		# A bare Capitalized/UPPERCASE param (`f ( ABC; ABC )`) parses like a signature-literal's bare type (`param.type` set, `param.name` left nil, see #parse_func -- a real function param always starts lowercase, so a bare Capitalized token there can only mean a signature literal, e.g. `{Number -> String;}`) rather than a named param. #interp_func_body assumed every param has `.name` set, raising a raw NoMethodError (`undefined method 'value' for nil`) the first time it read `param.name.value`, instead of a real Code error.
		assert_raises Code::Invalid_Parameter_Name do
			Code.interp <<~CODE
			    f ( ABC; ABC )
			    x := 1
			    f(x)
			CODE
		end

		# A genuine signature literal (never called, just described/assigned) is unaffected.
		refute_raises Code::Invalid_Parameter_Name do
			Code.interp '(Number -> String;)'
		end
	end

	def test_context_stringifies_as_a_struct_for_display_regression
		# `@` is the Context bare-named struct (a Code::Instance) whose `to_s` member is synthesized to a
		# bodyless stand-in. #stringify_for_display used to run that empty body directly, so `@puts @` and
		# `` `@` `` interpolation printed blank. Now display renders it the same shape every other struct
		# prints as -- `Name <member: Type = value, ...>` over every member; an explicit `@.to_s()` call
		# still goes through the stand-in and gives `@<name>`.
		dump = Code.interp('"`@`"')
		assert_match(/\AContext <name: String = 'Global', /, dump)
		assert_includes dump, "root_path: String = '"
		assert_includes dump, 'to_s: ( -> String;)'
		assert_includes dump, 'puts: (Args -> Args;)'

		assert_equal '@Global', Code.interp('@.to_s()')

		# Only the members declared in backend/context.code show -- not the short-alias function stand-ins
		# (`add_readable`, `readable`, ...) that #fill_context also puts on the instance.
		refute_includes dump, 'readable: Any'
		refute_includes dump, 'add_readable:'

		# `@.types` is declared `Array\String`; a plain scope's composed types go in as an Array, not a
		# Set (which mismatched the member's own type).
		assert_includes dump, 'types: Array'
		refute_includes dump, 'types: Array = Set{'

		# Inside a Type body, `@` is that Type's own context.
		assert_match(/\AContext <name: String = 'Foo', /, Code.interp(<<~CODE))
		    Foo { nm := 'f'  dump := "`@`" }
		    Foo().dump
		CODE

		# A directly constructed `Context()` (a Struct composing `Context`, not the Ruby class) renders
		# too, rather than crashing `Struct#to_s` on its func-signature members.
		assert_match(/\AContext <name: String, /, Code.interp('"`Context()`"'))
		assert_match(/name: String = 'x'/, Code.interp(%q("`Context(name := 'x')`")))
	end

	def test_struct_with_a_func_signature_member_stringifies_regression
		# A `name: (sig)` struct member's `type` is a raw Func_Signature, not a Scope. Member#to_s did
		# `type.?@display_name` on it -- but `.?` didn't catch Invalid_Dot_Infix_Left_Operand (raised for
		# a non-Scope receiver), so `@puts` / interpolation of any such struct crashed. Now `.?` yields
		# nil there and Member#to_s falls back to interpolating the signature itself.
		assert_equal '<fn: ( -> String;), x: Number = 5>', Code.interp(<<~CODE)
		    S <fn: (-> String;), x: Number>
		    "`S(nil, 5)`"
		CODE

		assert_equal '<fn: ( -> String;), x: Number>', Code.interp(<<~CODE)
		    S <fn: (-> String;), x: Number>
		    "`S`"
		CODE
	end

	def test_bare_dot_at_on_a_receiver_resolves_that_receivers_context_regression
		# `X.@` (bare `@`, no member) runs #context_for mid dot-access, when `stack` is narrowed to just
		# the receiver -- `find_in_stack 'Context'` couldn't see the stdlib `Context` declaration there,
		# so the built context had no data members and wasn't even `=== Context`. Now it falls back to
		# `global['Context']`.
		assert_equal true, Code.interp(<<~CODE)
		    Duck { nm := 1 }
		    c := Duck.@
		    c === Context and c.name == 'Duck'
		CODE
	end

	def test_nil_satisfies_any_type_contract_regression
		# `nil` is the universal unset value every typed slot starts as (`x: String` -> nil, `T()` with
		# no args -> nil members), so re-assigning nil to a typed member/var must be allowed too -- it
		# used to raise Type_Contract_Violation ("expected String, got unknown").
		assert_nil Code.interp(<<~CODE)
		    T <name: String>
		    t := T()
		    t.name = nil
		    t.name
		CODE

		assert_nil Code.interp("x: String = 'hi'\nx = nil\nx")

		# A genuine mismatch still raises.
		assert_raises(Code::Type_Contract_Violation) { Code.interp("x: String = 'hi'\nx = 123") }
	end

	# Array/Dictionary/Set's own `to_s` each check `it === String` to decide whether to call
	# `it.to_string()` for quote-preserving display -- but `===` is deliberately true for the literal
	# `Any` type (the universal wildcard, in either operand position) and for a bare, uninstantiated
	# `String` Type reference (`String === String`), neither of which has a callable `to_string()`
	# instance method. That used to raise Undeclared_Identifier (for Any) or
	# Cannot_Call_Instance_Member_On_Type (for a bare String) instead of just falling back to the
	# plain interpolated display, same as `member.code` already guards against for the same reason
	# (`.?to_string() or ...`).
	def test_collection_to_s_does_not_crash_on_a_bare_type_element_regression
		refute_raises(Code::Undeclared_Identifier) { Code.interp('[Any].to_s()') }
		refute_raises(Code::Cannot_Call_Instance_Member_On_Type) { Code.interp('[String].to_s()') }
		refute_raises(Code::Undeclared_Identifier) { Code.interp('<Any, 1>.to_s()') }
		refute_raises(Code::Undeclared_Identifier) { Code.interp('Set([Any]).to_s()') }

		# An actual String element still displays quoted, unaffected.
		assert_equal "['hi']", Code.interp("['hi'].to_s()")
	end

	def test_when_matches_a_bare_type_reference_subject
		out = Code.interp <<~CODE
		    Animal { }
		    result := if Animal
		    	"body-value"
		    when Animal
		    	"matched"
		    end
		    result
		CODE
		assert_equal 'matched', out
	end

	def test_when_matches_a_type_instance_subject
		out = Code.interp <<~CODE
		    Animal { }
		    result := if Animal()
		    	"body-value"
		    when Animal
		    	"matched"
		    end
		    result
		CODE
		assert_equal 'matched', out
	end

	def test_when_matches_a_bare_struct_reference_subject
		out = Code.interp <<~CODE
		    Add_Expr <left: Any, right: Any>
		    result := if Add_Expr
		    	"body-value"
		    when Add_Expr
		    	"matched"
		    end
		    result
		CODE
		assert_equal 'matched', out
	end

	def test_when_matches_a_constructed_struct_instance_subject
		out = Code.interp <<~CODE
		    Add_Expr <left: Any, right: Any>
		    result := if Add_Expr(1, 2)
		    	"body-value"
		    when Add_Expr
		    	"matched"
		    end
		    result
		CODE
		assert_equal 'matched', out
	end

	def test_when_struct_instance_does_not_match_an_unrelated_struct_type
		out = Code.interp <<~CODE
		    Add_Expr <left: Any, right: Any>
		    Var_Expr <name: String>
		    result := if Var_Expr('x')
		    	"body-value"
		    when Add_Expr
		    	"wrong"
		    when Var_Expr
		    	"right"
		    end
		    result
		CODE
		assert_equal 'right', out
	end

	# Regression: a tagged variant's enclosing_scope is its base Type, so `==` used to dispatch Array's element-by-element overload on the type itself, and `Array\D == Array\D` was false.
	def test_tagged_type_equals_itself_regression
		out = Code.interp <<~CODE
		    D <>
		    t := Array\\D
		    t == t
		CODE
		assert out
	end

	def test_struct_with_a_tagged_type_member_is_found_by_include_regression
		out = Code.interp <<~CODE
		    D <>
		    Event <deltas: Array\\D>
		    e := Event(deltas := [])
		    [e].include?(e)
		CODE
		assert out
	end

	# Regression: flatten used to unwrap only the top level of nested arrays.
	def test_array_flatten_unwraps_every_level_regression
		out = Code.interp '[[1, [2, [3]]]].flatten()'
		assert_equal [1, 2, 3], out.values
	end

	# Regression: Array's `<<` used to return its right operand, so `c << 1 << 2` appended 2 to the 1, not to c.
	def test_array_shovel_returns_the_array_so_it_chains_regression
		out = Code.interp <<~CODE
		    c := []
		    c << 1 << 2
		    c
		CODE
		assert_equal [1, 2], out.values
	end

	# Regression: a `for ... by` chunk was a bare Code::Array with no link to the Array type, so it had no Array methods (`to_s`, `get`, ...) and printed as a Ruby object.
	def test_for_by_chunks_are_real_arrays_regression
		out = Code.interp <<~CODE
		    out := []
		    for [10, 20, 30] by 2,1
		    	out.push(it.to_s())
		    end
		    out
		CODE
		assert_equal ['[10, 20]', '[20, 30]', '[30]'], out.values
	end

	# Regression: `[2] + [1]` built a bare Code::Array with no link to the Array type, so it had no Array methods.
	def test_array_plus_gives_a_real_array_regression
		out = Code.interp <<~CODE
		    x := [2] + [1]
		    x.count()
		CODE
		assert_equal 2, out
	end

	# Regression: Array `-`, `*`, `&` and `|` crashed with a Ruby NoMethodError.
	def test_array_minus_times_and_or_regression
		assert_equal [1, 3], Code.interp('[2, 1, 2, 3] - [2]').values
		assert_equal [2, 2, 2], Code.interp('([2] * 3)').values
		assert_equal 3, Code.interp('([2] * 3).count()')
		assert_equal '1, 2, 3', Code.interp("[1, 2, 3] * ', '")
		assert_equal '', Code.interp("[] * ','")
		assert_equal [2, 3], Code.interp('[1, 2, 2, 3] & [2, 3, 4]').values
		assert_equal [1, 2, 3], Code.interp('[1, 2, 2] | [2, 3]').values
	end

	def test_array_minus_and_or_use_the_languages_own_equality
		out = Code.interp <<~CODE
		    H <x: Int>
		    a := [H(1), H(2)]
		    b := [H(2)]
		    [(a - b).count(), (a & b).count(), (a | b).count()]
		CODE
		assert_equal [1, 1, 2], out.values
	end

	# Regression: a struct-typed member printed its type as `Struct` instead of the struct's own name, because a named struct kept the display name it was built with.
	def test_struct_typed_member_prints_the_struct_name_regression
		out = Code.interp <<~CODE
		    Hex <x: Int>
		    Move <from: Hex>
		    "`Move(from := Hex(1))`"
		CODE
		assert_equal '<from: Hex = <x: Integer = 1>>', out
	end

	# Regression: a comment whose text was `)` matched `curr? ')'` in the parser and closed the function body early. Code.interp removes comments before parsing, so this goes through Code.parse, the way the Declarator parses an `@load`ed file.
	def test_comment_holding_a_delimiter_does_not_end_a_body_regression
		refute_raises do
			Code.parse <<~CODE
			    f (;
			    	x := 1
			    # )
			    # ;
			    	x
			    )
			CODE
		end
	end

	def test_bitwise_and_or_on_numbers_still_work_after_array_overloads
		assert_equal [2, 7], Code.interp('[6 & 3, 6 | 1]').values
	end

	# The message said "does not respond to `nil`", because the ivar was set after Code::Error had already formatted it. It also had no location, because the error got the instance, not the `@ruby` line.
	def test_missing_ruby_proxy_names_the_method_and_points_at_the_ruby_line
		error = assert_raises Code::Missing_Ruby_Proxy_Declaration do
			Code.interp <<~CODE
			    Thing {
			    	go (;
			    		@ruby
			    	)
			    }
			    Thing().go()
			CODE
		end
		assert_equal 'proxy_go', error.proxy_method_name
		assert_equal 'Thing does not respond to `proxy_go`', error.detail_message
		assert_equal 'ruby', error.expression.value
		assert_equal [3, 3], [error.expression.line_start, error.expression.column_start]

		plain = error.message.gsub(/\e\[[\d;]*m/, '')
		assert_includes plain, '@ruby'
		refute_includes plain, 'unknown location'
	end

	def test_missing_static_ruby_proxy_names_the_type
		error = assert_raises Code::Missing_Ruby_Proxy_Declaration do
			Code.interp <<~CODE
			    Thing {
			    	Self.make (;
			    		@ruby
			    	)
			    }
			    Thing.make()
			CODE
		end
		assert_equal 'Thing does not respond to `proxy_make`', error.detail_message
		assert_equal 3, error.expression.line_start
	end

	def test_a_return_in_an_if_body_skips_the_rest_of_the_body
		out = Code.interp <<~CODE
			ran := []

			go (;
				if true
					return 'early'
					ran.push('body')
				end
				ran.push('after')
			)

			<go(), ran.count()>
		CODE
		assert_equal ['early', 0], out.values
	end

	def test_a_return_in_an_else_or_elif_body_skips_the_rest_of_the_body
		out = Code.interp <<~CODE
			in_else (;
				unless true
					'body'
				else
					return 'early'
					'late'
				end
			)

			in_elif (;
				if false
					'body'
				elif true
					return 'early'
					'late'
				end
				'after'
			)

			<in_else(), in_elif()>
		CODE
		assert_equal ['early', 'early'], out.values
	end

	def test_a_return_in_a_when_body_skips_the_rest_of_the_body
		out = Code.interp <<~CODE
			after_body (t;
				if t
				when 'a'
					return 'early'
					'late'
				end
			)

			after_else (t;
				if t
					'body'
				else
				when nil
					return 'early'
					'late'
				end
			)

			<after_body('a'), after_else(nil)>
		CODE
		assert_equal ['early', 'early'], out.values
	end

	def test_a_return_unless_in_a_when_body_gives_back_the_value
		out = Code.interp <<~CODE
			Bad + Error <>

			find (-> Bad | Nil;
				nil\\Bad
			)

			go (t;
				if t
				when 'a'
					found := find()
					return found unless found
					found.missing
				end
			)

			go('a') =>= nil\\Bad
		CODE
		assert_equal true, out
	end

	def test_a_return_in_a_while_body_ends_the_loop_and_the_function
		out = Code.interp <<~CODE
			in_body (;
				i := 0
				while i < 3
					i += 1
					return i if i == 1
				end
				'after'
			)

			in_when (;
				i := 0
				while i < 3
					i += 1
				when true
					return 'early'
					'late'
				end
				'after'
			)

			<in_body(), in_when()>
		CODE
		assert_equal [1, 'early'], out.values
	end

	def test_a_return_in_a_block_skips_the_rest_of_the_block
		out = Code.interp <<~CODE
			go (;
				{
					return 'early'
					'late'
				}
				'after'
			)

			go()
		CODE
		assert_equal 'early', out
	end

	# `Dictionary()` raised Dictionary_Dot_Write, because its constructor did `self.hash = hash`.
	def test_the_dictionary_constructor
		assert_equal({}, Code.interp("Dictionary()").hash)
		assert_equal({ 'a' => 1 }, Code.interp("Dictionary({a = 1})").hash)

		out = Code.interp <<~CODE
			original := {a = 1}
			copy     := Dictionary(original)
			copy[:b] = 2
			original
		CODE
		assert_equal({ 'a' => 1 }, out.hash)
	end

	# A type with a standard library name used to reopen the built-in; through an alias (`Map :: Dictionary`), it changed `Dictionary`. Now it is a new type, and `@push_scope` is the one way to change a built-in.
	def test_a_type_named_like_an_alias_is_its_own_type
		out = Code.interp <<~CODE
			Map {
				width := 10
			}

			<Map().width, Map.@name>
		CODE
		assert_equal [10, 'Map'], out.values

		assert_raises Code::Undeclared_Identifier do
			Code.interp <<~CODE
				Map {
					width := 10
				}

				{a = 1}.width
			CODE
		end
	end

	def test_a_type_named_like_a_built_in_shadows_it
		out = Code.interp <<~CODE
			Time {
				ticks := 0
			}

			Time().ticks
		CODE
		assert_equal 0, out

		assert_raises Code::Undeclared_Identifier do
			Code.interp <<~CODE
				Float {
					bits := 32
				}

				x := 1.5
				x.bits
			CODE
		end
	end

	def test_push_scope_still_changes_a_built_in
		out = Code.interp <<~CODE
			@push_scope String
			shout (;
				upcase() + "!"
			)
			@pop_scope String

			"hi".shout()
		CODE
		assert_equal 'HI!', out
	end

	# An instance built with `Type()` keeps its own copy of each method, so `@push_scope` did not reach an instance built before it, and the type's body gave an instance built after it the old method again.
	def test_push_scope_overrides_a_method_on_instances_built_before_and_after
		out = Code.interp <<~CODE
			Button {
				label := 'default'

				greet (;
					"hi from `label`"
				)

				other (;
					'other'
				)
			}

			before := Button()
			before.label = 'before'

			mine := Button()
			@push_scope mine
			other (;
				'its own'
			)
			@pop_scope mine

			@push_scope Button
			greet (;
				"hello from `label`"
			)
			other (;
				'new other'
			)
			label := 'pushed'
			@pop_scope Button

			after := Button()
			<before.greet(), after.greet(), before.other(), mine.other()>
		CODE
		assert_equal ['hello from before', 'hello from default', 'new other', 'its own'], out.values
	end

	def test_push_scope_overrides_a_built_in_method_on_an_array_built_before
		out = Code.interp <<~CODE
			numbers := Array([1, 2, 3])

			@push_scope Array
			each ( func;
				for values
					func(it * 10)
				end
			)
			@pop_scope Array

			seen := []
			numbers.each((it;
				seen.push(it)
			))
			seen
		CODE
		assert_equal [10, 20, 30], out.values
	end

	# `return true if x for xs` parsed as `return true if (x for xs)`, so the condition was the loop's last pass, and only the last item counted. A trailing `for` now applies to the whole statement.
	def test_a_trailing_for_applies_to_the_whole_postfix_if
		out = Code.interp <<~CODE
			starts_with_any? ( text: String, prefixes: Array\\String -> Bool;
				return true if text.start_with?(it) for prefixes
				false
			)

			<starts_with_any?('ax', ['a', 'b']), starts_with_any?('bx', ['a', 'b']), starts_with_any?('cx', ['a', 'b'])>
		CODE
		assert_equal [true, true, false], out.values

		expr = Code.parse('return true if g(it) for xs').first
		assert_kind_of Code::For_Loop_Expr, expr
		assert_kind_of Code::Conditional_Expr, expr.body.first
	end

	def test_a_trailing_for_applies_to_the_whole_postfix_unless
		out = Code.interp <<~CODE
			kept := []
			kept << it unless it == 2 for [1, 2, 3]
			kept
		CODE
		assert_equal [1, 3], out.values
	end

	def test_a_grouped_for_stays_the_condition
		expr = Code.parse('return true if (g(it) for xs)').first
		assert_kind_of Code::Conditional_Expr, expr
	end

	# `Methods :: GET | HEAD` with `GET := "GET"` read `GET` as a type name, so no value matched it, silently.
	def test_a_constant_that_holds_a_literal_is_a_literal_type
		out = Code.interp <<~CODE
			GET  := "GET"
			HEAD := "HEAD"
			Methods :: GET | HEAD

			[("GET" =>= Methods), ("HEAD" =>= Methods), ("BREW" =>= Methods)]
		CODE
		assert_equal [true, true, false], out.values

		assert_raises Code::Type_Contract_Violation do
			Code.interp <<~CODE
				GET  := "GET"
				HEAD := "HEAD"
				Methods :: GET | HEAD

				method: Methods = "BREW"
			CODE
		end
	end

	def test_a_constant_that_holds_a_literal_as_a_one_name_alias
		out = Code.interp <<~CODE
			GET := "GET"
			Get_Only :: GET

			[("GET" =>= Get_Only), ("HEAD" =>= Get_Only)]
		CODE
		assert_equal [true, false], out.values
	end

	# A name in a chain is looked up when a value is checked, so the constant can come after the alias
	def test_a_constant_that_holds_a_literal_declared_after_the_alias
		out = Code.interp <<~CODE
			Methods :: GET | "HEAD"
			GET := "GET"

			[("GET" =>= Methods), ("BREW" =>= Methods)]
		CODE
		assert_equal [true, false], out.values
	end

	def test_a_constant_that_holds_a_value_raises_in_a_type_alias
		error = assert_raises Code::Not_A_Type_Or_Literal do
			Code.interp <<~CODE
				LIST := [1, 2]
				Listed :: LIST | String
			CODE
		end
		assert_equal 'LIST', error.name
	end

	# A tagged nil with a message is an Instance, and showed as `nil` or as the Ruby object
	def test_a_tagged_nil_with_a_message_shows_its_tag
		out = Code.interp <<~CODE
			Bad_Request + Error <>

			fail (-> Int | Nil;
				return nil\\Bad_Request('why')
			)

			"`nil\\Bad_Request('why')` `fail()`"
		CODE
		assert_equal 'nil\Bad_Request nil\Bad_Request', out.to_s
	end

	# A value that Ruby builds (a socket from `wait_for_connection`) found its type only in the standard library or in Global, so with a named load it reached none of its type's methods, and `.read_available` called the Ruby method instead of naming it
	def test_a_value_ruby_builds_finds_its_type_in_a_named_load
		out = Code.interp <<~CODE
			Net := @load 'lang/tcp_server'

			server     := Net.Tcp_Server(0)
			client     := Net.Tcp_Socket('localhost', server.port)
			connection := server.wait_for_connection()
			method     := connection.read_available

			client.close()
			connection.close()
			server.close()
			method
		CODE
		assert_instance_of Code::Func, out
	end

	# `xs[i] += 1` computed the new value, then declared it on the current scope under a nil name, so the Array did not change and no error was raised
	def test_a_compound_operator_writes_through_a_subscript
		out = Code.interp <<~CODE
			numbers := [1, 2, 3]
			numbers[1] += 10
			numbers[0] *= 5
			numbers[-1] -= 1

			grid := [[1, 2], [3]]
			grid[0][1] += 5

			counts := {:x = 1}
			counts[:x] += 4

			<numbers, grid[0][1], counts[:x], numbers.sum()>
		CODE
		assert_equal [5, 12, 2], out.values[0].values
		assert_equal 7, out.values[1]
		assert_equal 5, out.values[2]
		assert_equal 19, out.values[3]
	end

	# `xs[next_index()] += 1` evaluated the key two times, so it read one slot and wrote the next
	def test_a_compound_operator_evaluates_a_subscript_one_time
		out = Code.interp <<~CODE
			calls := 0

			next_index (;
				calls += 1
				calls - 1
			)

			numbers := [10, 20, 30]
			numbers[next_index()] += 1

			reads := 0

			get_numbers (;
				reads += 1
				numbers
			)

			get_numbers()[1] += 2

			<numbers, calls, reads>
		CODE
		assert_equal [11, 22, 30], out.values[0].values
		assert_equal 1, out.values[1]
		assert_equal 1, out.values[2]
	end

	# `d[:missing] += 1` reads nil, and nil has no `+`. It raised a raw NoMethodError, while `nil + 1` raises Undeclared_Infix_Operator.
	def test_a_compound_operator_on_a_value_without_the_operator_raises
		[
			"counts := {:x = 1}\ncounts[:y] += 1",
			"numbers := [1]\nnumbers[5] += 1",
			"x := nil\nx += 1",
			"s := 'a'\ns -= 1",
		].each do |source|
			assert_raises(Code::Undeclared_Infix_Operator, source) { Code.interp source }
		end
	end

	# `next_counter().n += 1` evaluated the receiver two times, so it read one Counter and wrote the next
	def test_a_compound_operator_evaluates_a_member_receiver_one_time
		out = Code.interp <<~CODE
			Counter {
				n := 10
			}

			counters := [Counter(), Counter()]
			calls    := 0

			next_counter (;
				calls += 1
				counters[calls - 1]
			)

			next_counter().n += 1

			Holder {
				counter := Counter()

				bump (;
					self.counter.n += 5
				)
			}

			reads  := 0
			holder := Holder()

			get_holder (;
				reads += 1
				holder
			)

			get_holder().counter.n += 2
			holder.bump()

			<counters[0].n, counters[1].n, calls, holder.counter.n, reads>
		CODE
		assert_equal [11, 10, 1, 17, 1], out.values
	end

	def test_a_compound_operator_on_a_member_still_checks_the_member
		assert_raises(Code::Undeclared_Identifier) { Code.interp "T {\n\tv := 1\n}\nt := T()\nt.missing += 1" }
		assert_raises(Code::Receiver_Is_Nil) { Code.interp "n := nil\nn.v += 1" }
		assert_raises(Code::Type_Contract_Violation) do
			Code.interp <<~CODE
				Money {
					@operator + @infix ( left, right;
						"not money"
					)
				}

				Wallet {
					money: Money = Money()
				}

				wallet := Wallet()
				wallet.money += 1
			CODE
		end
		assert_raises(Code::Cannot_Reassign_Constant) { Code.interp "T {\n\tLIMIT := 1\n}\nt := T()\nt.LIMIT += 1" }
	end

	# `t.?v += 1` read the member, then wrote the result to the current scope under a nil name, so the member did not change and no error was raised
	def test_a_compound_operator_through_an_optional_dot_works_like_a_dot
		out = Code.interp <<~CODE
			Counter {
				n := 1
				m := nil
			}

			counter := Counter()
			counter.?n += 2
			counter.?m ||= 7

			reads := 0

			get_counter (;
				reads += 1
				counter
			)

			get_counter().?n += 3

			<counter.n, counter.m, reads>
		CODE
		assert_equal [6, 7, 1], out.values
	end

	def test_a_compound_operator_through_an_optional_dot_on_a_nil_does_nothing
		out = Code.interp <<~CODE
			Failed <>

			calls := 0

			next_value (;
				calls += 1
				calls
			)

			plain  := nil
			tagged := nil\\Failed

			first  := (plain.?n += next_value())
			second := (tagged.?n ||= next_value())

			<first, second, calls, plain>
		CODE
		assert_nil out.values[0]
		assert_nil out.values[1]
		assert_equal 0, out.values[2]
		assert_nil out.values[3]
	end

	def test_a_compound_operator_through_an_optional_dot_still_checks_the_member
		assert_raises(Code::Undeclared_Identifier) { Code.interp "T {\n\tv := 1\n}\nt := T()\nt.?missing += 1" }
		assert_raises(Code::Undeclared_Identifier) { Code.interp "missing.?v += 1" }
		assert_raises(Code::Cannot_Reassign_Constant) { Code.interp "T {\n\tLIMIT := 1\n}\nt := T()\nt.?LIMIT += 1" }
	end

	# `t.?v = 5` raised a raw RuntimeError, because a `.?` target fell through to the code for a plain name
	def test_an_assignment_through_an_optional_dot_works_like_a_dot
		out = Code.interp <<~CODE
			Counter {
				n := 1
			}

			counter := Counter()
			counter.?n = 5

			reads := 0

			get_counter (;
				reads += 1
				counter
			)

			second := (get_counter().?n = 6)

			<counter.n, second, reads>
		CODE
		assert_equal [6, 6, 1], out.values
	end

	def test_an_assignment_through_an_optional_dot_on_a_nil_does_nothing
		out = Code.interp <<~CODE
			Failed <>

			calls := 0

			next_value (;
				calls += 1
				calls
			)

			plain  := nil
			tagged := nil\\Failed

			first  := (plain.?n = next_value())
			second := (tagged.?n = next_value())

			<first, second, calls, plain>
		CODE
		assert_nil out.values[0]
		assert_nil out.values[1]
		assert_equal 0, out.values[2]
		assert_nil out.values[3]
	end

	def test_an_assignment_through_an_optional_dot_still_checks_the_member
		assert_raises(Code::Cannot_Assign_Undeclared_Identifier) { Code.interp "T {\n\tv := 1\n}\nt := T()\nt.?missing = 1" }
		assert_raises(Code::Undeclared_Identifier) { Code.interp "missing.?v = 1" }
		assert_raises(Code::Cannot_Reassign_Constant) { Code.interp "T {\n\tLIMIT := 1\n}\nt := T()\nt.?LIMIT = 1" }
		assert_raises(Code::Type_Contract_Violation) { Code.interp "T {\n\tv: Int = 1\n}\nt := T()\nt.?v = 'a'" }
	end

	# `t.?v := 5` did not change `t.v`, and gave no error
	def test_a_declaration_through_an_optional_dot_is_a_parse_error
		["t.?v := 5", "a.b.?c := 5", "get().?v := 5"].each do |source|
			assert_raises(Code::Cannot_Declare_Through_Optional_Dot, source) { Code.parse source }
		end
		refute_raises { Code.parse "t.?v.w := 5" }
		refute_raises { Code.parse "t.v := 5" }
		refute_raises { Code.parse "f(n := t.?v)" }
	end

	def test_a_compound_operator_on_a_static_member_works
		out = Code.interp <<~CODE
			Counter {
				Self.count := 0

				bump (;
					Self.count += 1
				)
			}

			Counter().bump()
			Counter.count += 2
			Counter.count
		CODE
		assert_equal 3, out
	end

	# A compound operator did not look at a type's `@operator`, so `xs -= [1]` raised, while `xs - [1]` worked
	def test_a_compound_operator_uses_the_operator_of_its_type
		out = Code.interp <<~CODE
			Money {
				cents := 0

				@operator + @infix ( left, right;
					result := Money()
					result.cents = left.cents + right
					result
				)
			}

			wallet := Money()
			wallet += 5
			wallet += 2

			less  := [1, 2, 3]
			less -= [1]

			either  := [1, 2]
			either |= [2, 3]

			both  := [1, 2]
			both &= [2, 3]

			<wallet.cents, less, either, both>
		CODE
		assert_equal 7, out.values[0]
		assert_equal [2, 3], out.values[1].values
		assert_equal [1, 2, 3], out.values[2].values
		assert_equal [2], out.values[3].values
	end

	def test_an_operator_of_a_compound_form_replaces_the_whole_operation
		out = Code.interp <<~CODE
			Counter {
				n := 0

				@operator += @infix ( left, right;
					left.n = left.n + right
					:not_assigned
				)
			}

			counter := Counter()
			before  := counter
			counter += 3
			<counter.n, before.n>
		CODE
		assert_equal [3, 3], out.values
	end

	# `||=` and `&&=` are in reference.md, but each one sent the Ruby method `||` or `&&`, which does not exist
	def test_logical_compound_operators_assign_like_their_logical_operators
		out = Code.interp <<~CODE
			a := nil
			a ||= 1

			b := 2
			b ||= 3

			c := 2
			c &&= 3

			d := false
			d &&= 3

			Missing <>
			e := nil\\Missing
			e ||= 4

			f := {:x = nil}
			f[:x] ||= 5

			<a, b, c, d, e, f[:x]>
		CODE
		assert_equal [1, 2, 3, false, 4, 5], out.values
	end

	def test_logical_compound_operators_run_the_right_side_only_when_they_assign
		out = Code.interp <<~CODE
			calls := 0

			next_value (;
				calls += 1
				calls
			)

			a := 9
			a ||= next_value()

			b := nil
			b &&= next_value()

			c := nil
			c ||= next_value()

			d := 9
			d &&= next_value()

			<a, b, c, d, calls>
		CODE
		assert_equal 9, out.values[0]
		assert_nil out.values[1]
		assert_equal 1, out.values[2]
		assert_equal 2, out.values[3]
		assert_equal 2, out.values[4]
	end

	def test_a_logical_compound_operator_still_needs_a_declared_name
		assert_raises(Code::Undeclared_Identifier) { Code.interp "missing ||= 1" }
	end

	# `xs += [3]` built its Array outside the interpreter, with no link to its type, so its methods were not there and it printed as a Ruby object
	def test_a_compound_operator_result_is_linked_to_its_type
		out = Code.interp <<~CODE
			xs := [1, 2]
			xs += [3]

			pair := <x := 1>
			pair += <y := 2>

			<xs.length(), "`xs`", pair.y>
		CODE
		assert_equal 3, out.values[0]
		assert_equal '[1, 2, 3]', out.values[1].value
		assert_equal 2, out.values[2]
	end

	def test_a_compound_operator_keeps_its_plain_values
		out = Code.interp <<~CODE
			n := 7
			n += 1
			n *= 2
			n -= 1
			n /= 3
			n %= 4
			n **= 2
			n <<= 2
			n >>= 1
			n |= 1
			n &= 7
			n ^= 2

			on := true
			on &= false

			s := "a"
			s += "b"

			<n, on, s, n.abs()>
		CODE
		assert_equal 1, out.values[0] # 8, 16, 15, 5, 1, 1, 4, 2, 3, 3, 1
		assert_equal false, out.values[1]
		assert_equal 'ab', out.values[2]
	end

	# These reached Ruby's own TypeError or NoMethodError, with a Ruby backtrace in place of the language's error
	def test_an_operator_that_cannot_take_its_right_side_raises_a_language_error
		{
			'1 + "a"'                => ['+', 'Integer', 'String'],
			'2 ** "a"'               => ['**', 'Integer', 'String'],
			'[1] + 2'                => ['+', 'Array', 'Integer'],
			'1 & "a"'                => ['&', 'Integer', 'String'],
			'1.5 << 1'               => ['<<', 'Float', 'Integer'],
			"x := 1\nx += 'a'"       => ['+', 'Integer', 'String'],
			"x := [1]\nx += 2"       => ['+', 'Array', 'Integer'],
			"xs := [1]\nxs[0] += 'a'" => ['+', 'Integer', 'String'],
		}.each do |source, (operator, left_type, right_type)|
			error = assert_raises(Code::Invalid_Infix_Operands, source) { Code.interp source }
			assert_equal [operator, left_type, right_type], [error.operator, error.left_type, error.right_type], source
		end
	end

	# `if right when it =>= String ... else @panic` reached `else` only for a falsy right side, so `"a" + 1` gave nil
	def test_adding_a_non_string_to_a_string_panics
		['"a" + 1', "s := 'a'\ns += 1", '"a" + nil'].each do |source|
			assert_raises(RuntimeError, source) { Code.interp source }
		end
	end

	def test_a_bare_return_before_a_postfix_condition
		out = Code.interp <<~CODE
			when_zero ( x;
				return if x == 0
				'other'
			)

			when_falsy ( x;
				return unless x
				'truthy'
			)

			[when_zero(0), when_zero(1), when_falsy(false), when_falsy(true)]
		CODE
		assert_equal [nil, 'other', nil, 'truthy'], out.values
	end

	def test_clear_empties_an_array_in_place
		out = Code.interp <<~CODE
			items := [1, 2, 3]
			same  := items
			given := items.clear()
			kept? := given.@object_id == items.@object_id
			<items.count(), same.count(), kept?>
		CODE
		assert_equal [0, 0, true], out.values
	end

	def test_a_cleared_array_key_is_still_found
		out = Code.interp <<~CODE
			key  := [1, 2]
			dict := {}
			dict[key] = 'found'
			key.clear()
			dict[[]]
		CODE
		assert_equal 'found', out
	end

	# A function found through a splat was bound to the scope that splats it, so a static `@ruby` method looked for its proxy there.
	def test_a_static_ruby_method_reached_through_a_splat_finds_its_proxy
		assert_equal 4, Code.interp("{\n\t@splatr Buffer\n\tsize_of(:u32)\n}")
		assert_equal 4, Code.interp("@splatr Buffer\nsize_of(:u32)")
	end
end
