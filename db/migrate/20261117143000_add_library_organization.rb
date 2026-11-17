class AddLibraryOrganization < ActiveRecord::Migration[8.1]
  def change
    create_table :collections do |t|
      t.references :user, null: false, foreign_key: true
      t.string :name, null: false, collation: "NOCASE"
      t.text :description
      t.timestamps
    end
    add_index :collections, [ :user_id, :name ], unique: true
    add_index :collections, [ :id, :user_id ], unique: true
    add_reference :bookmarks, :collection
    add_foreign_key :bookmarks, :collections, column: [ :collection_id, :user_id ], primary_key: [ :id, :user_id ]
    add_index :bookmarks, [ :user_id, :collection_id, :archived_at ]
    create_table :saved_searches do |t|
      t.references :user, null: false, foreign_key: true
      t.references :collection
      t.string :name, null: false, collation: "NOCASE"
      t.json :filters, null: false, default: {}
      t.timestamps
    end
    add_index :saved_searches, [ :user_id, :name ], unique: true
    add_foreign_key :saved_searches, :collections, column: [ :collection_id, :user_id ], primary_key: [ :id, :user_id ]
  end
end
