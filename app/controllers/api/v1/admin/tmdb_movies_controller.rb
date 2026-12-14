class Api::V1::Admin::TmdbMoviesController < Api::V1::Admin::BaseController
  # GET /api/v1/admin/tmdb_movies/:tmdb_id
  # Xem trước thông tin phim trên TMDb (chưa lưu gì vào DB).
  def show
    if ENV["TMDB_READ_ACCESS_TOKEN"].blank?
      return render json: { error: "Server chưa cấu hình TMDB_READ_ACCESS_TOKEN" }, status: :service_unavailable
    end

    data = TmdbService.new.movie_details(params[:tmdb_id])
    return render json: { error: "Không tìm thấy phim trên TMDb (id=#{params[:tmdb_id]})" }, status: :not_found unless data

    existing = Movie.find_by(tmdb_id: data["id"])
    render json: {
      tmdb_id: data["id"],
      title: data["title"].presence || data["original_title"],
      original_title: data["original_title"],
      overview: data["overview"],
      release_date: data["release_date"],
      runtime: data["runtime"],
      vote_average: data["vote_average"],
      genres: (data["genres"] || []).map { |g| g["name"] },
      poster_url: TmdbService.image_url(data["poster_path"], "w342"),
      imported_movie_id: existing&.id
    }, status: :ok
  end
end
