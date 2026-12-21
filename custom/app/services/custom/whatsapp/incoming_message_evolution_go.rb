# frozen_string_literal: true

# rubocop:disable Metrics/ModuleLength
module Custom::Whatsapp::IncomingMessageEvolutionGo
  EVOLUTION_GO_REMOTE_JID_KEY = 'evolution_go_remote_jid'
  EVOLUTION_GO_PARTICIPANT_JID_KEY = 'evolution_go_participant_jid'
  EVOLUTION_GO_PARTICIPANT_PUSH_NAME_KEY = 'evolution_go_participant_push_name'

  def process_statuses
    return super unless evolution_go_channel?

    statuses = Array.wrap(@processed_params[:statuses]).filter_map(&:with_indifferent_access)
    return if statuses.blank?

    statuses.each { |status| process_evolution_go_status(status) }
  end

  def process_evolution_go_status(status)
    return if status[:id].blank?

    unless find_message_by_source_id(status[:id])
      defer_evolution_go_status(status)
      return
    end

    update_whatsapp_identifiers_from_status(status)
    update_message_with_status(@message, status)
  rescue ArgumentError => e
    Rails.logger.error "Error while processing Evolution Go status update #{e.message}"
  end

  def defer_evolution_go_status(status)
    reason = Custom::Whatsapp::EvolutionGo::ChatFilter.ignored_reason(status[:chat_kind], inbox.channel.provider_config)
    if reason
      Custom::Whatsapp::EvolutionGo::EventDiagnostics.record(inbox.channel, :receipt, reason, status: status)
      return
    end

    Custom::Whatsapp::Evolution::DeferredStatusJob.set(
      wait: Custom::Whatsapp::Evolution::DeferredStatusJob::DEFER_WAIT
    ).perform_later(
      inbox.id,
      status.deep_stringify_keys,
      1
    )
    Custom::Whatsapp::EvolutionGo::EventDiagnostics.record(inbox.channel, :receipt, :deferred, attempt: 1, status: status)
  end

  def update_message_with_status(message, status)
    return super unless evolution_go_channel?

    new_status = status[:status].to_s
    return unless status_promotion?(message.status, new_status)

    super
  end

  # Enqueue after the inbound transaction commits. perform_later inside
  # create_regular_message races Sidekiq against an uncommitted Message row
  # (MediaDownloadJob then Message.find_by → nil and silently drops the file).
  def process_messages
    return super unless evolution_go_channel?

    begin
      super
      enqueue_pending_evolution_go_media_download
    rescue StandardError
      release_evolution_go_inbound_dedup_lock!
      raise
    ensure
      release_unpersisted_inbound_dedup_lock!
    end
  end

  def download_attachment_file(attachment_payload)
    return download_evolution_go_media(attachment_payload) if evolution_go_channel? && attachment_payload[:_evolution_go_message].present?

    super
  end

  private

  def find_message_by_source_id(source_id)
    return super unless evolution_go_channel?

    return unless source_id

    @message = Custom::Whatsapp::EvolutionGo::MessageLookup.find(inbox, source_id)
  end

  def lock_message_source_id!
    return super unless evolution_go_channel?

    source_id = messages_data&.first&.dig(:id)
    return false if source_id.blank?

    lock = Custom::Whatsapp::EvolutionGo::MessageDedupLock.build(inbox: inbox, source_id: source_id)
    unless lock.acquire!
      raise MutexApplicationJob::LockAcquisitionError,
            "Evolution Go inbound dedup lock busy for source_id=#{source_id}"
    end

    @evolution_go_dedup_lock = lock
    @evolution_go_dedup_lock_acquired = true
    true
  end

  def release_evolution_go_inbound_dedup_lock!
    return unless @evolution_go_dedup_lock_acquired

    @evolution_go_dedup_lock.release!
    @evolution_go_dedup_lock_acquired = false
  end

  # A busy lock raises so the webhook job retries. An early return after we
  # acquired the lock (contact missing) must not keep the key for a day.
  def release_unpersisted_inbound_dedup_lock!
    return unless @evolution_go_dedup_lock_acquired
    return if @message&.persisted?
    return if @contact&.blocked?

    release_evolution_go_inbound_dedup_lock!
  end

  # rubocop:disable Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity -- optional Evolution Go attrs
  def message_content_attributes(message)
    attrs = super
    return attrs unless evolution_go_channel?

    remote_jid = message[:evolution_go_remote_jid].presence || message['evolution_go_remote_jid'].presence
    attrs[EVOLUTION_GO_REMOTE_JID_KEY] = remote_jid if remote_jid.present?

    participant_jid = message[:evolution_go_participant_jid].presence || message['evolution_go_participant_jid'].presence
    attrs[EVOLUTION_GO_PARTICIPANT_JID_KEY] = participant_jid if participant_jid.present?

    participant_push_name = message[:evolution_go_participant_push_name].presence ||
                            message['evolution_go_participant_push_name'].presence
    attrs[EVOLUTION_GO_PARTICIPANT_PUSH_NAME_KEY] = participant_push_name if participant_push_name.present?

    unavailable_type = evolution_go_unavailable_type(message)
    attrs['unavailable_type'] = unavailable_type if unavailable_type.present?
    attrs
  end
  # rubocop:enable Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity

  # Persist a localized placeholder and mark the bubble as unsupported so the
  # dashboard can translate (e.g. view-once media WhatsApp cannot deliver).
  def create_unsupported_message(message)
    return super unless evolution_go_channel?

    log_error(message) if error_webhook_event?(message)
    process_in_reply_to(message)
    create_message(message, source_id: message[:id])
    apply_evolution_go_unsupported_content!(message)
    @message.save!
  end

  def apply_evolution_go_unsupported_content!(message)
    I18n.with_locale(inbox.account.locale) do
      @message.content = I18n.t(evolution_go_unsupported_i18n_key(message))
    end
    attrs = @message.content_attributes.merge(is_unsupported: true)
    unavailable_type = evolution_go_unavailable_type(message)
    attrs['unavailable_type'] = unavailable_type if unavailable_type.present?
    @message.content_attributes = attrs
  end

  def evolution_go_unavailable_type(message)
    message[:evolution_go_unavailable_type].presence || message['evolution_go_unavailable_type'].presence
  end

  def evolution_go_unsupported_i18n_key(message)
    if evolution_go_unavailable_type(message).to_s == 'view_once'
      'conversations.messages.whatsapp.view_once_unavailable'
    else
      'conversations.messages.whatsapp.unsupported_message'
    end
  end

  def download_evolution_go_media(attachment_payload)
    @pending_evolution_go_media = attachment_payload
    nil
  end

  def enqueue_pending_evolution_go_media_download
    return if @pending_evolution_go_media.blank? || @message.blank? || @message.id.blank?

    Custom::Whatsapp::EvolutionGo::MediaDownloadJob.perform_later(
      inbox.channel.id,
      @message.id,
      @pending_evolution_go_media.deep_stringify_keys,
      message_type.to_s
    )
    @pending_evolution_go_media = nil
  end

  def evolution_go_channel?
    inbox.channel.is_a?(Channel::Whatsapp) && inbox.channel.provider == 'evolution_go'
  end

  def status_promotion?(current, new_status)
    return true if new_status == 'failed'
    return false unless Custom::Whatsapp::IncomingMessageBaseService::STATUS_PROGRESSION.include?(new_status)

    current_index = Custom::Whatsapp::IncomingMessageBaseService::STATUS_PROGRESSION.index(current.to_s) || -1
    new_index = Custom::Whatsapp::IncomingMessageBaseService::STATUS_PROGRESSION.index(new_status)
    new_index > current_index
  end
end
# rubocop:enable Metrics/ModuleLength

Whatsapp::IncomingMessageBaseService.prepend(Custom::Whatsapp::IncomingMessageEvolutionGo)
