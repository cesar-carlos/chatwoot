module Custom::Internal::ExpireDataOperationFilesJob
  private

  def scrub_staged_rows(record)
    super
    return unless record.source_metadata['file_format'] == 'data7'

    record.items.in_batches(of: self.class::CLEANUP_BATCH_SIZE) do |batch|
      # rubocop:disable Rails/SkipsModelValidations
      batch.update_all("metadata = metadata - 'original_fields' - 'row_error'")
      # rubocop:enable Rails/SkipsModelValidations
    end
  end
end
