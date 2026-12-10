require 'rails_helper'

RSpec.describe Internal::ExpireDataOperationFilesJob do
  it 'removes Data7 source values and diagnostics while retaining row locations and outcomes' do
    data_import = create(:data_import, source_provider: 'csv', source_metadata: { file_format: 'data7' },
                                       status: :completed_with_errors, completed_at: 31.days.ago)
    metadata = { fields: { name: 'Source' }, original_fields: { NomeCliente: 'Source' },
                 row_error: 'diagnostic', row_number: 1, line_start: 2, line_end: 3 }
    item = data_import.items.create!(source_provider: 'csv', source_object_type: 'contact', source_object_id: 'row:1',
                                     status: :failed, last_error_message: 'diagnostic', metadata: metadata)
    described_class.perform_now
    expect(item.reload.metadata).to eq('row_number' => 1, 'line_start' => 2, 'line_end' => 3)
    expect(item.last_error_message).to be_nil
    expect(data_import.reload.source_metadata['artifacts_expired_at']).to be_present
  end
end
