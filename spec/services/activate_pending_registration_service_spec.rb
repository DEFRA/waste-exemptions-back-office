# frozen_string_literal: true

require "rails_helper"

RSpec.describe ActivatePendingRegistrationService do
  subject(:run_service) { described_class.run(registration:) }

  let(:registration) do
    create(:registration, registration_exemptions: build_list(:registration_exemption, 3, state))
  end
  let(:state) { :pending }
  let(:registration_exemptions) { registration.registration_exemptions.reload }
  let(:order) { create(:order, :with_charge_detail, order_owner: registration.account) }
  let(:payment_amount) { order.total_charge_amount }
  let(:expected_expiry_date) do
    Date.current + WasteExemptionsEngine.configuration.years_before_expiry.years - 1.day
  end

  before do
    create(:payment,
           account: registration.account,
           payment_status: WasteExemptionsEngine::Payment::PAYMENT_STATUS_SUCCESS,
           payment_amount:)
  end

  shared_examples "activates the registration" do
    it "activates every exemption from today" do
      run_service

      expect(registration_exemptions).to all(
        have_attributes(state: "active", registered_on: Date.current, expires_on: expected_expiry_date)
      )
    end
  end

  shared_examples "does not activate the registration" do
    it "does not change the exemptions" do
      expect { run_service }.not_to(change { registration.registration_exemptions.reload.map(&:attributes) })
    end
  end

  context "when the balance is fully paid" do
    it_behaves_like "activates the registration"

    it "records the new state and dates in the change history", :versioning do
      run_service

      version_json = JSON.parse(registration.versions.last.json)
      expect(version_json["registration_exemptions"]).to be_present.and all(
        include("state" => "active", "expires_on" => expected_expiry_date.to_s)
      )
    end
  end

  context "when the registration is overpaid" do
    let(:payment_amount) { order.total_charge_amount + 1 }

    it_behaves_like "activates the registration"
  end

  context "when the balance is partly paid" do
    let(:payment_amount) { order.total_charge_amount - 1 }

    it_behaves_like "does not activate the registration"
  end

  context "when the registration is already active" do
    let(:state) { :active }

    it_behaves_like "does not activate the registration"
  end

  context "when the registration is deregistered" do
    let(:state) { :ceased }

    it_behaves_like "does not activate the registration"
  end
end
