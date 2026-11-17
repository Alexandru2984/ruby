class Session < ApplicationRecord
  LIFETIME = 30.days

  belongs_to :user
  def verified_for_two_factor?
    !user.otp_enabled? || (mfa_verified_at && mfa_verified_at >= user.otp_enabled_at)
  end

  scope :active, -> { where(created_at: LIFETIME.ago..) }
end
