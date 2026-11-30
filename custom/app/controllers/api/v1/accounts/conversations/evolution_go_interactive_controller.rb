# frozen_string_literal: true

class Api::V1::Accounts::Conversations::EvolutionGoInteractiveController < Api::V1::Accounts::Conversations::BaseController
  before_action :ensure_evolution_go!

  def show
    message = @conversation.messages.find(params[:message_id])
    results = Custom::Whatsapp::EvolutionGo::PollResultsSync.new(message: message).perform(allow_unavailable: true)
    raise Custom::Whatsapp::EvolutionGo::ApiError, 'A sent interactive poll is required' unless results

    render json: results
  rescue Custom::Whatsapp::EvolutionGo::ApiError
    render json: { error: 'Poll results unavailable', code: 'POLL_RESULTS' }, status: :unprocessable_entity
  end

  def create
    authorize @conversation, :reply?
    blob = Custom::Whatsapp::EvolutionGo::InteractiveMediaUpload.new(
      conversation: @conversation, file: params.permit(:file)[:file]
    ).perform
    render json: { url: Rails.application.routes.url_helpers.rails_blob_url(blob), content_type: blob.content_type }
  rescue Custom::Whatsapp::EvolutionGo::ApiError
    render json: { error: 'Invalid interactive media', code: 'INVALID_MEDIA' }, status: :unprocessable_entity
  end

  private

  def ensure_evolution_go!
    channel = @conversation.inbox.channel
    return if channel.is_a?(Channel::Whatsapp) && channel.provider == 'evolution_go'

    render json: { error: 'Evolution Go inbox required' }, status: :unprocessable_entity
  end
end
