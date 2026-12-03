class Api::V1::WalletsController < Api::V1::BaseController
  # POST /api/v1/wallet/deposit
  def deposit
    amount = parse_amount(params[:amount])
    return render json: { error: "Số tiền nạp không hợp lệ" }, status: :unprocessable_entity if amount.nil?
    return render json: { error: "Số tiền nạp phải lớn hơn 0" }, status: :unprocessable_entity if amount <= 0

    current_user.with_lock do
      current_user.update!(balance: current_user.balance + amount)
    end

    render json: {
      message: "Nạp #{amount}đ thành công",
      balance: current_user.balance
    }, status: :ok
  end

  private

  def parse_amount(raw_amount)
    Integer(raw_amount.to_s, 10)
  rescue ArgumentError
    nil
  end
end
