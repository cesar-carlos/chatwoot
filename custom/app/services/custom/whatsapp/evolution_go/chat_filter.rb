# frozen_string_literal: true

module Custom::Whatsapp::EvolutionGo::ChatFilter
  module_function

  # Classify the actual chat before RecipientAlt/SenderAlt can resolve to a participant.
  def kind(jid)
    return 'status' if jid == 'status@broadcast'
    return 'group' if Custom::Whatsapp::Evolution::GroupContactService.group_jid?(jid.to_s)
    return 'lid' if jid.to_s.end_with?('@lid')

    jid.present? ? 'direct' : 'unknown'
  end

  def ignored_reason(kind, config)
    case kind
    when 'group'
      :group_ignored if Custom::Whatsapp::EvolutionGo::ProviderConfig.enabled?(config, 'ignore_groups')
    when 'status'
      :status_ignored if Custom::Whatsapp::EvolutionGo::ProviderConfig.enabled?(config, 'ignore_status')
    end
  end
end
