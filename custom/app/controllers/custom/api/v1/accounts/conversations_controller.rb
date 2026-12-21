# frozen_string_literal: true

module Custom::Api::V1::Accounts::ConversationsController
  def self.prepended(base)
    # FORK: current_user_participating? for ChatList applyRoleFilter
    base.include Api::V1::ConversationsHelper
  end

  def create
    Current.conversation_opened_by = Custom::Conversations::OpenedByStamper::AGENT
    ActiveRecord::Base.transaction do
      @conversation = Custom::Conversations::AgentStartService.new(
        contact_inbox: @contact_inbox,
        user: Current.user,
        params: params
      ).perform
      Messages::MessageBuilder.new(Current.user, @conversation, params[:message]).perform if params[:message].present?
    end
  rescue CustomExceptions::Conversation::OpenAssignedToOtherAgent,
         CustomExceptions::Conversation::OutsidePermissionScope => e
    render_error_response(e)
  ensure
    Current.conversation_opened_by = nil
  end

  def toggle_status
    stamp_opened_by_agent_on_reopen!
    super
  end

  def update_last_seen
    previous_seen_at = @conversation.agent_last_seen_at
    super
    return if @conversation.agent_last_seen_at == previous_seen_at

    Custom::Whatsapp::EvolutionGo::MarkReadService.new(conversation: @conversation).perform(
      since: previous_seen_at, through: @conversation.agent_last_seen_at
    )
  end

  private

  def stamp_opened_by_agent_on_reopen!
    return unless Current.user.is_a?(User)
    return unless reopening_conversation_to_open?

    Custom::Conversations::OpenedByStamper.stamp!(
      @conversation,
      Custom::Conversations::OpenedByStamper::AGENT
    )
  end

  def reopening_conversation_to_open?
    if params[:status].present?
      params[:status].to_s == 'open' && !@conversation.open?
    else
      # toggle_status: open ↔ resolved; pending/snoozed → open
      !@conversation.open?
    end
  end
end

Api::V1::Accounts::ConversationsController.prepend_mod_with('Api::V1::Accounts::ConversationsController')
