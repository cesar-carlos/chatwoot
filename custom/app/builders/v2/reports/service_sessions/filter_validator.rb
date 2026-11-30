class V2::Reports::ServiceSessions::FilterValidator
  MAX_ALLOWED_RANGE = 6.months
  MAX_ID = (2**63) - 1
  MAX_TIMESTAMP = 253_402_300_799 # Last second of year 9999.
  SINGLE_IDS = %i[inbox_id team_id page per_page].freeze
  ID_LISTS = %i[user_ids label_ids].freeze

  def initialize(params)
    @params = params
  end

  def error_key
    return 'invalid_filters' unless valid_filters?
    return 'invalid_date_range' unless valid_timestamps?
    return if @params[:since].blank? || @params[:until].blank?

    difference = @params[:until].to_i - @params[:since].to_i
    return 'invalid_date_range' if difference.negative?
    return 'date_range_too_long' if difference > MAX_ALLOWED_RANGE
  end

  private

  def valid_filters?
    SINGLE_IDS.all? { |key| optional_integer?(@params[key], max: key == :page ? (2**31) - 1 : MAX_ID, min: 1) } &&
      ID_LISTS.all? { |key| valid_id_list?(@params[key]) } &&
      [nil, '', true, false, 'true', 'false'].include?(@params[:business_hours])
  end

  def valid_timestamps?
    %i[since until].all? { |key| optional_integer?(@params[key], max: MAX_TIMESTAMP, min: 0) }
  end

  def optional_integer?(value, max:, min:)
    return true if value.nil? || value == ''
    return false unless value.is_a?(String) || value.is_a?(Integer)

    value.to_s.match?(/\A\d+\z/) && value.to_i.between?(min, max)
  end

  def valid_id_list?(value)
    return true if value.nil? || value == ''
    return false unless value.is_a?(String)

    value.split(',', -1).all? do |id|
      id.strip.present? && optional_integer?(id.strip, max: MAX_ID, min: 1)
    end
  end
end
