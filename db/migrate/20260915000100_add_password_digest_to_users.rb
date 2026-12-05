class AddPasswordDigestToUsers < ActiveRecord::Migration[8.1]
  def up
    add_column :users, :password_digest, :string
  end

  def down
    raise ActiveRecord::IrreversibleMigration, "Removing password_digest would discard upgraded users' passwords"
  end
end
