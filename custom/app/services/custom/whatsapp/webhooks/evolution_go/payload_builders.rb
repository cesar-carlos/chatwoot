# frozen_string_literal: true

# rubocop:disable Metrics/ModuleLength, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity, Metrics/AbcSize
module Custom::Whatsapp::Webhooks::EvolutionGo::PayloadBuilders
  MESSAGE_TYPE_MAP = {
    'conversation' => 'text',
    'extendedTextMessage' => 'text',
    'imageMessage' => 'image',
    'documentMessage' => 'document',
    'audioMessage' => 'audio',
    'videoMessage' => 'video',
    'stickerMessage' => 'sticker',
    'locationMessage' => 'location',
    'liveLocationMessage' => 'location',
    'contactMessage' => 'contacts',
    'contactsArrayMessage' => 'contacts'
  }.freeze

  MEDIA_MESSAGE_KEYS = %w[
    imageMessage
    documentMessage
    audioMessage
    videoMessage
    stickerMessage
  ].freeze

  UNSUPPORTED_TYPE_PLACEHOLDERS = {
    # Meta AI / bot rich replies without extractable text (image-only, etc.)
    'richResponseMessage' => '[AI message]'
  }.freeze

  CONTEXT_INFO_MESSAGE_KEYS = %w[
    extendedTextMessage
    imageMessage
    videoMessage
    audioMessage
    documentMessage
    stickerMessage
    contactMessage
    locationMessage
    buttonsResponseMessage
    templateButtonReplyMessage
    listResponseMessage
    interactiveResponseMessage
    richResponseMessage
    interactiveMessage
    listMessage
    buttonsMessage
    templateMessage
    pollCreationMessage
    pollCreationMessageV2
    pollCreationMessageV3
  ].freeze

  # Drops decrypted inline base64 before a payload is stored in Redis.
  def self.strip_inline_base64(value)
    case value
    when ActionController::Parameters
      strip_inline_base64(value.to_unsafe_hash)
    when Hash
      cleaned = value.is_a?(ActiveSupport::HashWithIndifferentAccess) ? {}.with_indifferent_access : {}
      value.each do |key, nested|
        next if key.to_s == 'base64'

        cleaned[key] = strip_inline_base64(nested)
      end
      cleaned
    when Array
      value.map { |entry| strip_inline_base64(entry) }
    else
      value
    end
  end

  private

  def map_message_type(message)
    return nil if message.blank?

    message = message.with_indifferent_access
    # Reactions are handled by MessageReactionSyncService — never create a text placeholder.
    return nil if message['reactionMessage'].present?
    return nil if blank_poll_update?(message)

    MEDIA_MESSAGE_KEYS.each do |key|
      return MESSAGE_TYPE_MAP[key] if message[key].present?
    end

    return 'location' if message['locationMessage'].present? || message['liveLocationMessage'].present?
    return 'contacts' if message['contactMessage'].present? || message['contactsArrayMessage'].present?
    return 'text' if interactive_reply_body(message).present?

    body = extract_text_body(message)
    return 'text' if body.present?

    # Named placeholders ([AI message]) stay as text.
    return 'text' if named_unsupported_placeholder(message).present?

    if catch_all_unsupported_keys?(message)
      log_unsupported_inbound(message, action: 'unsupported')
      return 'unsupported'
    end

    log_unsupported_inbound(message, action: 'skipped_blank_type')
    nil
  end

  def build_message_hash(data, wa_id, message_type, key)
    return nil if wa_id.blank?
    return nil if message_type.blank?

    remote_jid = group_remote_jid(key, wa_id)
    message_hash = {
      from: wa_id,
      id: key['id'] || key[:id],
      timestamp: (data['messageTimestamp'] || data[:messageTimestamp]).to_s,
      type: message_type,
      evolution_go_remote_jid: remote_jid
    }.compact

    return nil unless apply_message_type_payload!(message_hash, data, message_type)

    message_hash
  end

  def apply_message_type_payload!(message_hash, data, message_type)
    case message_type
    when 'text'
      apply_text_payload!(message_hash, data)
    when 'image', 'video', 'audio', 'document', 'sticker'
      message_hash[message_type.to_sym] = build_media_payload(data, message_type)
      true
    when 'location'
      apply_location_payload!(message_hash, data)
    when 'contacts'
      apply_contacts_payload!(message_hash, data)
    when 'unsupported'
      true
    else
      false
    end
  end

  def apply_text_payload!(message_hash, data)
    body = extract_text_body(data['message'] || data[:message] || {})
    return false if body.blank?

    body = Custom::Whatsapp::Evolution::MarkdownConverter.inbound(body) if convert_markdown_inbound?
    message_hash[:text] = { body: body }
    true
  end

  def extract_text_body(message)
    message = (message || {}).with_indifferent_access
    body = message['conversation'] ||
           message.dig('extendedTextMessage', 'text') ||
           message.dig('imageMessage', 'caption') ||
           message.dig('videoMessage', 'caption') ||
           message.dig('documentMessage', 'caption') ||
           interactive_reply_body(message) ||
           interactive_inbound_body(message) ||
           interactive_template_body(message) ||
           rich_response_body(message)
    return body if body.present?

    unsupported_placeholder(message)
  end

  # Meta AI / WhatsApp bots send AIRichResponseMessage (JSON: richResponseMessage)
  # with text in submessages[].messageText — not conversation / extendedTextMessage.
  def rich_response_body(message)
    dig = Custom::Whatsapp::EvolutionGo::FieldDig
    rich = dig.dig_field(message, 'richResponseMessage')
    return unless rich.is_a?(Hash)

    rich = rich.with_indifferent_access
    texts = Array.wrap(dig.dig_field(rich, 'submessages')).filter_map do |sub|
      next unless sub.is_a?(Hash)

      dig.dig_field(sub.with_indifferent_access, 'messageText').to_s.presence
    end
    texts.join("\n\n").presence
  end

  def interactive_reply_body(message)
    native = Custom::Whatsapp::EvolutionGo::NativeFlowReply.body(message)
    return native if native.present?

    button = message['buttonsResponseMessage']
    if button.present?
      button = button.with_indifferent_access
      return button['selectedDisplayText'].presence || button.dig('Response', 'SelectedDisplayText').presence ||
             button['selectedButtonID'].presence || button['selectedButtonId'].presence
    end

    template = message['templateButtonReplyMessage']
    if template.present?
      template = template.with_indifferent_access
      return template['selectedDisplayText'].presence || template['selectedID'].presence || template['selectedId'].presence
    end

    list = message['listResponseMessage']
    return if list.blank?

    list = list.with_indifferent_access
    list.dig('singleSelectReply', 'selectedRowID').presence || list.dig('singleSelectReply', 'selectedRowId').presence ||
      list['title'].presence ||
      list['description'].presence
  end

  # Business templates arrive as templateMessage → Format → InteractiveMessageTemplate
  # (whatsmeow PascalCase) with body.text + NativeFlowMessage CTA/quick-reply buttons.
  def interactive_template_body(message)
    interactive = dig_interactive_message(message)
    return if interactive.blank?

    body_text = dig_interactive_body_text(interactive)
    button_labels = dig_native_flow_button_labels(interactive)
    parts = [body_text.presence, *button_labels.map { |label| "[#{label}]" }].compact
    parts.join("\n\n").presence
  end

  def dig_interactive_message(message)
    dig = Custom::Whatsapp::EvolutionGo::FieldDig
    direct = dig.dig_field(message, 'interactiveMessage')
    return direct.with_indifferent_access if direct.is_a?(Hash)

    template = dig.dig_field(message, 'templateMessage')
    return nil unless template.is_a?(Hash)

    template = template.with_indifferent_access
    format = dig.dig_field(template, 'format')
    return nil unless format.is_a?(Hash)

    format = format.with_indifferent_access
    hydrated = dig.dig_field(format, 'interactiveMessageTemplate')
    return nil unless hydrated.is_a?(Hash)

    interactive = dig.dig_field(hydrated.with_indifferent_access, 'interactiveMessage')
    interactive.is_a?(Hash) ? interactive.with_indifferent_access : nil
  end

  def dig_interactive_body_text(interactive)
    dig = Custom::Whatsapp::EvolutionGo::FieldDig
    body = dig.dig_field(interactive, 'body')
    return nil unless body.is_a?(Hash)

    dig.dig_field(body.with_indifferent_access, 'text').presence
  end

  def dig_native_flow_button_labels(interactive)
    dig = Custom::Whatsapp::EvolutionGo::FieldDig
    native_flow = interactive_content_field(interactive, 'nativeFlowMessage')
    return [] unless native_flow.is_a?(Hash)

    buttons = dig.dig_field(native_flow.with_indifferent_access, 'buttons')
    Array.wrap(buttons).filter_map { |button| native_flow_button_label(button) }.uniq
  end

  # encoding/json preserves the protobuf oneof wrapper; protojson flattens it.
  def interactive_content_field(interactive, key)
    dig = Custom::Whatsapp::EvolutionGo::FieldDig
    direct = dig.dig_field(interactive, key)
    return direct if direct.is_a?(Hash)

    wrapper = dig.dig_field(interactive, 'interactiveMessage')
    dig.dig_field(wrapper, key) if wrapper.is_a?(Hash)
  end

  def native_flow_button_label(button)
    return unless button.is_a?(Hash)

    button = button.with_indifferent_access
    dig = Custom::Whatsapp::EvolutionGo::FieldDig
    params_json = dig.dig_field(button, 'buttonParamsJSON').presence ||
                  dig.dig_field(button, 'buttonParamsJson').presence
    if params_json.present?
      parsed = Custom::Whatsapp::EvolutionGo::NativeFlowReply.parse_params(params_json)
      label = parsed['display_text'].presence || parsed['displayText'].presence
      return label if label.present?
    end

    dig.dig_field(button, 'displayText').presence || dig.dig_field(button, 'name').presence
  end

  def add_reply_context!(message_hash, data)
    context_info = extract_context_info(data)
    return if context_info.blank?

    # Evolution Go / whatsmeow JSON uses stanzaID; Baileys docs use stanzaId.
    stanza_id = dig_stanza_id(context_info)
    return if stanza_id.blank?

    message_hash[:context] = { id: stanza_id }
  end

  def dig_stanza_id(context_info)
    info = context_info.with_indifferent_access
    %w[stanzaId stanzaID StanzaID StanzaId].filter_map { |key| info[key].presence }.first&.to_s
  end

  def extract_context_info(data)
    message = (data['message'] || data[:message] || {}).with_indifferent_access
    CONTEXT_INFO_MESSAGE_KEYS.each do |type|
      nested = message[type]
      next if nested.blank?

      nested = nested.with_indifferent_access
      context_info = nested['contextInfo'] || nested['ContextInfo']
      return context_info.with_indifferent_access if context_info.present?
    end

    top_level = data['contextInfo'] || data[:contextInfo] || data['ContextInfo'] || data[:ContextInfo]
    top_level.present? ? top_level.with_indifferent_access : nil
  end

  def unsupported_placeholder(message)
    named_unsupported_placeholder(message)
  end

  def named_unsupported_placeholder(message)
    return nil if message.blank?

    message = message.with_indifferent_access
    return nil if message['reactionMessage'].present?
    return nil if message['protocolMessage'].present?

    type_key = UNSUPPORTED_TYPE_PLACEHOLDERS.keys.find { |key| message[key].present? }
    return UNSUPPORTED_TYPE_PLACEHOLDERS[type_key] if type_key

    nil
  end

  def catch_all_unsupported_keys?(message)
    return false if message.blank?

    message = message.with_indifferent_access
    return false if message['reactionMessage'].present?
    return false if message['protocolMessage'].present?
    return false if named_unsupported_placeholder(message).present?

    # Wrappers should already be unwrapped by EvolutionGoPayloadAdapter; if they
    # remain, skip so callers can retry unwrap (do not invent a bubble).
    return false if message.key?('viewOnceMessageV2') ||
                    message.key?('viewOnceMessage') ||
                    message.key?('viewOnceMessageV2Extension') ||
                    message.key?('ephemeralMessage') ||
                    message.key?('documentWithCaptionMessage') ||
                    message.key?('secretEncryptedMessage')

    message.keys.any? { |key| key.to_s.end_with?('Message') }
  end

  def log_unsupported_inbound(message, action:)
    message = (message || {}).with_indifferent_access
    protocol = (message['protocolMessage'] || {}).with_indifferent_access
    Rails.logger.info(
      "[EVOLUTION_GO] unsupported inbound action=#{action} " \
      "channel=#{channel&.id} keys=#{message.keys.join(',')} " \
      "protocol_type=#{protocol['type'] || protocol['typeName']}"
    )
  end

  def apply_location_payload!(message_hash, data)
    message = (data['message'] || data[:message] || {}).with_indifferent_access
    location = message['locationMessage'] || message['liveLocationMessage']
    return false if location.blank?

    location = location.with_indifferent_access
    latitude = location['degreesLatitude'] || location['latitude']
    longitude = location['degreesLongitude'] || location['longitude']
    return false if latitude.blank? || longitude.blank?

    name = location['name'].presence
    address = location['address'].presence
    maps_url = "https://maps.google.com/?q=#{latitude},#{longitude}"

    message_hash[:location] = {
      latitude: latitude,
      longitude: longitude,
      name: name,
      address: address,
      url: maps_url
    }.compact

    message_hash[:text] = { body: [name, address, maps_url].compact.join(' — ') } if name.present? || address.present?
    true
  end

  def apply_contacts_payload!(message_hash, data)
    message = (data['message'] || data[:message] || {}).with_indifferent_access
    contacts = extract_contacts(message)
    return false if contacts.blank?

    message_hash[:contacts] = contacts
    true
  end

  def extract_contacts(message)
    if message['contactsArrayMessage'].present?
      Array.wrap(message.dig('contactsArrayMessage', 'contacts')).filter_map do |entry|
        entry = (entry || {}).with_indifferent_access
        build_contact_hash(entry['contactMessage'] || entry)
      end
    elsif message['contactMessage'].present?
      [build_contact_hash(message['contactMessage'])].compact
    else
      []
    end
  end

  def build_contact_hash(contact)
    return nil if contact.blank?

    contact = contact.with_indifferent_access
    display_name = contact['displayName'].presence
    vcard = contact['vcard'].to_s
    phone = vcard[/waid=\d+:(\+?[\d\s()-]+)/, 1] || vcard[/TEL[^:]*:([^\n]+)/, 1]
    phone_list = if phone.present?
                   [{ phone: phone.gsub(/\D/, '').presence || phone.strip }]
                 else
                   [{ phone: 'Phone number is not available' }]
                 end

    {
      name: {
        formatted_name: display_name,
        first_name: display_name
      }.compact,
      phones: phone_list
    }
  end

  def convert_markdown_inbound?
    Custom::Whatsapp::EvolutionGo::ProviderConfig.enabled?(config, 'convert_markdown_inbound')
  end

  def build_media_payload(data, type)
    message = data['message'] || data[:message] || {}
    message_key = media_message_key(message, type)
    media = message[message_key] || message[message_key.to_sym] || {}

    media_fields(media).merge(
      id: (data.dig('key', 'id') || data.dig(:key, :id)),
      _evolution_go_message: evolution_go_message_metadata(data, message)
    ).compact
  end

  def media_fields(media)
    {
      caption: media['caption'] || media[:caption],
      filename: media['fileName'] || media[:fileName],
      mimetype: media['mimetype'] || media[:mimetype]
    }
  end

  def evolution_go_message_metadata(data, message)
    {
      'key' => data['key'] || data[:key],
      'message' => message_without_inline_base64(message),
      'messageTimestamp' => data['messageTimestamp'] || data[:messageTimestamp]
    }
  end

  # Inline base64 can be many megabytes. The download job calls /message/downloadmedia.
  def message_without_inline_base64(message)
    return message unless message.is_a?(Hash)

    Custom::Whatsapp::Webhooks::EvolutionGo::PayloadBuilders.strip_inline_base64(message.deep_dup)
  end

  def media_message_key(message, type)
    return 'stickerMessage' if type == 'sticker' && (message['stickerMessage'].present? || message[:stickerMessage].present?)

    "#{type}Message"
  end

  def group_remote_jid(key, wa_id)
    addressing = jid_resolver.addressing_jid(key)
    return addressing if addressing.present?

    remote_jid = extract_remote_jid(key)
    return remote_jid if group_jid?(remote_jid)

    group_jid?(wa_id) ? wa_id : remote_jid
  end

  def group_jid?(remote_jid)
    Custom::Whatsapp::Evolution::GroupContactService.group_jid?(remote_jid)
  end
end
# rubocop:enable Metrics/ModuleLength, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity, Metrics/AbcSize
