class AddReadingWorkspaceToBookmarks < ActiveRecord::Migration[8.1]
  def change
    add_column :bookmarks, :notes, :text
    add_column :bookmarks, :read_at, :datetime
    add_index :bookmarks, [ :user_id, :archived_at, :read_at ]
  end
end
