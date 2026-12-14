require "test_helper"

class Api::V1::SubtitlesControllerTest < ActionDispatch::IntegrationTest
  SRT = "1\n00:00:01,000 --> 00:00:02,000\nXin chào\n".freeze

  setup do
    @user = User.create!(name: "Uploader", email: "sub_#{SecureRandom.hex(4)}@example.com", password: "password123")
    @other = User.create!(name: "Other", email: "other_#{SecureRandom.hex(4)}@example.com", password: "password123")
    @admin = User.create!(name: "Admin", email: "admin_#{SecureRandom.hex(4)}@example.com", password: "password123", role: :admin)
    @movie = Movie.create!(title: "Sub Movie", is_published: true)
    @episode = Episode.create!(movie: @movie, season_number: 1, episode_number: 1, title: "Tập 1")
  end

  def auth(user) = { "Authorization" => "Bearer #{user.api_token}" }

  def upload_file(content = SRT, name = "sub.srt")
    Rack::Test::UploadedFile.new(StringIO.new(content), "application/x-subrip", original_filename: name)
  end

  def create_subtitle(user: @user, language: "vi")
    Subtitle.create!(episode: @episode, user: user, language: language, label: "Tiếng Việt", source_file: SRT)
  end

  test "requires login to upload" do
    post "/api/v1/episodes/#{@episode.id}/subtitles", params: { file: upload_file, language: "vi" }
    assert_response :unauthorized
  end

  test "uploads an SRT file and stores it as WebVTT" do
    assert_difference -> { Subtitle.count }, 1 do
      post "/api/v1/episodes/#{@episode.id}/subtitles",
           params: { file: upload_file, language: "vi", label: "Tiếng Việt" }, headers: auth(@user)
    end
    assert_response :created

    data = response.parsed_body["data"]
    assert_equal "vi", data["language"]
    assert_equal "Uploader", data["user_name"]
    assert_equal 1, data["cue_count"]
    assert Subtitle.last.content.start_with?("WEBVTT")
  end

  test "rejects unsupported extension and invalid content" do
    post "/api/v1/episodes/#{@episode.id}/subtitles",
         params: { file: upload_file(SRT, "sub.txt"), language: "vi" }, headers: auth(@user)
    assert_response :unprocessable_entity

    post "/api/v1/episodes/#{@episode.id}/subtitles",
         params: { file: upload_file("không có timing"), language: "vi" }, headers: auth(@user)
    assert_response :unprocessable_entity
    assert_match "Không tìm thấy câu thoại", response.parsed_body["errors"].join
  end

  test "rejects a second subtitle in the same language from the same user" do
    create_subtitle
    post "/api/v1/episodes/#{@episode.id}/subtitles",
         params: { file: upload_file, language: "vi" }, headers: auth(@user)
    assert_response :unprocessable_entity
  end

  test "lists subtitles and serves WebVTT publicly" do
    sub = create_subtitle

    get "/api/v1/episodes/#{@episode.id}/subtitles"
    assert_response :success
    assert_equal [sub.id], response.parsed_body["data"].map { |s| s["id"] }

    get "/api/v1/subtitles/#{sub.id}.vtt"
    assert_response :success
    assert_equal "text/vtt", response.media_type
    assert response.body.start_with?("WEBVTT")
  end

  test "only uploader or admin can delete" do
    sub = create_subtitle

    delete "/api/v1/subtitles/#{sub.id}", headers: auth(@other)
    assert_response :forbidden

    delete "/api/v1/subtitles/#{sub.id}", headers: auth(@admin)
    assert_response :success
    assert_not Subtitle.exists?(sub.id)
  end
end
