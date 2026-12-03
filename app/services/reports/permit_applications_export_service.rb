# frozen_string_literal: true

require "csv"

module Reports
  class PermitApplicationsExportService < WasteExemptionsEngine::BaseService

    HEADERS = [
      "WEX number",
      "Organisation name",
      "Site address",
      "Site postcode",
      "Site Grid Reference",
      "EA operational area",
      "Permit application number",
      "Permit status",
      "Date of update"
    ].freeze

    def run
      CSV.generate do |csv|
        csv << HEADERS
        registrations.each do |registration|
          presenter = PermitApplicationPresenter.new(registration)
          site_addresses = registration.site_addresses.presence || [nil]

          site_addresses.each do |site_address|
            csv << present_row(presenter, site_address)
          end
        end
      end
    end

    private

    def registrations
      WasteExemptionsEngine::Registration.permit_application_in_progress
                                         .includes(:site_addresses)
                                         .order(id: :asc)
    end

    def present_row(presenter, site_address)
      [
        presenter.reference,
        presenter.operator_name,
        *site_columns(site_address),
        presenter.permit_application_number,
        presenter.permit_application_status_label,
        presenter.permit_application_updated_on
      ]
    end

    def site_columns(site_address)
      return [nil, nil, nil, nil] if site_address.nil?
      return [nil, nil, site_address.grid_reference, site_address.area] if site_address.located_by_grid_reference?

      [postal_address(site_address), site_address.postcode, nil, site_address.area]
    end

    def postal_address(address)
      [address.premises, address.street_address, address.locality, address.city].compact_blank.join(", ")
    end
  end
end
