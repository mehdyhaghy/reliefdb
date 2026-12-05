# Legacy shipment loads: the feature was retired, but some needs/availability records still
# point to a load, so the table and this association are kept.
class Load < ApplicationRecord
  has_many :conditions, dependent: :nullify
end
