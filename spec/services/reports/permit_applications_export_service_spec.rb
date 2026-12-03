# frozen_string_literal: true

require "rails_helper"

module Reports
  RSpec.describe PermitApplicationsExportService do
    subject(:rows) { CSV.parse(described_class.run) }

    let(:grid_reference_site) do
      build(:address, :site_address, grid_reference: "SK 32448 44489", area: "East Midlands")
    end
    let(:postal_site) do
      build(:address, :site_address, :manual,
            premises: "2", street_address: "The Hollow", locality: nil, city: "Brampton",
            postcode: "CA8 7JJ", grid_reference: "NY 12345 67890", area: "Cumbria")
    end
    let(:site_addresses) { [grid_reference_site] }
    let!(:registration) do
      create(:registration, :permit_application_in_progress,
             operator_name: "Waste is Us",
             permit_application_updated_at: Time.zone.local(2026, 11, 25, 10, 30),
             addresses: site_addresses)
    end

    def rows_for(reg)
      rows.select { |row| row.first == reg.reference }
    end

    it "includes the header row" do
      expect(rows.first).to eq(described_class::HEADERS)
    end

    context "when the site is located by grid reference" do
      it "exports the grid reference and area without a postal address" do
        expect(rows_for(registration)).to eq(
          [[registration.reference, "Waste is Us", nil, nil, "SK 32448 44489", "East Midlands",
            "EPR/AB1234CD/A001", "Assigned to PO", "25/11/2026"]]
        )
      end
    end

    context "when the site has a postal address" do
      let(:site_addresses) { [postal_site] }

      it "exports the address and postcode without the derived grid reference" do
        expect(rows_for(registration)).to eq(
          [[registration.reference, "Waste is Us", "2, The Hollow, Brampton", "CA8 7JJ", nil, "Cumbria",
            "EPR/AB1234CD/A001", "Assigned to PO", "25/11/2026"]]
        )
      end
    end

    context "when the registration has multiple sites" do
      let(:site_addresses) do
        [build(:address, :site_address, site_suffix: "00001", grid_reference: "SK 32448 44489"),
         build(:address, :site_address, site_suffix: "00002", grid_reference: "SK 11111 22222")]
      end

      it "exports one row per site" do
        expect(rows_for(registration).pluck(4)).to eq(["SK 32448 44489", "SK 11111 22222"])
      end
    end

    context "when the registration has no site address" do
      let(:site_addresses) { [] }

      it "exports one row with blank site columns" do
        expect(rows_for(registration)).to eq(
          [[registration.reference, "Waste is Us", nil, nil, nil, nil,
            "EPR/AB1234CD/A001", "Assigned to PO", "25/11/2026"]]
        )
      end
    end

    context "when the permit application has no update date" do
      before { registration.update(permit_application_updated_at: nil) }

      it "leaves the date of update blank" do
        expect(rows_for(registration).first.last).to be_nil
      end
    end

    context "when a registration is not marked as permit application in progress" do
      let!(:unmarked_registration) { create(:registration) }

      it "does not export it" do
        expect(rows_for(unmarked_registration)).to be_empty
      end
    end

    context "when there are several marked registrations" do
      let!(:later_registration) { create(:registration, :permit_application_in_progress) }

      it "orders them by ascending WEX number" do
        expect(rows.drop(1).map(&:first)).to eq([registration.reference, later_registration.reference])
      end
    end
  end
end
