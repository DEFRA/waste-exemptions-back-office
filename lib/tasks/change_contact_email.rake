# frozen_string_literal: true

namespace :contact_email do
  desc "Change contact email address for all active registrations with the given email"
  task :change, %i[old_email new_email] => :environment do |_task, args|
    old_email = args[:old_email].to_s
    new_email = args[:new_email].to_s
    result = ChangeContactEmailService.run(old_email: old_email, new_email: new_email, dry_run: true)

    if result[:count].zero?
      puts "No active registrations found with contact email: #{old_email}" unless Rails.env.test?
      next
    end

    # :nocov:
    unless Rails.env.test?
      puts "Found #{result[:count]} active registration(s) with contact email: #{old_email}"
      puts "Change to: #{new_email}"
      print "Proceed? (y/N): "
      next puts "Aborted." unless $stdin.gets.chomp.casecmp("y").zero?
    end
    # :nocov:

    result = ChangeContactEmailService.run(old_email: old_email, new_email: new_email)
    puts "Updated #{result[:updated]} active registration(s)" unless Rails.env.test?
  end
end
