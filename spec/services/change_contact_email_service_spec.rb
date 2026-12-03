# frozen_string_literal: true

require "rails_helper"

RSpec.describe ChangeContactEmailService do
  describe ".run", :versioning do
    let(:old_email) { "old@example.com" }
    let(:new_email) { "new@example.com" }

    let!(:active_registration) do
      create(:registration, :with_active_exemptions, contact_email: old_email)
    end

    let!(:ceased_registration) do
      create(:registration, :with_ceased_exemptions, contact_email: old_email)
    end

    it "updates only active registrations and records the change" do
      result = described_class.run(old_email: old_email, new_email: new_email)

      expect(result).to eq(count: 1, updated: 1)

      active_registration.reload
      expect(active_registration.contact_email).to eq(new_email)
      expect(active_registration.reason_for_change).to eq("Contact email changed from #{old_email} to #{new_email}")
      expect(active_registration.versions.last.whodunnit).to eq("System")

      expect(ceased_registration.reload.contact_email).to eq(old_email)
    end

    it "returns count only when dry_run is true" do
      result = described_class.run(old_email: old_email, new_email: new_email, dry_run: true)

      expect(result).to eq(count: 1, updated: 0)
      expect(active_registration.reload.contact_email).to eq(old_email)
    end
  end
end
