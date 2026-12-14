class Api::V1::Admin::UsersController < Api::V1::Admin::BaseController
  before_action :set_user, only: [:show, :update, :destroy, :toggle_ban]

  # GET /api/v1/admin/users
  def index
    scope = User.all
    if params[:q].present?
      keyword = "%#{ActiveRecord::Base.sanitize_sql_like(params[:q].strip)}%"
      scope = scope.where("users.name ILIKE :q OR users.email ILIKE :q", q: keyword)
    end
    scope = scope.where(role: params[:role]) if params[:role].present? && User.roles.key?(params[:role])
    if params[:status] == "banned"
      scope = scope.where(is_locked: true)
    elsif params[:status] == "active"
      scope = scope.where(is_locked: false)
    end

    users = scope.order(created_at: :desc).to_a
    stats_by_user = build_user_purchase_stats(users.map(&:id))

    render json: {
      summary: build_summary,
      users: users.map { |user| serialize_admin_user(user, stats_by_user[user.id] || empty_stats) }
    }, status: :ok
  end

  # GET /api/v1/admin/users/:id
  def show
    stats = build_user_purchase_stats([@user.id])[@user.id] || empty_stats
    purchases = @user.movie_purchases.includes(:movie).order(purchased_at: :desc).limit(20)

    render json: {
      user: serialize_admin_user(@user, stats),
      purchases: purchases.map do |p|
        {
          id: p.id,
          movie_id: p.movie_id,
          movie_title: p.movie&.title,
          price: p.price,
          purchased_at: p.purchased_at,
          expires_at: p.expires_at,
          active: p.expires_at > Time.current
        }
      end
    }, status: :ok
  end

  # POST /api/v1/admin/users
  def create
    user = User.new(create_user_params)
    if user.save
      render json: {
        message: "Tạo tài khoản thành công",
        user: serialize_admin_user(user, empty_stats)
      }, status: :created
    else
      render json: { errors: user.errors.full_messages }, status: :unprocessable_entity
    end
  end

  # PATCH/PUT /api/v1/admin/users/:id
  def update
    attrs = update_user_params.to_h
    attrs.delete("password") if attrs["password"].blank?

    if @user.id == current_user.id
      if attrs.key?("is_locked") && ActiveModel::Type::Boolean.new.cast(attrs["is_locked"])
        return render json: { error: "Không thể tự khóa tài khoản đang đăng nhập" }, status: :unprocessable_entity
      end
      if attrs["role"].present? && attrs["role"].to_s != "admin"
        return render json: { error: "Không thể tự hạ quyền admin của chính mình" }, status: :unprocessable_entity
      end
    end

    was_locked = @user.is_locked?
    if @user.update(attrs)
      @user.regenerate_api_token if !was_locked && @user.is_locked?
      stats = build_user_purchase_stats([@user.id])[@user.id] || empty_stats
      render json: {
        message: "Cập nhật tài khoản thành công",
        user: serialize_admin_user(@user, stats)
      }, status: :ok
    else
      render json: { errors: @user.errors.full_messages }, status: :unprocessable_entity
    end
  end

  # DELETE /api/v1/admin/users/:id
  def destroy
    if @user.id == current_user.id
      return render json: { error: "Không thể tự xóa tài khoản đang đăng nhập" }, status: :unprocessable_entity
    end

    @user.destroy!
    render json: { message: "Đã xóa tài khoản #{@user.email}" }, status: :ok
  end

  # PATCH /api/v1/admin/users/:id/toggle_ban
  def toggle_ban
    if @user.id == current_user.id
      return render json: { error: "Không thể tự khóa tài khoản đang đăng nhập" }, status: :unprocessable_entity
    end

    new_state = !@user.is_locked?
    @user.update!(is_locked: new_state)
    @user.regenerate_api_token if new_state

    stats = build_user_purchase_stats([@user.id])[@user.id] || empty_stats
    render json: {
      message: new_state ? "Đã khóa tài khoản #{@user.email}" : "Đã mở khóa tài khoản #{@user.email}",
      user: serialize_admin_user(@user, stats)
    }, status: :ok
  end

  private

  def set_user
    @user = User.find_by(id: params[:id])
    render json: { error: "User not found" }, status: :not_found unless @user
  end

  def create_user_params
    params.permit(:name, :email, :password, :role, :balance, :is_locked)
  end

  def update_user_params
    params.permit(:name, :email, :password, :role, :balance, :is_locked)
  end

  def empty_stats
    { total_spent: 0, purchases_count: 0, active_vip_count: 0 }
  end

  def build_user_purchase_stats(user_ids)
    return {} if user_ids.empty?

    now = Time.current
    rows = MoviePurchase
      .where(user_id: user_ids)
      .group(:user_id)
      .pluck(
        :user_id,
        Arel.sql("COALESCE(SUM(price), 0)"),
        Arel.sql("COUNT(*)"),
        Arel.sql("COUNT(*) FILTER (WHERE expires_at > #{ActiveRecord::Base.connection.quote(now)})")
      )

    rows.each_with_object({}) do |(user_id, total_spent, purchases_count, active_vip_count), acc|
      acc[user_id] = {
        total_spent: total_spent.to_i,
        purchases_count: purchases_count.to_i,
        active_vip_count: active_vip_count.to_i
      }
    end
  end

  def build_summary
    now = Time.current
    top_spenders = MoviePurchase
      .joins(:user)
      .group("users.id", "users.name", "users.email")
      .order(Arel.sql("SUM(movie_purchases.price) DESC"))
      .limit(5)
      .pluck("users.id", "users.name", "users.email", Arel.sql("SUM(movie_purchases.price)"), Arel.sql("COUNT(*)"))
      .map do |id, name, email, total_spent, count|
        { id: id, name: name, email: email, total_spent: total_spent.to_i, purchases_count: count.to_i }
      end

    revenue_by_day = MoviePurchase
      .where("purchased_at >= ?", 6.days.ago.beginning_of_day)
      .group(Arel.sql("DATE(purchased_at)"))
      .order(Arel.sql("DATE(purchased_at) ASC"))
      .pluck(Arel.sql("DATE(purchased_at)"), Arel.sql("COALESCE(SUM(price), 0)"), Arel.sql("COUNT(*)"))
      .map do |date, revenue, count|
        { date: date.to_s, revenue: revenue.to_i, purchases_count: count.to_i }
      end

    {
      total_users: User.count,
      active_users: User.where(is_locked: false).count,
      banned_users: User.where(is_locked: true).count,
      total_revenue: MoviePurchase.sum(:price).to_i,
      total_balance: User.sum(:balance).to_i,
      active_vip_subscriptions: MoviePurchase.where("expires_at > ?", now).count,
      top_spenders: top_spenders,
      revenue_by_day: revenue_by_day
    }
  end

  def serialize_admin_user(user, stats)
    {
      id: user.id,
      name: user.name,
      email: user.email,
      role: user.role,
      balance: user.balance,
      is_locked: user.is_locked,
      total_spent: stats[:total_spent],
      purchases_count: stats[:purchases_count],
      active_vip_count: stats[:active_vip_count],
      created_at: user.created_at,
      updated_at: user.updated_at
    }
  end
end
