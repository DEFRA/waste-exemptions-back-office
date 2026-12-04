# frozen_string_literal: true

class PermitApplicationPresenter < BasePresenter
  def exemption_codes
    exemptions.map(&:code).sort.join(", ")
  end

  def permit_application_status_label
    I18n.t("permit_applications.statuses.#{permit_application_status}")
  end

  def permit_application_updated_on
    return nil if permit_application_updated_at.blank?

    format_date(permit_application_updated_at)
  end
end
