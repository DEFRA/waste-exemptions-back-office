# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Payment details" do
  def charge_breakdown_rows
    response.parsed_body.css("table.govuk-table").first.css("tbody tr").map do |row|
      row.css("td").map { |cell| cell.text.squish }
    end
  end

  shared_examples "a correct charges table headers" do
    it { expect(response).to have_http_status(:ok) }

    it { expect(response.body).to include I18n.t("#{i18n_page}.heading", reference: registration.reference) }

    # charges
    it { expect(response.body).to include I18n.t("#{i18n_charge_breakdown_section}.heading") }
  end

  shared_examples "a correct charge breakdown headers" do
    it "includes the expected charges table headers" do
      aggregate_failures do
        expect(response.body).to include I18n.t("#{i18n_charge_breakdown_section}.headers.date")
        expect(response.body).to include I18n.t("#{i18n_charge_breakdown_section}.headers.breakdown")
        expect(response.body).to include I18n.t("#{i18n_charge_breakdown_section}.headers.amount")
      end
    end

    it { expect(response.body).to include I18n.t("#{i18n_charge_breakdown_section}.registration_charge_label") }
    it { expect(response.body).to include I18n.t("#{i18n_charge_breakdown_section}.total_charge_label") }
  end

  shared_examples "a correct charge adjustment section details" do
    it { expect(response.body).to include I18n.t("#{i18n_details_section}.charge_adjustments.heading") }

    it "includes the expected charge adjustments table headers" do
      aggregate_failures do
        expect(response.body).to include I18n.t("#{i18n_details_section}.charge_adjustments.headers.date")
        expect(response.body).to include I18n.t("#{i18n_details_section}.charge_adjustments.headers.type")
        expect(response.body).to include I18n.t("#{i18n_details_section}.charge_adjustments.headers.comments")
        expect(response.body).to include I18n.t("#{i18n_details_section}.charge_adjustments.headers.amount")
      end
    end
  end

  shared_examples "a correct payment section details" do
    it { expect(response.body).to include I18n.t("#{i18n_details_section}.payments.heading") }

    it "includes the expected payments table headers" do
      aggregate_failures do
        expect(response.body).to include I18n.t("#{i18n_details_section}.payments.headers.date")
        expect(response.body).to include I18n.t("#{i18n_details_section}.payments.headers.reference")
        expect(response.body).to include I18n.t("#{i18n_details_section}.payments.headers.type")
        expect(response.body).to include I18n.t("#{i18n_details_section}.payments.headers.amount")
      end
    end

    it "includes payment details" do
      expect(response.body).to include account.payments.success.first.reference
    end
  end

  shared_examples "a correct refunds section details" do
    it { expect(response.body).to include I18n.t("#{i18n_details_section}.refunds.heading") }

    it "includes the expected refund table headers" do
      aggregate_failures do
        expect(response.body).to include I18n.t("#{i18n_details_section}.refunds.headers.date")
        expect(response.body).to include I18n.t("#{i18n_details_section}.refunds.headers.reference")
        expect(response.body).to include I18n.t("#{i18n_details_section}.refunds.headers.comments")
        expect(response.body).to include I18n.t("#{i18n_details_section}.refunds.headers.status")
        expect(response.body).to include I18n.t("#{i18n_details_section}.refunds.headers.amount")
      end
    end
  end

  shared_examples "a correct balance section details" do
    it { expect(response.body).to include I18n.t("#{i18n_details_section}.balance.heading") }
    it { expect(response.body).to include I18n.t("#{i18n_details_section}.balance.amount") }
    it { expect(response.body).to include (registration.account.balance / 100).round(2).to_s }
  end

  shared_examples "a separated no-charge exemption row" do
    let(:user) { create(:user) }
    let(:chargeable_band) { create(:band) }
    let(:no_charge_band) do
      create(
        :band,
        initial_compliance_charge: build(:charge, :initial_compliance_charge, charge_amount: 0),
        additional_compliance_charge: build(:charge, :additional_compliance_charge, charge_amount: 0)
      )
    end
    let(:charged_exemption) { create(:exemption, code: "U1", band: chargeable_band) }
    let(:no_charge_exemption) { create(:exemption, code: "T28", band: no_charge_band) }
    let(:account) { create(:account) }
    let(:registration) do
      multisite ? create(:registration, :multisite_complete, account:) : create(:registration, account:)
    end
    let(:site_count) { multisite ? 3 : 1 }
    let(:expected_chargeable_row_label) { multisite ? "U1 x [3]" : "U1" }
    let(:expected_no_charge_row_label) { multisite ? "T28 x [3]" : "T28" }
    let(:unexpected_combined_row_label) do
      multisite ? "T28, U1 x [#{site_count}]" : "T28, U1"
    end
    let(:order) do
      create(
        :order,
        order_owner: account,
        exemptions: [charged_exemption, no_charge_exemption],
        charge_detail: build(
          :charge_detail,
          registration_charge_amount: 2500,
          site_count:,
          band_charge_details: [
            build(
              :band_charge_detail,
              band: chargeable_band,
              initial_compliance_charge_amount: 5000,
              additional_compliance_charge_amount: 0
            ),
            build(
              :band_charge_detail,
              band: no_charge_band,
              initial_compliance_charge_amount: 0,
              additional_compliance_charge_amount: 0
            )
          ]
        )
      )
    end

    before do
      order
      sign_in(user)

      get registration_payment_details_path(registration.reference)
    end

    it "shows the no-charge exemption on a separate zero-value row" do
      breakdowns = charge_breakdown_rows.pluck(-2)
      no_charge_row = charge_breakdown_rows.find { |row| row[-2] == expected_no_charge_row_label }

      expect(breakdowns).to include(expected_chargeable_row_label, expected_no_charge_row_label)
      expect(breakdowns).not_to include(unexpected_combined_row_label)
      expect(no_charge_row).to eq([expected_no_charge_row_label, "£0.00"])
    end
  end

  describe "GET /registrations/:reference/payment_details" do
    let(:registration) { create(:registration, account: create(:account, :with_order, :with_payment)) }
    let(:account) { registration.account }
    let(:order) { account.orders.first }
    let(:i18n_page) { ".payment_details.index" }
    let(:i18n_actions_section) { "#{i18n_page}.actions_section" }

    context "when a valid user is not signed in" do
      before { sign_out(create(:user)) }

      it "redirects to the sign-in page" do
        get registration_payment_details_path(registration.reference)

        expect(response).to redirect_to(new_user_session_path)
      end
    end

    context "when a valid user is signed in" do
      let(:user) { create(:user) }

      before do
        sign_in(user)
        get registration_payment_details_path(registration.reference)
      end

      it "renders the show template" do
        expect(response).to render_template(:index)
      end

      it "includes the correct reference" do
        expect(response.body).to include(registration.reference)
      end

      context "for the details section when registration is single-site" do
        let(:i18n_details_section) { "#{i18n_page}.details_section" }
        let(:i18n_charge_breakdown_section) { ".payment_details.charge_breakdown.details_section.charges" }

        # charges
        it_behaves_like "a correct charges table headers"

        # charge breakdown
        it_behaves_like "a correct charge breakdown headers"

        it "includes charge details" do
          expected_exemption_codes = order.exemptions.pluck(:code).sort
          expect(response.body).to include expected_exemption_codes.join(", ")
        end

        # charge adjustments
        it_behaves_like "a correct charge adjustment section details"

        # payments
        it_behaves_like "a correct payment section details"

        # refunds
        it_behaves_like "a correct refunds section details"

        # balance
        it_behaves_like "a correct balance section details"
      end

      context "for the details section when registration is multi-site" do
        let(:i18n_details_section) { "#{i18n_page}.details_section" }
        let(:registration) { create(:registration, :multisite_complete, account: create(:account, :with_order, :with_payment)) }
        let(:i18n_charge_breakdown_section) { ".payment_details.charge_breakdown.details_section.charges" }

        # charges
        it_behaves_like "a correct charges table headers"

        # charge breakdown
        it_behaves_like "a correct charge breakdown headers"

        it "includes charge details with number of sites" do
          expected_exemption_codes = order.exemptions.pluck(:code).sort
          expect(response.body).to include "#{expected_exemption_codes.join(', ')} x [#{order.charge_detail.site_count}]"
        end

        # charge adjustments
        it_behaves_like "a correct charge adjustment section details"

        # payments
        it_behaves_like "a correct payment section details"

        # refunds
        it_behaves_like "a correct refunds section details"

        # balance
        it_behaves_like "a correct balance section details"
      end

      it { expect(response.body).to include I18n.t("#{i18n_actions_section}.heading", reference: registration.reference) }

    end

    describe "reverse payment link" do
      let(:payment) do
        create(:payment,
               payment_type: WasteExemptionsEngine::Payment::PAYMENT_TYPE_BANK_TRANSFER,
               payment_status: "success",
               account:)
      end

      before do
        sign_in(user)

        account.payments << payment

        get registration_payment_details_path(registration.reference)
      end

      context "when user does not have reverse_payment permission" do
        let(:user) { create(:user, :data_viewer) }

        it "does not display the reverse payment link" do
          expect(response.body).not_to include(I18n.t("#{i18n_actions_section}.links.reverse_payment"))
        end
      end

      context "when user has reverse_payment permission" do
        let(:user) { create(:user, :developer) }

        it "displays the reverse payment link" do
          expect(response.body).to include(I18n.t("#{i18n_actions_section}.links.reverse_payment"))
        end
      end
    end

    describe "refund payment link" do
      let(:payment) do
        create(:payment,
               payment_type: WasteExemptionsEngine::Payment::PAYMENT_TYPE_BANK_TRANSFER,
               payment_status: "success",
               account:)
      end

      before do
        sign_in(user)

        account.payments << payment

        get registration_payment_details_path(registration.reference)
      end

      context "when user does not have refund_payment permission" do
        let(:user) { create(:user) }

        it "does not display the refund payment link" do
          expect(response.body).not_to include(I18n.t("#{i18n_actions_section}.links.record_refund"))
        end
      end

      context "when user has refund_payment permission" do
        let(:user) { create(:user, :developer) }

        it "displays the refund payment link" do
          expect(response.body).to include(I18n.t("#{i18n_actions_section}.links.record_refund"))
        end
      end
    end

    describe "refund card payment link" do
      let(:payment) do
        create(:payment, :success,
               payment_type: WasteExemptionsEngine::Payment::PAYMENT_TYPE_GOVPAY,
               govpay_id: "govpay-payment-id",
               account:)
      end

      before do
        sign_in(user)

        account.payments << payment

        get registration_payment_details_path(registration.reference)
      end

      context "when user does not have refund_card_payment permission" do
        let(:user) { create(:user, :developer) }

        it "does not display the refund card payment link" do
          expect(response.body).not_to include(I18n.t("#{i18n_actions_section}.links.refund_card_payment"))
        end
      end

      context "when user has refund_card_payment permission" do
        let(:user) { create(:user, :admin_team_lead) }

        it "displays the refund card payment link" do
          expect(response.body).to include(I18n.t("#{i18n_actions_section}.links.refund_card_payment"))
        end
      end
    end

    describe "increase or decrease a charge link" do
      before do
        sign_in(user)

        get registration_payment_details_path(registration.reference)
      end

      context "when user does not have add_charge_adjustment permission" do
        let(:user) { create(:user, :data_viewer) }

        it "does not display the increase or decrease a charge link" do
          expect(response.body).not_to include(I18n.t("#{i18n_actions_section}.links.charge_adjustment"))
        end
      end

      context "when user has add_charge_adjustment permission" do
        let(:user) { create(:user, :developer) }

        it "displays the increase or decrease a charge link" do
          expect(response.body).to include(I18n.t("#{i18n_actions_section}.links.charge_adjustment"))
        end
      end
    end

    context "when a single-site order mixes charged and no-charge exemptions" do
      let(:multisite) { false }

      it_behaves_like "a separated no-charge exemption row"
    end

    context "when a multi-site order mixes charged and no-charge exemptions" do
      let(:multisite) { true }

      it_behaves_like "a separated no-charge exemption row"
    end
  end
end
