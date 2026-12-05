# Read-only report: how many user accounts there are and how many are in use.
#   bin/rails runner script/report_user_counts.rb
# From a dev machine:
#   ssh -i "$SSH_KEY" "$HOST" "cd /opt/reliefdb && docker compose --env-file .env.production -f deploy/docker-compose.prod.yml exec -T web bin/rails runner -" < script/report_user_counts.rb
now = Time.current
usable = User.where(verified: 1, deleted: 0)

puts "Now #{now.utc.iso8601}"
puts "All accounts:           #{User.count}"
puts "Deleted:                #{User.where.not(deleted: 0).count}"
puts "Not verified:           #{User.where(verified: 0, deleted: 0).count}"
puts "Can sign in:            #{usable.count}"
puts "  admins:               #{usable.where(priv_admin: true).count}"
puts "  can edit:             #{usable.where(priv_write: true).count}"
[ 1, 7, 30, 90, 365 ].each do |days|
  puts "Signed in, last #{days.to_s.rjust(3)} days: #{usable.where(logged_in_at: (now - days.days)..).count}"
end
puts "Never signed in:        #{usable.where(logged_in_at: nil).count}"
puts "New accounts, last 30 days: #{User.where(created_at: (now - 30.days)..).count}"
