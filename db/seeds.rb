# This file should ensure the existence of records required to run the application
# They are created with priority over existing records (using find_or_create_by)

# db:prepare seeds a fresh database; never create sample accounts with default passwords in production.
if Rails.env.production? && (ENV["SEED_ADMIN_PASSWORD"].blank? || ENV["SEED_USER_PASSWORD"].blank?)
  puts "Skipping sample data in production (set SEED_ADMIN_PASSWORD and SEED_USER_PASSWORD to seed)."
  return
end

puts "Creating sample disaster relief data..."

# Create admin user
admin = User.find_or_create_by(login: 'admin') do |u|
  u.firstname = 'System'
  u.lastname = 'Administrator'
  u.email = 'admin@relief.example.com'
  u.verified = 1
  u.priv_admin = true
  u.priv_write = true
  u.priv_read = true
  u.priv_read_sensitive = true
  u.priv_new_shelters = true
  u.change_password(ENV.fetch('SEED_ADMIN_PASSWORD', 'ReliefAdmin123!'))
end

# Create test user
test_user = User.find_or_create_by(login: 'testuser') do |u|
  u.firstname = 'Test'
  u.lastname = 'User'
  u.email = 'test@relief.example.com'
  u.verified = 1
  u.priv_write = true
  u.priv_read = true
  u.priv_new_shelters = true
  u.change_password(ENV.fetch('SEED_USER_PASSWORD', 'ReliefUser123!'))
end

puts "Created users: #{admin.login}, #{test_user.login}"

# Create categories to match original navigation
volunteers_category = Category.find_or_create_by(id: 14, name: 'Volunteers') do |c|
  c.notes = 'Volunteer opportunities and requests'
  c.updated_by_user = admin
end

services_category = Category.find_or_create_by(id: 15, name: 'Services') do |c|
  c.notes = 'Services available to disaster survivors'
  c.updated_by_user = admin
end

housing_category = Category.find_or_create_by(id: 16, name: 'Housing') do |c|
  c.notes = 'Housing and shelter resources'
  c.updated_by_user = admin
end

meals_category = Category.find_or_create_by(id: 18, name: 'Meals') do |c|
  c.notes = 'Prepared meals and food services'
  c.updated_by_user = admin
end

# Keep existing categories for backward compatibility
food_category = Category.find_or_create_by(name: 'Food') do |c|
  c.notes = 'Food and beverage items'
  c.updated_by_user = admin
end

medical_category = Category.find_or_create_by(name: 'Medical') do |c|
  c.notes = 'Medical supplies and equipment'
  c.updated_by_user = admin
end

clothing_category = Category.find_or_create_by(name: 'Clothing') do |c|
  c.notes = 'Clothing and personal items'
  c.updated_by_user = admin
end

shelter_category = Category.find_or_create_by(name: 'Shelter Supplies') do |c|
  c.notes = 'Temporary housing and shelter materials'
  c.updated_by_user = admin
end

puts "Created navigation categories: #{[ volunteers_category, services_category, housing_category, meals_category ].map(&:name).join(', ')}"
puts "Created item categories: #{[ food_category, medical_category, clothing_category, shelter_category ].map(&:name).join(', ')}"

# Create items
items_data = [
  # Meals category items
  { name: 'Hot Meals', category: meals_category, notes: 'Prepared hot meals for disaster survivors' },
  { name: 'Soup Kitchen Services', category: meals_category, notes: 'Community meal services' },
  { name: 'Food Distribution', category: meals_category, notes: 'Food pantry and distribution services' },

  # Services category items
  { name: 'Case Management', category: services_category, notes: 'Individual assistance and case management' },
  { name: 'Mental Health Services', category: services_category, notes: 'Counseling and mental health support' },
  { name: 'Financial Assistance', category: services_category, notes: 'Emergency financial aid' },
  { name: 'Legal Services', category: services_category, notes: 'Legal aid and advocacy' },
  { name: 'Child Care', category: services_category, notes: 'Emergency childcare services' },
  { name: 'Transportation', category: services_category, notes: 'Emergency transportation services' },
  { name: 'Medical Services', category: services_category, notes: 'Emergency medical care' },

  # Housing category items
  { name: 'Emergency Shelter', category: housing_category, notes: 'Temporary emergency housing' },
  { name: 'Transitional Housing', category: housing_category, notes: 'Longer-term temporary housing' },
  { name: 'Hotel Vouchers', category: housing_category, notes: 'Temporary hotel accommodations' },
  { name: 'Home Repair', category: housing_category, notes: 'Emergency home repair services' },
  { name: 'Rental Assistance', category: housing_category, notes: 'Emergency rental payment assistance' },

  # Volunteers category items
  { name: 'General Volunteers', category: volunteers_category, notes: 'General volunteer opportunities' },
  { name: 'Skilled Volunteers', category: volunteers_category, notes: 'Volunteers with specific skills (medical, construction, etc.)' },
  { name: 'Volunteer Coordination', category: volunteers_category, notes: 'Volunteer management and coordination' },
  { name: 'Volunteer Training', category: volunteers_category, notes: 'Training for disaster response volunteers' },

  # Food items (keeping existing)
  { name: 'Bottled Water', category: food_category, notes: 'Emergency drinking water' },
  { name: 'MREs (Meals Ready-to-Eat)', category: food_category, notes: 'Military-style emergency meals' },
  { name: 'Canned Food', category: food_category, notes: 'Non-perishable canned goods' },
  { name: 'Baby Formula', category: food_category, notes: 'Infant nutrition' },
  { name: 'Pet Food', category: food_category, notes: 'Food for displaced animals' },

  # Medical items
  { name: 'First Aid Kits', category: medical_category, notes: 'Basic medical supplies' },
  { name: 'Prescription Medications', category: medical_category, notes: 'Critical medications' },
  { name: 'Bandages', category: medical_category, notes: 'Wound care supplies' },
  { name: 'Disinfectant', category: medical_category, notes: 'Sanitizing supplies' },

  # Clothing items
  { name: 'Adult Clothing', category: clothing_category, notes: 'General adult clothing' },
  { name: 'Children\'s Clothing', category: clothing_category, notes: 'Clothing for minors' },
  { name: 'Blankets', category: clothing_category, notes: 'Bedding and warmth' },
  { name: 'Personal Hygiene Items', category: clothing_category, notes: 'Toiletries and hygiene' },

  # Shelter supplies
  { name: 'Tents', category: shelter_category, notes: 'Temporary shelter structures' },
  { name: 'Tarps', category: shelter_category, notes: 'Waterproof covering' },
  { name: 'Sleeping Bags', category: shelter_category, notes: 'Portable bedding' },
  { name: 'Portable Generators', category: shelter_category, notes: 'Emergency power' }
]

created_items = []
items_data.each do |item_data|
  item = Item.find_or_create_by(name: item_data[:name]) do |i|
    i.notes = item_data[:notes]
    i.updated_by_user = admin
    i.qty_per_pallet = rand(50..500)
  end

  # Associate with category
  item_data[:category].items << item unless item_data[:category].items.include?(item)
  created_items << item
end

puts "Created #{created_items.length} items"

# Create shelters
shelters_data = [
  {
    name: 'Hurricane Relief Center',
    state: 'LA',
    parish: 'Orleans',
    town: 'New Orleans',
    organization: 'Red Cross',
    facility_type: 1, # Shelter
    status: 1, # Open
    address: '123 Relief Blvd\nNew Orleans, LA 70112',
    main_phone: '(504) 555-0100',
    mgt_contact: 'John Manager',
    mgt_phone: '(504) 555-0101',
    capacity: 200,
    current_population: 150
  },
  {
    name: 'Community Assistance Warehouse',
    state: 'TX',
    parish: 'Harris',
    town: 'Houston',
    organization: 'Salvation Army',
    facility_type: 3, # Warehouse
    status: 1, # Open
    address: '456 Warehouse St\nHouston, TX 77001',
    main_phone: '(713) 555-0200',
    supply_contact: 'Mary Supply',
    supply_phone: '(713) 555-0201',
    capacity: 0,
    current_population: 0
  },
  {
    name: 'Emergency Walk-in Resource Center',
    state: 'FL',
    parish: 'Miami-Dade',
    town: 'Miami',
    organization: 'Local Government',
    facility_type: 2, # Walk-in Resource
    status: 1, # Open
    address: '789 Help Ave\nMiami, FL 33101',
    main_phone: '(305) 555-0300',
    capacity: 50,
    current_population: 25
  },
  {
    name: 'Animal Shelter - Emergency',
    state: 'CA',
    parish: 'Los Angeles',
    town: 'Los Angeles',
    organization: 'ASPCA',
    facility_type: 7, # Animal Shelter
    status: 1, # Open
    address: '321 Pet Care Ln\nLos Angeles, CA 90001',
    main_phone: '(323) 555-0400',
    capacity: 100,
    current_population: 75
  }
]

created_shelters = []
shelters_data.each do |shelter_data|
  shelter = Shelter.create!(shelter_data.merge(
    country: "US",
    updated_by_user: admin,
    dc: false,
    zip: shelter_data[:address].match(/\d{5}/)[0].to_i
  ))

  # Associate users with shelters
  shelter.users << admin
  shelter.users << test_user if rand > 0.5

  created_shelters << shelter
end

puts "Created #{created_shelters.length} shelters"

# Create sample conditions (needs and surpluses)
conditions_data = []

created_shelters.each do |shelter|
  # Create some needs
  sample_items = created_items.sample(rand(3..6))
  sample_items.each do |item|
    conditions_data << {
      type: 'Need',
      shelter: shelter,
      item: item,
      qty_needed: rand(10..100),
      urgency: rand(1..4),
      notes: "Urgent need for #{item.name.downcase} at #{shelter.name}",
      updated_by_user: [ admin, test_user ].sample
    }
  end

  # Create some surpluses (fewer than needs)
  if rand > 0.6
    surplus_items = created_items.sample(rand(1..3))
    surplus_items.each do |item|
      conditions_data << {
        type: 'Surplus',
        shelter: shelter,
        item: item,
        surplus_individual: rand(20..200),
        surplus_crates: rand(1..10),
        qty_per_crate: rand(10..50),
        notes: "Available surplus of #{item.name.downcase} at #{shelter.name}",
        updated_by_user: [ admin, test_user ].sample
      }
    end
  end
end

created_conditions = []
conditions_data.each do |condition_data|
  condition = Condition.create!(condition_data)
  created_conditions << condition
end

puts "Created #{created_conditions.length} conditions (needs and surpluses)"

# Create sample resources
resources_data = [
  { kind: 'Transportation', name: 'Large Truck Fleet' },
  { kind: 'Transportation', name: 'Helicopter Service' },
  { kind: 'Communications', name: '24/7 Call Center' },
  { kind: 'Communications', name: 'Ham Radio Network' },
  { kind: 'Medical', name: 'Mobile Medical Unit' },
  { kind: 'Medical', name: 'Emergency Pharmacy' },
  { kind: 'Volunteers', name: 'Trained Disaster Response Team' },
  { kind: 'Equipment', name: 'Heavy Machinery' }
]

created_resources = []
resources_data.each do |resource_data|
  resource = Resource.find_or_create_by(
    kind: resource_data[:kind],
    name: resource_data[:name]
  ) do |r|
    r.updated_by_user = admin
    r.notes = "Available for disaster relief operations"
  end
  created_resources << resource
end

# Associate some resources with shelters
created_shelters.each do |shelter|
  shelter.resources << created_resources.sample(rand(1..4))
end

puts "Created #{created_resources.length} resources"

puts "\nSample data creation complete!"
puts "\nLogin credentials:"
puts "Admin user: admin, test user: testuser"
puts "Passwords: SEED_ADMIN_PASSWORD and SEED_USER_PASSWORD, or the defaults at the top of db/seeds.rb"
puts "\nDatabase contains:"
puts "- #{User.count} users"
puts "- #{Category.count} categories"
puts "- #{Item.count} items"
puts "- #{Shelter.count} shelters"
puts "- #{Condition.count} conditions"
puts "- #{Resource.count} resources"
