# frozen_string_literal: true

require "rails_helper"

RSpec.describe OctoberReformCommsLetterService do
  describe ".run" do
    include_context "with a reform comms letter to send"

    it_behaves_like "a reform comms letter service"
  end
end
