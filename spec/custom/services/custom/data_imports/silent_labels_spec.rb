require 'rails_helper'

RSpec.describe Custom::DataImports::SilentLabels do
  self.use_transactional_tests = false

  it 'preserves an import label and a manual label edited concurrently' do
    account = create(:account)
    contact = create(:contact, account: account)
    ready = Queue.new
    start = Queue.new
    workers = [:import, :manual].map do |source|
      Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          copy = Contact.find(contact.id)
          copy.label_list
          ready << true
          start.pop
          source == :import ? described_class.apply(copy, ['batch']) : copy.add_labels(['manual'])
        end
      end
    end
    Timeout.timeout(10) do
      2.times { ready.pop }
      2.times { start << true }
      workers.each(&:value)
    end
    expect(contact.reload.label_list).to contain_exactly('batch', 'manual')
  ensure
    workers&.each { |worker| worker.kill if worker.alive? }
    workers&.each(&:join)
    account&.destroy!
  end
end
