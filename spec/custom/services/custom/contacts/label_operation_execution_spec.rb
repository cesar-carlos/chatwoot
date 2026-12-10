require 'rails_helper'

RSpec.describe Custom::Contacts::LabelOperationExecution do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account) }
  let(:source) { create(:label, account: account, title: 'old') }
  let(:destination) { create(:label, account: account, title: 'new') }
  let!(:contact) { create(:contact, :with_email, contact_type: :lead, account: account) }

  def prepare(operation: 'add', selection: { mode: 'all' })
    params = { operation: operation, selection: selection }
    params[:source_label_id] = source.id unless operation == 'add'
    params[:destination_label_id] = destination.id unless operation == 'remove'
    record = Custom::Contacts::LabelOperationRequest.new(account: account, user: user, params: params).create!
    Custom::Contacts::PrepareLabelOperationJob.perform_now(record.id)
    record.reload
  end

  def execute(record)
    record.update!(status: 'queued')
    Custom::Contacts::ExecuteLabelOperationJob.perform_now(record.id)
    record.reload
  end

  it 'freezes contact IDs, preserves other labels and does not reapply completed items' do
    contact.add_labels(['keep'])
    record = prepare
    later = create(:contact, :with_email, contact_type: :lead, account: account)
    expect(record.expected_changes).to eq(1)
    execute(record)
    expect(record.status).to eq('completed')
    expect(record.items.pluck(:status)).to eq(['changed'])
    expect(contact.reload.label_list).to match_array(%w[keep new])
    expect(later.reload.label_list).to be_empty
    contact.remove_labels(['new'])
    Custom::Contacts::ExecuteLabelOperationJob.perform_now(record.id)
    expect(contact.reload.label_list).to eq(['keep'])
  end

  it 'does not add a replacement after another editor removes the source' do
    contact.add_labels(['old'])
    record = prepare(operation: 'replace')
    contact.remove_labels(['old'])
    execute(record)
    expect(record.items.pluck(:status)).to eq(['unchanged'])
    expect(contact.reload.label_list).to be_empty
  end

  it 'preserves labels added after the review' do
    contact.add_labels(['old'])
    record = prepare(operation: 'replace')
    contact.add_labels(['concurrent'])
    execute(record)
    expect(contact.reload.label_list).to match_array(%w[concurrent new])
  end

  it 'reports deleted contacts as skipped' do
    record = prepare
    contact.destroy!
    execute(record)
    expect(record.items.pluck(:status, :error_code)).to eq([%w[skipped contact_deleted]])
  end

  it 'stops if membership is removed' do
    record = prepare
    account.account_users.find_by!(user: user).destroy!
    execute(record)
    expect(record.error_code).to eq('access_revoked')
    expect(contact.reload.label_list).to be_empty
  end

  it 'stops when a required label is renamed' do
    record = prepare
    destination.update!(title: 'renamed')
    execute(record)
    expect(record.error_code).to eq('label_changed')
    expect(record.items.pluck(:status)).to eq(['pending'])
  end

  it 'stops when a required label is deleted' do
    record = prepare
    destination.destroy!
    execute(record)
    expect(record.error_code).to eq('label_changed')
  end

  it 'processes bounded batches and resumes pending items' do
    create_list(:contact, 2, :with_email, contact_type: :lead, account: account)
    record = prepare
    stub_const('Custom::Contacts::LabelOperationExecution::BATCH_SIZE', 2)
    execute(record)
    expect(record.items.group(:status).count).to eq('changed' => 2, 'pending' => 1)
    expect(record.status).to eq('processing')
    Custom::Contacts::ExecuteLabelOperationJob.perform_now(record.id)
    expect(record.reload.status).to eq('completed')
    expect(record.items.group(:status).count).to eq('changed' => 3)
  end

  it 'reports individual validation failures and continues' do
    other = create(:contact, :with_email, contact_type: :lead, account: account)
    record = prepare
    allow(Custom::Contacts::SilentLabelChange).to receive(:new).and_wrap_original do |method, **args|
      service = method.call(**args)
      allow(service).to receive(:perform).and_raise(ActiveRecord::RecordInvalid.new(contact)) if args[:contact].id == contact.id
      service
    end
    execute(record)
    expect(record.status).to eq('completed_with_errors')
    expect(record.items.group(:status).count).to eq('failed' => 1, 'changed' => 1)
    expect(other.reload.label_list).to eq(['new'])
  end

  it 'leaves conversation labels and the catalog intact when removing' do
    conversation = create(:conversation, account: account, contact: contact)
    conversation.add_labels(['old'])
    contact.add_labels(['old'])
    record = prepare(operation: 'remove')
    execute(record)
    expect(contact.reload.label_list).to be_empty
    expect(conversation.reload.label_list).to eq(['old'])
    expect(account.labels.find(source.id)).to be_present
  end

  it 'does not dispatch contact events during preparation or execution' do
    destination
    user
    expect(Rails.configuration.dispatcher).not_to receive(:dispatch)
    execute(prepare)
  end

  it 'prepares once even if delivered twice' do
    record = prepare
    Custom::Contacts::PrepareLabelOperationJob.perform_now(record.id)
    expect(record.items.count).to eq(1)
  end

  it 'applies a frozen filtered selection using the existing filter service' do
    other = create(:contact, :with_email, contact_type: :lead, account: account, name: 'Other')
    filter = { attribute_key: 'name', filter_operator: 'equal_to', values: [contact.name], query_operator: nil }
    record = prepare(selection: { mode: 'filtered', payload: [filter] })
    execute(record)
    expect(contact.reload.label_list).to eq(['new'])
    expect(other.reload.label_list).to be_empty
  end

  it 'scopes a text search to the account' do
    create(:contact, name: contact.name)
    record = prepare(selection: { mode: 'search', q: contact.name })
    expect(record.items.pluck(:contact_id)).to eq([contact.id])
  end

  it 'selects sidebar labels without affecting other contacts' do
    source
    contact.add_labels(['old'])
    create(:contact, :with_email, contact_type: :lead, account: account)
    record = prepare(selection: { mode: 'label', label: 'old' })
    expect(record.items.pluck(:contact_id)).to eq([contact.id])
  end

  it 'snapshots active contacts' do
    allow(OnlineStatusTracker).to receive(:get_available_contact_ids).with(account.id).and_return([contact.id])
    expect(prepare(selection: { mode: 'active' }).items.pluck(:contact_id)).to eq([contact.id])
  end

  it 'rejects IDs from another account instead of silently broadening selection' do
    foreign = create(:contact)
    expect { prepare(selection: { mode: 'selected', ids: [contact.id, foreign.id] }) }.to raise_error(ArgumentError)
  end

  [{ mode: 'all', q: 'ignored' }, { mode: 'selected', ids: ['1'] }, { mode: 'filtered', payload: {} },
   { mode: 'filtered', payload: [] }, { mode: 'search', q: [] }, { mode: 'label', label: '' }, { mode: 'unknown' }].each do |selection|
    it "rejects invalid selection #{selection}" do
      expect { prepare(selection: selection) }.to raise_error(ArgumentError)
      expect(ContactLabelOperation.count).to eq(0)
    end
  end

  it 'stops after the custom role loses contact management permission' do
    role = create(:custom_role, account: account, permissions: ['contact_manage'])
    account.account_users.find_by!(user: user).update!(custom_role: role)
    record = prepare
    role.update!(permissions: ['label_manage'])
    execute(record)
    expect(record.error_code).to eq('access_revoked')
    expect(contact.reload.label_list).to be_empty
  end

  it 'rolls back a contact change if its item cannot be recorded' do
    record = prepare
    allow(Custom::Contacts::SilentLabelChange).to receive(:new).and_wrap_original do |method, **args|
      service = method.call(**args)
      allow(service).to receive(:perform).and_wrap_original do |perform|
        perform.call
        raise ActiveRecord::RecordInvalid, contact
      end
      service
    end
    execute(record)
    expect(record.items.pluck(:status)).to eq(['failed'])
    expect(contact.reload.label_list).to be_empty
  end

  it 'does not include hidden visitors in the all-contacts scope' do
    account.enable_features!('crm_v2')
    visitor = create(:contact, account: account, contact_type: :visitor)
    record = prepare
    expect(record.items.pluck(:contact_id)).to eq([contact.id])
    expect(record.items.where(contact_id: visitor.id)).to be_empty
  end

  it 'does not grant a custom label manager contact maintenance access' do
    role = create(:custom_role, account: account, permissions: ['label_manage'])
    account.account_users.find_by!(user: user).update!(custom_role: role)
    record = prepare
    expect(record.error_code).to eq('access_revoked')
    expect(record.items).to be_empty
  end

  it 'preserves completion when a delayed duplicate execution reports a failure' do
    record = prepare
    record.update!(status: 'queued')
    allow(described_class).to receive(:new).and_wrap_original do |method, current|
      service = method.call(current)
      allow(service).to receive(:perform) do
        method.call(record.reload).perform
        raise Custom::Contacts::LabelOperationGuard::Halt, 'access_revoked'
      end
      service
    end
    Custom::Contacts::ExecuteLabelOperationJob.perform_now(record.id)
    expect(record.reload.status).to eq('completed')
    expect(record.error_code).to be_nil
    expect(contact.reload.label_list).to eq(['new'])
  end

  it 'preserves a ready review when a delayed preparation reports a failure' do
    record = prepare
    allow(Custom::Contacts::LabelOperationPreparation).to receive(:new).and_raise(ArgumentError)
    Custom::Contacts::PrepareLabelOperationJob.perform_now(record.id)
    expect(record.reload.status).to eq('ready')
    expect(record.error_code).to be_nil
  end

  %w[remove replace].each do |operation|
    it "snapshots only contacts with the source label for #{operation}" do
      source
      contact.add_labels(%w[old keep])
      unrelated = create(:contact, :with_email, contact_type: :lead, account: account)
      create(:conversation, account: account, contact: unrelated).add_labels(['old'])
      foreign = create(:contact, :with_email, contact_type: :lead)
      foreign.add_labels(['old'])
      record = prepare(operation: operation)
      expect(record.items.pluck(:contact_id)).to eq([contact.id])
      expect(record.expected_changes).to eq(1)
      unrelated.add_labels(['old'])
      execute(record)
      expect(record.items.pluck(:status)).to eq(['changed'])
      expect(contact.reload.label_list).to match_array(operation == 'remove' ? ['keep'] : %w[keep new])
      expect(unrelated.reload.label_list).to eq(['old'])
      expect(foreign.reload.label_list).to eq(['old'])
    end
  end

  %w[selected search filtered label active].each do |mode|
    it "intersects source-label eligibility with the #{mode} scope" do
      source
      create(:label, account: account, title: 'segment')
      contact.add_labels(%w[old segment])
      outside = create(:contact, :with_email, contact_type: :lead, account: account, name: 'Outside')
      outside.add_labels(['old'])
      untagged = create(:contact, :with_email, contact_type: :lead, account: account)
      selections = {
        'selected' => { mode: mode, ids: [contact.id, untagged.id] },
        'search' => { mode: mode, q: contact.name },
        'filtered' => { mode: mode, payload: [{ attribute_key: 'name', filter_operator: 'equal_to',
                                                values: [contact.name], query_operator: nil }] },
        'label' => { mode: mode, label: 'segment' },
        'active' => { mode: mode }
      }
      allow(OnlineStatusTracker).to receive(:get_available_contact_ids).with(account.id).and_return([contact.id, untagged.id])
      record = prepare(operation: 'remove', selection: selections.fetch(mode))
      expect(record.items.pluck(:contact_id)).to eq([contact.id])
      expect(record.expected_changes).to eq(1)
    end
  end

  it 'completes an empty removal without processing unlabelled contacts' do
    record = prepare(operation: 'remove')
    expect(record.items).to be_empty
    expect(record.expected_changes).to eq(0)
    expect(Custom::Contacts::SilentLabelChange).not_to receive(:new)
    execute(record)
    expect(record.status).to eq('completed')
    expect(contact.reload.label_list).to be_empty
  end
end
