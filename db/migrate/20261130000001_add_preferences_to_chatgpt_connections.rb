class AddPreferencesToChatgptConnections < ActiveRecord::Migration[7.1]
  def change
    add_column :chatgpt_connections, :preferences, :jsonb, default: {}, null: false
  end
end
