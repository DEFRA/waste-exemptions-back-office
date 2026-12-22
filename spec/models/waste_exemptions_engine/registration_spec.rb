# frozen_string_literal: true

require "rails_helper"

RSpec.describe WasteExemptionsEngine::Registration do
  subject(:registration) { build(:registration) }

  let(:matching_registration) { create(:registration) }
  let(:non_matching_registration) { create(:registration) }

  describe ".renewals" do
    it "returns registrations that are renewals of older registrations" do
      registration = create(:registration)
      renewal = create(:registration, referring_registration: registration)

      result = described_class.renewals

      expect(result).to include(renewal)
      expect(result).not_to include(registration)
    end
  end

  describe ".contact_email_present" do
    let(:registration) { create(:registration) }

    it "returns registrations with a contact email" do
      registration.update(contact_email: "test@example.com")

      result = described_class.contact_email_present

      expect(result).to include(registration)
    end

    [nil, ""].each do |blank_email|
      it "does not return registrations with a contact email of #{blank_email.inspect}" do
        registration.update(contact_email: blank_email)

        result = described_class.contact_email_present

        expect(result).not_to include(registration)
      end
    end
  end

  describe ".contact_email_not_present" do
    let(:registration) { create(:registration) }

    [nil, ""].each do |blank_email|
      it "returns registrations with a contact email of #{blank_email.inspect}" do
        registration.update(contact_email: blank_email)

        result = described_class.contact_email_not_present

        expect(result).to include(registration)
      end
    end

    it "does not return registrations with a contact email" do
      registration.update(contact_email: "test@example.com")

      result = described_class.contact_email_not_present

      expect(result).not_to include(registration)
    end
  end

  describe ".with_current_exemptions" do
    it "returns registrations with at least one active, unexpired exemption" do
      registration = create(:registration,
                            registration_exemptions: [build(:registration_exemption, :active),
                                                      build(:registration_exemption, :ceased)])

      result = described_class.with_current_exemptions

      expect(result).to include(registration)
    end

    it "does not return registrations with no current exemptions" do
      registration = create(:registration, registration_exemptions: [build(:registration_exemption, :active,
                                                                           expires_on: Time.zone.yesterday)])

      result = described_class.with_current_exemptions

      expect(result).not_to include(registration)
    end

    it "returns each registration once regardless of how many current exemptions it has" do
      registration = create(:registration,
                            registration_exemptions: build_list(:registration_exemption, 3, :active))

      result = described_class.with_current_exemptions

      expect(result.where(id: registration.id).count).to eq(1)
    end
  end

  describe ".site_address_is_not_nccc" do
    let(:registration) { create(:registration, :site_uses_address) }

    it "returns registrations that don't have the NCCC postcode in the site address" do
      registration.site_address.update(postcode: "AA1 1AA")

      result = described_class.site_address_is_not_nccc

      expect(result).to include(registration)
    end

    it "does not return registrations that do have the NCCC postcode in the site address" do
      registration.site_address.update(postcode: "S9 4WF")

      result = described_class.site_address_is_not_nccc

      expect(result).not_to include(registration)
    end
  end

  describe ".linear" do
    let(:registration) { create(:registration) }

    it "returns registrations where is_linear is set to TRUE" do
      registration.update(is_linear: true)

      result = described_class.linear
      expect(result).to include(registration)
    end

    it "does not return registrations where is_linear is not set to TRUE" do
      registration.update(is_linear: false)

      result = described_class.linear
      expect(result).not_to include(registration)
    end
  end

  describe "#linear?" do
    let(:registration) { create(:registration) }

    it "returns true when is_linear is set to TRUE" do
      registration.update(is_linear: true)
      expect(registration).to be_linear
    end

    it "returns false when is_linear is not set to TRUE" do
      registration.update(is_linear: false)
      expect(registration).not_to be_linear
    end
  end

  describe "#restorable?" do
    %w[ceased revoked].each do |state|
      context "when the registration is #{state}" do
        let(:registration) { create(:registration, registration_exemptions: build_list(:registration_exemption, 2, state: state)) }

        it { expect(registration).to be_restorable }
      end
    end

    %w[active expired].each do |state|
      context "when the registration is #{state}" do
        let(:registration) { create(:registration, registration_exemptions: build_list(:registration_exemption, 2, state: state)) }

        it { expect(registration).not_to be_restorable }
      end
    end
  end

  describe "#previously_deregistered_exemptions?" do
    let(:registration) { create(:registration, registration_exemptions: build_list(:registration_exemption, 3, state: :active)) }

    context "when all of the exemptions were deregistered at the same time" do
      before { registration.registration_exemptions.each(&:revoke!) }

      it { expect(registration).not_to be_previously_deregistered_exemptions }
    end

    context "when an exemption was deregistered before the rest" do
      before do
        registration.registration_exemptions.first.update!(state: "ceased", deregistered_at: 1.month.ago)
        registration.registration_exemptions.drop(1).each(&:revoke!)
      end

      it { expect(registration).to be_previously_deregistered_exemptions }
    end

    context "when there are no deregistered exemptions" do
      it { expect(registration).not_to be_previously_deregistered_exemptions }
    end
  end

  describe "#renewable?" do

    before do
      allow(WasteExemptionsEngine.configuration)
        .to receive_messages(renewal_window_before_expiry_in_days: 28, renewal_window_after_expiry_in_days: 30)
    end

    let(:registration_exemption) { build(:registration_exemption, expires_on: expires_on, state: state) }
    let(:registration) { create(:registration, registration_exemptions: [registration_exemption]) }

    context "when the registration is in a renewal window and renewal state" do
      let(:expires_on) { 10.days.from_now }
      let(:state) { "active" }

      it "returns true" do
        expect(registration).to be_renewable
      end
    end

    context "when the registration is not in a renewal window" do
      let(:expires_on) { 50.days.from_now }
      let(:state) { "active" }

      it "returns false" do
        expect(registration).not_to be_renewable
      end
    end

    context "when the registration is not in a renewal state" do
      let(:expires_on) { 10.days.from_now }
      let(:state) { "ceased" }

      it "returns false" do
        expect(registration).not_to be_renewable
      end
    end
  end

  describe "#in_renewable_state?" do

    let(:registration_exemption) { build(:registration_exemption, state: state) }
    let(:registration) { create(:registration, registration_exemptions: [registration_exemption]) }

    before do
      allow(registration).to receive(:state).and_return(state)
    end

    context "when the state is active" do
      let(:state) { "active" }

      it "returns true" do
        expect(registration).to be_in_renewable_state
      end
    end

    context "when the state is expired" do
      let(:state) { "expired" }

      it "returns true" do
        expect(registration).to be_in_renewable_state
      end
    end

    context "when the state is not expired nor active" do
      let(:state) { "ceased" }

      it "returns false" do
        expect(registration).not_to be_in_renewable_state
      end
    end
  end

  describe "#search_registration_and_relations" do
    let(:term) { nil }
    let(:scope) { described_class.search_registration_and_relations(term) }

    context "when the search term is an applicant_email" do
      let(:term) { matching_registration.applicant_email }

      it "does not return registrations based on applicant email" do
        expect(scope).not_to include(matching_registration)
      end

      it "does not return others" do
        expect(scope).not_to include(non_matching_registration)
      end

      context "when the search term is in the wrong case" do
        let(:term) { matching_registration.applicant_email.upcase }

        it "still does not return matching results" do
          expect(scope).not_to include(matching_registration)
        end
      end
    end

    context "when the search is a phone number" do
      context "when searching applicant number" do
        it_behaves_like "searching phone number attribute", :applicant_phone
      end

      context "when searching contact number" do
        it_behaves_like "searching phone number attribute", :contact_phone
      end
    end

    context "when the search term is an applicant_first_name" do
      let(:term) { matching_registration.applicant_first_name }

      it "does not return registrations based on applicant name" do
        expect(scope).not_to include(matching_registration)
      end

      it "does not return others" do
        expect(scope).not_to include(non_matching_registration)
      end
    end

    context "when the search term is an applicant_last_name" do
      let(:term) { matching_registration.applicant_last_name }

      it "does not return registrations based on applicant name" do
        expect(scope).not_to include(matching_registration)
      end

      it "does not return others" do
        expect(scope).not_to include(non_matching_registration)
      end
    end

    context "when the search term is an applicant's full name" do
      let(:term) { "#{matching_registration.applicant_first_name} #{matching_registration.applicant_last_name}" }

      it "does not return registrations based on applicant name" do
        expect(scope).not_to include(matching_registration)
      end

      it "does not return others" do
        expect(scope).not_to include(non_matching_registration)
      end
    end

    context "when the search term is an contact_email" do
      let(:term) { matching_registration.contact_email }

      it "returns registrations with a matching reference" do
        expect(scope).to include(matching_registration)
      end

      it "does not return others" do
        expect(scope).not_to include(non_matching_registration)
      end
    end

    context "when the search term is an contact_first_name" do
      let(:term) { matching_registration.contact_first_name }

      it "returns registrations with a matching contact name" do
        expect(scope).to include(matching_registration)
      end

      it "does not return others" do
        expect(scope).not_to include(non_matching_registration)
      end
    end

    context "when the search term is an contact_last_name" do
      let(:term) { matching_registration.contact_last_name }

      it "returns registrations with a matching contact name" do
        expect(scope).to include(matching_registration)
      end

      it "does not return others" do
        expect(scope).not_to include(non_matching_registration)
      end
    end

    context "when the search term is an contact's full name" do
      let(:term) { "#{matching_registration.contact_first_name} #{matching_registration.contact_last_name}" }

      it "returns registrations with a matching contact name" do
        expect(scope).to include(matching_registration)
      end

      it "does not return others" do
        expect(scope).not_to include(non_matching_registration)
      end
    end

    context "when the search term is an operator_name" do
      let(:term) { matching_registration.operator_name }

      it "returns registrations with a matching operator name" do
        expect(scope).to include(matching_registration)
      end

      it "does not return others" do
        expect(scope).not_to include(non_matching_registration)
      end

      context "when the search term is a partial operator_name" do
        let(:term) { matching_registration.operator_name[0, 5] }

        it "returns registrations with a matching operator name" do
          expect(scope).to include(matching_registration)
        end
      end
    end

    context "when the search term is a reference" do
      let(:term) { matching_registration.reference }

      it "returns registrations with a matching reference" do
        expect(scope).to include(matching_registration)
      end

      it "does not return others" do
        expect(scope).not_to include(non_matching_registration)
      end
    end

    context "when the search term is a related address's postcode" do
      context "when the address is a site address" do
        let(:site_address) { matching_registration.site_address }
        let(:term) { site_address.postcode }

        it "is included in the scope" do
          expect(scope).to include(matching_registration)
        end
      end

      context "when the address is a contact address" do
        let(:contact_address) { matching_registration.contact_address }
        let(:term) { contact_address.postcode }

        it "is included in the scope" do
          expect(scope).to include(matching_registration)
        end
      end

      context "when the address is an operator address" do
        let(:operator_address) { matching_registration.operator_address }
        let(:term) { operator_address.postcode }

        it "is included in the scope" do
          expect(scope).to include(matching_registration)
        end
      end

      it "does not return others" do
        expect(scope).not_to include(non_matching_registration)
      end
    end

    context "when the search term is a related person's name" do
      let(:matching_registration) { create(:registration, :partnership) }
      let(:non_matching_registration) { create(:registration, :partnership) }
      let(:term) do
        person = matching_registration.people.first
        "#{person.first_name} #{person.last_name}"
      end

      it "returns registrations with a matching person" do
        expect(scope).to include(matching_registration)
      end

      it "does not return others" do
        expect(scope).not_to include(non_matching_registration)
      end
    end

    context "when a registration is a placeholder" do
      let(:placeholder_registration) { create(:registration, placeholder: true) }
      let(:term) { placeholder_registration.reference }

      it "does not return placeholder registrations" do
        expect(scope).not_to include(placeholder_registration)
      end
    end
  end

  describe "#active?" do

    let(:registration_exemption) { build(:registration_exemption, state: exemption_state) }
    let(:registration) { create(:registration, registration_exemptions: [registration_exemption]) }

    context "when the state is :active" do
      let(:exemption_state) { "active" }

      it "returns `true`" do
        expect(registration.active?).to be true
      end
    end

    %w[ceased revoked expired].each do |state|
      context "when the state is :#{state}" do

        let(:exemption_state) { state }

        it "returns `false`" do
          expect(registration.active?).to be false
        end
      end
    end
  end

  describe "#pending_payment?" do
    let(:registration) { create(:registration, registration_exemptions: [build(:registration_exemption, :active)]) }

    context "when the account still owes money" do
      before { allow(registration.account).to receive(:balance).and_return(-1_000) }

      it "returns `true`" do
        expect(registration.pending_payment?).to be true
      end
    end

    context "when the account is paid up" do
      before { allow(registration.account).to receive(:balance).and_return(0) }

      it "returns `false`" do
        expect(registration.pending_payment?).to be false
      end
    end

    context "when there is no account" do
      before { registration.account = nil }

      it "returns `false`" do
        expect(registration.pending_payment?).to be false
      end
    end

    context "when the registration is not active" do
      let(:registration) { create(:registration, registration_exemptions: [build(:registration_exemption, :ceased)]) }

      before { allow(registration.account).to receive(:balance).and_return(-1_000) }

      it "returns `false`" do
        expect(registration.pending_payment?).to be false
      end
    end
  end

  describe "#deregistered_on" do
    let(:registration) { create(:registration, registration_exemptions: registration_exemptions) }

    context "when the registration is ceased" do
      let(:registration_exemptions) do
        [
          build(:registration_exemption, :ceased, deregistered_at: Date.new(2026, 10, 20)),
          build(:registration_exemption, :ceased, deregistered_at: Date.new(2026, 10, 23))
        ]
      end

      it "returns the most recent deregistration date" do
        expect(registration.deregistered_on).to eq Date.new(2026, 10, 23)
      end
    end

    context "when the registration is revoked and some exemptions were ceased earlier" do
      let(:registration_exemptions) do
        [
          build(:registration_exemption, :ceased, deregistered_at: Date.new(2026, 10, 20)),
          build(:registration_exemption, :revoked, deregistered_at: Date.new(2026, 10, 23))
        ]
      end

      it "returns the date the exemptions matching the registration state were deregistered" do
        expect(registration.deregistered_on).to eq Date.new(2026, 10, 23)
      end
    end

    context "when the registration is active" do
      let(:registration_exemptions) { [build(:registration_exemption, :active)] }

      it "returns `nil`" do
        expect(registration.deregistered_on).to be_nil
      end
    end
  end

  describe "#state" do
    %w[active pending ceased revoked expired].each do |state|
      context "when all of the registration's exemption registrations are #{state}" do
        let(:registration) do
          registration = create(:registration)
          registration.registration_exemptions.each do |re|
            re.state = state
            re.save!
          end
          registration
        end

        it "returns \"#{state}\"" do
          expect(registration.state).to eq state
        end
      end
    end

    context "when the registration's exemption registrations have mixed states" do
      subject(:registration) { create(:registration, registration_exemptions: registration_exemptions) }

      context "when at least one exemption is in an active status" do
        let(:registration_exemptions) do
          [
            build(:registration_exemption, :active),
            build(:registration_exemption, :revoked)
          ]
        end

        it "returns active status" do
          expect(registration.state).to eq("active")
        end
      end

      context "when no exemption in the registration is still active" do
        let(:registration_exemptions) do
          [
            build(:registration_exemption, :revoked),
            build(:registration_exemption, :ceased)
          ]
        end

        context "when at least one exemption is in a revoked status" do
          it "returns revoked status" do
            expect(registration.state).to eq("revoked")
          end
        end

        context "when no exemption is in a revoked status" do
          let(:registration_exemptions) do
            [
              build(:registration_exemption, :expired),
              build(:registration_exemption, :ceased)
            ]
          end

          context "when at least one exemption is in a expired status" do
            it "returns expired status" do
              expect(registration.state).to eq("expired")
            end
          end

          context "when no exemption is in a expired status" do
            let(:registration_exemptions) do
              [
                build(:registration_exemption, :ceased),
                build(:registration_exemption, :ceased)
              ]
            end

            it "returns ceased status" do
              expect(registration.state).to eq("ceased")
            end
          end
        end
      end
    end
  end
end
