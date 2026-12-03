class Api::V1::PurchasesController < Api::V1::BaseController
  # POST /api/v1/movies/:movie_id/purchase
  def create 
    movie = Movie.find_by(id: params[:movie_id], is_published: true)
    return render json: { error: "Movie not found" }, status: :not_found unless movie 

    already_bought = current_user.movie_purchases.where(movie_id: movie.id).where("expires_at > ?", Time.current).exists?

    if already_bought
      return render json: { error: "Phim này đã kích hoạt VIP Mode rồi" }, status: :unprocessable_entity
    end
    
    if current_user.balance < MoviePurchase::VIP_PRICE
      return render json: { error: "Số dư không đủ (cần 800đ)" }, status: :unprocessable_entity
    end

    now = Time.current
    purchase = nil
    ActiveRecord::Base.transaction do
      current_user.update!(balance: current_user.balance - MoviePurchase::VIP_PRICE)
      purchase = current_user.movie_purchases.create!(
        movie: movie,
        price: MoviePurchase::VIP_PRICE,
        purchased_at: now,
        expires_at: now + MoviePurchase::VIP_DURATION
      )
    end

    render json: {
      message: "Kích hoạt VIP Mode thành công",
      balance: current_user.balance,
      purchase: purchase
    }, status: :created
  end 

end
