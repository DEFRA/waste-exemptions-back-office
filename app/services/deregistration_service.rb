# frozen_string_literal: true

class DeregistrationService

  attr_reader :current_user, :resource

  def initialize(current_user, resource)
    @current_user = current_user
    @resource = resource
  end

  def deregister!(state_transition, deregistration_message, record_history: true)
    return unless current_user.can?(:deregister, resource)

    record_state_before_deregistering if record_history

    if resource.is_a?(WasteExemptionsEngine::Registration) || resource.is_a?(WasteExemptionsEngine::Address)
      resource.registration_exemptions.each do |re|
        DeregistrationService.new(current_user, re)
                             .deregister!(state_transition, deregistration_message, record_history: false)
      end
    else
      # Assign current_user's email address as version author
      PaperTrail.request(whodunnit: current_user.email) do
        # Apply the new state via the AASM helper method.
        resource.public_send("#{state_transition}!")
        resource.update(deregistration_message: deregistration_message, deregistered_by: current_user.email)
      end
    end

    record_change_history(deregistration_message) if record_history
  end

  private

  # Self-service edits recreate the exemptions after saving their registration version
  def record_state_before_deregistering
    registration.paper_trail.save_with_version
  end

  def record_change_history(deregistration_message)
    registration.registration_exemptions.reload
    registration.reason_for_change = deregistration_message
    # PaperTrail uses this as the version's date
    registration.updated_at = Time.current
    PaperTrail.request(whodunnit: current_user.email) { registration.paper_trail.save_with_version }
  end

  def registration
    @registration ||= resource.is_a?(WasteExemptionsEngine::Registration) ? resource : resource.registration
  end
end
