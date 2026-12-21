# frozen_string_literal: true

load WasteExemptionsEngine::Engine.root.join("app", "models", "waste_exemptions_engine", "payment.rb")

module WasteExemptionsEngine
  class Payment < ApplicationRecord
    scope :not_cancelled, -> { where.not(payment_status: PAYMENT_STATUS_CANCELLED) }
    scope :refunds_and_reversals, lambda {
      where(payment_type: [PAYMENT_TYPE_REFUND, PAYMENT_TYPE_REVERSAL])
        .where(payment_status: [PAYMENT_STATUS_SUCCESS, PAYMENT_STATUS_SUBMITTED])
        .order(date_time: :desc)
    }
    scope :excluding_refunds_and_reversals, -> { where.not(payment_type: [PAYMENT_TYPE_REFUND, PAYMENT_TYPE_REVERSAL]) }
    scope :pending_refunds, lambda {
      where(payment_type: PAYMENT_TYPE_REFUND, payment_status: PAYMENT_STATUS_SUBMITTED)
    }
    scope :refundable, lambda {
      where(payment_type: REFUNDABLE_PAYMENT_TYPES)
        .success
        .reject(&:refundable_through_govpay?)
        .select { |payment| payment.available_refund_amount.positive? }
    }
    scope :card_refundable, lambda {
      where(payment_type: PAYMENT_TYPE_GOVPAY)
        .success
        .select { |payment| payment.refundable_through_govpay? && payment.available_refund_amount.positive? }
    }
    scope :successful_payments, -> { excluding_refunds_and_reversals.success.order(date_time: :desc) }
    scope :reverseable, lambda {
      excluding_refunds_and_reversals
        .success
        .where.not(payment_type: PAYMENT_TYPE_GOVPAY)
        .where.not(id: Payment.where.not(associated_payment_id: nil).select(:associated_payment_id))
        .order(date_time: :desc)
    }

    # An unsuccessful refund took no money, so it must not count towards what has been refunded.
    def total_refunded_or_pending
      Payment.where(associated_payment_id: id,
                    payment_type: PAYMENT_TYPE_REFUND,
                    payment_status: [PAYMENT_STATUS_SUCCESS, PAYMENT_STATUS_SUBMITTED])
             .sum(:payment_amount).abs
    end

    def total_reversed_amount
      Payment.where(associated_payment_id: id, payment_type: PAYMENT_TYPE_REVERSAL).sum(:payment_amount).abs
    end

    def available_refund_amount
      return 0 unless REFUNDABLE_PAYMENT_TYPES.include?(payment_type)

      remaining_payment_amount = payment_amount - total_refunded_or_pending - total_reversed_amount
      [remaining_payment_amount, available_balance].min
    end

    def available_for_refund?
      available_refund_amount.positive?
    end

    def refundable_through_govpay?
      govpay_payment? && govpay_id.present?
    end

    private

    # Refunds which have been requested from Govpay but not yet confirmed do not count towards
    # the account balance, so take them off before working out what is left to refund.
    def available_balance
      account.balance - account.payments.pending_refunds.sum(:payment_amount).abs
    end
  end
end
