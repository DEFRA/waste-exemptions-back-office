# frozen_string_literal: true

# Requests a refund of a card payment through the Govpay API and records it as a pending
# refund. Govpay confirms the outcome later through the refund webhook, which updates the
# status of the recorded refund.
class GovpayRefundService < WasteExemptionsEngine::BaseService
  class RefundError < StandardError; end

  def run(payment:, amount_in_pence:, reason:, user: nil)
    @payment = payment
    @amount = amount_in_pence
    @reason = reason
    @user = user

    record_refund(request_refund(amount_available_at_govpay))
  rescue StandardError => e
    Rails.logger.error "#{e.class} error refunding card payment #{payment&.id}: #{e.message}"
    Airbrake.notify(e, message: "Error refunding card payment", payment_id: payment&.id)
    nil
  end

  private

  attr_reader :payment, :amount, :reason, :user

  def request_refund(refund_amount_available)
    response = govpay_api.send_request(
      method: :post,
      path: "/payments/#{payment.govpay_id}/refunds",
      is_moto: payment.moto_payment,
      params: { amount: amount, refund_amount_available: refund_amount_available }
    )

    JSON.parse(response&.body.to_s)
  end

  # Govpay rejects a refund request unless the amount we believe is available matches its own
  # view of the payment, so take the value from Govpay rather than calculating it ourselves.
  def amount_available_at_govpay
    find_payment_at_govpay.dig("refund_summary", "amount_available")
  end

  # A payment belongs to one of our two Govpay accounts and the moto flag decides which one we
  # ask. We only started recording that flag in December 2026, so earlier back office payments
  # all look like front office ones. Try the other account before giving up, and keep what we
  # find so the refund request itself goes to the right place.
  def find_payment_at_govpay
    fetch_payment(payment.moto_payment)
  rescue DefraRubyGovpay::GovpayApiError
    other_account = !payment.moto_payment
    govpay_payment = fetch_payment(other_account)
    payment.update!(moto_payment: other_account)

    govpay_payment
  end

  def fetch_payment(is_moto)
    response = govpay_api.send_request(
      method: :get,
      path: "/payments/#{payment.govpay_id}",
      is_moto: is_moto
    )

    JSON.parse(response&.body.to_s)
  end

  def govpay_api
    @govpay_api ||= DefraRubyGovpay::API.new(
      host_is_back_office: WasteExemptionsEngine.configuration.host_is_back_office?
    )
  end

  def record_refund(response)
    refund_id = response["refund_id"]
    raise RefundError, "Govpay did not return a refund id for payment #{payment.id}" if refund_id.blank?

    WasteExemptionsEngine::Payment.create!(
      account_id: payment.account_id,
      associated_payment: payment,
      comments: reason,
      created_by: user&.email,
      date_time: Time.zone.now,
      govpay_id: refund_id,
      payment_amount: -amount,
      payment_status: refund_status(response),
      payment_type: WasteExemptionsEngine::Payment::PAYMENT_TYPE_REFUND,
      payment_uuid: SecureRandom.uuid,
      reference: "#{payment.reference}/REFUND",
      refunded_payment_govpay_id: payment.govpay_id
    )
  end

  def refund_status(response)
    status = response["status"]
    return status if WasteExemptionsEngine::Payment.payment_statuses.key?(status)

    WasteExemptionsEngine::Payment::PAYMENT_STATUS_SUBMITTED
  end
end
