# frozen_string_literal: true

require "notifications/client"

# Tells operators with no contact email that the statutory instrument behind the waste exemptions
# reforms has been made
class SiMadeLetterService < ReformCommsLetterService
  TEMPLATE_ID = "a3b6bca4-eda8-49c8-bac9-13f6ae36c032"
  TEMPLATE_LABEL = "SI made letter - December 2026"

  private

  def notify_client
    Notifications::Client.new(WasteExemptionsEngine.configuration.notify_api_key)
  end
end
