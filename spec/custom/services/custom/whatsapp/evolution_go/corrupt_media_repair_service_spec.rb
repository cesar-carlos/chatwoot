# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Custom::Whatsapp::EvolutionGo::CorruptMediaRepairService do
  it 'leaves a lossy PDF blob attached and never schedules its purge' do
    message = create(:message)
    pdf = "%PDF-1.4\n% content"
    corrupt = Base64.decode64("data:application/pdf;base64,#{Base64.strict_encode64(pdf)}")
    attachment = message.attachments.build(account_id: message.account_id, file_type: :file)
    attachment.file.attach(io: StringIO.new(corrupt), filename: 'original.pdf', content_type: 'application/pdf', identify: false)
    attachment.save!
    blob = attachment.file.blob
    result = nil

    expect { result = described_class.new(attachment: attachment).perform }.not_to have_enqueued_job(ActiveStorage::PurgeJob)
    expect(result).to eq(status: :failed, reason: 'recover_failed')
    expect(attachment.reload.file.blob.id).to eq(blob.id)
    expect(attachment.file.download).to eq(corrupt)
  end
end
