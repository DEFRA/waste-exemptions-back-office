# frozen_string_literal: true

namespace :one_off do
  # https://eaflood.atlassian.net/browse/RUBY-4594
  # rake one_off:send_si_made_letters[500,live-run] to send a batch of up to 500 letters,
  # otherwise runs in dry-run mode by default. Leave the batch size blank to use the default (1,000).
  # Send a batch of 1 first and check the letter in Notify, since a letter Notify rejects is not sent again.
  desc "Send a batch of SI made letters to unique contacts on active registrations with no contact email"
  task :send_si_made_letters, %i[batch_size mode] => [:environment] do |_task, args|
    dry_run = args[:mode] != "live-run"
    batch_size = (args[:batch_size].presence || SendSiMadeLettersService::DEFAULT_BATCH_SIZE).to_i

    puts "[DRY RUN] No letters will be sent" if dry_run

    SendSiMadeLettersService.run(batch_size:, dry_run:)
  end
end
