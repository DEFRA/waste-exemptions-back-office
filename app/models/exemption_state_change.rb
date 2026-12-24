# frozen_string_literal: true

class ExemptionStateChange
  DEREGISTERED_STATES = %w[ceased revoked].freeze

  attr_reader :previous_state, :state, :address_id, :deregistered_by

  def initialize(older_exemption, newer_exemption, addresses)
    @previous_state = older_exemption&.dig("state")
    @state = newer_exemption["state"]
    @address_id = newer_exemption["address_id"]
    @exemption_id = newer_exemption["exemption_id"]
    @deregistered_by = newer_exemption["deregistered_by"]
    @addresses = addresses
  end

  def deregistration?
    previous_state == "active" && DEREGISTERED_STATES.include?(state)
  end

  def restoration?
    DEREGISTERED_STATES.include?(previous_state) && state == "active"
  end

  def previous_text
    I18n.t("change_history.exemption_states.#{previous_state}")
  end

  def updated_text
    I18n.t("change_history.exemption_states.#{restoration? ? 'restored' : state}")
  end

  def exemption_code
    WasteExemptionsEngine::Exemption.find(@exemption_id).code
  end

  def location
    return "" if address.blank?

    address["grid_reference"].presence ||
      address.values_at("premises", "street_address", "city", "postcode").compact_blank.join(", ")
  end

  private

  def address
    @addresses.find { |address| address["id"] == address_id } ||
      @addresses.find { |address| address["address_type"] == "site" }
  end
end
