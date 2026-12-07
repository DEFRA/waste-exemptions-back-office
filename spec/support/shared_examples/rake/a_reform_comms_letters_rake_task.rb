# frozen_string_literal: true

# Needs rake_task and sender, the service the task runs.
# rubocop:disable-next RSpec/ExpectOutput
RSpec.shared_examples "a reform comms letters rake task" do
  original_stdout = $stdout # rubocop:disable RSpec/LeakyLocalVariable

  subject(:run_rake_task) { rake_task.invoke("500", "live-run") }

  let(:default_batch_size) { sender::DEFAULT_BATCH_SIZE }

  before do
    $stdout = StringIO.new
    allow(sender).to receive(:run)
  end

  after do
    $stdout = original_stdout
    rake_task.reenable
  end

  it "sends a batch of letters" do
    run_rake_task

    expect(sender).to have_received(:run).with(batch_size: 500, dry_run: false)
  end

  context "when no batch size is given" do
    it "sends the default batch size of letters" do
      rake_task.invoke("", "live-run")

      expect(sender).to have_received(:run).with(batch_size: default_batch_size, dry_run: false)
    end
  end

  context "when running in dry run mode (default)" do
    subject(:run_rake_task) { rake_task.invoke }

    it "does not send the letters" do
      run_rake_task

      expect(sender).to have_received(:run).with(batch_size: default_batch_size, dry_run: true)
    end

    it "outputs that no letters will be sent" do
      expect { run_rake_task }.to output("[DRY RUN] No letters will be sent\n").to_stdout
    end
  end
end
