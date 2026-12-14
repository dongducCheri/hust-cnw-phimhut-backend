# Chuẩn hoá file phụ đề người dùng upload (.srt hoặc .vtt) về WebVTT.
#   result = SubtitleConverter.new(raw_bytes).call
#   result.vtt        # => "WEBVTT\n\n00:00:01.000 --> ..."
#   result.cue_count  # => số câu thoại
# Raise SubtitleConverter::InvalidSubtitle nếu file không đọc được.
class SubtitleConverter
  class InvalidSubtitle < StandardError; end

  Result = Struct.new(:vtt, :cue_count, keyword_init: true)

  # 00:01:02,345 --> 00:01:04,000   (SRT)   |   01:02.345 --> 01:04.000   (VTT, giờ có thể bỏ)
  TIMESTAMP = /(?:\d{1,2}:)?\d{1,2}:\d{2}[.,]\d{1,3}/
  TIMING_LINE = /\A\s*(#{TIMESTAMP})\s*-->\s*(#{TIMESTAMP})(.*)\z/

  def initialize(raw)
    @raw = raw.to_s
  end

  def call
    text = normalize_encoding(@raw)
    text = text.delete_prefix("﻿").gsub(/\r\n?/, "\n")
    raise InvalidSubtitle, "File phụ đề rỗng" if text.strip.empty?

    vtt_input = text.lstrip.start_with?("WEBVTT")
    blocks = text.strip.split(/\n{2,}/)
    blocks.shift if vtt_input # bỏ header "WEBVTT ..."

    cues = blocks.filter_map { |block| parse_block(block, vtt_input) }
    raise InvalidSubtitle, "Không tìm thấy câu thoại nào (file không đúng định dạng SRT/VTT)" if cues.empty?

    Result.new(vtt: "WEBVTT\n\n" + cues.join("\n\n") + "\n", cue_count: cues.size)
  end

  private

  # Phụ đề Việt hay gặp: UTF-8 (có/không BOM), UTF-16 (Notepad "Unicode"), hoặc Windows-1258/1252.
  def normalize_encoding(raw)
    bytes = raw.dup.force_encoding(Encoding::BINARY)
    if bytes.start_with?("\xFF\xFE".b)
      return bytes.byteslice(2..).force_encoding(Encoding::UTF_16LE).encode(Encoding::UTF_8)
    elsif bytes.start_with?("\xFE\xFF".b)
      return bytes.byteslice(2..).force_encoding(Encoding::UTF_16BE).encode(Encoding::UTF_8)
    end

    utf8 = bytes.dup.force_encoding(Encoding::UTF_8)
    return utf8 if utf8.valid_encoding?

    decode_windows_1258(bytes)
  rescue EncodingError
    raise InvalidSubtitle, "Không đọc được bảng mã của file phụ đề"
  end

  # Ruby không có converter cho Windows-1258 (bảng mã tiếng Việt cũ). Bảng này chỉ khác
  # Windows-1252 ở vài vị trí: giải mã như 1252 rồi đổi các ký tự đó, cuối cùng ghép dấu (NFC).
  CP1252_TO_CP1258 = {
    "Ã" => "Ă", "Ì" => "̀", "Ð" => "Đ", "Ò" => "̉", "Õ" => "Ơ", "Ý" => "Ư", "Þ" => "̃",
    "ã" => "ă", "ì" => "́", "ð" => "đ", "ò" => "̣", "õ" => "ơ", "ý" => "ư", "þ" => "₫"
  }.freeze

  def decode_windows_1258(bytes)
    text = bytes.encode(Encoding::UTF_8, Encoding::Windows_1252, invalid: :replace, undef: :replace, replace: "?")
    text.gsub(Regexp.union(CP1252_TO_CP1258.keys), CP1252_TO_CP1258).unicode_normalize(:nfc)
  end

  def parse_block(block, vtt_input)
    lines = block.split("\n")
    timing_index = lines.index { |l| l.match?(TIMING_LINE) }
    return nil unless timing_index

    # Bỏ các block metadata của VTT (NOTE, STYLE, REGION) – chúng không có dòng timing ở đầu
    return nil if vtt_input && lines.first.to_s.start_with?("NOTE", "STYLE", "REGION") && timing_index.positive?

    m = lines[timing_index].match(TIMING_LINE)
    start_ts = format_timestamp(m[1])
    end_ts = format_timestamp(m[2])
    settings = vtt_input ? m[3].to_s.rstrip : ""

    text_lines = lines[(timing_index + 1)..].map(&:rstrip).reject(&:empty?)
    return nil if text_lines.empty?

    "#{start_ts} --> #{end_ts}#{settings}\n#{text_lines.join("\n")}"
  end

  # "1:02:03,4" -> "01:02:03.400" ; "02:03.450" -> "00:02:03.450"
  def format_timestamp(ts)
    clock, millis = ts.split(/[.,]/)
    parts = clock.split(":").map(&:to_i)
    parts.unshift(0) while parts.size < 3
    h, m, s = parts
    format("%02d:%02d:%02d.%03d", h, m, s, millis.ljust(3, "0").to_i)
  end
end
