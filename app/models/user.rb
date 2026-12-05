require "digest"

class User < ApplicationRecord
  has_and_belongs_to_many :shelters, -> { order("upper(name)") }
  has_many :searches, -> { order("save_name") }
  has_many :favorites, dependent: :delete_all

  # Legacy rows are allowed to have no digest until their first successful login.
  has_secure_password validations: false, reset_token: { expires_in: 30.minutes }
  generates_token_for :email_verification, expires_in: 24.hours do
    [ email, verified ]
  end

  generates_token_for :account_restore, expires_in: 7.days do
    [ deleted, delete_after ]
  end

  # The link in every non-account email: opens the user's email preferences without signing in.
  # It never expires, so an old email can still unsubscribe.
  generates_token_for :email_preferences

  has_many :email_preferences, dependent: :delete_all

  # Users who get emails of this type: active accounts that haven't turned it or all email off.
  scope :receiving_email, ->(kind) {
    kind = kind.to_s
    chosen = EmailPreference.where("email_preferences.user_id = users.id").where(kind: kind)
    base = where(verified: 1, deleted: 0, emails_off_at: nil)
    if EmailPreference.default_for(kind)
      base.where.not(chosen.where(subscribed: false).arel.exists)
    else
      base.where(chosen.where(subscribed: true).arel.exists)
    end
  }

  def wants_email?(kind) = emails_off_at.nil? && email_choice(kind)

  # This type's own setting, apart from "turn off all email".
  def email_choice(kind)
    choice = email_preferences.find { |preference| preference.kind == kind.to_s }
    choice ? choice.subscribed : EmailPreference.default_for(kind)
  end

  # kinds: { "announcements" => true/false }; all_off: turn off every email except account mail.
  def update_email_preferences(kinds: {}, all_off: nil)
    transaction do
      kinds.each do |kind, on|
        next unless EmailPreference::KINDS.key?(kind.to_s)
        email_preferences.find_or_initialize_by(kind: kind.to_s).update!(subscribed: ActiveModel::Type::Boolean.new.cast(on))
      end
      unless all_off.nil?
        off = ActiveModel::Type::Boolean.new.cast(all_off)
        update_columns(emails_off_at: off ? (emails_off_at || Time.current) : nil)
      end
    end
    email_preferences.reset
  end

  # Accounts an admin creates without an email get a unique address on a reserved domain.
  PLACEHOLDER_EMAIL_DOMAIN = "users.invalid".freeze
  PASSWORD_ALPHABET = "abcdefghjkmnpqrstuvwxyz23456789".chars.freeze

  def self.placeholder_email(login)
    "#{login.to_s.strip.downcase}@#{PLACEHOLDER_EMAIL_DOMAIN}"
  end

  def placeholder_email?
    email.to_s.downcase.end_with?("@#{PLACEHOLDER_EMAIL_DOMAIN}")
  end

  # 16 random characters without look-alikes (0/o, 1/l/i), in groups of four: about 79 bits.
  def self.generate_password
    Array.new(4) { Array.new(4) { PASSWORD_ALPHABET.sample(random: SecureRandom) }.join }.join("-")
  end

  def credential_version
    Digest::SHA256.hexdigest(password_digest.to_s)
  end

  validates :login, presence: true, length: { within: 3..40 }, uniqueness: true,
    format: { with: /\A[a-zA-Z0-9_]+\z/ }, on: :create
  validates :firstname, :lastname, :email, presence: true
  validates :country, inclusion: { in: ->(_) { [ Country::WORLDWIDE, *Country::NAMES.keys ] } }, allow_blank: true
  normalizes :country, with: ->(value) { value.to_s.strip.upcase.presence }
  validates :email, uniqueness: true, on: :create
  validates :password, presence: true, if: -> { new_record? || @changing_password || password_digest_changed? }
  validates :password, confirmation: true, length: { minimum: 12 }, if: -> { password.present? }
  validate do
    errors.add(:password, :too_many_bytes) if password.to_s.bytesize > 72
  end
  before_save :clear_legacy_credentials, if: :password_digest_changed?
  after_save { @changing_password = false }

  def initials
    self.class.abbrev_name(firstname, lastname)
  end

  def self.abbrev_name(firstname, lastname)
    firstname.to_s[0..0] + lastname.to_s[0..2]
  end

  def login=(value)
    super(value&.strip&.downcase)
  end

  def change_password(password, confirmation = nil)
    @changing_password = true
    self.password = password
    self.password_confirmation = confirmation || password
  end

  def self.unverified?(login)
    find_by(login: login.to_s.strip.downcase, verified: 0, deleted: 0)
  end

  def self.authenticate(login, password)
    return nil unless password.is_a?(String) && password.present? && password.bytesize <= 72

    user = find_by(login: login.to_s.strip.downcase, verified: 1, deleted: 0)
    return nil unless user
    return user.authenticate(password) || nil if user.password_digest.present?

    # Lock and recheck so a concurrent password reset cannot be overwritten.
    user.with_lock do
      return user.authenticate(password) || nil if user.password_digest.present?
      return nil unless user.verified == 1 && user.deleted == 0 && user.legacy_password_matches?(password)

      user.password = password.strip
      # Preserve existing accounts even if old profile fields or passwords no
      # longer satisfy signup rules. No legacy hash remains after conversion.
      user.save!(validate: false)
    end
    user
  rescue BCrypt::Errors::InvalidHash
    nil
  end

  def legacy_password_matches?(password)
    return false if salt.blank? || salted_password.blank?

    candidate = case salted_password.length
    when 40
      pepper = ENV.fetch("LEGACY_SHA1_PEPPER", "change-me")
      hash = ->(value) { Digest::SHA1.hexdigest("#{pepper}--#{value}--") }
      hash.call(salt + hash.call(password.strip))
    when 64
      self.class.salted_password(salt, self.class.hashed(password.strip))
    else
      return false
    end
    ActiveSupport::SecurityUtils.secure_compare(salted_password, candidate)
  end

  # Read-only compatibility with the immediately preceding SHA256 version.
  def self.hashed(value)
    secret = ENV["LEGACY_SECRET_KEY_BASE"].presence || Rails.application.secret_key_base
    Digest::SHA256.hexdigest("#{value}--#{secret[0..15]}")
  end

  def self.salted_password(salt, hashed_password)
    hashed(salt + hashed_password)
  end

  private

  def clear_legacy_credentials
    self.salt = nil
    self.salted_password = nil
    self.security_token = nil
    self.token_expiry = nil
  end
end
