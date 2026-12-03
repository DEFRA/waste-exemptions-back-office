# frozen_string_literal: true

require "rails_helper"

RSpec.describe PermitApplicationForm do
  subject(:form) { described_class.new(registration: registration) }

  let(:registration) { create(:registration) }
  let(:params) { { permit_application_number: "EPR/AB1234CD/A001", permit_application_status: "issued" } }

  describe "#submit" do
    context "with valid params" do
      it { expect(form.submit(params)).to be(true) }

      it "updates the registration" do
        form.submit(params)

        expect(registration.reload).to have_attributes(
          permit_application_number: "EPR/AB1234CD/A001",
          permit_application_status: "issued"
        )
      end

      it "strips whitespace from the permit application number" do
        form.submit(params.merge(permit_application_number: "  EPR/AB1234CD/A001  "))

        expect(registration.reload.permit_application_number).to eq("EPR/AB1234CD/A001")
      end

      it "records the marked reason for change" do
        form.submit(params)

        expect(registration.reload.reason_for_change).to eq("Marked as permit application in progress")
      end
    end

    describe "permit application update date" do
      let(:now) { Time.zone.local(2026, 11, 30, 12, 0) }
      let(:earlier) { Time.zone.local(2026, 11, 1, 9, 0) }

      around { |example| Timecop.freeze(now) { example.run } }

      context "when the registration is marked" do
        it "sets the update date" do
          expect { form.submit(params) }.to change { registration.reload.permit_application_updated_at }.from(nil).to(now)
        end
      end

      context "when the registration is already marked" do
        let(:registration) do
          create(:registration, :permit_application_in_progress, permit_application_updated_at: earlier)
        end
        let(:unchanged_params) do
          { permit_application_number: registration.permit_application_number,
            permit_application_status: registration.permit_application_status }
        end

        it "updates the date when only the status changes" do
          expect { form.submit(unchanged_params.merge(permit_application_status: "issued")) }
            .to change { registration.reload.permit_application_updated_at }.from(earlier).to(now)
        end

        it "updates the date when only the number changes" do
          expect { form.submit(unchanged_params.merge(permit_application_number: "EPR/ZZ9999ZZ/A002")) }
            .to change { registration.reload.permit_application_updated_at }.from(earlier).to(now)
        end

        it "does not update the date when the details are unchanged" do
          expect { form.submit(unchanged_params) }
            .not_to change { registration.reload.permit_application_updated_at }
        end
      end
    end

    context "when the permit application number is blank" do
      it "is invalid and does not update the registration" do
        expect(form.submit(params.merge(permit_application_number: ""))).to be(false)
        expect(form.errors[:permit_application_number]).to be_present
        expect(registration.reload.permit_application_number).to be_nil
      end
    end

    context "when the permit application status is not recognised" do
      it "is invalid" do
        expect(form.submit(params.merge(permit_application_status: "foo"))).to be(false)
        expect(form.errors[:permit_application_status]).to be_present
      end
    end
  end

  describe "#status_options" do
    it "returns an option for every status" do
      expect(form.status_options.map(&:id)).to eq(WasteExemptionsEngine::Registration::PERMIT_APPLICATION_STATUSES)
    end
  end
end
