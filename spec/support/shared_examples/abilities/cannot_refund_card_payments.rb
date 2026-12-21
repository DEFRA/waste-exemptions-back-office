# frozen_string_literal: true

RSpec.shared_examples "cannot refund card payments" do
  it { expect(subject).not_to be_able_to(:refund_card_payment, registration) }
end
