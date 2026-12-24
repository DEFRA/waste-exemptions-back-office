# frozen_string_literal: true

class RestorationService

  attr_reader :current_user, :resource

  def initialize(current_user, resource)
    @current_user = current_user
    @resource = resource
  end

  def restore!(restoration_message, record_history: true)
    return unless current_user.can?(:restore, resource)

    record_state_before_restoring if record_history

    if resource.is_a?(WasteExemptionsEngine::Registration)
      resource.registration_exemptions.each do |re|
        RestorationService.new(current_user, re).restore!(restoration_message, record_history: false)
      end
    else
      # Assign current_user's email address as version author
      PaperTrail.request(whodunnit: current_user.email) do
        # Set the reason first so it lands in the version the transition writes.
        resource.reason_for_change = restoration_message
        resource.restore!
      end
    end

    record_change_history(restoration_message) if record_history
  end

  private

  # Older deregistrations did not save a registration version
  def record_state_before_restoring
    registration.paper_trail.save_with_version
  end

  def record_change_history(restoration_message)
    registration.registration_exemptions.reload
    registration.reason_for_change = restoration_message
    # PaperTrail uses this as the version's date
    registration.updated_at = Time.current
    PaperTrail.request(whodunnit: current_user.email) { registration.paper_trail.save_with_version }
  end

  def registration
    @registration ||= resource.is_a?(WasteExemptionsEngine::Registration) ? resource : resource.registration
  end
end
