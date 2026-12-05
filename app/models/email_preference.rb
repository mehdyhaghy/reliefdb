# A user's choice for one email type. Without a row the type's default applies. Account mail
# (sign-up, password reset, deletion notice) is not listed here: it is always sent.
class EmailPreference < ApplicationRecord
  # default: whether users get this type until they change it. A type added later that users
  # must ask for (such as match alerts) uses default: false.
  KINDS = { "announcements" => { default: true } }.freeze

  belongs_to :user

  validates :kind, inclusion: { in: KINDS.keys }, uniqueness: { scope: :user_id }

  def self.default_for(kind) = KINDS.fetch(kind.to_s)[:default]
end
