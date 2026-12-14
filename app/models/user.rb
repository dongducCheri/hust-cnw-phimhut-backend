class User < ApplicationRecord
  has_secure_password 
  has_secure_token :api_token

  enum :role, { user: 0, admin: 1 }, default: :user
  validates :name, presence: true
  validates :email, presence: true, uniqueness: true
  validates :balance, numericality: { only_integer: true, greater_than_or_equal_to: 0 }

  has_many :watchlists, dependent: :destroy
  has_many :watchlist_movies, through: :watchlists, source: :movie
  has_many :comments, dependent: :destroy
  has_many :movie_purchases, dependent: :destroy
  has_many :subtitles, dependent: :destroy

  def vip_for?(movie)
    active_vip_purchase_for(movie).present?
  end

  def active_vip_purchase_for(movie)
    return nil unless movie

    movie_purchases
      .where(movie_id: movie.id)
      .where("expires_at > ?", Time.current)
      .order(expires_at: :desc)
      .first
  end
end
