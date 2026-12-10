# frozen_string_literal: true

class CardRefundForm
  include ActiveModel::Model

  COMMENTS_MAX_LENGTH = 500

  attr_accessor :payment_id, :comments, :user

  validates :comments, presence: true, length: { maximum: COMMENTS_MAX_LENGTH }
  validate :payment_can_be_refunded

  def submit(params)
    self.payment_id = params[:payment_id]
    self.comments = params[:comments]

    return false unless valid?

    refund = GovpayRefundService.run(
      payment: payment,
      amount_in_pence: refund_amount,
      reason: comments,
      user: user
    )
    return true if refund.present?

    errors.add(:base, :refund_not_made)
    false
  end

  def payment
    return @payment if defined?(@payment)

    @payment = WasteExemptionsEngine::Payment.find_by(id: payment_id)
  end

  def refund_amount
    payment&.available_refund_amount.to_i
  end

  private

  def payment_can_be_refunded
    if payment.blank?
      errors.add(:payment, :payment_missing)
    elsif !payment.govpay_payment? || payment.govpay_id.blank?
      errors.add(:payment, :not_a_card_payment)
    elsif !refund_amount.positive?
      errors.add(:payment, :nothing_to_refund)
    end
  end
end
