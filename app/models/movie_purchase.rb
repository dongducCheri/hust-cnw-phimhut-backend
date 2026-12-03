class MoviePurchase < ApplicationRecord
  VIP_PRICE = 800
  VIP_DURATION = 10.days

  belongs_to :user
  belongs_to :movie

  validates :price, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :purchased_at, :expires_at, presence: true
end