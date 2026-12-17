# frozen_string_literal: true

# Smoke test for audio transcription fork components.
# Run without a real Groq API key:
#   bundle exec rails runner doc/scripts/smoke_test_audio_transcription.rb
#
# Optional dry-run mode (default): stubs Groq provider and skips external calls.

dry_run = !ENV['SMOKE_TEST_LIVE']

$stdout.puts '=== Audio Transcription Smoke Test ==='
$stdout.puts "Mode: #{dry_run ? 'dry-run (stubbed)' : 'live'}"

account = Account.first
user = User.first
attachment = Attachment.where(file_type: :audio).first

unless account && user
  $stdout.puts '❌ Missing account or user seed data'
  abort
end

$stdout.puts "\n1. Manual-only mode check"
automatic_enabled = ActiveModel::Type::Boolean.new.cast(account.audio_transcriptions)
manual_allowed = user.groq_token.present?
$stdout.puts "   account.audio_transcriptions=#{automatic_enabled} (ignored — auto disabled in fork)"
$stdout.puts "   user.has_groq_token=#{user.groq_token.present?}"
$stdout.puts "   manual Groq allowed=#{manual_allowed}"

$stdout.puts "\n2. Metadata reader"
if attachment
  text = Custom::TranscriptionMetadata.read_text(attachment)
  state = Custom::TranscriptionMetadata.read_state(attachment)
  $stdout.puts "   attachment_id=#{attachment.id} state=#{state.inspect} text_length=#{text.length}"
else
  $stdout.puts '   skipped (no audio attachment found)'
end

$stdout.puts "\n3. Provider dry-run"
if dry_run
  provider = Custom::Transcription::GroqProvider.new(user: user, params: {})

  if attachment
    stubbed_result = {
      text: 'smoke-test transcript',
      state: 'success',
      provider: 'groq',
      model: Custom::Groq::AudioTranscriptionService::DEFAULT_MODEL,
      transcribed_at: Time.current.to_i,
      metadata: {}
    }
    provider.define_singleton_method(:transcribe) { |_attachment, _options = {}| stubbed_result }
    result = provider.transcribe(attachment)
    $stdout.puts "   provider returned state=#{result[:state]} text=#{result[:text]}"
  else
    $stdout.puts '   skipped (no audio attachment found)'
  end
else
  $stdout.puts '   live mode requested — set SMOKE_TEST_LIVE=1 only when Groq token is configured'
end

$stdout.puts "\n4. Rate limiter"
limiter = Custom::Transcription::RateLimiter.new(user_id: user.id)
within = limiter.within_limit?
$stdout.puts "   within_limit?=#{within}"

$stdout.puts "\n✅ Smoke test completed"
