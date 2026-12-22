# frozen_string_literal: true

# Activates a registration that was waiting for payment, once its balance is cleared.
class ActivatePendingRegistrationService < WasteExemptionsEngine::BaseService
  def run(registration:)
    registration.with_lock do
      pending_exemptions = registration.registration_exemptions.where(state: :pending)

      return if pending_exemptions.empty? || registration.account.balance.negative?

      pending_exemptions.each do |registration_exemption|
        registration_exemption.update!(state: :active, registered_on: Time.zone.today, expires_on: expires_on)
      end

      # Without this version the change history page would miss the next expiry date change
      registration.paper_trail.save_with_version
    end
  end

  private

  def expires_on
    Time.zone.today + (WasteExemptionsEngine.configuration.years_before_expiry.years - 1.day)
  end
end
