class AddSnoozedUntilToBookmarks < ActiveRecord::Migration[8.1]
  def change
    add_column :bookmarks, :snoozed_until, :datetime
    add_index :bookmarks, %i[user_id snoozed_until]
  end
end
