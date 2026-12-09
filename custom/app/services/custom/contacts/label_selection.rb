class Custom::Contacts::LabelSelection
  KEYS = %w[mode ids q label payload].freeze

  def initialize(account:, user:, options:)
    @account = account
    @user = user
    @options = options.with_indifferent_access
  end

  def validate!
    raise ArgumentError, 'Invalid contact selection.' if (@options.keys - KEYS).any?

    allowed = { 'selected' => %w[mode ids], 'all' => %w[mode], 'active' => %w[mode],
                'search' => %w[mode q], 'filtered' => %w[mode payload], 'label' => %w[mode label] }[@options[:mode]]
    raise ArgumentError, 'Invalid contact scope.' unless allowed && (@options.keys - allowed).empty?

    validate_values!
    contacts.limit(1).load
    self
  end

  def contacts
    case @options[:mode]
    when 'selected' then @account.contacts.where(id: @options[:ids])
    when 'search'
      @account.contacts.where('name ILIKE :q OR email ILIKE :q OR phone_number ILIKE :q OR contacts.identifier LIKE :q',
                              q: "%#{@options[:q].strip}%")
    when 'active'
      @account.contacts.where(id: OnlineStatusTracker.get_available_contact_ids(@account.id))
    else
      export_selection.contacts
    end
  end

  private

  def validate_values!
    case @options[:mode]
    when 'selected' then validate_ids!
    when 'search' then validate_text!(:q)
    when 'label'
      validate_text!(:label)
      export_selection.validate!
    when 'filtered'
      raise ArgumentError, 'Filters are required.' unless @options[:payload].is_a?(Array) && @options[:payload].present?

      export_selection.validate!
    end
  end

  def validate_ids!
    ids = @options[:ids]
    valid = ids.is_a?(Array) && ids.present? && ids.all? { |id| id.is_a?(Integer) && id.positive? }
    raise ArgumentError, 'Select contact IDs.' unless valid
    raise ArgumentError, 'A selected contact is unavailable.' unless @account.contacts.where(id: ids).count == ids.uniq.size
  end

  def validate_text!(key)
    raise ArgumentError, 'A selection value is required.' unless @options[key].is_a?(String) && @options[key].strip.present?
  end

  def export_selection
    DataExports::ContactSelection.new(account: @account, user: @user, options: @options.slice(:label, :payload))
  end
end
