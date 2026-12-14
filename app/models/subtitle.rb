class Subtitle < ApplicationRecord
  MAX_FILE_SIZE = 1.megabyte
  LANGUAGE_FORMAT = /\A[a-z]{2,3}(-[A-Za-z]{2,4})?\z/ # vi, en, ja, zh-Hans, pt-BR...

  belongs_to :episode
  belongs_to :user

  validates :language, presence: true, format: { with: LANGUAGE_FORMAT, message: "không hợp lệ (vd: vi, en, ja)" }
  validates :label, presence: true, length: { maximum: 50 }
  validates :content, presence: true, length: { maximum: 2.megabytes }, unless: -> { @source_error }
  validate :one_subtitle_per_language_per_user

  # Nhận nội dung file gốc (.srt/.vtt), chuẩn hoá sang WebVTT.
  # Lỗi định dạng được đưa vào errors để controller trả 422 như các validation khác.
  def source_file=(raw)
    result = SubtitleConverter.new(raw).call
    self.content = result.vtt
    self.cue_count = result.cue_count
  rescue SubtitleConverter::InvalidSubtitle => e
    @source_error = e.message
  end

  validate { errors.add(:base, @source_error) if @source_error }

  private

  # Lỗi đặt ở :base để full_messages không bị chèn tiền tố "Language ..."
  def one_subtitle_per_language_per_user
    duplicate = Subtitle.where(episode_id: episode_id, user_id: user_id, language: language).where.not(id: id).exists?
    errors.add(:base, "Bạn đã tải phụ đề ngôn ngữ này cho tập này rồi, hãy xoá bản cũ trước") if duplicate
  end
end
