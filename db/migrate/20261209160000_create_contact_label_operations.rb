# FORK: durable, reviewable contact classification jobs.
class CreateContactLabelOperations < ActiveRecord::Migration[7.1]
  def change # rubocop:disable Metrics/MethodLength -- two additive tables and their indexes
    create_table :contact_label_operations do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }
      t.references :user, foreign_key: { on_delete: :nullify }
      t.string :operation, null: false
      t.string :status, null: false, default: 'preparing'
      t.jsonb :selection, null: false, default: {}
      t.jsonb :label_snapshot, null: false, default: {}
      t.integer :expected_changes, null: false, default: 0
      t.datetime :expires_at
      t.datetime :completed_at
      t.string :error_code
      t.timestamps
    end
    add_index :contact_label_operations, [:account_id, :user_id, :id], name: 'index_contact_label_operations_history'
    create_table :contact_label_operation_items do |t| # rubocop:disable Rails/CreateTableWithTimestamps -- journal timing is stored on the operation
      t.references :contact_label_operation, null: false, foreign_key: { on_delete: :cascade }, index: false
      # Keep the ID after contact deletion so the result can report a skipped item.
      t.bigint :contact_id, null: false
      t.string :status, null: false, default: 'pending'
      t.string :error_code
    end
    add_index :contact_label_operation_items, [:contact_label_operation_id, :contact_id], unique: true, name: 'index_label_operation_contact'
    add_index :contact_label_operation_items, [:contact_label_operation_id, :status, :id], name: 'index_label_operation_pending'
  end
end
