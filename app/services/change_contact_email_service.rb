# frozen_string_literal: true

class ChangeContactEmailService < WasteExemptionsEngine::BaseService
  def run(old_email:, new_email:, dry_run: false)
    @old_email = old_email.to_s.strip
    @new_email = new_email.to_s.strip

    validate_emails!
    { count: registrations.length, updated: dry_run ? 0 : update_registrations }
  end

  private

  attr_reader :old_email, :new_email

  def validate_emails!
    raise ArgumentError, "Both old_email and new_email must be provided" if old_email.blank? || new_email.blank?
  end

  def registrations
    @registrations ||= WasteExemptionsEngine::Registration
                       .joins(:registration_exemptions)
                       .merge(WasteExemptionsEngine::RegistrationExemption.active)
                       .where("LOWER(contact_email) = ?", old_email.downcase)
                       .distinct
                       .to_a
  end

  def update_registrations
    return 0 if registrations.empty?

    change_reason = "Contact email changed from #{old_email} to #{new_email}"

    ActiveRecord::Base.transaction do
      registrations.each do |registration|
        PaperTrail.request(whodunnit: "System") do
          registration.contact_email = new_email
          registration.reason_for_change = change_reason
          registration.save!
        end
      end
    end

    registrations.length
  end
end
