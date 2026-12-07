# frozen_string_literal: true

# A letter to Jane Smith at Acme Ltd, 1, High Street, Bristol, BS1 1AA for two registrations, with Notify stubbed.
RSpec.shared_context "with a reform comms letter to send" do
  subject(:run_service) { described_class.run(**letter_args) }

  let(:letter_args) do
    { first_name: "Jane", last_name: "Smith", address_lines: ["Acme Ltd", "1", "High Street", "Bristol", "BS1 1AA"],
      registrations: }
  end
  let(:registrations) { create_list(:registration, 2) }

  let(:notify_client) { instance_double(Notifications::Client) }
  let(:notify_response) do
    instance_double(Notifications::Client::ResponseNotification,
                    id: "notification-id",
                    content: { "subject" => "Letter subject", "body" => "Letter body" })
  end

  before do
    allow(Notifications::Client).to receive(:new).and_return(notify_client)
    allow(notify_client).to receive(:send_letter).and_return(notify_response)
  end
end
