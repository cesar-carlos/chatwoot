class CreateChatgptConnections < ActiveRecord::Migration[7.1]
  def change
    create_table :chatgpt_connections do |t|
      t.references :account_user, null: false, index: { unique: true }, foreign_key: { on_delete: :cascade }
      t.text :credentials
      t.string :subject
      t.string :client_id
      t.string :model
      t.string :provider, default: 'api', null: false
      t.timestamps
    end
  end
end
