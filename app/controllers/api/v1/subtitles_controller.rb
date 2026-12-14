class Api::V1::SubtitlesController < Api::V1::BaseController
  skip_before_action :authenticate_api_user!, only: [:index, :show]
  before_action :set_episode, only: [:index, :create]
  before_action :set_subtitle, only: [:show, :destroy]

  # Chống spam upload: tối đa 10 lần / 10 phút cho mỗi user
  rate_limit to: 10, within: 10.minutes, only: :create,
             by: -> { current_user&.id || request.remote_ip },
             with: -> { render json: { error: "Bạn tải phụ đề quá nhanh, thử lại sau ít phút" }, status: :too_many_requests }

  # GET /api/v1/episodes/:episode_id/subtitles
  def index
    subtitles = @episode.subtitles.includes(:user).order(:language, :created_at)
    render json: { data: SubtitleSerializer.new(subtitles).serializable_hash }, status: :ok
  end

  # GET /api/v1/subtitles/:id.vtt  -> nội dung WebVTT
  def show
    response.headers["Cache-Control"] = "public, max-age=300"
    render plain: @subtitle.content, content_type: "text/vtt; charset=utf-8", status: :ok
  end

  # POST /api/v1/episodes/:episode_id/subtitles  (multipart: file, language, label)
  def create
    file = params[:file]
    unless file.respond_to?(:read)
      return render json: { error: "Vui lòng chọn file phụ đề (.srt hoặc .vtt)" }, status: :unprocessable_entity
    end
    unless File.extname(file.original_filename.to_s).downcase.in?(%w[.srt .vtt])
      return render json: { error: "Chỉ chấp nhận file .srt hoặc .vtt" }, status: :unprocessable_entity
    end
    if file.size > Subtitle::MAX_FILE_SIZE
      return render json: { error: "File phụ đề tối đa 1 MB" }, status: :payload_too_large
    end

    subtitle = @episode.subtitles.new(
      user: current_user,
      language: params[:language].to_s.strip,
      label: params[:label].to_s.strip.presence || params[:language].to_s.strip,
      source_file: file.read
    )

    if subtitle.save
      render json: {
        message: "Tải phụ đề thành công",
        data: SubtitleSerializer.new(subtitle).serializable_hash
      }, status: :created
    else
      render json: { errors: subtitle.errors.full_messages }, status: :unprocessable_entity
    end
  end

  # DELETE /api/v1/subtitles/:id
  def destroy
    unless @subtitle.user_id == current_user.id || current_user.admin?
      return render json: { error: "Bạn không có quyền xoá phụ đề này" }, status: :forbidden
    end

    @subtitle.destroy!
    render json: { message: "Đã xoá phụ đề" }, status: :ok
  end

  private

  def set_episode
    @episode = Episode.joins(:movie).where(movies: { is_published: true }).find_by(id: params[:episode_id])
    render json: { error: "Episode not found" }, status: :not_found unless @episode
  end

  def set_subtitle
    @subtitle = Subtitle.find_by(id: params[:id])
    render json: { error: "Subtitle not found" }, status: :not_found unless @subtitle
  end
end
