require "test_helper"

class Api::V1::HlsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = User.create!(
      name: "Test User",
      email: "hls_test_#{SecureRandom.hex(4)}@example.com",
      password: "password123",
      balance: 5000
    )
    @movie = Movie.create!(title: "Test Movie", is_published: true)
    @episode = Episode.create!(
      movie: @movie,
      season_number: 1,
      episode_number: 1,
      title: "Episode 1"
    )
    @auth_headers = { "Authorization" => "Bearer #{@user.api_token}" }
  end

  test "variant returns throttled proxy URLs when user has not purchased VIP" do
    fake_storage = Object.new
    fake_storage.define_singleton_method(:get_object_body) do |_key|
      "#EXTM3U\n#EXTINF:4.0,\nsegment_0000.ts\n"
    end

    R2StorageService.stub(:new, fake_storage) do
      get "/api/v1/episodes/#{@episode.id}/hls/720p/index.m3u8", headers: @auth_headers
    end

    assert_response :success
    assert_includes response.body, "/api/v1/episodes/#{@episode.id}/hls/720p/segments/segment_0000.ts?token="
  end

  test "variant returns direct R2 presigned URLs when user has active VIP" do
    MoviePurchase.create!(
      user: @user,
      movie: @movie,
      price: MoviePurchase::VIP_PRICE,
      purchased_at: Time.current,
      expires_at: 10.days.from_now
    )

    fake_storage = Object.new
    fake_storage.define_singleton_method(:get_object_body) do |_key|
      "#EXTM3U\n#EXTINF:4.0,\nsegment_0000.ts\n"
    end
    fake_storage.define_singleton_method(:presigned_get_url) do |key|
      "https://r2.example.com/#{key}?signed=1"
    end

    R2StorageService.stub(:new, fake_storage) do
      get "/api/v1/episodes/#{@episode.id}/hls/720p/index.m3u8", headers: @auth_headers
    end

    assert_response :success
    assert_includes response.body, "https://r2.example.com/episodes/#{@episode.id}/hls/720p/segment_0000.ts?signed=1"
  end

  test "segment rejects unauthenticated requests" do
    get "/api/v1/episodes/#{@episode.id}/hls/720p/segments/segment_0000.ts"
    assert_response :unauthorized
  end
end
