# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Change contact email task", type: :rake do
  include_context "rake"

  describe "contact_email:change" do
    let(:rake_task) { Rake::Task["contact_email:change"] }

    after { rake_task.reenable }

    it "calls the service" do
      allow(ChangeContactEmailService).to receive(:run)
        .and_return(count: 0, updated: 0)

      rake_task.invoke("old@example.com", "new@example.com")

      expect(ChangeContactEmailService).to have_received(:run)
        .with(old_email: "old@example.com", new_email: "new@example.com", dry_run: true)
    end
  end
end
