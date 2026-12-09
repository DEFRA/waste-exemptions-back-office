# frozen_string_literal: true

class CardRefundsController < ApplicationController
  before_action :authorize

  def index
    @payments = refundable_payments.map { |payment| PaymentPresenter.new(payment) }
  end

  def new
    @payment = refundable_payment(params[:payment_id])
    return redirect_to_payment_details if @payment.blank?

    @card_refund_form = CardRefundForm.new(user: current_user,
                                           payment_id: @payment.id,
                                           comments: suggested_reason)
  end

  def create
    @payment = refundable_payment(card_refund_params[:payment_id])
    return redirect_to_payment_details if @payment.blank?

    @card_refund_form = CardRefundForm.new(user: current_user)

    if @card_refund_form.submit(card_refund_params)
      return redirect_to_payment_details(success: I18n.t("card_refunds.create.success"))
    end

    render :new
  end

  private

  def authorize
    find_resource(params[:registration_reference])
    authorize! :refund_card_payment, @resource
  end

  def find_resource(reference)
    @resource = WasteExemptionsEngine::Registration.find_by(reference: reference)
  end

  def refundable_payments
    @resource.account.payments.card_refundable
  end

  # Only this registration's own payments can be refunded, whichever id is posted.
  def refundable_payment(payment_id)
    refundable_payments.find { |payment| payment.id == payment_id.to_i }
  end

  # A refund usually follows a charge adjustment, so suggest the reason given for the most
  # recent adjustment.
  def suggested_reason
    @resource.account.charge_adjustments.order(created_at: :desc).first&.reason
  end

  def redirect_to_payment_details(flash_messages = {})
    redirect_to registration_payment_details_path(registration_reference: @resource.reference),
                flash: flash_messages
  end

  def card_refund_params
    params.require(:card_refund_form).permit(:comments, :payment_id)
  end
end
