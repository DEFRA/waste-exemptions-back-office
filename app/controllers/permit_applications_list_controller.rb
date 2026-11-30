# frozen_string_literal: true

class PermitApplicationsListController < ApplicationController
  REGISTRATIONS_PER_PAGE = 100

  before_action :authorize

  def index
    respond_to do |format|
      format.html do
        @registrations = WasteExemptionsEngine::Registration.permit_application_in_progress
                                                            .order(id: :asc)
                                                            .page(params[:page])
                                                            .per(REGISTRATIONS_PER_PAGE)
      end

      format.csv do
        timestamp = Time.zone.now.strftime("%Y-%m-%d_%H:%M")
        send_data Reports::PermitApplicationsExportService.run,
                  filename: "permit_applications_in_progress_#{timestamp}.csv"
      end
    end
  end

  private

  def authorize
    authorize! :manage_permit_application, WasteExemptionsEngine::Registration
  end
end
