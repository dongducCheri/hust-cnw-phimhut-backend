class Api::V1::HlsController < Api::V1::BaseController
  SAFE_PATH_PART = /\A[a-zA-Z0-9_.-]+\z/

  skip_before_action :authenticate_api_user!, only: [:segment]
  before_action :authenticate_segment_user!, only: [:segment]
  before_action :set_episode

  # GET /api/v1/episodes/:id/hls/master.m3u8
  def master
    master_url = "#{request.base_url}#{request.path}"
    body = HlsManifestRewriterService.new(@episode).rewrite_master(master_url)
    render_m3u8(body)
  end

  # GET /api/v1/episodes/:id/hls/:quality/index.m3u8
  def variant
    is_vip = current_user.vip_for?(@episode.movie)
    body = HlsManifestRewriterService.new(@episode).rewrite_variant(
      params[:quality],
      is_vip: is_vip,
      segment_url_builder: ->(segment) {
        api_v1_episode_hls_segment_url(
          id: @episode.id,
          quality: params[:quality],
          segment: segment,
          token: generate_segment_token(params[:quality], segment)
        )
      }
    )
    render_m3u8(body)
  end

  # GET /api/v1/episodes/:id/hls/:quality/segments/:segment
  def segment
    quality = params[:quality].to_s
    segment_name = params[:segment].to_s
    unless valid_path_part?(quality) && valid_path_part?(segment_name)
      return render json: { error: "Invalid segment path" }, status: :bad_request
    end

    segment_key = "episodes/#{@episode.id}/hls/#{quality}/#{segment_name}"
    storage = R2StorageService.new

    if current_user.vip_for?(@episode.movie)
      return redirect_to storage.presigned_get_url(segment_key), allow_other_host: true
    end

    size = storage.object_size(segment_key)
    return render json: { error: "Segment not found" }, status: :not_found unless size

    response.headers["Content-Type"] = "video/mp2t"
    response.headers["Content-Length"] = size.to_s
    response.headers["Cache-Control"] = "no-store"
    self.status = :ok
    self.response_body = Enumerator.new do |yielder|
      ThrottledSegmentStreamer.new(storage: storage).stream(segment_key, yielder)
    end
  end

  private

  def set_episode
    @episode = Episode.find_by(id: params[:id])
    render json: { error: "Episode not found" }, status: :not_found unless @episode
  end

  def valid_path_part?(part)
    part.match?(SAFE_PATH_PART) && !part.include?("..")
  end

  def authenticate_segment_user!
    payload = segment_verifier.verified(params[:token], purpose: :hls_segment)
    if payload &&
       payload["episode_id"].to_s == params[:id].to_s &&
       payload["quality"].to_s == params[:quality].to_s &&
       payload["segment"].to_s == params[:segment].to_s
      @current_user = User.find_by(id: payload["user_id"])
    else
      authenticate_optional_user!
    end

    render json: { error: "Unauthorized" }, status: :unauthorized unless @current_user
  end

  def generate_segment_token(quality, segment_name)
    segment_verifier.generate(
      {
        "user_id" => current_user.id,
        "episode_id" => @episode.id,
        "quality" => quality.to_s,
        "segment" => segment_name.to_s
      },
      purpose: :hls_segment,
      expires_in: R2StorageService::DEFAULT_EXPIRES_IN
    )
  end

  def segment_verifier
    Rails.application.message_verifier(:hls_segment)
  end

  def render_m3u8(content)
    #trả nội dung file .m3u8 về cho trình duyệt (thay vì render json)
    response.headers["Cache-Control"] = "no-store"
    # .m3u8 chứa các link .ts có hạn 5 tiếng và gắn với quyền xem hiện tại của user. Nếu trình duyệt tự ý lưu cache lại, sau 5 tiếng mở lên sẽ dùng link cũ đã hết hạn 
    render plain: content, content_type: "application/vnd.apple.mpegurl", status: :ok
  end
end