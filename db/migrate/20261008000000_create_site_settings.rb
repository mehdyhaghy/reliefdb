class CreateSiteSettings < ActiveRecord::Migration[8.1]
  def change
    create_table :site_settings do |t|
      t.string :site_name
      t.string :site_tagline
      t.string :site_title
      t.string :contact_general_name
      t.string :contact_general_email
      t.string :contact_general_phone
      t.string :contact_support_name
      t.string :contact_support_email
      t.string :donate_payee
      t.text :donate_address
      t.string :donate_url
      t.string :donate_email
      t.text :quick_links
      t.boolean :banner_enabled, null: false, default: false
      t.string :banner_message, limit: 280
      t.string :banner_link_url
      t.string :banner_link_text
      t.string :banner_severity, null: false, default: "info"
      t.datetime :banner_starts_at
      t.datetime :banner_ends_at
      t.timestamps
    end
  end
end
