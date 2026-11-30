class Custom::ChatgptConnection < ApplicationRecord
  self.table_name = 'chatgpt_connections'
  belongs_to :account_user
  encrypts :credentials
  validates :provider, inclusion: { in: %w[api chatgpt] }
  validates :account_user_id, uniqueness: true

  def token_set
    credentials.present? ? JSON.parse(credentials) : {}
  end

  def connected?
    token_set['access_token'].present?
  end

  def clear_credentials!
    update!(credentials: nil, subject: nil, client_id: nil, model: nil, provider: 'api')
  end
end
