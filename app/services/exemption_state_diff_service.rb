# frozen_string_literal: true

class ExemptionStateDiffService < WasteExemptionsEngine::BaseService

  def run(older_version_json:, newer_version_json:, whodunnit:)
    @older_version = JSON.parse(older_version_json.presence || "{}")
    @newer_version = JSON.parse(newer_version_json.presence || "{}")
    @whodunnit = whodunnit

    changes = exemption_changes.select { |change| show?(change) }
    changes.group_by { |change| [change.previous_state, change.state] }.values.flat_map { |group| rows(group) }
  end

  private

  def exemption_changes
    older_exemptions = @older_version["registration_exemptions"].to_a.index_by { |exemption| exemption["id"] }

    @newer_version["registration_exemptions"].to_a.map do |exemption|
      ExemptionStateChange.new(older_exemptions[exemption["id"]], exemption, @newer_version["addresses"].to_a)
    end
  end

  # Ignore older deregistrations picked up by someone else's later change
  def show?(change)
    change.restoration? || (change.deregistration? && change.deregistered_by == @whodunnit)
  end

  def rows(changes)
    return [registration_row(changes)] if changes.length == @newer_version["registration_exemptions"].length

    changes.group_by(&:address_id).values.map { |site_changes| site_row(site_changes) }
  end

  def registration_row(changes)
    row(changes.first, I18n.t("change_history.exemption_states.registration"), nil)
  end

  def site_row(changes)
    row(changes.first, changes.map(&:exemption_code).join(", "), changes.first.location)
  end

  def row(change, description, location)
    ["~", "registration_exemptions.state",
     "#{change.previous_text}\n#{description}", "#{change.updated_text}\n#{description}", location]
  end
end
