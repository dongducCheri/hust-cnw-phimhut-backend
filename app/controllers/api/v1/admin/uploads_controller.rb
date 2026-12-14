# Upload .mp4 lên Cloudflare R2 theo kiểu multipart, chia nhỏ từng part (qua server Rails).
# Trình duyệt: create -> part (lặp) -> complete. File gốc nằm ở key mà HlsVideoService
# mặc định đọc: episodes/:id/raw/source.mp4
class Api::V1::Admin::UploadsController < Api::V1::Admin::BaseController
  PART_SIZE     = 16 * 1024 * 1024  # 16 MiB (R2: part >= 5 MiB, các part bằng nhau trừ part cuối)
  MAX_PARTS     = 10_000
  MAX_FILE_SIZE = PART_SIZE * MAX_PARTS

  before_action :set_episode

  # POST /api/v1/admin/episodes/:episode_id/upload  { filename, size }
  def create
    size = params[:size].to_i
    filename = params[:filename].to_s
    unless filename.downcase.end_with?(".mp4")
      return render json: { error: "Chỉ chấp nhận file .mp4" }, status: :unprocessable_entity
    end
    if size <= 0 || size > MAX_FILE_SIZE
      return render json: { error: "Kích thước file không hợp lệ" }, status: :unprocessable_entity
    end

    key = raw_key
    upload_id = storage.create_multipart_upload(key, content_type: "video/mp4")
    render json: {
      upload_id: upload_id,
      key: key,
      part_size: PART_SIZE,
      total_parts: (size.to_f / PART_SIZE).ceil
    }, status: :created
  end

  # PUT /api/v1/admin/episodes/:episode_id/upload/part?upload_id=...&part_number=N
  # Body: dữ liệu thô (application/octet-stream) của part.
  def part
    part_number = params[:part_number].to_i
    upload_id = params[:upload_id].to_s
    if upload_id.blank? || part_number < 1 || part_number > MAX_PARTS
      return render json: { error: "upload_id hoặc part_number không hợp lệ" }, status: :unprocessable_entity
    end

    body = request.body.read
    if body.blank?
      return render json: { error: "Part rỗng" }, status: :unprocessable_entity
    end
    if body.bytesize > PART_SIZE
      return render json: { error: "Part vượt quá #{PART_SIZE} bytes" }, status: :payload_too_large
    end

    etag = storage.upload_part(raw_key, upload_id, part_number, body)
    render json: { part_number: part_number, etag: etag }, status: :ok
  end

  # POST /api/v1/admin/episodes/:episode_id/upload/complete
  # { upload_id, parts: [{ part_number, etag }], transcode: true|false }
  def complete
    upload_id = params[:upload_id].to_s
    parts = Array(params[:parts]).map do |p|
      { part_number: p[:part_number].to_i, etag: p[:etag].to_s }
    end.sort_by { |p| p[:part_number] }

    if upload_id.blank? || parts.empty? || parts.any? { |p| p[:part_number] < 1 || p[:etag].blank? }
      return render json: { error: "Thiếu upload_id hoặc danh sách parts" }, status: :unprocessable_entity
    end

    storage.complete_multipart_upload(raw_key, upload_id, parts)
    size = storage.object_size(raw_key)

    result = { key: raw_key, size: size, transcode_enqueued: false }
    if ActiveModel::Type::Boolean.new.cast(params[:transcode])
      begin
        TranscodeVideoJob.perform_later(@episode.id, raw_key)
        result[:transcode_enqueued] = true
      rescue StandardError => e
        Rails.logger.error "[Admin] Không đẩy được TranscodeVideoJob: #{e.class}: #{e.message}"
        result[:transcode_error] = "Upload xong nhưng không đẩy được job chuyển HLS (Redis/Sidekiq?): #{e.message}"
      end
    end

    render json: result, status: :ok
  end

  # DELETE /api/v1/admin/episodes/:episode_id/upload?upload_id=...
  def destroy
    upload_id = params[:upload_id].to_s
    return render json: { error: "Thiếu upload_id" }, status: :unprocessable_entity if upload_id.blank?

    storage.abort_multipart_upload(raw_key, upload_id)
    render json: { message: "Đã huỷ upload" }, status: :ok
  end

  private

  def set_episode
    @episode = Episode.find_by(id: params[:episode_id])
    render json: { error: "Episode not found" }, status: :not_found unless @episode
  end

  def raw_key
    @episode.raw_key
  end
end
