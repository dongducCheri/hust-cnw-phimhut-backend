class Api::V1::Admin::MoviesController < Api::V1::Admin::BaseController
  # GET /api/v1/admin/movies  -> 20 phim mới nhất (kể cả chưa publish)
  def index
    movies = Movie.includes(episodes: { video_attachment: :blob }).order(created_at: :desc).limit(20)
    render json: { data: movies.map { |m| movie_json(m) } }, status: :ok
  end

  # GET /api/v1/admin/movies/:id
  def show
    movie = Movie.includes(episodes: { video_attachment: :blob }).find_by(id: params[:id])
    return render json: { error: "Movie not found" }, status: :not_found unless movie

    render json: movie_json(movie), status: :ok
  end

  # POST /api/v1/admin/movies/import  { tmdb_id: 603 }
  def import
    tmdb_id = Integer(params[:tmdb_id].to_s, 10, exception: false)
    return render json: { error: "tmdb_id không hợp lệ" }, status: :unprocessable_entity unless tmdb_id&.positive?

    result = MovieImporterService.new.import_by_tmdb_id(tmdb_id)
    unless result[:success]
      return render json: { error: result[:message] }, status: :not_found
    end

    movie = Movie.includes(episodes: { video_attachment: :blob }).find(result[:movie].id)
    render json: movie_json(movie), status: :ok
  rescue ActiveRecord::RecordInvalid => e
    render json: { error: e.message }, status: :unprocessable_entity
  end
end
