# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Permit applications list" do
  let(:user) { create(:user, :developer) }

  let!(:registration) do
    create(:registration, :permit_application_in_progress,
           operator_name: "Waste is Us",
           permit_application_updated_at: Time.zone.local(2026, 11, 25, 10, 30))
  end

  before do
    create(:registration)
    sign_in(user)
  end

  describe "GET /permit-applications" do
    it "renders the index template" do
      get permit_applications_list_path

      expect(response).to render_template("permit_applications_list/index")
    end

    it "lists only registrations marked as permit application in progress" do
      get permit_applications_list_path

      expect(assigns(:registrations)).to contain_exactly(registration)
    end

    it "shows the permit application details" do
      get permit_applications_list_path

      expect(response.body).to include("Waste is Us", "EPR/AB1234CD/A001", "Assigned to PO", "25/11/2026")
    end

    it "does not show the CSV-only site columns" do
      get permit_applications_list_path

      expect(response.body).not_to include("Site postcode")
    end

    it "links each registration to its update page" do
      get permit_applications_list_path

      expect(response.body).to include(
        edit_registration_permit_application_path(registration_reference: registration.reference)
      )
    end

    it "paginates 100 registrations to a page" do
      get permit_applications_list_path

      expect(assigns(:registrations).limit_value).to eq(100)
    end

    it "offers a download of the full list as CSV" do
      get permit_applications_list_path

      expect(response.body).to include(permit_applications_list_path(format: :csv))
    end

    it "shows the menu item" do
      get root_path

      expect(response.body).to include("Registrations marked as permit in progress")
    end

    context "when there are several marked registrations" do
      let!(:later_registration) { create(:registration, :permit_application_in_progress) }

      it "orders them by ascending WEX number" do
        get permit_applications_list_path

        expect(assigns(:registrations).to_a).to eq([registration, later_registration])
      end
    end

    context "when the user's role has no access" do
      let(:user) { create(:user, :admin_team_user) }

      it "redirects to the permission denied page" do
        get permit_applications_list_path

        expect(response).to redirect_to("/pages/permission")
      end

      it "hides the menu item" do
        get root_path

        expect(response.body).not_to include("Registrations marked as permit in progress")
      end
    end
  end

  describe "GET /permit-applications.csv" do
    it "responds with a CSV attachment" do
      get permit_applications_list_path(format: :csv)

      expect(response.header["Content-Disposition"]).to include("permit_applications_in_progress_")
    end

    it "includes the marked registrations" do
      get permit_applications_list_path(format: :csv)

      expect(response.body).to include("#{registration.reference},Waste is Us")
    end

    context "when the user's role has no access" do
      let(:user) { create(:user, :admin_team_user) }

      it "redirects to the permission denied page" do
        get permit_applications_list_path(format: :csv)

        expect(response).to redirect_to("/pages/permission")
      end
    end
  end
end
