#!/usr/bin/env ruby
require 'uri'

# FORK: the entrypoint evaluates stdout as shell exports before Rails starts.
if !ENV['DATABASE_URL'].nil? && ENV['DATABASE_URL'] != ''
  uri = URI(ENV.fetch('DATABASE_URL', nil))
  $stdout.puts "export POSTGRES_HOST=#{uri.host} POSTGRES_PORT=#{uri.port} POSTGRES_USERNAME=#{uri.user}"
elsif ENV['POSTGRES_PORT'].nil? || ENV['POSTGRES_PORT'] == ''
  $stdout.puts 'export POSTGRES_PORT=5432'
end
