class V2::Reports::ServiceSessions::BaseBuilder
  include DateRangeHelper
  include V2::Reports::ServiceSessions::MetricsHelper
  include V2::Reports::ServiceSessions::Qualification

  CONVERSATION_LABEL_JOIN_SQL = <<~SQL.squish.freeze
    INNER JOIN taggings
      ON taggings.taggable_id = conversations.id
     AND taggings.taggable_type = 'Conversation'
     AND taggings.context = 'labels'
    INNER JOIN tags service_session_tags ON service_session_tags.id = taggings.tag_id
  SQL

  attr_reader :account, :params

  DEFAULT_PAGE = 1
  DEFAULT_PER_PAGE = 25
  MAX_PER_PAGE = 100

  def initialize(account:, params:)
    @account = account
    @params = params || {}
  end

  private

  def metric_column
    use_business_hours? ? :value_in_business_hours : :value
  end

  def use_business_hours?
    ActiveModel::Type::Boolean.new.cast(params[:business_hours])
  end

  def open_sessions_base_scope(apply_label_filter: true)
    scope = account.conversations.where(status: [:open, :pending]).joins(:inbox)
    apply_conversation_filters(scope, apply_label_filter: apply_label_filter)
  end

  def open_sessions_scope(apply_label_filter: true)
    scope = open_sessions_base_scope(apply_label_filter: apply_label_filter).joins(open_cycle_join_sql)
    apply_open_session_date_filter(scope)
  end

  # Snapshot of currently open sessions (entity filters only) for backlog aging metrics.
  def open_sessions_snapshot_scope(apply_label_filter: true)
    open_sessions_base_scope(apply_label_filter: apply_label_filter).joins(open_cycle_join_sql)
  end

  def closed_sessions_scope(apply_label_filter: true)
    scope = account.reporting_events.where(name: 'conversation_resolved')
    scope = apply_reporting_event_filters(scope, apply_label_filter: apply_label_filter)
    qualified_sessions(apply_closed_date_filter(scope))
  end

  def apply_conversation_filters(scope, apply_label_filter: true)
    scope = scope.where(inbox_id: inbox_id) if inbox_id.present?
    scope = scope.where(team_id: team_id) if team_id.present?
    scope = scope.where(assignee_id: user_ids) if user_ids.present?
    return scope unless apply_label_filter

    apply_label_filter_to_conversations(scope)
  end

  def apply_reporting_event_filters(scope, apply_label_filter: true)
    scope = scope.where(inbox_id: inbox_id) if inbox_id.present?
    scope = scope.joins(:conversation).where(conversations: { team_id: team_id }) if team_id.present?
    scope = scope.where(user_id: user_ids) if user_ids.present?
    return scope unless apply_label_filter

    apply_label_filter_to_reporting_events(scope)
  end

  def apply_label_filter_to_conversations(scope)
    return scope if label_ids.blank?

    scope.where(id: labeled_conversation_ids)
  end

  def apply_label_filter_to_reporting_events(scope)
    return scope if label_ids.blank?

    scope.where(conversation_id: labeled_conversation_ids)
  end

  def labeled_conversation_ids
    titles = account.labels.where(id: label_ids).select(:title)
    account.conversations.joins(CONVERSATION_LABEL_JOIN_SQL).where(service_session_tags: { name: titles }).select(:id)
  end

  def apply_open_session_date_filter(scope)
    return scope if since_time.blank? && until_time.blank?

    session_time_sql = open_session_started_at_sql

    if since_time.present? && until_time.present?
      scope.where("#{session_time_sql} >= ? AND #{session_time_sql} <= ?", since_time, until_time)
    elsif since_time.present?
      scope.where("#{session_time_sql} >= ?", since_time)
    else
      scope.where("#{session_time_sql} <= ?", until_time)
    end
  end

  def apply_closed_date_filter(scope)
    return scope if since_time.blank? && until_time.blank?

    if since_time.present? && until_time.present?
      scope.where('reporting_events.event_end_time >= ? AND reporting_events.event_end_time <= ?', since_time, until_time)
    elsif since_time.present?
      scope.where('reporting_events.event_end_time >= ?', since_time)
    else
      scope.where('reporting_events.event_end_time <= ?', until_time)
    end
  end

  def since_time
    return @since_time if defined?(@since_time)

    @since_time = params[:since].present? ? parse_date_time(params[:since].to_s) : nil
  end

  def until_time
    return @until_time if defined?(@until_time)

    @until_time = params[:until].present? ? parse_date_time(params[:until].to_s) : nil
  end

  def inbox_id
    params[:inbox_id]
  end

  def team_id
    params[:team_id]
  end

  def user_ids
    @user_ids ||= normalize_ids(params[:user_ids])
  end

  def label_ids
    @label_ids ||= normalize_ids(params[:label_ids])
  end

  def normalize_ids(value)
    return [] if value.blank?

    Array(value)
      .flat_map { |item| item.to_s.split(',') }
      .map(&:strip)
      .reject(&:blank?)
      .map(&:to_i)
      .uniq
  end

  def page
    parsed_page = params[:page].to_i
    parsed_page.positive? ? parsed_page : DEFAULT_PAGE
  end

  def per_page
    parsed_per_page = params[:per_page].to_i
    return DEFAULT_PER_PAGE unless parsed_per_page.positive?

    [parsed_per_page, MAX_PER_PAGE].min
  end

  def paginate_scope(scope)
    scope.offset((page - 1) * per_page).limit(per_page)
  end

  def pagination_meta(total_count)
    {
      page: page,
      per_page: per_page,
      total_count: total_count,
      total_pages: total_count.zero? ? 0 : (total_count.to_f / per_page).ceil
    }
  end

  def serialize_resource(resource)
    return nil if resource.blank?

    {
      id: resource.id,
      name: resource.try(:name) || resource.try(:title)
    }
  end

  # Label/team grouping needs conversations in scope. The team filter already joins it.
  def join_conversations(scope)
    team_id.present? ? scope : scope.joins(:conversation)
  end

  def sort_grouped_rows(rows)
    rows.sort_by do |row|
      [-row[:closed_sessions_count].to_i, -row[:open_sessions_count].to_i, row[:name].to_s.downcase]
    end
  end
end
