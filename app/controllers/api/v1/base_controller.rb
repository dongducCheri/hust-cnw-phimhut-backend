class Api::V1::BaseController < ApplicationController
  include Pagy::Backend
  before_action :authenticate_api_user!
  attr_reader :current_user
  
  private
  def authenticate_optional_user! 
    token = request.headers["Authorization"]&.split(" ")&.last
    @current_user = User.find_by(api_token: token) if token.present?
  end

  def authenticate_api_user!
    authenticate_optional_user!
    return render json: { error: 'Unauthorized' }, status: :unauthorized unless @current_user

    if @current_user.is_locked?
      render json: { error: "Tài khoản của bạn đã bị khóa" }, status: :forbidden
    end
  end

  def require_admin!
    render json: { error: 'Forbidden' }, status: :forbidden unless @current_user&.admin?
  end


end
