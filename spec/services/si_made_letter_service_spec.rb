# frozen_string_literal: true

require "rails_helper"

RSpec.describe SiMadeLetterService do
  describe ".run" do
    include_context "with a reform comms letter to send"

    it_behaves_like "a reform comms letter service"

    it "uses a different Notify template from the other reform comms letters" do
      expect(described_class::TEMPLATE_ID).not_to eq(OctoberReformCommsLetterService::TEMPLATE_ID)
      expect(described_class::TEMPLATE_ID).not_to eq(FollowUpReformCommsLetterService::TEMPLATE_ID)
    end
  end
end
