# Monitor bulk reindex progress
# RAILS_ENV=production bundle exec rails runner script/monitor_reindex.rb

# FORK: keep progress visible to the CLI independently of Rails logging.
$stdout.puts 'Monitoring bulk reindex progress (Ctrl+C to stop)...'
$stdout.puts ''

loop do
  bulk_queue = Sidekiq::Queue.new('bulk_reindex_low')
  prod_queue = Sidekiq::Queue.new('async_database_migration')
  retry_set = Sidekiq::RetrySet.new

  $stdout.puts "[#{Time.zone.now.strftime('%Y-%m-%d %H:%M:%S')}]"
  $stdout.puts "  Bulk Reindex Queue: #{bulk_queue.size} jobs"
  $stdout.puts "  Production Queue: #{prod_queue.size} jobs"
  $stdout.puts "  Retry Queue: #{retry_set.size} jobs"
  $stdout.puts "  #{('-' * 60)}"

  sleep(30)
end
