# frozen_string_literal: true

require "rails_helper"

RSpec.describe ExemptionStateChange do
  subject(:change) { described_class.new({ "state" => previous_state }, newer_exemption, addresses) }

  let(:exemption) { create(:exemption) }
  let(:previous_state) { "active" }
  let(:state) { "revoked" }
  let(:address_id) { 2 }
  let(:newer_exemption) { { "state" => state, "exemption_id" => exemption.id, "address_id" => address_id } }
  let(:addresses) do
    [
      { "id" => 1, "address_type" => "site", "grid_reference" => "ST 11111 11111" },
      { "id" => 2, "address_type" => "site", "grid_reference" => "ST 22222 22222" },
      { "id" => 3, "address_type" => "site", "premises" => "1", "street_address" => "High Street", "postcode" => "BS1 1AA" }
    ]
  end

  it "has the exemption code" do
    expect(change.exemption_code).to eq(exemption.code)
  end

  [
    ["active", "ceased", true, false],
    ["active", "revoked", true, false],
    ["ceased", "active", false, true],
    ["revoked", "active", false, true],
    ["active", "active", false, false],
    ["active", "expired", false, false]
  ].each do |previous_state, state, deregistration, restoration|
    context "when the state goes from #{previous_state} to #{state}" do
      let(:previous_state) { previous_state }
      let(:state) { state }

      it { expect(change.deregistration?).to be(deregistration) }
      it { expect(change.restoration?).to be(restoration) }
    end
  end

  it "is neither a deregistration nor a restoration when the exemption is new" do
    change = described_class.new(nil, newer_exemption, addresses)

    expect(change).not_to be_deregistration
    expect(change).not_to be_restoration
  end

  describe "text" do
    it "describes a deregistration" do
      expect([change.previous_text, change.updated_text]).to eq(%w[Active Revoked])
    end

    context "when the exemption is restored" do
      let(:previous_state) { "revoked" }
      let(:state) { "active" }

      it "describes a restoration" do
        expect([change.previous_text, change.updated_text]).to eq(%w[Revoked Restored])
      end
    end
  end

  describe "#location" do
    it "is the grid reference of the exemption's address" do
      expect(change.location).to eq("ST 22222 22222")
    end

    context "when the address has no grid reference" do
      let(:address_id) { 3 }

      it "is the postal address" do
        expect(change.location).to eq("1, High Street, BS1 1AA")
      end
    end

    context "when the exemption has no address" do
      let(:address_id) { nil }

      it "is the location of the first site" do
        expect(change.location).to eq("ST 11111 11111")
      end
    end

    context "when there are no addresses" do
      let(:addresses) { [] }

      it "is blank" do
        expect(change.location).to eq("")
      end
    end
  end
end
