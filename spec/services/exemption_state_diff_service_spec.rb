# frozen_string_literal: true

require "rails_helper"

RSpec.describe ExemptionStateDiffService, :versioning do
  subject(:changes) do
    described_class.run(older_version_json: older_version_json, newer_version_json: version_json, whodunnit: user_email)
  end

  let(:user_email) { "user@wex.gov.uk" }
  let(:registration) do
    create(:registration, registration_exemptions: build_list(:registration_exemption, 3, :active))
  end
  let(:registration_exemptions) { registration.registration_exemptions.order(:id).to_a }
  let(:site_location) { registration.site_address.grid_reference }
  let(:older_version_json) { version_json }

  def version_json
    registration.reload.paper_trail.save_with_version
    registration.versions.last.json
  end

  def code_for(*exemptions)
    exemptions.map { |registration_exemption| registration_exemption.exemption.code }.join(", ")
  end

  def update_states(exemptions, state)
    exemptions.each { |registration_exemption| registration_exemption.update!(state: state, deregistered_by: user_email) }
    registration.reload
  end

  describe ".run" do
    context "when nothing has changed" do
      before { older_version_json }

      it "returns no changes" do
        expect(changes).to be_empty
      end
    end

    context "when every exemption is revoked" do
      before do
        older_version_json
        update_states(registration_exemptions, "revoked")
      end

      it "returns a single row for the whole registration, with no location" do
        expect(changes).to eq(
          [["~", "registration_exemptions.state", "Active\nregistration", "Revoked\nregistration", nil]]
        )
      end
    end

    context "when every exemption is restored" do
      before do
        update_states(registration_exemptions, "ceased")
        older_version_json
        update_states(registration_exemptions, "active")
      end

      it "describes the restoration" do
        expect(changes).to eq(
          [["~", "registration_exemptions.state", "Ceased\nregistration", "Restored\nregistration", nil]]
        )
      end
    end

    context "when a single exemption is revoked" do
      before do
        older_version_json
        update_states(registration_exemptions.first(1), "revoked")
      end

      it "returns a row for the exemption's site" do
        expect(changes).to eq(
          [["~", "registration_exemptions.state",
            "Active\n#{code_for(registration_exemptions.first)}",
            "Revoked\n#{code_for(registration_exemptions.first)}",
            site_location]]
        )
      end
    end

    context "when exemptions on more than one site are ceased" do
      let(:registration) do
        create(:registration, registration_exemptions: build_list(:registration_exemption, 4, :active))
      end
      let(:second_site) do
        create(:address, :site_address, registration: registration,
                                        site_suffix: "00002", grid_reference: "ST 11111 22222")
      end
      let(:ceased_exemptions) { [registration_exemptions.first, registration_exemptions.third] }

      before do
        registration_exemptions.last(2).each { |re| re.update!(address: second_site) }
        registration.reload
        older_version_json
        update_states(ceased_exemptions, "ceased")
      end

      it "groups the exemptions by site" do
        expect(changes).to contain_exactly(
          ["~", "registration_exemptions.state",
           "Active\n#{code_for(registration_exemptions.first)}",
           "Ceased\n#{code_for(registration_exemptions.first)}",
           site_location],
          ["~", "registration_exemptions.state",
           "Active\n#{code_for(registration_exemptions.third)}",
           "Ceased\n#{code_for(registration_exemptions.third)}",
           second_site.grid_reference]
        )
      end
    end

    context "when an exemption expires" do
      before do
        older_version_json
        update_states(registration_exemptions.first(1), "expired")
      end

      it "returns no changes" do
        expect(changes).to be_empty
      end
    end
  end
end
