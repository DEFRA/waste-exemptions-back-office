# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Sites" do
  let(:user) { create(:user, role: :customer_service_adviser) }

  before { sign_in(user) }

  shared_examples "renders the index template and returns a 200 response" do
    before { get "/registrations/#{registration.reference}/sites" }

    it { expect(response).to render_template(:index) }
    it { expect(response).to have_http_status(:ok) }
  end

  shared_examples "includes the correct content" do
    before { get "/registrations/#{registration.reference}/sites" }

    it { expect(response.body).to include("Waste operation sites") }
    it { expect(response.body).to include(site_address.reference) }
    it { expect(response.body).to include(site_address.grid_reference) }
    it { expect(response.body).to include(site_address.description) }
    it { expect(response.body).to include(site_address.area.to_s) }
    it { expect(response.body).to include(site_address.site_status.capitalize) }
    it { expect(response.body).to include(site_address.ceased_or_revoked_exemptions) }
  end

  describe "GET /bo/registrations/:reference/sites/" do
    context "when registration is single-site" do
      let(:registration) { create(:registration) }
      let(:site_address) { registration.site_address }

      it_behaves_like "renders the index template and returns a 200 response"
      it_behaves_like "includes the correct content"
    end

    context "when registration is waiting for payment" do
      let(:registration) { create(:registration, registration_exemptions: build_list(:registration_exemption, 1, :pending)) }

      before { registration.registration_exemptions.first.update!(address: registration.site_address) }

      it "shows the site as inactive" do
        get "/registrations/#{registration.reference}/sites"

        expect(response.body).to include("Inactive - payment pending")
      end
    end

    context "when registration is multi-site" do
      let(:registration) { create(:registration, :multisite_complete) }
      let(:site_address) { registration.site_addresses.first }

      it_behaves_like "renders the index template and returns a 200 response"
      it_behaves_like "includes the correct content"

      it "paginates the results" do
        registration = create(:registration, :multisite_complete, addresses: [])

        get "/registrations/#{registration.reference}/sites"

        expect(response.body).to include("Waste operation sites")
        expect(response.body).to include("Showing 1 &ndash; 20 of 30 results")
        expect(response.body).to include("Next")
        expect(response.body).not_to include("Prev")

        get "/registrations/#{registration.reference}/sites?sites_page=2"

        expect(response.body).to include("Waste operation sites")
        expect(response.body).to include("Showing 21 &ndash; 30 of 30 results")
        expect(response.body).not_to include("Next")
        expect(response.body).to include("Prev")
      end

      it "ignores the global page parameter from registrations pagination" do
        registration = create(:registration, :multisite_complete, addresses: [])

        get "/registrations/#{registration.reference}/sites", params: { page: "2" }

        expect(response.body).to include("Waste operation sites")
        expect(response.body).to include("Showing 1 &ndash; 20 of 30 results")
      end
    end
  end
end
