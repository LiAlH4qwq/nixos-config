# frozen_string_literal: true

require_relative "../../../lib/discourse_matrix_bridge/config"
require_relative "../../../lib/discourse_matrix_bridge/client"

module Jobs
  class MatrixBridgeSendEvent < ::Jobs::Base
    sidekiq_options retry: 5

    def execute(args)
      return unless DiscourseMatrixBridge::Config.enabled?

      payload = args[:payload] || args["payload"]
      return if payload.blank?

      DiscourseMatrixBridge::Client.deliver(payload.to_s)
    end
  end
end
