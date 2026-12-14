require "test_helper"

class Api::V1::Admin::UsersControllerTest < ActionDispatch::IntegrationTest
  setup do
    @admin = User.create!(
      name: "Admin",
      email: "admin_#{SecureRandom.hex(4)}@example.com",
      password: "password123",
      role: :admin,
      balance: 0
    )
    @user = User.create!(
      name: "Normal User",
      email: "user_#{SecureRandom.hex(4)}@example.com",
      password: "password123",
      role: :user,
      balance: 2000
    )
    @movie = Movie.create!(title: "VIP Movie", is_published: true)
    MoviePurchase.create!(
      user: @user,
      movie: @movie,
      price: MoviePurchase::VIP_PRICE,
      purchased_at: Time.current,
      expires_at: 10.days.from_now
    )
    @admin_headers = { "Authorization" => "Bearer #{@admin.api_token}" }
    @user_headers = { "Authorization" => "Bearer #{@user.api_token}" }
  end

  test "non-admin cannot access admin users index" do
    get "/api/v1/admin/users", headers: @user_headers
    assert_response :forbidden
  end

  test "admin can list users with spending summary" do
    get "/api/v1/admin/users", headers: @admin_headers
    assert_response :success

    body = JSON.parse(response.body)
    assert_equal MoviePurchase::VIP_PRICE, body.dig("summary", "total_revenue")
    target = body["users"].find { |u| u["id"] == @user.id }
    assert_not_nil target
    assert_equal MoviePurchase::VIP_PRICE, target["total_spent"]
    assert_equal 1, target["purchases_count"]
  end

  test "admin can create, update, toggle_ban and delete user" do
    post "/api/v1/admin/users",
         params: { name: "New User", email: "new_#{SecureRandom.hex(4)}@example.com", password: "password123", balance: 1500 },
         headers: @admin_headers
    assert_response :created
    created_id = JSON.parse(response.body).dig("user", "id")

    patch "/api/v1/admin/users/#{created_id}", params: { name: "Updated Name", balance: 3000 }, headers: @admin_headers
    assert_response :success
    assert_equal 3000, JSON.parse(response.body).dig("user", "balance")

    patch "/api/v1/admin/users/#{created_id}/toggle_ban", headers: @admin_headers
    assert_response :success
    assert_equal true, JSON.parse(response.body).dig("user", "is_locked")

    created_user = User.find(created_id)
    post "/api/v1/login", params: { email: created_user.email, password: "password123" }
    assert_response :forbidden

    delete "/api/v1/admin/users/#{created_id}", headers: @admin_headers
    assert_response :success
    assert_nil User.find_by(id: created_id)
  end
end
