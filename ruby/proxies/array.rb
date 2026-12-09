module Code
	# note: Be sure to prefix with Code:: whenever referencing this Array type to prevent ambiguity with Ruby's ::Array!
	class Array < Instance
		extend Ruby_Proxies
		attr_accessor :values

		def initialize values = [], name = 'Array'
			super name
			@values                 = values || []
			@declarations['values'] = @values
		end

		proxy_delegate 'values'
		proxy :push
		proxy :pop
		proxy :shuffle
		proxy :shift
		proxy :unshift, as: :prepend # lang/array.code's `unshift(;)` was renamed to `prepend(;)` (unshift is now just an alias, see #Interpreter#interp_directive's `@ruby` lookup, which resolves by the func's own declared name -- "prepend" -- not whatever alias it was called through)
		proxy :length
		proxy :count
		proxy :join
		proxy :empty?
		proxy :index
		proxy :reduce
		proxy :delete_at
		proxy :delete
		proxy :max
		proxy :min
		proxy :sum
		proxy :compact

		def proxy_Self *args
			# `Array(1, 2, 3)` -> those elements; `Array([1, 2, 3])` / `Array(other)` -> a lone
			# collection argument is unwrapped (the historical single-arg contract); `Array(5)` -> `[5]`.
			source =
				if args.length == 1
					case (a = args.first)
					when Code::Array, Code::Set then a.values
					when Code::Range            then a.range.to_a
					when ::Array                then a
					when ::Range                then a.to_a
					else args
					end
				else
					args
				end

			@values                 = source.dup
			@declarations['values'] = @values
			self
		end

		def proxy_new size, value
			@values = ::Array.new(size, value)
			@declarations['values'] = @values
			self
		end

		def proxy_of value,  size
			proxy_new size, value
		end

		# note; To prevent Scope#[] or Scope#get from missing out on the actual location of the array elements. Standard members still call through to [] and get. I'm manually calling these proxy methods in some places.
		def proxy_get index
			values[index]
		end

		def proxy_set index, value
			values[index] = value
		end

		# With no argument, multiplies every value. With an array, gives the cartesian product, the same as Ruby's own Array#product.
		def proxy_product other = nil
			return values.reduce 1, :* unless other

			values.product other.values
		end

		def proxy_random
			values.sample
		end

		def proxy_zip other_array
			values.zip other_array.values
		end

		def proxy_concat other_array
			values.concat other_array.values
		end

		# Gives the same Array, as Ruby's own clear does.
		def proxy_clear
			values.clear
			self
		end

		def proxy_flatten depth = -1
			# Unwrap every nested Code::Array, not only the top level, since Ruby's own flatten cannot look inside a Code::Array.
			unwrap     = ->(items) { items.map { |v| v.is_a?(Code::Array) ? unwrap.(v.values) : v } }
			ruby_array = unwrap.(values)
			Code::Array.new ruby_array.flatten depth
		end

		def proxy_insert index, *things
			values.insert(index, *things)
			wrap_if_array values
		end

		# first/last/slice can return either a single element or a raw Ruby Array (with a count/range argument) -- only wrap the latter, so `it.first` (no arg) still returns a scalar
		def proxy_first * args
			wrap_if_array values.first(*args)
		end

		def proxy_last * args
			wrap_if_array values.last(*args)
		end

		def proxy_slice * args
			wrap_if_array values.slice(*args)
		end

		def proxy_reverse
			Code::Array.new values.reverse
		end

		def proxy_sort
			Code::Array.new values.sort
		end

		# The index breaks a tie, because Ruby's own sort_by is not stable.
		# @param keys Code::Array, one key per value, from `sort_by`'s map in lang/array.code
		def proxy__sort_by_keys keys
			key_values = keys.values.map { it.respond_to?(:value) ? it.value : it }
			Code::Array.new values.each_with_index.sort_by { |_, i| [key_values[i], i] }.map(&:first)
		end

		def proxy_uniq
			Code::Array.new values.uniq
		end

		# As a Dictionary key, an Array compares by its values, the same as a struct (Struct#hash), so `d[[1, 2]]` finds an entry made with another `[1, 2]`.
		def eql? other
			other.is_a?(Code::Array) && key_values.eql?(other.key_values)
		end

		def hash
			[self.class, key_values].hash
		end

		def key_values
			values.map { |value| value.is_a?(Code::Number) || value.is_a?(Code::String) ? value.value : value }
		end

		def == other
			# I think there's more to this than a simple evaluation. Tbd...
			values == other&.values
		end

		def + other
			Code::Array.new(values + other.values)
		end

		# `[1, 2] * 3` repeats the elements, and `[1, 2] * ', '` joins them like Ruby's. The right side arrives wrapped (Code::Integer, Code::String), see #interp_arithmetic_infix.
		def * right
			right.value.is_a?(::String) ? values.join(right.value) : Code::Array.new(values * right.value)
		end

		private

		def wrap_if_array result
			result.is_a?(::Array) ? Code::Array.new(result) : result
		end
	end

	class Array
		# Each of these changes the values in place, so the Array may be a Dictionary key now under its old hash (Dictionary#find_key).
		%i[proxy_push proxy_pop proxy_shift proxy_prepend proxy_delete_at proxy_delete proxy_insert proxy_concat proxy_set proxy_clear].each do |name|
			changes_values = instance_method name
			define_method name do |*args, &block|
				Code::Dictionary.key_changed!
				changes_values.bind(self).call(*args, &block)
			end
		end
	end
end
