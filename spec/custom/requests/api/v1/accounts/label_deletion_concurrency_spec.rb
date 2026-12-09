require 'rails_helper'

RSpec.describe 'Label deletion during classification', type: :request do
  self.use_transactional_tests = false

  it 'includes associations committed while deletion waited for the label lock' do
    account = create(:account)
    contact = create(:contact, account: account)
    label = create(:label, account: account, title: 'classification')
    waiting = Queue.new
    arguments = Queue.new
    allow(Labels::RemoveAssociationsJob).to receive(:perform_later) { |**args| arguments << args }

    worker = nil
    Label.transaction do
      Label.lock('FOR SHARE').find(label.id)
      worker = Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          Current.account = account
          copy = Label.find(label.id)
          allow(copy).to receive(:with_lock).and_wrap_original do |method, &block|
            waiting << true
            method.call(&block)
          end
          controller = Api::V1::Accounts::LabelsController.new
          controller.instance_variable_set(:@label, copy)
          allow(controller).to receive(:head)
          controller.destroy
        ensure
          Current.reset
        end
      end
      Timeout.timeout(10) { waiting.pop }
      Custom::Contacts::SilentLabels.change(contact, add: [label.title])
    end
    Timeout.timeout(10) { worker.value }
    cleanup = arguments.pop
    expect(contact.reload.label_list).to eq(['classification'])
    Labels::DestroyService.new(**cleanup).perform
    expect(contact.reload.label_list).to be_empty
  ensure
    worker&.kill if worker&.alive?
    worker&.join
    account&.destroy!
  end
end
