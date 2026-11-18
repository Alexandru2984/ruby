class AddShareTokenToCollections < ActiveRecord::Migration[8.1]
  def change
    add_column :collections, :share_token, :string
    add_column :collections, :shared_at, :datetime
    add_index :collections, :share_token, unique: true
  end
end
