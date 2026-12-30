# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Change History" do
  let(:registration) { create(:registration) }
  let(:user) { create(:user, role: :customer_service_adviser) }

  before do
    sign_in(user)
  end

  describe "GET /bo/registrations/:reference/change_history/", :versioning do
    context "when change history is present" do
      before do
        # Initial registration settings that will be ignored
        registration.update(placeholder: true)
        registration.update(reference: "WEX123", placeholder: false)
        # Registration change
        registration.update(contact_first_name: "Johnny", contact_last_name: "Smith", contact_position: "Manager")
      end

      it "renders the index template, returns a 200 response and includes the correct content" do
        get "/registrations/#{registration.reference}/change_history"

        aggregate_failures do
          expect(response).to render_template(:index)
          expect(response).to have_http_status(:ok)
          expect(response.body).to include("Change history")
          expect(response.body).to include("Johnny")
          expect(response.body).to include("Smith")
          expect(response.body).to include("Manager")
        end
      end
    end

    context "when exemptions have been deregistered and restored" do
      let(:admin_team_user) { build(:user, :admin_team_user) }
      let(:registration) do
        create(:registration, registration_exemptions: build_list(:registration_exemption, 3, :active))
      end

      before do
        registration.update(placeholder: true)
        registration.update(reference: "WEX123", placeholder: false)
      end

      context "when the whole registration is revoked and then restored" do
        before do
          DeregistrationService.new(admin_team_user, registration).deregister!(:revoke, "Revoked in error")
          RestorationService.new(admin_team_user, registration.reload).restore!("Restored after review")
        end

        it "records both changes against the registration" do
          get "/registrations/#{registration.reference}/change_history"

          aggregate_failures do
            expect(response).to have_http_status(:ok)
            expect(response.body).to include("Revoked<br/>registration")
            expect(response.body).not_to include("<strong>")
            expect(response.body).to include("Restored<br/>registration")
            expect(response.body).to include("Revoked in error")
            expect(response.body).to include("Restored after review")
          end
        end
      end

      context "when the exemptions were deregistered without saving a registration version" do
        before do
          PaperTrail.request(whodunnit: "previous_user@wex.gov.uk") { registration.registration_exemptions.each(&:revoke!) }
        end

        it "does not attribute the deregistration to a later change" do
          registration.reload.update(contact_first_name: "New", reason_for_change: "Typo")
          get "/registrations/#{registration.reference}/change_history"

          expect(response.body).to include("Typo")
          expect(response.body).not_to include("Revoked<br/>registration")
        end

        it "records the restoration" do
          RestorationService.new(admin_team_user, registration.reload).restore!("Restored after review")
          get "/registrations/#{registration.reference}/change_history"

          expect(response.body).to include("Restored<br/>registration")
          expect(response.body).to include("Restored after review")
        end
      end

      context "when the same reason is given each time" do
        before do
          travel_to(Date.new(2026, 3, 1)) { registration }
          travel_to(Date.new(2026, 3, 2)) { deregister_and_restore }
          travel_to(Date.new(2026, 3, 3)) { deregister_and_restore }
        end

        def deregister_and_restore
          DeregistrationService.new(admin_team_user, registration.reload).deregister!(:revoke, "Same reason")
          RestorationService.new(admin_team_user, registration.reload).restore!("Same reason")
        end

        it "shows the date of each change" do
          get "/registrations/#{registration.reference}/change_history"

          expect(response.body.scan("02 March 2026").length).to eq(2)
          expect(response.body.scan("03 March 2026").length).to eq(2)
        end
      end

      context "when the registration is edited and then revoked" do
        before do
          registration.update(contact_first_name: "New", reason_for_change: "Typo")
          DeregistrationService.new(admin_team_user, registration).deregister!(:revoke, "Enforcement action")
        end

        it "shows the reason for each change" do
          get "/registrations/#{registration.reference}/change_history"

          expect(response.body).to include("Typo")
          expect(response.body).to include("Enforcement action")
        end
      end

      context "when the registration is revoked after a self-service edit" do
        before do
          edit_registration = WasteExemptionsEngine::FrontOfficeEditRegistration.create!(reference: registration.reference)
          edit_registration.update!(contact_first_name: "New")
          allow(WasteExemptionsEngine::RegistrationEditConfirmationEmailService).to receive(:run)
          WasteExemptionsEngine::FrontOfficeEditCompletionService.run(edit_registration:)

          DeregistrationService.new(admin_team_user, registration.reload).deregister!(:revoke, "Enforcement action")
        end

        it "records the deregistration" do
          get "/registrations/#{registration.reference}/change_history"

          expect(response.body).to include("Revoked<br/>registration")
          expect(response.body).to include("Enforcement action")
        end
      end

      context "when a single exemption is ceased" do
        let(:registration_exemption) { registration.registration_exemptions.first }

        before do
          DeregistrationService.new(admin_team_user, registration_exemption).deregister!(:cease, "No longer needed")
        end

        it "records the exemption and its site location" do
          get "/registrations/#{registration.reference}/change_history"

          aggregate_failures do
            expect(response).to have_http_status(:ok)
            expect(response.body).to include("Location")
            expect(response.body).to include("Ceased<br/>#{registration_exemption.exemption.code}")
            expect(response.body).to include(registration.site_address.grid_reference)
            expect(response.body).to include("No longer needed")
          end
        end
      end
    end

    context "when no changes made to registration apart from initial creation" do
      it "renders the index template, returns a 200 response and includes the correct content" do
        get "/registrations/#{registration.reference}/change_history"

        expect(response).to render_template(:index)
        expect(response).to have_http_status(:ok)
        expect(response.body).to include("Change history")
        expect(response.body).not_to include("System")
      end
    end

    context "when user has no access or registration does not exist" do
      it "redirects to the permissions page" do
        get "/registrations/NOT-EXISTING/change_history"

        expect(response).to redirect_to("/pages/permission")
      end
    end
  end
end
