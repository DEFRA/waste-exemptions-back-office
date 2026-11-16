# frozen_string_literal: true

RSpec.shared_examples "can refund card payments" do
  it { expect(subject).to be_able_to(:refund_card_payment, registration) }
end
