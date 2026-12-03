# frozen_string_literal: true

# Sends the SI made letter once to each unique contact name and address on an active registration
# with no contact email, skipping registrations to which it was already sent.
class SendSiMadeLettersService < ReformCommsLettersSender
  private

  def letter_service
    SiMadeLetterService
  end

  def candidate_registrations
    WasteExemptionsEngine::Registration
      .with_current_exemptions
      .contact_email_not_present
  end
end
