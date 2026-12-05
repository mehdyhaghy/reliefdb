class AddQueryIndexes < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  INDEXES = {
    categories_items: [ [ :category_id, :item_id ], [ :item_id, :category_id ] ],
    conditions: [ [ :shelter_id, :type, :urgency ], [ :updated_at, :id ] ],
    faq_entries: [ [ :faq_category_id, :position ] ],
    histories: [ [ :objtype, :objid, :timestamp ] ],
    projects: [ [ :shelter_id ] ],
    resources_shelters: [ [ :resource_id, :shelter_id ], [ :shelter_id, :resource_id ] ],
    searches: [ [ :user_id, :save_name ] ],
    shelters: [ [ :name ], [ :state, :parish, :name ] ],
    shelters_users: [ [ :user_id, :shelter_id ] ],
    tasks: [ [ :project_id, :position ] ],
    users: [ [ :login ], [ :email ] ]
  }.freeze

  def up
    INDEXES.each do |table, indexes|
      indexes.each do |columns|
        options = { if_not_exists: true }
        options[:algorithm] = :concurrently if connection.adapter_name == "PostgreSQL"
        add_index table, columns, **options
      end
    end
  end

  def down
    INDEXES.each do |table, indexes|
      indexes.each do |columns|
        options = { if_exists: true }
        options[:algorithm] = :concurrently if connection.adapter_name == "PostgreSQL"
        remove_index table, column: columns, **options
      end
    end
  end
end
