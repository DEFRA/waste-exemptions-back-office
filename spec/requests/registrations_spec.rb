# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Registrations" do
  let(:registration) { create(:registration) }

  describe "GET /registrations/:reference" do
    context "when a user is signed in" do
      before { sign_in(create(:user)) }

      it "renders the show template and includes the correct reference" do
        get "/registrations/#{registration.reference}"

        expect(response).to render_template(:show)
        expect(response.body).to include(registration.reference)
      end

      it "does not show applicant details on the details page" do
        get "/registrations/#{registration.reference}"

        expect(response.body).not_to include("Applicant details")
        expect(response.body).not_to include(registration.applicant_email)
      end

      it "includes the correct back link" do
        search_terms = { term: "foo", filter: "registrations", page: "2" }
        get "/registrations/#{registration.reference}", params: search_terms

        expect(response.body).to include("Back to search results")

        root_path_with_search_terms = root_path(search_terms).gsub("&", "&amp;")
        expect(response.body).to include(root_path_with_search_terms)
      end

      it "shows the single site count as a link in the sites row" do
        get "/registrations/#{registration.reference}"

        aggregate_failures do
          expect(response.body).to include("Site location(s)")
          expect(response.body).to include(%(href="/registrations/#{registration.reference}/sites">1 site</a>))
          expect(response.body).not_to include("See sites")
        end
      end

      it "shows the registration status without a heading suffix for an active registration" do
        get "/registrations/#{registration.reference}"

        aggregate_failures do
          expect(response.body).to include("Registration status")
          expect(response.body).to include("Active")
          expect(response.body).to include("Registration details for #{registration.reference}")
          expect(response.body).not_to include("Registration details for #{registration.reference} (")
        end
      end

      it "shows the status and the date it happened for a ceased registration" do
        ceased_registration = create(
          :registration,
          registration_exemptions: build_list(:registration_exemption, 1, :ceased,
                                              deregistered_at: Date.new(2026, 10, 23))
        )

        get "/registrations/#{ceased_registration.reference}"

        aggregate_failures do
          expect(response.body).to include("Ceased (23 October 2026)")
          expect(response.body).to include("Registration details for #{ceased_registration.reference} (Ceased)")
        end
      end

      it "labels an active registration with an outstanding charge as pending payment" do
        registration.account.orders.create!(
          charge_detail: build(:charge_detail, registration_charge_amount: 129_200, band_charge_details: [])
        )

        get "/registrations/#{registration.reference}"

        aggregate_failures do
          expect(response.body).to include("Active - pending payment")
          expect(response.body).to include("Registration details for #{registration.reference} (Pending payment)")
        end
      end

      it "labels a registration waiting for payment as inactive" do
        pending_registration = create(:registration, registration_exemptions: build_list(:registration_exemption, 1, :pending))

        get "/registrations/#{pending_registration.reference}"

        aggregate_failures do
          expect(response).to have_http_status(:ok)
          expect(response.body).to include("Registration details for #{pending_registration.reference} (Inactive - payment pending)")
          expect(response.body).to include("(created on #{Time.zone.today.strftime('%-d %B %Y')})")
        end
      end

      it "pluralises the linked site count for multisite registrations" do
        multisite_registration = create(:registration, :multisite_complete)

        get "/registrations/#{multisite_registration.reference}"

        expect(response.body).to include(
          %(href="/registrations/#{multisite_registration.reference}/sites">#{multisite_registration.site_addresses.count} sites</a>)
        )
      end
    end

    context "when a valid user is not signed in" do
      before { sign_out(create(:user)) }

      it "redirects to the sign-in page" do
        get "/registrations/#{registration.id}"

        expect(response).to redirect_to(new_user_session_path)
      end
    end
  end

  describe "PATCH /registrations/:reference/mark_as_legacy_bulk" do
    let(:resource) { create(:registration) }

    context "when a valid user is not signed in" do
      before do
        sign_out(create(:user))
        patch "/registrations/#{resource.reference}/mark_as_legacy_bulk"
      end

      it { expect(response).to redirect_to(new_user_session_path) }
    end

    context "when a qualified user is signed in" do
      before { sign_in(create(:user, role: :developer)) }

      it "updates the is_legacy_bulk attribute" do
        expect { patch "/registrations/#{resource.reference}/mark_as_legacy_bulk" }
          .to change { resource.reload.is_legacy_bulk }.to true
      end

      it "returns to the registration details page" do
        patch "/registrations/#{resource.reference}/mark_as_legacy_bulk"

        expect(response).to redirect_to "/registrations/#{resource.reference}"
      end

      it "shows a flash message" do
        patch "/registrations/#{resource.reference}/mark_as_legacy_bulk"
        follow_redirect!

        expect(response.body).to include I18n.t("registrations.marked_as_legacy_bulk")
      end
    end
  end

  describe "PATCH /registrations/:reference/mark_as_legacy_linear" do
    let(:resource) { create(:registration) }

    context "when a valid user is not signed in" do
      before do
        sign_out(create(:user))
        patch "/registrations/#{resource.reference}/mark_as_legacy_linear"
      end

      it { expect(response).to redirect_to(new_user_session_path) }
    end

    context "when a qualified user is signed in" do
      before { sign_in(create(:user, role: :developer)) }

      it "updates the is_linear attribute" do
        expect { patch "/registrations/#{resource.reference}/mark_as_legacy_linear" }
          .to change { resource.reload.is_linear }.to true
      end

      it "returns to the registration details page" do
        patch "/registrations/#{resource.reference}/mark_as_legacy_linear"

        expect(response).to redirect_to "/registrations/#{resource.reference}"
      end

      it "shows a flash message" do
        patch "/registrations/#{resource.reference}/mark_as_legacy_linear"
        follow_redirect!

        expect(response.body).to include I18n.t("registrations.marked_as_legacy_linear")
      end
    end
  end

  describe "GET /registrations/linear" do
    before { registration.update(is_linear: true) }

    context "when a user is signed in" do
      before { sign_in(create(:user)) }

      it "renders the linear template and includes the correct header" do
        get "/registrations/linear"

        expect(response).to render_template(:linear)
        expect(response.body).to include("Linear registrations")
      end

      it "includes the correct back link" do
        get "/registrations/linear"

        expect(response.body).to include("Back")
        expect(response.body).to include(root_path)
      end

      it "includes linear registrations" do
        get "/registrations/linear"

        expect(response.body).to include(registration.reference)
      end

      it "includes pagination controls" do
        get "/registrations/linear"

        expect(response.body).to include("Pagination")
      end

      it "paginates the results" do
        allow(Kaminari.config).to receive(:default_per_page).and_return(2)

        create_list(:registration, 3, is_linear: true)

        get "/registrations/linear"

        expect(response.body).to include(WasteExemptionsEngine::Registration.first.reference)
        expect(response.body).to include("Showing 1 &ndash; 2 of 4 results")
        expect(response.body).to include("Next")
        expect(response.body).not_to include("Prev")

        get "/registrations/linear?page=2"

        expect(response.body).to include(WasteExemptionsEngine::Registration.last.reference)
        expect(response.body).to include("Showing 3 &ndash; 4 of 4 results")
        expect(response.body).not_to include("Next")
        expect(response.body).to include("Prev")
      end
    end

    context "when a valid user is not signed in" do
      before { sign_out(create(:user)) }

      it "redirects to the sign-in page" do
        get "/registrations/linear"

        expect(response).to redirect_to(new_user_session_path)
      end
    end
  end
end
