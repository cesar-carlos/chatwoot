class Custom::DataImports::Data7::GroupResults
  def initialize(data_import)
    @data_import = data_import
  end

  def perform
    @data_import.items.skipped.find_in_batches(batch_size: 1000) do |items|
      numbers = items.filter_map { |item| item.metadata['duplicate_of'] }
      principals = @data_import.items.where(source_object_id: numbers.map { |number| "row:#{number}" }).index_by(&:source_object_id)
      items.each do |item|
        next unless item.metadata['duplicate_of']

        principal = principals.fetch("row:#{item.metadata['duplicate_of']}")
        if principal.imported?
          item.update!(chatwoot_record_type: 'Contact', chatwoot_record_id: principal.chatwoot_record_id)
        elsif principal.failed?
          item.update!(status: :failed, last_error_code: 'Data7GroupFailed',
                       last_error_message: "Principal record #{principal.metadata['row_number']} failed: #{principal.last_error_message}")
        end
      end
    end
  end
end
