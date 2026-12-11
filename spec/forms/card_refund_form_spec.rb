# frozen_string_literal: true

require "rails_helper"

RSpec.describe CardRefundForm do
  subject(:form) { described_class.new(user: user) }

  let(:user) { build(:user, :admin_team_lead) }
  let(:account) { create(:account) }
  let(:payment) do
    create(:payment, :success,
           account: account,
           payment_type: WasteExemptionsEngine::Payment::PAYMENT_TYPE_GOVPAY,
           payment_amount: 1_000,
           govpay_id: "govpay-payment-id")
  end
  let(:params) { { payment_id: payment.id, comments: "T8 withdrawn" } }

  before { allow(GovpayRefundService).to receive(:run).and_return(build(:payment)) }

  describe "#submit" do
    it "refunds the full amount available" do
      form.submit(params)

      expect(GovpayRefundService).to have_received(:run).with(
        payment: payment,
        amount_in_pence: 1_000,
        reason: "T8 withdrawn",
        user: user
      )
    end

    it "returns true" do
      expect(form.submit(params)).to be true
    end

    context "when the refund request fails" do
      before { allow(GovpayRefundService).to receive(:run).and_return(nil) }

      it "returns false" do
        expect(form.submit(params)).to be false
      end

      it "adds an error" do
        form.submit(params)

        expect(form.errors[:base]).to be_present
      end
    end

    context "when no reason is given" do
      let(:params) { { payment_id: payment.id, comments: "" } }

      it "returns false" do
        expect(form.submit(params)).to be false
      end

      it "adds an error" do
        form.submit(params)

        expect(form.errors[:comments]).to be_present
      end

      it "does not request a refund" do
        form.submit(params)

        expect(GovpayRefundService).not_to have_received(:run)
      end
    end

    context "when the reason is too long" do
      let(:params) { { payment_id: payment.id, comments: "a" * 501 } }

      it "returns false" do
        expect(form.submit(params)).to be false
      end
    end

    context "when the payment does not exist" do
      let(:params) { { payment_id: 0, comments: "T8 withdrawn" } }

      it "returns false" do
        expect(form.submit(params)).to be false
      end

      it "adds an error" do
        form.submit(params)

        expect(form.errors[:payment]).to be_present
      end
    end

    context "when the payment is not a card payment" do
      let(:payment) { create(:payment, :bank_transfer, account: account, payment_amount: 1_000) }

      it "returns false" do
        expect(form.submit(params)).to be false
      end
    end

    context "when there is nothing left to refund" do
      before do
        create(:payment, :success,
               account: account,
               payment_type: WasteExemptionsEngine::Payment::PAYMENT_TYPE_REFUND,
               payment_amount: -1_000,
               associated_payment: payment)
      end

      it "returns false" do
        expect(form.submit(params)).to be false
      end
    end
  end
end
