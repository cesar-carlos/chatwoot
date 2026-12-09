require 'rails_helper'

RSpec.describe Custom::Contacts::SilentLabelChange do
  self.use_transactional_tests = false

  it 'preserves a simultaneous manual addition while replacing a label' do
    account = create(:account)
    contact = create(:contact, account: account)
    contact.add_labels(['old'])
    ready = Queue.new
    start = Queue.new
    workers = [:manual, :maintenance].map do |mode|
      Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          copy = Contact.find(contact.id)
          copy.label_list
          ready << true
          start.pop
          if mode == :manual
            copy.add_labels(['manual'])
          else
            described_class.new(contact: copy, operation: 'replace', source: 'old', destination: 'new').perform
          end
        end
      end
    end
    Timeout.timeout(10) do
      2.times { ready.pop }
      2.times { start << true }
      workers.each(&:value)
    end
    expect(contact.reload.label_list).to contain_exactly('new', 'manual')
  ensure
    workers&.each { |worker| worker.kill if worker.alive? }
    workers&.each(&:join)
    account&.destroy!
  end

  it 'records one result when two workers deliver the same operation' do
    account = create(:account)
    user = create(:user, account: account)
    contact = create(:contact, :with_email, contact_type: :lead, account: account)
    label = create(:label, account: account)
    params = { operation: 'add', destination_label_id: label.id, selection: { mode: 'all' } }
    record = Custom::Contacts::LabelOperationRequest.new(account: account, user: user, params: params).create!
    Custom::Contacts::PrepareLabelOperationJob.perform_now(record.id)
    record.update!(status: 'queued')
    start = Queue.new
    workers = Array.new(2) do
      Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          start.pop
          Custom::Contacts::ExecuteLabelOperationJob.perform_now(record.id)
        end
      end
    end
    Timeout.timeout(10) do
      2.times { start << true }
      workers.each(&:value)
    end
    expect(record.reload.status).to eq('completed')
    expect(record.items.group(:status).count).to eq('changed' => 1)
    expect(contact.reload.label_list).to eq([label.title])
  ensure
    workers&.each { |worker| worker.kill if worker.alive? }
    workers&.each(&:join)
    account&.destroy!
  end
end
