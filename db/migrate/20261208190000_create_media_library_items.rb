# FORK: durable account-owned media independent of conversation retention.
class CreateMediaLibraryItems < ActiveRecord::Migration[7.1]
  def change
    create_table :media_library_items do |t|
      t.references :account, null: false
      t.string :public_token, null: false
      t.timestamps
    end
    add_index :media_library_items, :public_token, unique: true
  end
end
