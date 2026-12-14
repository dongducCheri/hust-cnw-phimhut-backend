# Phục vụ giao diện admin (file HTML tĩnh). Trang tự đăng nhập qua /api/v1/login
# và chỉ gọi các API /api/v1/admin/* (các API này đều yêu cầu role admin).
class AdminPagesController < ApplicationController
  # GET /admin
  def index
    response.headers["Cache-Control"] = "no-store"
    send_file Rails.root.join("app/views/admin/index.html"),
              type: "text/html; charset=utf-8",
              disposition: "inline"
  end
end
