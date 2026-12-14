require "test_helper"

class SubtitleConverterTest < ActiveSupport::TestCase
  test "converts SRT to WebVTT" do
    srt = "1\r\n00:00:01,000 --> 00:00:03,500\r\nXin chào\r\n\r\n2\r\n00:00:04,000 --> 00:00:06,000\r\nDòng 1\r\nDòng 2\r\n"
    result = SubtitleConverter.new(srt).call

    assert_equal 2, result.cue_count
    assert_equal <<~VTT, result.vtt
      WEBVTT

      00:00:01.000 --> 00:00:03.500
      Xin chào

      00:00:04.000 --> 00:00:06.000
      Dòng 1
      Dòng 2
    VTT
  end

  test "keeps valid WebVTT, normalizes short timestamps and drops NOTE blocks" do
    vtt = "﻿WEBVTT - test\n\nNOTE ghi chú\nkhông phải câu thoại\n\nintro\n01:02.5 --> 01:04.000 line:90%\nHello\n"
    result = SubtitleConverter.new(vtt).call

    assert_equal 1, result.cue_count
    assert_equal "WEBVTT\n\n00:01:02.500 --> 00:01:04.000 line:90%\nHello\n", result.vtt
  end

  test "decodes UTF-16LE files saved by Notepad" do
    srt = "1\n00:00:01,000 --> 00:00:02,000\nTiếng Việt\n"
    raw = "\xFF\xFE".b + srt.encode(Encoding::UTF_16LE).b
    result = SubtitleConverter.new(raw).call

    assert_includes result.vtt, "Tiếng Việt"
  end

  test "falls back to Windows-1258 for legacy encoded files" do
    # "Việt Nam Đă" trong Windows-1258: ê (0xEA) + dấu nặng tổ hợp (0xF2), Đ = 0xD0, ă = 0xE3
    raw = "1\n00:00:01,000 --> 00:00:02,000\nVi\xEA\xF2t Nam \xD0\xE3\n".b
    result = SubtitleConverter.new(raw).call

    assert_includes result.vtt, "Việt Nam Đă"
    assert result.vtt.valid_encoding?
  end

  test "rejects files without any cue" do
    assert_raises(SubtitleConverter::InvalidSubtitle) { SubtitleConverter.new("").call }
    assert_raises(SubtitleConverter::InvalidSubtitle) { SubtitleConverter.new("chỉ là văn bản\nkhông có timing").call }
  end
end
