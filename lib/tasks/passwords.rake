namespace :passwords do
  desc "Report password migration progress without exposing users or hashes"
  task migration_status: :environment do
    users = User.where(deleted: 0)
    modern = users.where.not(password_digest: [ nil, "" ]).count
    legacy = users.where(password_digest: [ nil, "" ]).where.not(salted_password: [ nil, "" ]).count
    missing = users.where(password_digest: [ nil, "" ], salted_password: [ nil, "" ]).count
    puts "Bcrypt: #{modern}; legacy awaiting login: #{legacy}; password reset required: #{missing}"
  end
end
