class UserSerializer < BaseSerializer
  attributes :id, :email, :name, :role, :balance, :is_locked
  attribute :active_vip_movies do |user|
    purchases = user.movie_purchases.where("expires_at > ?", Time.current).order(purchased_at: :desc).includes(:movie)
    purchases.map do |p|
      {
        movie_id: p.movie_id,
        title: p.movie.title,
        purchased_at: p.purchased_at.in_time_zone("Asia/Ho_Chi_Minh").strftime("%H:%M %d/%m/%Y"),
        expires_at: p.expires_at
      }
    end
  end
end