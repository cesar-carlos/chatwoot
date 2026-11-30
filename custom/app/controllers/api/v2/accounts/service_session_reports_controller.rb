class Api::V2::Accounts::ServiceSessionReportsController < Api::V1::Accounts::BaseController
  before_action :check_authorization
  before_action :validate_filters!
  before_action :prepare_builder_params

  def summary
    render_report_with(V2::Reports::ServiceSessions::SummaryBuilder)
  end

  def open
    render_report_with(V2::Reports::ServiceSessions::OpenSessionsBuilder)
  end

  def closed
    render_report_with(V2::Reports::ServiceSessions::ClosedSessionsBuilder)
  end

  def by_agent
    render_report_with(V2::Reports::ServiceSessions::AgentBuilder)
  end

  def by_inbox
    render_report_with(V2::Reports::ServiceSessions::InboxBuilder)
  end

  def by_team
    render_report_with(V2::Reports::ServiceSessions::TeamBuilder)
  end

  def by_label
    render_report_with(V2::Reports::ServiceSessions::LabelBuilder)
  end

  private

  def check_authorization
    authorize :report, :view?
  end

  def prepare_builder_params
    @builder_params = {
      since: permitted_params[:since],
      until: permitted_params[:until],
      business_hours: ActiveModel::Type::Boolean.new.cast(permitted_params[:business_hours]),
      inbox_id: permitted_params[:inbox_id],
      team_id: permitted_params[:team_id],
      user_ids: permitted_params[:user_ids],
      label_ids: permitted_params[:label_ids],
      page: permitted_params[:page],
      per_page: permitted_params[:per_page]
    }
  end

  def render_report_with(builder_class)
    builder = builder_class.new(account: Current.account, params: @builder_params)
    render json: builder.build
  end

  def permitted_params
    params.permit(:since, :until, :business_hours, :inbox_id, :team_id, :user_ids, :label_ids, :page, :per_page)
  end

  def validate_filters!
    error = V2::Reports::ServiceSessions::FilterValidator.new(params).error_key
    render_could_not_create_error(I18n.t("errors.reports.#{error}")) if error
  end
end
