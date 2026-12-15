# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Card Refunds" do
  let(:user) { create(:user, :admin_team_lead) }
  let(:registration) { create(:registration) }
  let(:payment) do
    create(:payment, :success,
           payment_type: WasteExemptionsEngine::Payment::PAYMENT_TYPE_GOVPAY,
           payment_amount: 3_000,
           govpay_id: "govpay-payment-id")
  end

  before do
    registration.account.payments << payment
    sign_in(user)
  end

  shared_examples "not permitted" do
    it { expect(response.code).to eq(WasteExemptionsEngine::ApplicationController::UNSUCCESSFUL_REDIRECTION_CODE.to_s) }
    it { expect(response.location).to include("/pages/permission") }
  end

  describe "GET /registrations/:reference/refund-card-payment" do
    it "lists the refundable card payments" do
      get registration_card_refunds_path(registration_reference: registration.reference)

      expect(response).to render_template(:index)
      expect(response).to have_http_status(:ok)
      expect(response.body).to include("£30")
    end

    context "when the payment was not made by card" do
      let(:payment) { create(:payment, :bank_transfer, payment_amount: 3_000) }

      it "does not list the payment" do
        get registration_card_refunds_path(registration_reference: registration.reference)

        expect(response.body).not_to include("£30")
      end
    end

    context "when the user is not signed in" do
      before { sign_out(user) }

      it "redirects to the sign-in page" do
        get registration_card_refunds_path(registration_reference: registration.reference)

        expect(response).to redirect_to(new_user_session_path)
      end
    end

    context "when the user does not have permission" do
      let(:user) { create(:user, :finance_user) }

      before { get registration_card_refunds_path(registration_reference: registration.reference) }

      it_behaves_like "not permitted"
    end
  end

  describe "GET /registrations/:reference/refund-card-payment/:payment_id/new" do
    it "renders the confirmation page with the amount to refund" do
      get new_registration_card_refund_path(registration_reference: registration.reference, payment_id: payment.id)

      expect(response).to render_template(:new)
      expect(response).to have_http_status(:ok)
      expect(response.body).to include("£30")
    end

    it "suggests the reason given for the most recent charge adjustment" do
      registration.account.charge_adjustments << build(:charge_adjustment,
                                                       adjustment_type: "decrease",
                                                       amount: 100,
                                                       reason: "T8 withdrawn")

      get new_registration_card_refund_path(registration_reference: registration.reference, payment_id: payment.id)

      expect(response.body).to include("T8 withdrawn")
    end

    context "when the payment cannot be refunded" do
      it "redirects to the payment details" do
        get new_registration_card_refund_path(registration_reference: registration.reference, payment_id: 0)

        expect(response).to redirect_to(
          registration_payment_details_path(registration_reference: registration.reference)
        )
      end
    end

    context "when the user does not have permission" do
      let(:user) { create(:user, :finance_user) }

      before do
        get new_registration_card_refund_path(registration_reference: registration.reference, payment_id: payment.id)
      end

      it_behaves_like "not permitted"
    end
  end

  describe "POST /registrations/:reference/refund-card-payment" do
    let(:params) { { card_refund_form: { payment_id: payment.id, comments: "T8 withdrawn" } } }

    context "when the refund is accepted by Govpay" do
      before { allow(GovpayRefundService).to receive(:run).and_return(build(:payment)) }

      it "redirects to the payment details" do
        post registration_card_refunds_path(registration_reference: registration.reference), params: params

        expect(response).to redirect_to(
          registration_payment_details_path(registration_reference: registration.reference)
        )
      end

      it "requests the refund" do
        post registration_card_refunds_path(registration_reference: registration.reference), params: params

        expect(GovpayRefundService).to have_received(:run).with(
          payment: payment,
          amount_in_pence: 3_000,
          reason: "T8 withdrawn",
          user: user
        )
      end
    end

    context "when the payment belongs to another registration" do
      let(:other_payment) do
        create(:payment, :success,
               payment_type: WasteExemptionsEngine::Payment::PAYMENT_TYPE_GOVPAY,
               payment_amount: 3_000,
               govpay_id: "another-govpay-payment-id")
      end
      let(:params) { { card_refund_form: { payment_id: other_payment.id, comments: "T8 withdrawn" } } }

      before do
        create(:registration).account.payments << other_payment
        allow(GovpayRefundService).to receive(:run).and_return(build(:payment))
      end

      it "does not refund it" do
        post registration_card_refunds_path(registration_reference: registration.reference), params: params

        expect(response).to redirect_to(
          registration_payment_details_path(registration_reference: registration.reference)
        )
        expect(GovpayRefundService).not_to have_received(:run)
      end
    end

    context "when no reason is given" do
      let(:params) { { card_refund_form: { payment_id: payment.id, comments: "" } } }

      it "re-renders the confirmation page" do
        post registration_card_refunds_path(registration_reference: registration.reference), params: params

        expect(response).to render_template(:new)
      end
    end

    context "when Govpay rejects the refund" do
      before { allow(GovpayRefundService).to receive(:run).and_return(nil) }

      it "tells the user the refund was not made" do
        post registration_card_refunds_path(registration_reference: registration.reference), params: params

        expect(response).to render_template(:new)
        expect(response.body).to include("The refund was not made")
      end
    end

    context "when the user does not have permission" do
      let(:user) { create(:user, :finance_user) }

      before { post registration_card_refunds_path(registration_reference: registration.reference), params: params }

      it_behaves_like "not permitted"
    end
  end
end
