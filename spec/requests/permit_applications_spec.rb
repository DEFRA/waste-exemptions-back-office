# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Permit applications" do
  let(:user) { create(:user, :developer) }
  let(:registration) { create(:registration, :with_active_exemptions) }
  let(:marked_registration) { create(:registration, :with_active_exemptions, :permit_application_in_progress) }
  let(:valid_params) do
    { permit_application_form: { permit_application_number: "EPR/XY9876ZZ/A001", permit_application_status: "duly_made" } }
  end

  before { sign_in(user) }

  shared_examples "not permitted" do
    it { expect(response.code).to eq(WasteExemptionsEngine::ApplicationController::UNSUCCESSFUL_REDIRECTION_CODE.to_s) }
    it { expect(response.location).to include("/pages/permission") }
  end

  describe "GET /permit-applications" do
    let!(:listed_registration) do
      create(:registration, :permit_application_in_progress,
             permit_application_updated_at: Time.zone.local(2026, 11, 25, 10, 30))
    end

    before { registration }

    it "renders the index template" do
      get permit_applications_path

      expect(response).to render_template("permit_applications/index")
    end

    it "lists only registrations marked as permit application in progress" do
      get permit_applications_path

      expect(assigns(:registrations)).to contain_exactly(listed_registration)
    end

    it "shows the permit application details" do
      get permit_applications_path

      expect(response.body).to include("EPR/AB1234CD/A001", "Assigned to PO", "25/11/2026")
    end

    it "shows the exemption codes" do
      get permit_applications_path

      expect(response.body).to include(*listed_registration.exemptions.map(&:code))
    end

    it "shows the column headings" do
      get permit_applications_path

      expect(response.body).to include("WEX number", "Exemptions", "Application number", "Permit status", "Date of update")
    end

    it "links each registration to its update page" do
      get permit_applications_path

      expect(response.body).to include(
        edit_registration_permit_application_path(registration_reference: listed_registration.reference)
      )
    end

    it "paginates 100 registrations to a page" do
      get permit_applications_path

      expect(assigns(:registrations).limit_value).to eq(100)
    end

    it "offers a download of the full list as CSV" do
      get permit_applications_path

      expect(response.body).to include(permit_applications_path(format: :csv))
    end

    it "shows the menu item" do
      get root_path

      expect(response.body).to include("Registrations marked as permit in progress")
    end

    context "when there are several marked registrations" do
      let!(:later_registration) { create(:registration, :permit_application_in_progress) }

      it "orders them by ascending WEX number" do
        get permit_applications_path

        expect(assigns(:registrations).to_a).to eq([listed_registration, later_registration])
      end
    end

    context "when the user does not have permission" do
      let(:user) { create(:user, :admin_team_user) }

      before { get permit_applications_path }

      it_behaves_like "not permitted"
    end

    context "when the user does not have permission and visits the dashboard" do
      let(:user) { create(:user, :admin_team_user) }

      it "hides the menu item" do
        get root_path

        expect(response.body).not_to include("Registrations marked as permit in progress")
      end
    end
  end

  describe "GET /permit-applications.csv" do
    let!(:listed_registration) do
      create(:registration, :permit_application_in_progress, operator_name: "Waste is Us")
    end

    it "responds with a CSV attachment" do
      get permit_applications_path(format: :csv)

      expect(response.header["Content-Disposition"]).to include("permit_applications_in_progress_")
    end

    it "includes the marked registrations" do
      get permit_applications_path(format: :csv)

      expect(response.body).to include("#{listed_registration.reference},Waste is Us")
    end

    context "when the user does not have permission" do
      let(:user) { create(:user, :admin_team_user) }

      before { get permit_applications_path(format: :csv) }

      it_behaves_like "not permitted"
    end
  end

  describe "GET /registrations/:reference/permit-application/new" do
    context "when the registration is active and not marked" do
      before { get new_registration_permit_application_path(registration.reference) }

      it { expect(response).to have_http_status(:ok) }
      it { expect(response.body).to include("Add details of the permit application") }
    end

    context "when the user is a service manager" do
      let(:user) { create(:user, :service_manager) }

      before { get new_registration_permit_application_path(registration.reference) }

      it { expect(response).to have_http_status(:ok) }
    end

    context "when the user is a policy adviser" do
      let(:user) { create(:user, :policy_adviser) }

      before { get new_registration_permit_application_path(registration.reference) }

      it { expect(response).to have_http_status(:ok) }
    end

    context "when the registration is already marked" do
      before { get new_registration_permit_application_path(marked_registration.reference) }

      it { expect(response).to redirect_to(registration_path(marked_registration.reference)) }
    end

    context "when the registration is not active" do
      let(:registration) { create(:registration, :with_ceased_exemptions) }

      before { get new_registration_permit_application_path(registration.reference) }

      it { expect(response).to redirect_to(registration_path(registration.reference)) }
    end

    %i[admin_team_user customer_service_adviser data_viewer admin_team_lead finance_user].each do |role|
      context "when the user is a #{role}" do
        let(:user) { create(:user, role) }

        before { get new_registration_permit_application_path(registration.reference) }

        it_behaves_like "not permitted"
      end
    end
  end

  describe "POST /registrations/:reference/permit-application" do
    context "with valid params" do
      it "marks the registration and redirects with a message" do
        post registration_permit_application_path(registration.reference), params: valid_params

        registration.reload
        expect(registration.permit_application_number).to eq("EPR/XY9876ZZ/A001")
        expect(registration.permit_application_status).to eq("duly_made")
        expect(registration.reason_for_change).to eq("Marked as permit application in progress")
        expect(response).to redirect_to(registration_path(registration.reference))

        follow_redirect!
        expect(response.body).to include("You have marked this registration as permit application in progress")
        expect(response.body).to include("Permit application in progress")
      end
    end

    context "with invalid params" do
      it "re-renders the form with errors and does not mark the registration" do
        post registration_permit_application_path(registration.reference),
             params: { permit_application_form: { permit_application_number: "", permit_application_status: "" } }

        expect(response).to have_http_status(:ok)
        expect(response.body).to include("Enter the permit application number")
        expect(response.body).to include("Select a permit status")
        expect(registration.reload.permit_application_in_progress?).to be(false)
      end
    end

    context "when the user does not have permission" do
      let(:user) { create(:user, :data_viewer) }

      before { post registration_permit_application_path(registration.reference), params: valid_params }

      it_behaves_like "not permitted"

      it { expect(registration.reload.permit_application_in_progress?).to be(false) }
    end
  end

  describe "GET /registrations/:reference/permit-application/edit" do
    context "when the registration is marked" do
      before { get edit_registration_permit_application_path(marked_registration.reference) }

      it { expect(response).to have_http_status(:ok) }
      it { expect(response.body).to include("EPR/AB1234CD/A001") }
    end

    context "when the registration is not marked" do
      before { get edit_registration_permit_application_path(registration.reference) }

      it { expect(response).to redirect_to(registration_path(registration.reference)) }
    end
  end

  describe "PATCH /registrations/:reference/permit-application" do
    it "updates the permit application details" do
      patch registration_permit_application_path(marked_registration.reference), params: valid_params

      marked_registration.reload
      expect(marked_registration.permit_application_number).to eq("EPR/XY9876ZZ/A001")
      expect(marked_registration.permit_application_status).to eq("duly_made")
      expect(marked_registration.reason_for_change).to eq("Permit application details updated")
      expect(response).to redirect_to(registration_path(marked_registration.reference))

      follow_redirect!
      expect(response.body).to include("You have updated the permit application details")
    end
  end

  describe "DELETE /registrations/:reference/permit-application" do
    it "unmarks the registration" do
      delete registration_permit_application_path(marked_registration.reference)

      marked_registration.reload
      expect(marked_registration.permit_application_number).to be_nil
      expect(marked_registration.permit_application_status).to be_nil
      expect(marked_registration.reason_for_change).to eq("Unmarked as permit application in progress")
      expect(response).to redirect_to(registration_path(marked_registration.reference))

      follow_redirect!
      expect(response.body).to include("You have unmarked this registration as permit application in progress")
    end

    it "clears the permit application update date" do
      marked_registration.update(permit_application_updated_at: Time.zone.now)

      expect { delete registration_permit_application_path(marked_registration.reference) }
        .to change { marked_registration.reload.permit_application_updated_at }.to(nil)
    end

    context "when the user does not have permission" do
      let(:user) { create(:user, :admin_team_user) }

      before { delete registration_permit_application_path(marked_registration.reference) }

      it_behaves_like "not permitted"

      it { expect(marked_registration.reload.permit_application_in_progress?).to be(true) }
    end
  end
end
