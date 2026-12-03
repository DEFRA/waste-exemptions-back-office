# frozen_string_literal: true

namespace :one_off do
  # https://eaflood.atlassian.net/browse/RUBY-4592
  # rake one_off:send_si_made_emails[live-run] to send the emails,
  # otherwise runs in dry-run mode by default
  desc "Send the SI made email once to each unique contact email on an active registration"
  task :send_si_made_emails, [:mode] => [:environment] do |_task, args|
    dry_run = args[:mode] != "live-run"

    puts "[DRY RUN] No emails will be sent" if dry_run && !Rails.env.test?

    SendSiMadeEmailsService.run(dry_run: dry_run)
  end
end
