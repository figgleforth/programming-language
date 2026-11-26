require 'minitest/autorun'
require_relative '../ruby/main'
require_relative 'base_test'
require 'timeout'

class Parser_Test < Base_Test
	def test_identifiers
		zipped = %w(variable_or_function CONSTANT Type).zip %I(identifier IDENTIFIER Identifier)
		zipped.each do |code, type|
			out = Code.parse code
			assert_kind_of Code::Identifier_Expr, out.first
			assert_equal code, out.first.value
			assert_nil out.first.type
		end
	end

	def test_integers_and_floats
		out = Code.parse '4'
		assert_kind_of Code::Number_Expr, out.first
		assert_equal 4, out.first.value
		assert_equal :integer, out.first.type

		out = Code.parse '2.3'
		assert_kind_of Code::Number_Expr, out.first
		assert_equal 2.3, out.first.value
		assert_equal :float, out.first.type
	end

	# Each alternate number kind now parses to its own dedicated subclass, not the shared base -- while a plain integer/float still stays a bare Code::Number_Expr. All four remain `is_a? Code::Number_Expr` (they subclass it), so nothing that only cares about "is this a number" needs to change.
	def test_number_literal_kinds_parse_to_their_own_subclass
		out = Code.parse '0b1010'
		assert_instance_of Code::Binary_Expr, out.first
		assert_kind_of Code::Number_Expr, out.first

		out = Code.parse '0xff'
		assert_instance_of Code::Hexadecimal_Expr, out.first
		assert_kind_of Code::Number_Expr, out.first

		out = Code.parse '1e10'
		assert_instance_of Code::Scientific_Notation_Expr, out.first
		assert_kind_of Code::Number_Expr, out.first

		out = Code.parse '4'
		assert_instance_of Code::Number_Expr, out.first
		refute_instance_of Code::Binary_Expr, out.first
		refute_instance_of Code::Hexadecimal_Expr, out.first
		refute_instance_of Code::Scientific_Notation_Expr, out.first

		out = Code.parse '2.3'
		assert_instance_of Code::Number_Expr, out.first
	end

	def test_binary_literal_parses_to_the_correct_integer_value
		out = Code.parse '0b1010'
		assert_kind_of Code::Number_Expr, out.first
		assert_equal :binary, out.first.type
		assert_equal 10, out.first.value

		out = Code.parse '0b0'
		assert_equal 0, out.first.value
	end

	def test_hexadecimal_literal_parses_to_the_correct_integer_value
		out = Code.parse '0xff'
		assert_kind_of Code::Number_Expr, out.first
		assert_equal :hexadecimal, out.first.type
		assert_equal 255, out.first.value

		out = Code.parse '0xff00ffff'
		assert_equal 4278255615, out.first.value
	end

	def test_scientific_notation_literal_parses
		out = refute_raises { Code.parse '1e10' }
		assert_kind_of Code::Number_Expr, out.first
		assert_equal :scientific_notation, out.first.type
		assert_equal 1e10, out.first.value

		out = refute_raises { Code.parse '1.5e-10' }
		assert_equal 1.5e-10, out.first.value
	end

	def test_hexadecimal_literal_composes_in_an_expression
		out = Code.parse '0xff + 1'
		assert_kind_of Code::Infix_Expr, out.first
		assert_equal '+', out.first.operator.value

		assert_kind_of Code::Number_Expr, out.first.left
		assert_equal :hexadecimal, out.first.left.type
		assert_equal 255, out.first.left.value

		assert_kind_of Code::Number_Expr, out.first.right
		assert_equal :integer, out.first.right.type
		assert_equal 1, out.first.right.value
	end

	def test_binary_literal_composes_in_an_expression
		out = Code.parse '0b101 + 0b1'
		assert_kind_of Code::Infix_Expr, out.first
		assert_equal '+', out.first.operator.value

		assert_kind_of Code::Number_Expr, out.first.left
		assert_equal :binary, out.first.left.type
		assert_equal 5, out.first.left.value

		assert_kind_of Code::Number_Expr, out.first.right
		assert_equal :binary, out.first.right.type
		assert_equal 1, out.first.right.value
	end

	def test_scientific_notation_literal_composes_in_an_expression
		out = Code.parse '1e2 + 1'
		assert_kind_of Code::Infix_Expr, out.first
		assert_equal '+', out.first.operator.value

		assert_kind_of Code::Number_Expr, out.first.left
		assert_equal :scientific_notation, out.first.left.type
		assert_equal 100.0, out.first.left.value

		assert_kind_of Code::Number_Expr, out.first.right
		assert_equal :integer, out.first.right.type
		assert_equal 1, out.first.right.value
	end

	def test_negative_hexadecimal_literal
		out = refute_raises { Code.parse '-0xff' }
		assert_equal 1, out.count
		assert_kind_of Code::Number_Expr, out.first
		assert_equal :hexadecimal, out.first.type
		assert_equal(-255, out.first.value)
	end

	def test_negative_binary_literal
		out = refute_raises { Code.parse '-0b101' }
		assert_equal 1, out.count
		assert_kind_of Code::Number_Expr, out.first
		assert_equal :binary, out.first.type
		assert_equal(-5, out.first.value)
	end

	def test_arithmetic_between_number_and_binary
		out = Code.parse '6 + 0b10'
		assert_kind_of Code::Infix_Expr, out.first
		assert_equal '+', out.first.operator.value
		assert_equal [6, :integer], [out.first.left.value, out.first.left.type]
		assert_equal [2, :binary], [out.first.right.value, out.first.right.type]

		out = Code.parse '0b10 - 6'
		assert_equal '-', out.first.operator.value
		assert_equal [2, :binary], [out.first.left.value, out.first.left.type]
		assert_equal [6, :integer], [out.first.right.value, out.first.right.type]
	end

	def test_arithmetic_between_number_and_hexadecimal
		out = Code.parse '6 * 0x4'
		assert_kind_of Code::Infix_Expr, out.first
		assert_equal '*', out.first.operator.value
		assert_equal [6, :integer], [out.first.left.value, out.first.left.type]
		assert_equal [4, :hexadecimal], [out.first.right.value, out.first.right.type]

		out = Code.parse '0x4 / 6'
		assert_equal '/', out.first.operator.value
		assert_equal [4, :hexadecimal], [out.first.left.value, out.first.left.type]
		assert_equal [6, :integer], [out.first.right.value, out.first.right.type]
	end

	def test_arithmetic_between_number_and_scientific_notation
		out = Code.parse '6 + 1e1'
		assert_kind_of Code::Infix_Expr, out.first
		assert_equal '+', out.first.operator.value
		assert_equal [6, :integer], [out.first.left.value, out.first.left.type]
		assert_equal [10.0, :scientific_notation], [out.first.right.value, out.first.right.type]

		out = Code.parse '1e1 - 6'
		assert_equal '-', out.first.operator.value
		assert_equal [10.0, :scientific_notation], [out.first.left.value, out.first.left.type]
		assert_equal [6, :integer], [out.first.right.value, out.first.right.type]
	end

	def test_arithmetic_between_binary_and_hexadecimal
		out = Code.parse '0b10 + 0x4'
		assert_kind_of Code::Infix_Expr, out.first
		assert_equal '+', out.first.operator.value
		assert_equal [2, :binary], [out.first.left.value, out.first.left.type]
		assert_equal [4, :hexadecimal], [out.first.right.value, out.first.right.type]

		out = Code.parse '0x4 * 0b10'
		assert_equal '*', out.first.operator.value
		assert_equal [4, :hexadecimal], [out.first.left.value, out.first.left.type]
		assert_equal [2, :binary], [out.first.right.value, out.first.right.type]
	end

	def test_arithmetic_between_binary_and_scientific_notation
		out = Code.parse '0b10 + 1e1'
		assert_kind_of Code::Infix_Expr, out.first
		assert_equal '+', out.first.operator.value
		assert_equal [2, :binary], [out.first.left.value, out.first.left.type]
		assert_equal [10.0, :scientific_notation], [out.first.right.value, out.first.right.type]

		out = Code.parse '1e1 - 0b10'
		assert_equal '-', out.first.operator.value
		assert_equal [10.0, :scientific_notation], [out.first.left.value, out.first.left.type]
		assert_equal [2, :binary], [out.first.right.value, out.first.right.type]
	end

	def test_arithmetic_between_hexadecimal_and_scientific_notation
		out = Code.parse '0x4 + 1e1'
		assert_kind_of Code::Infix_Expr, out.first
		assert_equal '+', out.first.operator.value
		assert_equal [4, :hexadecimal], [out.first.left.value, out.first.left.type]
		assert_equal [10.0, :scientific_notation], [out.first.right.value, out.first.right.type]

		out = Code.parse '1e1 * 0x4'
		assert_equal '*', out.first.operator.value
		assert_equal [10.0, :scientific_notation], [out.first.left.value, out.first.left.type]
		assert_equal [4, :hexadecimal], [out.first.right.value, out.first.right.type]
	end

	# A chain of all four kinds together, left-associative like any other `+` chain: `((6 + 0b10) + 0x4) + 1e1`.
	def test_arithmetic_chain_across_all_four_number_kinds
		out = Code.parse '6 + 0b10 + 0x4 + 1e1'
		top = out.first
		assert_kind_of Code::Infix_Expr, top
		assert_equal [10.0, :scientific_notation], [top.right.value, top.right.type]

		mid = top.left
		assert_kind_of Code::Infix_Expr, mid
		assert_equal [4, :hexadecimal], [mid.right.value, mid.right.type]

		inner = mid.left
		assert_kind_of Code::Infix_Expr, inner
		assert_equal [6, :integer], [inner.left.value, inner.left.type]
		assert_equal [2, :binary], [inner.right.value, inner.right.type]
	end

	def test_numbers_with_prefixes
		out = Code.parse '-42'
		assert_kind_of Code::Number_Expr, out.first
		assert_equal -42, out.first.value

		out = Code.parse '+4.2'
		assert_kind_of Code::Prefix_Expr, out.first
		assert_equal '+', out.first.operator.value
		assert_equal 4.2, out.first.expression.value
		assert_kind_of Code::Number_Expr, out.first.expression
	end

	def test_numbers_with_underscores
		out = Code.parse '2_000'
		assert_equal 1, out.count
		assert_kind_of Code::Number_Expr, out.first
		assert_equal 2000, out.first.value

		out = Code.parse '3_0_'
		assert_equal 2, out.count
		assert_kind_of Code::Number_Expr, out.first
		assert_equal 30, out.first.value
		assert_kind_of Code::Identifier_Expr, out.last
		assert_equal '_', out.last.value

		out = Code.parse '_2_00'
		assert_equal 1, out.count
		refute_kind_of Code::Number_Expr, out.first
		refute_equal 200, out.first.value

		out = Code.parse '-20three'
		assert_equal 2, out.count
		assert_kind_of Code::Number_Expr, out.first
		assert_kind_of Code::Identifier_Expr, out.last
		assert_equal -20, out.first.value
		assert_equal 'three', out.last.value

		out = Code.parse '40_two'
		assert_equal 2, out.count
		assert_kind_of Code::Number_Expr, out.first
		assert_kind_of Code::Identifier_Expr, out.last
		assert_equal 40, out.first.value
		assert_equal '_two', out.last.value

		out = Code.parse '4__5__2__2'
		assert_equal 1, out.count
		assert_kind_of Code::Number_Expr, out.first
		assert_equal 4522, out.first.value

		out = Code.parse 'a1234'
		assert_equal 1, out.count
		assert_kind_of Code::Identifier_Expr, out.first
		assert_equal 'a1234', out.first.value
		refute out.first.type
	end

	def test_strings
		out = Code.parse '"A string"'
		assert_kind_of Code::String_Expr, out.first
		refute out.first.interpolated

		out = Code.parse "'Another string'"
		assert_kind_of Code::String_Expr, out.first
		refute out.first.interpolated

		out = Code.parse '"An `interpolated` string"'
		assert_kind_of Code::String_Expr, out.first
		assert out.first.interpolated

		out = Code.parse "'Another `interpolated` string'"
		assert_kind_of Code::String_Expr, out.first
		assert out.first.interpolated
	end

	def test_compound_assignments
		out = Code.parse 'numbers += 1623'
		refute_kind_of Code::Identifier_Expr, out.first
		assert_kind_of Code::Infix_Expr, out.first
		assert_kind_of Code::Number_Expr, out.first.right
		assert_equal 1, out.count

		out = Code.parse 'numbers -= 1623'
		assert_kind_of Code::Infix_Expr, out.first

		out = Code.parse 'flag |= 2'
		assert_kind_of Code::Infix_Expr, out.first
	end

	def test_operator_precedence
		out = Code.parse '1 + 2 * 3 / 4 - 5 % 6'
		assert_kind_of Code::Infix_Expr, out.first
		assert_kind_of Code::Infix_Expr, out.first.left
		assert_kind_of Code::Number_Expr, out.first.left.left
		assert_equal 1, out.first.left.left.value
		assert_equal '+', out.first.left.operator.value
		assert_kind_of Code::Infix_Expr, out.first.left.right
		assert_kind_of Code::Infix_Expr, out.first.left.right.left
		assert_kind_of Code::Number_Expr, out.first.left.right.left.left
		assert_equal 2, out.first.left.right.left.left.value
		assert_kind_of Code::Number_Expr, out.first.left.right.left.right
		assert_equal 3, out.first.left.right.left.right.value
		assert_equal '/', out.first.left.right.operator.value
		assert_kind_of Code::Number_Expr, out.first.left.right.right
		assert_equal 4, out.first.left.right.right.value
		assert_equal '-', out.first.operator.value
		assert_kind_of Code::Infix_Expr, out.first.right
		assert_kind_of Code::Number_Expr, out.first.right.left
		assert_equal 5, out.first.right.left.value
		assert_equal '%', out.first.right.operator.value
		assert_kind_of Code::Number_Expr, out.first.right.right
		assert_equal 6, out.first.right.right.value
	end

	def test_operator_precedence_with_parentheses
		out = Code.parse '1 + ((2*3) / 4) - (5 % 6)'
		assert_kind_of Code::Infix_Expr, out.first
		assert_kind_of Code::Infix_Expr, out.first.left
		assert_equal '+', out.first.left.operator.value
		assert_kind_of Code::Number_Expr, out.first.left.left
		assert_equal 1, out.first.left.left.value
		assert_kind_of Code::Circumfix_Expr, out.first.left.right
		assert_kind_of Code::Infix_Expr, out.first.left.right.expressions.first
		assert_equal '/', out.first.left.right.expressions.first.operator.value
		assert_kind_of Code::Circumfix_Expr, out.first.left.right.expressions.first.left
		assert_equal 2, out.first.left.right.expressions.first.left.expressions.first.left.value
		assert_equal '*', out.first.left.right.expressions.first.left.expressions.first.operator.value
		assert_equal 3, out.first.left.right.expressions.first.left.expressions.first.right.value
		assert_kind_of Code::Number_Expr, out.first.left.right.expressions.first.right
		assert_equal 4, out.first.left.right.expressions.first.right.value
		assert_equal '-', out.first.operator.value
		assert_kind_of Code::Circumfix_Expr, out.first.right
		assert_kind_of Code::Number_Expr, out.first.right.expressions.first.left
		assert_equal 5, out.first.right.expressions.first.left.value
		assert_equal '%', out.first.right.expressions.first.operator.value
		assert_kind_of Code::Number_Expr, out.first.right.expressions.first.right
		assert_equal 6, out.first.right.expressions.first.right.value
	end

	def test_other
		out = Code.parse 'numbers := 4815'
		assert_kind_of Code::Infix_Expr, out.first
		assert_kind_of Code::Number_Expr, out.first.right
		assert_equal 1, out.count

		out = Code.parse 'numbers,'
		assert_kind_of Code::Infix_Expr, out.first
		assert_kind_of Code::Identifier_Expr, out.first.left
		assert_equal '=', out.first.operator.value

		out = Code.parse 'Type := {}'
		assert_kind_of Code::Infix_Expr, out.first
		assert_kind_of Code::Identifier_Expr, out.first.left
		assert_kind_of Code::Circumfix_Expr, out.first.right
		assert_equal 1, out.count

		out = Code.parse 'time: Float'
		assert_equal 'Float', out.first.type.value

		out = Code.parse 'num: Int = 1 + 2'
		assert_kind_of Code::Infix_Expr, out.first
		assert_kind_of Code::Infix_Expr, out.first.right
		assert_equal 'Int', out.first.left.type.value
	end

	def test_more_fixities
		out = Code.parse '1 + 2 * 3 / 4'
		assert_kind_of Code::Infix_Expr, out.first
		assert_equal 1, out.count

		out = Code.parse '1 < 2'
		assert_kind_of Code::Infix_Expr, out.first
		assert_equal 1, out.count

		out = Code.parse '2 >= 1'
		assert_kind_of Code::Infix_Expr, out.first
		assert_equal 1, out.count

		out = Code.parse '1 != 2'
		assert_kind_of Code::Infix_Expr, out.first
		assert_equal 1, out.count

		out = Code.parse '1 == 2'
		assert_kind_of Code::Infix_Expr, out.first
		assert_equal 1, out.count

		out = Code.parse '1 < 2, 4 > 3'
		assert_kind_of Code::Infix_Expr, out.first
		assert_kind_of Code::Infix_Expr, out.last
		assert_equal 2, out.count
	end

	def test_ranges
		out = Code.parse '1..2'
		assert_kind_of Code::Infix_Expr, out.first
		assert_kind_of Code::Number_Expr, out.first.left
		assert_equal '..', out.first.operator.value
		assert_kind_of Code::Number_Expr, out.first.right
		assert_equal 1, out.first.left.value
		assert_equal 2, out.first.right.value

		out = Code.parse '3.0..4.0'
		assert_kind_of Code::Number_Expr, out.first.left
		assert_kind_of Code::Infix_Expr, out.first
		assert_equal '..', out.first.operator.value
		assert_kind_of Code::Number_Expr, out.first.right
		assert_equal 3.0, out.first.left.value
		assert_equal 4.0, out.first.right.value

		out = Code.parse '3..<4'
		assert_kind_of Code::Number_Expr, out.first.left
		assert_kind_of Code::Infix_Expr, out.first
		assert_equal '..<', out.first.operator.value
		assert_kind_of Code::Number_Expr, out.first.right
		assert_equal 3, out.first.left.value
		assert_equal 4, out.first.right.value

		out = Code.parse '5>..6'
		assert_kind_of Code::Number_Expr, out.first.left
		assert_kind_of Code::Infix_Expr, out.first
		assert_equal '>..', out.first.operator.value
		assert_kind_of Code::Number_Expr, out.first.right
		assert_equal 5, out.first.left.value
		assert_equal 6, out.first.right.value

		out = Code.parse '7>..<8'
		assert_kind_of Code::Number_Expr, out.first.left
		assert_kind_of Code::Infix_Expr, out.first
		assert_equal '>..<', out.first.operator.value
		assert_kind_of Code::Number_Expr, out.first.right
		assert_equal 7, out.first.left.value
		assert_equal 8, out.first.right.value

		out = Code.parse '1..2, 3..<4, 5>..6, 7>..<8'
		assert_equal 4, out.count
		out.each do
			assert_kind_of Code::Infix_Expr, it
			assert_kind_of Code::Number_Expr, it.left
			assert_kind_of Code::Number_Expr, it.right
		end
	end

	# `...` is no longer a range operator -- it's reserved for the variadic param sugar. `..` is the base.
	def test_triple_dot_is_variadic_only_not_a_range
		refute_includes Code::RANGE_OPERATORS, '...'
		assert_includes Code::RANGE_OPERATORS, '..'

		# `f (x...; ...)` still parses as a variadic function
		out = Code.parse 'f (x...; x)'
		assert_kind_of Code::Func_Expr, out.first
		assert out.first.parameters.first.variadic

		# endless / beginless ranges use the two-dot base now
		assert_equal '..',  Code.parse('2..').first.operator.value
		assert_equal '..',  Code.parse('..3').first.operator.value
		assert_equal '..<', Code.parse('..<3').first.operator.value
	end

	def test_comma_separated_expressions
		out = Code.parse 'a, B, 5, "cool"'
		assert_equal 4, out.count
		assert_kind_of Code::Infix_Expr, out[0]
		assert_kind_of Code::Infix_Expr, out[1]
		assert_kind_of Code::Number_Expr, out[2]
		assert_kind_of Code::String_Expr, out[3]
	end

	def test_scope_keywords
		# `self` / `Self` / `Global` are bare scope keywords -- `Keyword.member` is a plain `.` dot access.
		assert_kind_of Code::Infix_Expr, Code.parse('Global.global_scope').first
		assert_kind_of Code::Infix_Expr, Code.parse('self.this_instance').first
		assert_kind_of Code::Infix_Expr, Code.parse('Self.type_scope').first

		# The nil-init and func-name forms desugar, tagging the identifier with the keyword itself.
		nil_init = Code.parse('self.x,').first
		assert_equal 'self', nil_init.left.scope_operator.value
		assert_equal 'Self', Code.parse('Self.f (;)').first.name.scope_operator.value
		assert_equal 'Global', Code.parse('Global.g (;)').first.name.scope_operator.value
	end

	def test_functions
		out = Code.parse '(;)'
		assert_kind_of Code::Func_Expr, out.first
		assert_empty out.first.expressions
		refute out.first.name

		out = Code.parse '(;
		)'
		assert_empty out.first.expressions
		refute out.first.name

		out = Code.parse 'named_function (;)'
		assert_equal 'named_function', out.first.name.value
	end

	def test_function_params
		out = Code.parse '( with_param; )'
		assert_equal 1, out.first.parameters.count
		assert_equal 0, out.first.expressions.count

		out = Code.parse 'named ( with_param; )'
		assert_equal 'named', out.first.name.value
		assert_equal 1, out.first.parameters.count
		refute out.first.parameters.first.default
		refute out.first.parameters.first.type

		out = Code.parse '( default_values := 4; )'
		assert out.first.parameters.first.default
		assert_kind_of Code::Number_Expr, out.first.parameters.first.default

		out = Code.parse 'named ( with, multiple, params := 5; )'
		assert_equal 3, out.first.parameters.count
		assert_equal out.first.parameters.map(&:name), %w(with multiple params).map { Code::Lexeme.new(:identifier, _1) }
		assert_equal out.first.parameters.map(&:default).map(&:nil?), [true, true, false]
	end

	def test_function_bodies
		out = Code.parse '
		square ( input;
			input * input
		)'
		refute_empty out.first.expressions
		assert_kind_of Code::Infix_Expr, out.first.expressions[0]

		out = Code.parse '
		nothing ( input;
			return input
		)'
		assert_kind_of Code::Prefix_Expr, out.first.expressions[0]
		assert_kind_of Code::Identifier_Expr, out.first.expressions[0].expression
	end

	def test_function_signatures
		out = Code.parse 'nothing ( input;
			return input
		)'
		assert_equal 'nothing(input;)', out.first.signature
	end

	def test_complex_function
		out = Code.parse '
		curr? ( sequence;
			if not remainder or not lexemes?
				return false
			end

			slice := remainder.slice(0, sequence.count)
			slice.(;
				expected := sequence[at]

				if expected === Array
					expected.any? (;
						it == it2
					)
				else
					it == expected
				end
			)
		)'
		assert_kind_of Code::Func_Expr, out.first
		assert_equal 'curr?', out.first.name.value
		assert_equal 3, out.first.expressions.count
		assert_equal 1, out.first.parameters.count

		early_return = out.first.expressions[0]
		assert_kind_of Code::Conditional_Expr, early_return
		assert_kind_of Code::Infix_Expr, early_return.condition
		assert_equal 'or', early_return.condition.operator.value
		assert_kind_of Code::Prefix_Expr, early_return.condition.left
		assert_kind_of Code::Prefix_Expr, early_return.condition.right
		assert_equal 1, early_return.when_true.count # todo One for return and one for false in `return false`. Maybe I should make it a prefix keyword.

		slice = out.first.expressions[1]
		assert_kind_of Code::Infix_Expr, slice

		tap = out.first.expressions.last
		assert_kind_of Code::Infix_Expr, tap
		assert_kind_of Code::Func_Expr, tap.right
		assert_equal 2, tap.right.expressions.count
		assert_kind_of Code::Infix_Expr, tap.right.expressions.first
		assert_kind_of Code::Conditional_Expr, tap.right.expressions.last

		conditional = tap.right.expressions.last
		assert_kind_of Code::Infix_Expr, conditional.condition
		assert_equal '===', conditional.condition.operator.value
		assert_equal 1, conditional.when_true.count # todo I don't think when_true and when_false convey that they return an array
		assert_equal 1, conditional.when_false.count

		# `expected.any? (; it == it2 )` -- a member call whose single anonymous-function argument
		# dropped its own parens (the spread-lambda sugar).
		any = conditional.when_true.first
		assert_kind_of Code::Call_Expr, any
		assert_kind_of Code::Infix_Expr, any.receiver
		assert_equal '.', any.receiver.operator.value
		assert_equal 'any?', any.receiver.right.value
		assert_equal 1, any.arguments.count
		assert_kind_of Code::Func_Expr, any.arguments.first
		assert_kind_of Code::Infix_Expr, any.arguments.first.expressions.first
		assert_equal 'it', any.arguments.first.expressions.first.left.value
		assert_equal 'it2', any.arguments.first.expressions.first.right.value
	end

	def test_function_calls
		out = Code.parse '(;)()'
		assert_kind_of Code::Call_Expr, out.first
		assert_kind_of Code::Func_Expr, out.first.receiver
		assert_empty out.first.arguments

		out = Code.parse '(;)(true)'
		refute_empty out.first.arguments
		assert_kind_of Code::Identifier_Expr, out.first.arguments.first

		out = Code.parse '(;)(1, 2, 3)'
		out.first.arguments.each do
			assert_kind_of Code::Number_Expr, it
		end
	end

	def test_types
		out = Code.parse 'String {}'
		assert_kind_of Code::Type_Expr, out.first
		assert_equal 'String', out.first.name

		out = Code.parse 'Transform {
			position,
			rotation,
		}'
		assert_equal 2, out.first.expressions.count

		out = Code.parse 'Entity {
			Self += Transform
		}'
		assert_kind_of Code::Composition_Expr, out.first.expressions.first
		assert_equal '+', out.first.expressions.first.operator.value
		assert_equal 'Self', out.first.expressions.first.target
		assert_equal 'Transform', out.first.expressions.first.identifier.value
	end

	def test_a_composition_line_in_a_type_body
		out = Code.parse 'Entity {
			+ Transform
			-Vec2
		}'
		first, second = out.first.expressions
		assert_kind_of Code::Composition_Expr, first
		assert_equal '+', first.operator.value
		assert_nil first.target
		assert_equal 'Transform', first.identifier.value
		assert_kind_of Code::Composition_Expr, second
		assert_equal '-', second.operator.value
		assert_equal 'Vec2', second.identifier.value
	end

	def test_mixed_inline_compositions
		out = Code.parse 'Xform + Transform - Vec2 + This {}'
		assert_kind_of Code::Composition_Expr, out.first.expressions.first
		assert_equal '+', out.first.expressions[0].operator.value
		assert_equal 'Transform', out.first.expressions[0].identifier.value
		assert_equal '-', out.first.expressions[1].operator.value
		assert_equal 'Vec2', out.first.expressions[1].identifier.value
		assert_equal '+', out.first.expressions[2].operator.value
		assert_equal 'This', out.first.expressions[2].identifier.value
	end

	def test_control_flows
		out = Code.parse 'if true
			celebrate()
		end'
		assert_kind_of Code::Conditional_Expr, out.first
		assert_kind_of Code::Call_Expr, out.first.when_true.first

		out = Code.parse 'wrap ( number, limit;
			if number > limit
				number = 0
			end
		 )'
		assert_kind_of Code::Conditional_Expr, out.first.expressions[0]

		out = Code.parse 'if 1 + 2 * 3 == 7
			"This one!"
		elif 1 + 2 * 3 == 9
			\'No, this one!\'
		else
			\'🤯\'
		end'
		assert_kind_of Code::Conditional_Expr, out.first
		assert_kind_of Code::Conditional_Expr, out.first.when_false
		assert_kind_of Code::String_Expr, out.first.when_false.when_false.first
	end

	def test_conditionals_at_end_of_line
		out = Code.parse 'eat while lexemes? && curr?()'
		assert_kind_of Code::Conditional_Expr, out.first
		assert_kind_of Code::Infix_Expr, out.first.condition
		assert_kind_of Code::Identifier_Expr, out.first.when_true.first
	end

	def test_unless_conditional
		out = Code.parse 'do_this unless the_condition'
		assert_kind_of Code::Conditional_Expr, out.first
		assert_kind_of Code::Identifier_Expr, out.first.condition
		assert_equal 'unless', out.first.type.value
		assert_equal 'the_condition', out.first.condition.value
		assert_kind_of Code::Identifier_Expr, out.first.when_true.first
		assert_equal 'do_this', out.first.when_true.first.value
	end

	def test_until_conditional
		out = Code.parse 'repeat_this until the_condition'
		assert_kind_of Code::Conditional_Expr, out.first
		assert_kind_of Code::Identifier_Expr, out.first.condition
		assert_equal 'until', out.first.type.value
		assert_equal 'the_condition', out.first.condition.value
		assert_kind_of Code::Identifier_Expr, out.first.when_true.first
		assert_equal 'repeat_this', out.first.when_true.first.value
	end

	def test_silly_elwhile
		out        = Code.parse '
		while a
			1
		elwhile b
			2
		elwhile c
			3
		else
			4
		end
		'
		while_case = out.first
		assert_kind_of Code::Conditional_Expr, while_case
		assert_equal 'while', while_case.type.value
		assert_kind_of Code::Number_Expr, while_case.when_true.first
		assert_equal 1, while_case.when_true.first.value
		assert_kind_of Code::Conditional_Expr, while_case.when_false

		elwhile = while_case.when_false
		assert_equal 'elwhile', elwhile.type.value
		assert_kind_of Code::Number_Expr, elwhile.when_true.first
		assert_equal 2, elwhile.when_true.first.value
		assert_kind_of Code::Conditional_Expr, elwhile.when_false

		elwhile = elwhile.when_false
		assert_equal 'elwhile', elwhile.type.value
		assert_kind_of Code::Number_Expr, elwhile.when_true.first
		assert_equal 3, elwhile.when_true.first.value
		assert_kind_of Code::Number_Expr, elwhile.when_false.first
		assert_equal 4, elwhile.when_false.first.value
	end

	def test_if_else
		# Direct copy-past from test_silly_elwhile
		out = Code.parse '
		if a
			1
		elif b
			2
		elif c
			3
		else
			4
		end
		'

		# elif elif else
		if_case = out.first
		assert_kind_of Code::Conditional_Expr, if_case
		assert_equal 'if', if_case.type.value
		assert_kind_of Code::Number_Expr, if_case.when_true.first
		assert_equal 1, if_case.when_true.first.value
		assert_kind_of Code::Conditional_Expr, if_case.when_false

		elif_case = if_case.when_false
		assert_equal 'elif', elif_case.type.value
		assert_kind_of Code::Number_Expr, elif_case.when_true.first
		assert_equal 2, elif_case.when_true.first.value
		assert_kind_of Code::Conditional_Expr, elif_case.when_false

		elif_case = elif_case.when_false
		assert_equal 'elif', elif_case.type.value
		assert_kind_of Code::Number_Expr, elif_case.when_true.first
		assert_equal 3, elif_case.when_true.first.value
		assert_kind_of Code::Number_Expr, elif_case.when_false.first
		assert_equal 4, elif_case.when_false.first.value
	end

	def test_circumfixes
		out = Code.parse '[], (), {}'
		assert_equal 3, out.count
		out.each do |it|
			assert_kind_of Code::Circumfix_Expr, it
			assert_empty it.expressions
		end

		out = Code.parse '[1, 2, 3]'
		assert_equal 3, out.first.expressions.count
	end

	def test_type_init
		out = Code.parse 'Type()'
		assert_kind_of Code::Call_Expr, out.first
	end

	def test_func_call
		out = Code.parse 'funk()'
		assert_kind_of Code::Call_Expr, out.first
	end

	def test_call_expr_improvement
		out = Code.parse 'Some.thing(1)'
		assert_kind_of Code::Call_Expr, out.first
		assert_kind_of Code::Infix_Expr, out.first.receiver
		assert_kind_of Code::Number_Expr, out.first.arguments.first
	end

	def test_spread_lambda_single_anon_func_argument_drops_its_parens
		# `xs.map(x; x*2)` is sugar for `xs.map((x; x*2))` -- only when the receiver is a member
		# access / call / subscript (never a bare identifier, which stays a `f(x; body)` declaration).
		spread  = Code.parse('xs.map(x; x * 2)').first
		wrapped = Code.parse('xs.map((x; x * 2))').first

		assert_kind_of Code::Call_Expr, spread
		assert_kind_of Code::Infix_Expr, spread.receiver
		assert_equal '.', spread.receiver.operator.value
		assert_equal 1, spread.arguments.count
		assert_kind_of Code::Func_Expr, spread.arguments.first
		assert_equal 1, spread.arguments.first.parameters.count
		assert_equal 'x', spread.arguments.first.parameters.first.name.value

		# same shape as the explicitly wrapped form
		assert_equal wrapped.class, spread.class
		assert_equal wrapped.arguments.first.class, spread.arguments.first.class
	end

	def test_spread_lambda_chains
		out = Code.parse 'xs.map(x; x * 2).filter(n; n > 2)'
		assert_kind_of Code::Call_Expr, out.first
		assert_kind_of Code::Infix_Expr, out.first.receiver           # .filter
		assert_kind_of Code::Call_Expr, out.first.receiver.left       # xs.map(...)
	end

	def test_spread_lambda_does_not_touch_bare_identifier_declarations
		# `f(x; body)` at a bare identifier is still a function *declaration*, unchanged.
		assert_kind_of Code::Func_Expr, Code.parse('double(n; n * 2)').first
	end

	def test_spread_lambda_only_for_a_lone_param_shaped_argument
		# a number then more is not "one anonymous-function argument" -- no spread, and (important) no
		# parser hang trying to read `0` as a parameter.
		result = Timeout.timeout(5) { Code.parse('xs.accumulate(0, a, x; a + x)') rescue :parse_error }
		refute_nil result, 'parser must terminate on this shape rather than spinning'
	end

	# A literal's own *value* can coincidentally equal a meaningful punctuation character (`';'`, `'('`,
	# `','`, ...) -- #anon_func_param_list_follows? used to scan upcoming tokens by value alone, so an
	# ordinary string argument like `.join(';')` got mistaken for a param-list-shaped spread-lambda
	# argument, purely because its *content* happens to spell the real param/body separator.
	def test_spread_lambda_not_triggered_by_a_string_argument_matching_the_separator_character
		out = Code.parse "xs.join(';')"
		assert_kind_of Code::Call_Expr, out.first
		assert_equal 1, out.first.arguments.count
		assert_kind_of Code::String_Expr, out.first.arguments.first
	end

	def test_spread_lambda_not_triggered_by_string_arguments_matching_other_param_list_tokens
		[',', ':', '->', '<', '>', '@', '(', ')', '[', '{'].each do |value|
			out = Code.parse "xs.join('#{value}')"
			assert_kind_of Code::String_Expr, out.first.arguments.first, "failed for '#{value}'"
		end
	end

	def test_join_with_a_semicolon_separator_actually_runs_correctly
		out = Code.interp "[1, 2, 3].join(';')"
		assert_equal '1;2;3', out
	end

	# #func_declaration_follows? has the same value-vs-type shape -- a param default whose own literal
	# value contains real syntax characters (parens, the separator) must not confuse where the param
	# list/body boundary actually is.
	def test_func_declaration_with_a_punctuation_like_string_default_still_parses_correctly
		out = Code.interp "f (x := '(;)'; x), f()"
		assert_equal '(;)', out
	end

	# Root-cause fix for the whole family above: Lexeme#is (the primitive every `curr?(...)` check goes
	# through) used to match a bare string comparator against `.value` alone, with no type check -- so
	# any literal (string/symbol/number/fence) whose own content coincidentally equalled a delimiter
	# confused whichever loop was scanning for that delimiter, not just the spread-lambda/func-decl
	# lookaheads. #parse_circumfix_expr (parses every `(...)`/`[...]`/`{...}`/`|...|` grouping -- calls,
	# groupings, arrays, dicts, struct literals) is the highest-traffic example: `until curr? closing`
	# mistook a literal argument equal to the closing character for the real delimiter, ending the
	# group early and leaving the true closer to crash the parser as an "unhandled lexeme".
	def test_call_argument_matching_the_closing_paren_does_not_end_the_call_early
		out = Code.interp "[1, 2].join(')')"
		assert_equal '1)2', out
	end

	def test_array_literal_element_matching_the_closing_bracket_parses_correctly
		out = Code.interp "['a', ']']"
		assert_equal ['a', ']'], out.values
	end

	def test_dictionary_value_matching_the_closing_brace_parses_correctly
		out = Code.interp "d := {:a = 1, :b = '}'}
		d.b"
		assert_equal '}', out
	end

	def test_grouped_value_matching_the_closing_paren_parses_correctly
		out = Code.interp "t := (')')
		t"
		assert_equal ')', out
	end

	def test_struct_member_matching_the_closing_angle_bracket_parses_correctly
		out = Code.interp "s := <'>'>
		s.0"
		assert_equal '>', out
	end

	def test_return_is_an_identifier
		out = Code.parse 'return 1 + 2'
		assert_kind_of Code::Prefix_Expr, out.first
	end

	def test_return_with_conditional_at_end_of_line
		out = Code.parse 'return x unless y'
		assert_kind_of Code::Conditional_Expr, out.first
		assert_kind_of Code::Prefix_Expr, out.first.when_true.first
		assert_kind_of Code::Identifier_Expr, out.first.when_true.first.expression
		assert_kind_of Code::Identifier_Expr, out.first.condition
	end

	def test_return_with_conditionals
		out = Code.parse 'return 3 if true'
		assert_kind_of Code::Conditional_Expr, out.first
		assert_kind_of Code::Prefix_Expr, out.first.when_true.first
		assert_kind_of Code::Number_Expr, out.first.when_true.first.expression
		assert_kind_of Code::Identifier_Expr, out.first.condition
	end

	def test_identifier_dot_integer_is_an_infix
		out = Code.parse 'something.4'
		assert_kind_of Code::Infix_Expr, out.first
		assert_kind_of Code::Identifier_Expr, out.first.left
		assert_kind_of Code::Number_Expr, out.first.right
		assert_equal 4, out.first.right.value
	end

	def test_identifier_dot_float_is_an_infix
		out = Code.parse 'not_gonna_work.4.8.15'
		assert_kind_of Code::Infix_Expr, out.first
		assert_kind_of Code::Identifier_Expr, out.first.left
		assert_kind_of Code::Array_Index_Expr, out.first.right
		assert_equal '4.8.15', out.first.right.value
		assert_equal [4, 8, 15], out.first.right.indices_in_order
	end

	def test_multidot_number_lexeme
		out = Code.parse '4.8.15.16.23.42'
		assert_kind_of Code::Array_Index_Expr, out.first
		assert_equal '4.8.15.16.23.42', out.first.value
		assert_equal [4, 8, 15, 16, 23, 42], out.first.indices_in_order
	end

	def test_complex_return_with_conditionals
		out = Code.parse 'return 4+2 if true'
		assert_kind_of Code::Conditional_Expr, out.first
		assert_kind_of Code::Prefix_Expr, out.first.when_true.first
		assert_kind_of Code::Infix_Expr, out.first.when_true.first.expression
		assert_kind_of Code::Identifier_Expr, out.first.condition
	end

	def test_possibly_ambigous_type_and_func_syntax_mixture
		out = Code.parse 'x , y , z'
		assert_kind_of Code::Infix_Expr, out.first
		assert_kind_of Code::Infix_Expr, out[1]
		assert_kind_of Code::Identifier_Expr, out.last

		out = Code.parse 'x , y , z'
		assert_kind_of Code::Infix_Expr, out.first
		assert_kind_of Code::Infix_Expr, out[1]
		assert_kind_of Code::Identifier_Expr, out.last
	end

	def test_function_signature
		out = Code.parse '(-> Identifier;)'
		assert_kind_of Code::Func_Signature_Expr, out.first

		out = Code.parse '(Number -> String;)'
		assert_kind_of Code::Func_Signature_Expr, out.first

		out = Code.parse 'string (number;)'
		assert_kind_of Code::Func_Expr, out.first
	end

	# Regression: a signature-literal's own param slot could itself be a bare, unnamed nested
	# signature literal (`(Any, (Any,Any;) -> Any;)`) -- used to crash with a raw Ruby RuntimeError
	# ("unexpected '(' in function parameter list") because only a single bare TYPE_IDENTIFIER token
	# was recognized as a nameless param type, never a nested `(...)`.
	def test_signature_literal_with_nested_bare_signature_param_regression
		out = Code.parse 'watch: (Any, (Any,Any;) -> Any;)'
		assert_kind_of Code::Func_Signature_Expr, out.first
		assert_equal 2, out.first.params.length
		assert_equal 'Any', out.first.params.first.type.value
		# No name/colon/`->` of its own, so this nested one stays a plain Func_Expr rather than being
		# repackaged into its own Func_Signature_Expr -- same rule the top-level form follows.
		assert_kind_of Code::Func_Expr, out.first.params[1].type
		assert_equal 2, out.first.params[1].type.parameters.length
	end

	def test_return_type_bare_type
		out = Code.parse "f (-> Any; 4)"
		assert_kind_of Code::Identifier_Expr, out.first.type
		assert_equal 'Any', out.first.type.value
		assert_equal :Identifier, out.first.type.kind
	end

	def test_return_type_composition
		out = Code.parse "f (-> Any | Nil; 1)"
		assert_kind_of Code::Type_Expr, out.first.type
		assert_equal 'Any', out.first.type.name
		assert_equal 1, out.first.type.expressions.length
		assert_kind_of Code::Composition_Expr, out.first.type.expressions.first
		assert_equal '|', out.first.type.expressions.first.operator.value
		assert_equal 'Nil', out.first.type.expressions.first.identifier.value
	end

	def test_return_type_struct
		out = Code.parse "f (-> <name: String>; 1)"
		assert_kind_of Code::Struct_Expr, out.first.type
		assert_equal ['name'], out.first.type.names
		assert_equal 'String', out.first.type.types.first.type.value
	end

	def test_return_type_struct_shape
		out = Code.parse "f (-> <Any, aaa: Any, bbb: Int = 15, ccc := '16'>; <1, 2, 3, 4>)"
		func_type = out.first.type
		assert_kind_of Code::Struct_Expr, func_type
		assert_equal [nil, 'aaa', 'bbb', 'ccc'], func_type.names

		bare, aaa, bbb, ccc = func_type.types
		assert_equal 'Any', bare.value
		assert_equal 'Any', aaa.type.value
		assert_equal 'Int', bbb.type.value
		assert_equal 15, bbb.member_default.value
		assert_equal '16', ccc.member_default.value
	end

	def test_return_type_in_parentheses_groups_one_type
		["f (-> (Any); 1)", "f (-> (Any,); 1)"].each do |code|
			func_type = Code.parse(code).first.type
			assert_kind_of Code::Identifier_Expr, func_type, code
			assert_equal 'Any', func_type.value, code
		end
	end

	def test_return_type_with_no_arrow_leaves_type_nil
		out = Code.parse "f (a, b; a + b)"
		refute out.first.type
	end

	def test_invalid_bare_return_type_raises
		assert_raises Code::Invalid_Return_Type_In_Function do
			Code.parse "f (-> 1+2; 1)"
		end
	end

	# A literal is a type that allows only that one value, so it is a valid return type.
	def test_a_literal_return_type_parses
		["f (-> 4; 4)", "f (-> 'ok'; 'ok')", "f (-> 'a' | 'b'; 'a')", "f (-> Int | 'auto'; 4)"].each do |code|
			out = Code.parse(code).first
			assert_kind_of Code::Type_Expr, out.type, code
			assert out.type.anonymous_composition, code
		end
	end

	# A list in parentheses was a Tuple. A struct replaces it: `-> <Any, Int>`.
	def test_a_list_in_parentheses_as_a_return_type_raises
		error = assert_raises Code::Values_In_Parentheses do
			Code.parse "f (-> (Any, Int); 1)"
		end
		assert_includes error.message, '<ok: Bool, data: Any>'
	end

	def test_double_less_than_is_operator
		out = Code.parse '<<'
		assert_kind_of Code::Operator_Expr, out.first
	end

	def test_writable_unpack_prefix
		out = Code.parse 'funk ( @splat with; )'
		assert_equal 'with', out.first.parameters.first.value
		assert_kind_of Code::Param_Expr, out.first.parameters.first
		assert out.first.parameters.first.add_to_writable
		refute out.first.parameters.first.add_to_readable
	end

	def test_readable_unpack_prefix
		out = Code.parse 'funk ( @splatr with; )'
		assert_equal 'with', out.first.parameters.first.value
		assert_kind_of Code::Param_Expr, out.first.parameters.first
		assert out.first.parameters.first.add_to_readable
		refute out.first.parameters.first.add_to_writable
	end

	def test_for_loops
		out = Code.parse '
		for []
		end'
		assert_empty out.first.body
		assert_instance_of Code::Circumfix_Expr, out.first.collection # note, The iterable becomes an Array in the interpreter.
		assert_equal '[]', out.first.collection.grouping
	end

	def test_for_loop_header_counts_only_commas_outside_brackets
		# The array's two commas and the struct's `:=` used to read as a C-style `for i := 0, i < n, i += 1` header.
		out = Code.parse 'for [<n := 1>, 2, 3]
		end'
		assert_instance_of Code::Circumfix_Expr, out.first.collection
		assert_nil out.first.counter

		out = Code.parse 'for i := 0, i < 3, i += 1
		end'
		assert_nil out.first.collection
		refute_nil out.first.counter

		# The postfix form has its own copy of the header check.
		out = Code.parse 'it for [<n := 1>, 2, 3]'
		assert_instance_of Code::Circumfix_Expr, out.first.collection
		assert_nil out.first.counter

		# A comma inside a call in the condition does not count either.
		out = Code.parse 'for i := 0, i < [3, 5].max(), i += 1
		end'
		refute_nil out.first.counter
	end

	# A leftover comma used to be dropped with no error: `for [1, 2], 3` looped over `[1, 2]`, and a four-part counting loop ran zero times.
	def test_for_loop_header_rejects_a_leftover_comma
		assert_raises(Code::Invalid_For_Loop_Header) { Code.parse "for [1, 2], 3\nend" }
		assert_raises(Code::Invalid_For_Loop_Header) { Code.parse "for [1, 2, 3, 4] by 2,1,5\nend" }
		assert_raises(Code::Invalid_For_Loop_Header) { Code.parse 'it for [1, 2], 3' }

		# A four-part counting loop points at the comma that starts the fourth part.
		error = assert_raises(Code::Invalid_For_Loop_Header) { Code.parse "for i := 0, i < 2, i += 1, 99\nend" }
		assert_equal 26, error.expression.column_start
		error = assert_raises(Code::Invalid_For_Loop_Header) { Code.parse 'it for i := 0, i < 2, i += 1, 99' }
		assert_equal 29, error.expression.column_start
	end

	def test_for_loop_header_keeps_the_stride_overlap_comma
		[
			"for [1, 2, 3, 4] by 2,1\nend",
			"for [1, 2, 3, 4] map by 2,1\nend",
			'it for [1, 2, 3, 4] by 2,1'
		].each do |source|
			loop_expr = Code.parse(source).first
			refute_nil loop_expr.stride, source
			refute_nil loop_expr.overlap, source
		end
	end

	def test_directive_identifier
		# `@word` with nothing after it is a bare Context read (routed by `.prefixed_with_at` at interpret
		# time), not a generic operand-grabbing directive -- there's no reserved-word list anymore.
		out = Code.parse '@whatever'
		assert_instance_of Code::Identifier_Expr, out.first
		assert out.first.prefixed_with_at

		# A trailing `(...)` is an ordinary call on that read.
		out = Code.parse '@whatever(a, b)'
		assert_instance_of Code::Call_Expr, out.first
		assert_instance_of Code::Identifier_Expr, out.first.receiver
		assert out.first.receiver.prefixed_with_at
	end

	def test_all_http_methods
		Code::HTTP_VERBS.each do |verb|
			assert_instance_of Code::Route_Expr, Code.parse("#{verb}://path (;)").first
		end
	end

	def test_route_declaration_with_http_method_directives
		refute_raises Code::Invalid_Http_Directive_Handler do
			out = Code.parse 'get://something (;)'
			assert_equal 1, out.count
			assert_instance_of Code::Route_Expr, out.first
			assert_equal 'get', out.first.http_method.value
			assert_equal "something", out.first.path
		end

		out = Code.parse '@whatever "endpoint" (;)'
		refute_instance_of Code::Route_Expr, out.first
		assert_instance_of Code::Identifier_Expr, out[0] # bare `@whatever` Identity read
		assert out[0].prefixed_with_at
		assert_instance_of Code::Func_Expr, out.last
	end

	def test_empty_html_element_expression
		out = Code.parse '```html
		```'
		assert_equal 1, out.count

		assert_instance_of Code::Html_Fence_Expr, out.first
	end

	def test_skip_and_stop_are_operators
		out = Code.parse 'skip'
		assert_instance_of Code::Operator_Expr, out.first

		out = Code.parse 'stop'
		assert_instance_of Code::Operator_Expr, out.first
	end

	def test_single_line_comments
		out = Code.parse '# abc'
		assert_instance_of Code::Comment_Expr, out.first

		out = Code.parse '# abc
		# def'
		assert_instance_of Code::Comment_Expr, out.first
		assert_instance_of Code::Comment_Expr, out.last
		assert out.first != out.last
	end

	def test_block_comments
		out = Code.parse '###abc###'
		assert_instance_of Code::Comment_Expr, out.first

		out = Code.parse '###abc
		def###'
		assert_instance_of Code::Comment_Expr, out.first
		assert_instance_of Code::Comment_Expr, out.last
		assert out.first == out.last

		out = Code.parse '###abc### ###def###'
		assert_instance_of Code::Comment_Expr, out.first
		assert_instance_of Code::Comment_Expr, out.last
		assert out.first != out.last
	end

	def test_fence_blocks
		out = Code.parse '```abc```'
		assert_instance_of Code::Fence_Expr, out.first

		out = Code.parse '```abc
		def```'
		assert_instance_of Code::Fence_Expr, out.first
		assert_instance_of Code::Fence_Expr, out.last
		assert out.first == out.last
	end

	def test_fence_expr_attributes
		out   = Code.parse '```
		some content here
		```'
		fence = out.first

		assert_instance_of Code::Fence_Expr, fence
		assert_equal :fence, fence.type
		assert_instance_of Code::String_Expr, fence.value
		assert fence.value.value.include?('some content here')
	end

	def test_fence_expr_multiline_content
		out   = Code.parse '```
		line one
		line two
		line three
		```'
		fence = out.first

		assert_instance_of Code::Fence_Expr, fence
		assert_equal :fence, fence.type
		assert fence.value.value.include?('line one')
		assert fence.value.value.include?('line two')
		assert fence.value.value.include?('line three')
	end

	def test_html_fence_expr_attributes
		out        = Code.parse '```html
		<div>Hello</div>
		```'
		html_fence = out.first

		assert_instance_of Code::Html_Fence_Expr, html_fence
		assert_instance_of Code::String_Expr, html_fence.body
		assert html_fence.body.value.include?('<div>Hello</div>')
		assert_equal html_fence.value, html_fence.body
		refute_nil html_fence.element
	end

	def test_html_fence_expr_with_interpolation
		out        = Code.parse '```html
		<h1>Welcome `name`</h1>
		```'
		html_fence = out.first

		assert_instance_of Code::Html_Fence_Expr, html_fence
		assert html_fence.body.value.include?('<h1>Welcome `name`</h1>')
		assert html_fence.body.interpolated
	end

	def test_html_fence_expr_without_interpolation
		out        = Code.parse '```html
		<p>Plain text</p>
		```'
		html_fence = out.first

		assert_instance_of Code::Html_Fence_Expr, html_fence
		refute html_fence.body.interpolated
	end

	def test_html_fence_strips_html_marker
		out        = Code.parse '```html
		<span>Content</span>
		```'
		html_fence = out.first

		assert_instance_of Code::Html_Fence_Expr, html_fence
		# The 'html' marker should be stripped from body
		refute html_fence.body.value.start_with?('html')
	end

	def test_operator_overload_parses
		assert_raises Code::Operator_Overload_Fixity_Must_Be_One_Of do
			Code.parse <<~CODE
			    @operator := @heehee 500 ( left, right; )
			CODE
		end

		assert_raises Code::Operator_Overload_Precedence_Must_Be_Integer do
			Code.parse <<~CODE
			    @operator $ @prefix hmm ( left, right; )
			CODE
		end

		assert_raises Code::Operator_Overload_Precedence_Must_Be_Integer do
			Code.parse <<~CODE
			    @operator + @infix notanumber ( left, right; )
			CODE
		end

		out      = Code.parse '@operator := @infix 500 ( left, right; )'
		overload = out.first
		assert_instance_of Code::Operator_Overload_Expr, overload
		assert_equal ':=', overload.value
		assert_equal 'infix', overload.fixity.value
		assert_equal 500, overload.precedence
		assert_instance_of Code::Func_Expr, overload.func_expr

		{ 'infix' => '~~', 'prefix' => '!!', 'postfix' => '??' }.each do |fixity, op|
			refute_raises do
				Code.parse "@operator #{op} @#{fixity} 300 ( x; x )"
			end
		end

		# Operator is registered so it can appear in a subsequent expression as Infix_Expr
		out   = Code.parse "@operator ~> @infix 700 ( left, right; left )\na ~> b"
		infix = out.last
		assert_instance_of Code::Infix_Expr, infix
		assert_equal '~>', infix.operator.value
		assert_equal 'a', infix.left.value
		assert_equal 'b', infix.right.value
	end

	def test_statement_expressions
		out = Code.parse "`1+2`"
		assert_kind_of Code::Statement_Expr, out.first
		assert_kind_of Code::Infix_Expr, out.first.expression
	end

	def test_fancier_statement_example
		out = Code.parse "x := `@load 'lang/string'`"
		assert_kind_of Code::Statement_Expr, out.last.right
	end
	def test_eluntil_and_elsuntil_chain_like_elwhile
		out = Code.parse("until a\n\t1\neluntil b\n\t2\nelsuntil c\n\t3\nend").first
		assert_equal 'until', out.type.value
		assert_equal 'eluntil', out.when_false.type.value
		assert_equal 'elsuntil', out.when_false.when_false.type.value
		assert_equal 3, out.when_false.when_false.when_true.first.value
	end
	# A chain keeps one kind, so the order it is read in is the order it runs in.
	def test_elif_in_a_loop_chain_raises
		%w(elif elsif).each do |link|
			%w(while until).each do |head|
				assert_raises(Code::Elif_In_Loop_Chain, "#{head} ... #{link}") { Code.parse "#{head} a\n\t1\n#{link} b\n\t2\nend" }
				assert_raises(Code::Elif_In_Loop_Chain, "#{head} ... elwhile ... #{link}") { Code.parse "#{head} a\n\t1\nelwhile c\n\t3\n#{link} b\n\t2\nend" }
			end
		end
	end

	def test_a_loop_branch_in_an_if_chain_raises
		%w(elwhile elswhile eluntil elsuntil).each do |link|
			%w(if unless).each do |head|
				assert_raises(Code::Loop_Branch_In_If_Chain, "#{head} ... #{link}") { Code.parse "#{head} a\n\t1\n#{link} b\n\t2\nend" }
			end
			assert_raises(Code::Loop_Branch_In_If_Chain, "if ... elif ... #{link}") { Code.parse "if a\n\t1\nelif c\n\t3\n#{link} b\n\t2\nend" }
		end
	end

	def test_a_chain_of_one_kind_still_parses
		refute_raises(StandardError) { Code.parse "if a\n\t1\nelif b\n\t2\nelsif c\n\t3\nelse\n\t4\nend" }
		refute_raises(StandardError) { Code.parse "while a\n\t1\neluntil b\n\t2\nelswhile c\n\t3\nelsuntil d\n\t4\nelse\n\t5\nend" }
	end
	# 11. In a Dictionary entry, a bare name stays an Identifier_Expr (the String key), and parentheses make a grouping that is evaluated.
	def test_dictionary_entry_left_sides
		entries = Code.parse('{camp = 1, (camp) = 2, :id = 3, 123 = 4}').first.expressions
		assert entries.all? { it.is_a?(Code::Infix_Expr) && it.operator.value == '=' }
		assert_instance_of Code::Identifier_Expr, entries[0].left
		assert_instance_of Code::Circumfix_Expr, entries[1].left
		assert_instance_of Code::Symbol_Expr, entries[2].left
		assert_kind_of Code::Number_Expr, entries[3].left
	end
end
