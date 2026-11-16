# frozen_string_literal: true

require "rails_helper"

RSpec.describe GovpayRefundService do
  subject(:run_service) do
    described_class.run(payment: payment, amount_in_pence: 500, reason: "T8 withdrawn", user: user)
  end

  let(:user) { build(:user, :admin_team_lead) }
  let(:account) { create(:account) }
  let(:payment) do
    create(:payment, :success,
           account: account,
           payment_type: WasteExemptionsEngine::Payment::PAYMENT_TYPE_GOVPAY,
           payment_amount: 1_000,
           govpay_id: "govpay-payment-id",
           moto_payment: true,
           reference: "REF")
  end

  let(:govpay_api) { instance_double(DefraRubyGovpay::API) }
  let(:payment_response) { instance_double(RestClient::Response, body: { refund_summary: { amount_available: 1_000 } }.to_json) }
  let(:refund_response) { instance_double(RestClient::Response, body: { refund_id: "govpay-refund-id", status: "submitted" }.to_json) }

  before do
    allow(DefraRubyGovpay::API).to receive(:new).and_return(govpay_api)
    allow(govpay_api).to receive(:send_request).with(hash_including(method: :get)).and_return(payment_response)
    allow(govpay_api).to receive(:send_request).with(hash_including(method: :post)).and_return(refund_response)
  end

  it "asks Govpay to refund the payment" do
    run_service

    expect(govpay_api).to have_received(:send_request).with(
      method: :post,
      path: "/payments/govpay-payment-id/refunds",
      is_moto: true,
      params: { amount: 500, refund_amount_available: 1_000 }
    )
  end

  it "records the refund as submitted" do
    refund = run_service

    expect(refund).to have_attributes(
      account_id: account.id,
      associated_payment_id: payment.id,
      comments: "T8 withdrawn",
      created_by: user.email,
      govpay_id: "govpay-refund-id",
      payment_amount: -500,
      payment_status: WasteExemptionsEngine::Payment::PAYMENT_STATUS_SUBMITTED,
      payment_type: WasteExemptionsEngine::Payment::PAYMENT_TYPE_REFUND,
      reference: "REF/REFUND",
      refunded_payment_govpay_id: "govpay-payment-id"
    )
  end

  context "when Govpay reports the refund as successful straight away" do
    let(:refund_response) { instance_double(RestClient::Response, body: { refund_id: "govpay-refund-id", status: "success" }.to_json) }

    it "records the refund as successful" do
      expect(run_service.payment_status).to eq(WasteExemptionsEngine::Payment::PAYMENT_STATUS_SUCCESS)
    end
  end

  context "when Govpay does not return a refund id" do
    let(:refund_response) { instance_double(RestClient::Response, body: { message: "nope" }.to_json) }

    it "does not record a refund" do
      payment

      expect { run_service }.not_to change(WasteExemptionsEngine::Payment, :count)
    end

    it "returns nil" do
      expect(run_service).to be_nil
    end
  end

  context "when the Govpay request fails" do
    before do
      allow(govpay_api).to receive(:send_request).with(hash_including(method: :post))
                                                 .and_raise(DefraRubyGovpay::GovpayApiError)
    end

    it "does not record a refund" do
      payment

      expect { run_service }.not_to change(WasteExemptionsEngine::Payment, :count)
    end

    it "returns nil" do
      expect(run_service).to be_nil
    end
  end
end
