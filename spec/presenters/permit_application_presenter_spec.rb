# frozen_string_literal: true

require "rails_helper"

RSpec.describe PermitApplicationPresenter do
  subject(:presenter) { described_class.new(registration) }

  let(:registration) do
    build(:registration, :permit_application_in_progress,
          permit_application_updated_at: Time.zone.local(2026, 11, 25, 10, 30))
  end

  describe "#permit_application_status_label" do
    it "returns the display label for the status" do
      expect(presenter.permit_application_status_label).to eq("Assigned to PO")
    end
  end

  describe "#permit_application_updated_on" do
    it "returns the date formatted as dd/mm/yyyy" do
      expect(presenter.permit_application_updated_on).to eq("25/11/2026")
    end

    context "when there is no update date" do
      before { registration.permit_application_updated_at = nil }

      it "returns nil" do
        expect(presenter.permit_application_updated_on).to be_nil
      end
    end
  end
end
