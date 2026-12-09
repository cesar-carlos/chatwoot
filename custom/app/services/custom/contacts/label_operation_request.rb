class Custom::Contacts::LabelOperationRequest
  LABEL_ROLES = { 'add' => ['destination'], 'remove' => ['source'], 'replace' => %w[source destination] }.freeze
  KEYS = %w[operation source_label_id destination_label_id selection].freeze

  def initialize(account:, user:, params:)
    @account = account
    @user = user
    @params = params.with_indifferent_access
  end

  def create!
    validate!
    record = ContactLabelOperation.create!(account: @account, user: @user, operation: @params[:operation],
                                           selection: @params[:selection], label_snapshot: label_snapshot)
    Custom::Contacts::PrepareLabelOperationJob.perform_later(record.id)
    record
  end

  private

  def validate!
    raise ArgumentError, 'Unsupported operation parameters.' if (@params.keys - KEYS).any?
    raise ArgumentError, 'Invalid operation.' unless Custom::Contacts::SilentLabelChange::OPERATIONS.include?(@params[:operation])
    raise ArgumentError, 'A contact selection is required.' unless @params[:selection].is_a?(Hash)

    Custom::Contacts::LabelSelection.new(account: @account, user: @user, options: @params[:selection]).validate!
    label_keys = LABEL_ROLES.fetch(@params[:operation]).map { |role| "#{role}_label_id" }
    raise ArgumentError, 'Unexpected label parameters.' if (@params.keys.grep(/_label_id\z/) - label_keys).any?
  end

  def label_snapshot
    raise ArgumentError, 'Labels must differ.' if @params[:operation] == 'replace' && @params[:source_label_id] == @params[:destination_label_id]

    roles = LABEL_ROLES.fetch(@params[:operation])
    roles.index_with do |role|
      id = @params["#{role}_label_id"]
      raise ArgumentError, 'Invalid label ID.' unless id.is_a?(Integer) && id.positive?

      label = @account.labels.find_by(id: id)
      raise ArgumentError, 'The label is unavailable.' unless label

      { id: label.id, title: label.title }
    end
  end
end
