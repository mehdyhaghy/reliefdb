class CreateCampaigns < ActiveRecord::Migration[8.1]
  def change
    create_table :campaigns do |t|
      t.string :name, null: false
      t.string :slug, null: false
      t.text :description
      t.string :status, null: false, default: "active"
      t.date :started_on
      t.date :ended_on
      t.integer :legacy_item_id
      t.integer :updated_by_id
      t.timestamps
    end
    add_index :campaigns, :slug, unique: true
    add_index :campaigns, :status
    add_index :campaigns, :legacy_item_id, unique: true

    create_table :campaign_memberships do |t|
      t.references :campaign, null: false, foreign_key: true
      t.integer :shelter_id, null: false
      t.text :notes
      t.datetime :joined_at, null: false
      t.timestamps
    end
    add_index :campaign_memberships, [ :campaign_id, :shelter_id ], unique: true
    add_index :campaign_memberships, :shelter_id
  end
end
