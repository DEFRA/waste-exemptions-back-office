# frozen_string_literal: true

namespace :contact_email do
  desc "Change contact email address for all active registrations with the given email"
  task :change, %i[old_email new_email] => :environment do |_task, args|
    old_email = args[:old_email].to_s
    new_email = args[:new_email].to_s
    result = ChangeContactEmailService.run(old_email: old_email, new_email: new_email, dry_run: true)

    if result[:count].zero?
      puts "No active registrations found with contact email: #{old_email}"
      next
    end

    result = ChangeContactEmailService.run(old_email: old_email, new_email: new_email)
    puts "Updated #{result[:updated]} registration(s) from #{old_email} to #{new_email}"
  end
end
