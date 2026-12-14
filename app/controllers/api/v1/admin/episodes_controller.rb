class Api::V1::Admin::EpisodesController < Api::V1::Admin::BaseController
  # GET /api/v1/admin/episodes/:id  -> trạng thái video của tập (dùng để kiểm tra sau khi transcode)
  def show
    episode = Episode.find_by(id: params[:id])
    return render json: { error: "Episode not found" }, status: :not_found unless episode

    raw_key = episode.raw_key
    render json: episode_json(episode).merge(
      raw_uploaded: !storage.object_size(raw_key).nil?,
      raw_key: raw_key
    ), status: :ok
  end
end
