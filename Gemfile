source 'https://rubygems.org'

ruby '~> 4.0.0' # any 4.0.x: CI gets the newest 4.0 release, and .ruby-version picks the local one

# Runtime
gem 'webrick', '~> 1.9'
gem 'listen',  '~> 3.9'
gem 'sequel',  '~> 5.99'
gem 'logger',  '~> 1.7'
gem 'sqlite3', '~> 2.9.0'
gem 'reline',  '~> 0.6.3'
gem "fiddle", "~> 1.1"

group :development do
	gem 'minitest', '~> 5.25' # 5.25.4 does not install on Ruby 4
	gem 'rake',     '13.3.0'
end

group :gamedev do
	gem 'raylib-bindings' # needed if you are going to @load one of the raylib libraries
end
