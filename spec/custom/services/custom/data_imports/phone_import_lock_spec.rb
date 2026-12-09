require 'rails_helper'
require 'timeout'

RSpec.describe Custom::DataImports::PhoneImportLock do
  self.use_transactional_tests = false

  let(:account) { create(:account) }

  after { account.destroy! }

  def import_phone(provider, phone, data_import)
    if provider == 'data7'
      Custom::DataImports::Data7::ContactWriter.new(Account.find(account.id),
                                                    { 'name' => 'Concurrent', 'phone_number' => phone, 'country' => 'BR' }).perform.first.id
    elsif provider == 'csv'
      DataImports::Csv::ContactWriter.new(Account.find(account.id), { 'name' => 'Concurrent', 'phone_number' => phone }).perform.first.id
    else
      importer = DataImports::Importer.new(data_import: DataImport.find(data_import.id))
      importer.send(:import_contact, { 'id' => SecureRandom.uuid, 'name' => 'Concurrent', 'phone' => phone })&.id
    end
  end

  %w[csv data7 intercom freshdesk].repeated_combination(2).each do |providers|
    it "serializes #{providers.join(' and ')} imports of both spellings" do
      imports = providers.map { |provider| create(:data_import, provider.to_sym, account: account) unless %w[csv data7].include?(provider) }
      account_id = account.id
      ready = Queue.new
      start = Queue.new
      allow(described_class).to receive(:synchronize).and_wrap_original do |original, *args, &block|
        ready << true
        start.pop
        original.call(*args, &block)
      end
      threads = providers.zip(['+556698765432', '+5566998765432'], imports).map do |provider, phone, data_import|
        Thread.new do
          ActiveRecord::Base.connection_pool.with_connection { import_phone(provider, phone, data_import) }
        end
      end
      Timeout.timeout(15) do
        2.times { ready.pop }
        2.times { start << true }
        ids = threads.map(&:value)
        expect(ids).not_to include(nil)
        expect(ids.uniq.size).to eq(1)
        expect(Contact.where(account_id: account_id).count).to eq(1)
      end
    ensure
      threads&.each { |thread| thread.kill if thread.alive? }
      threads&.each(&:join)
    end
  end

  it 'releases its lock and rolls back after an exception' do
    expect do
      described_class.synchronize(account.id, '+556698765432') do
        create(:contact, account: account, phone_number: '+556698765432')
        raise ArgumentError, 'Simulated failure'
      end
    end.to raise_error(ArgumentError, 'Simulated failure')
    expect(account.contacts.count).to eq(0)
    thread = Thread.new do
      ActiveRecord::Base.connection_pool.with_connection do
        described_class.synchronize(account.id, '+5566998765432') { true }
      end
    end
    expect(Timeout.timeout(5) { thread.value }).to be(true)
  ensure
    thread&.kill if thread&.alive?
    thread&.join
  end
end
