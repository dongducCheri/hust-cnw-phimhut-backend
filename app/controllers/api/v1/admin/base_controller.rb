require "aws-sdk-s3"

class Api::V1::Admin::BaseController < Api::V1::BaseController
  before_action :require_admin!

  rescue_from Aws::Errors::ServiceError do |e|
    Rails.logger.error "[Admin] R2 error: #{e.class}: #{e.message}"
    render json: { error: "Lỗi R2: #{e.message}" }, status: :bad_gateway
  end

  private

  def movie_json(movie)
    {
      id: movie.id,
      tmdb_id: movie.tmdb_id,
      title: movie.title,
      original_title: movie.original_title,
      release_year: movie.release_year,
      poster_url: movie.poster_url,
      overview: movie.overview,
      duration: movie.duration,
      episodes: movie.episodes.map { |episode| episode_json(episode) }
    }
  end

  def episode_json(episode)
    {
      id: episode.id,
      movie_id: episode.movie_id,
      season_number: episode.season_number,
      episode_number: episode.episode_number,
      title: episode.title,
      has_video: episode.video.attached?,
      stream_url: episode.stream_url
    }
  end

  def storage
    @storage ||= R2StorageService.new
  end
end
