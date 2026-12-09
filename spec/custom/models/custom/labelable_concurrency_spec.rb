require 'rails_helper'

RSpec.describe Custom::Labelable do
  self.use_transactional_tests = false

  titles = %w[first second]
  [:contact, :conversation].each do |factory|
    it "preserves both #{factory} additions from simultaneous workers" do
      account = create(:account)
      record = create(factory, account: account)
      ready = Queue.new
      start = Queue.new
      workers = titles.map do |title|
        Thread.new do
          ActiveRecord::Base.connection_pool.with_connection do
            copy = record.class.find(record.id)
            copy.labels.load
            copy.label_list
            ready << true
            start.pop
            copy.add_labels([title])
          end
        end
      end
      Timeout.timeout(10) do
        2.times { ready.pop }
        2.times { start << true }
        workers.each(&:value)
      end
      expect(record.reload.label_list).to contain_exactly('first', 'second')
    ensure
      workers&.each { |worker| worker.kill if worker.alive? }
      account&.destroy!
    end
  end
end
