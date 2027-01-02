# frozen_string_literal: true

# name: discourse-matrix-bridge
# about: Send a Discourse Chat channel to the Liuxu Matrix/Telegram relay.
# version: 0.1.0
# authors: LiAlH4
# url: https://github.com/LiAlH4qwq/nixos-config

require_relative "lib/discourse_matrix_bridge/config"
require_relative "lib/discourse_matrix_bridge/client"
require_relative "lib/discourse_matrix_bridge/virtual_users"

after_initialize do
  require_relative "app/jobs/regular/matrix_bridge_send_event"
  require_relative "app/controllers/discourse_matrix_bridge/events_controller"

  module ::DiscourseMatrixBridge
    module ChatHooks
      module_function

      def handle_created(message, channel, user)
        return unless DiscourseMatrixBridge::Config.enabled?
        return unless DiscourseMatrixBridge::Config.target_channel?(channel)
        return if user.present? &&
          (DiscourseMatrixBridge::Config.bot_user&.id == user.id ||
            DiscourseMatrixBridge::VirtualUsers.virtual?(user))

        text = message.message.to_s
        uploads =
          message
            .uploads
            .to_a
            .map do |upload|
              {
                id: upload.id,
                url: upload.url,
                original_filename: upload.original_filename,
                extension: upload.extension,
                width: upload.width,
                height: upload.height,
                kind:
                  upload.original_filename.to_s.match?(/\Asticker[-_]/i) ? "sticker" : "image",
              }
            end
        return if text.blank? && uploads.empty?

        payload = {
          event: "chat_message_created",
          message_id: message.id,
          channel_id: channel.id,
          user: {
            id: user&.id,
            username: user&.username,
            name: user&.name.presence || user&.username,
            bio: user&.user_profile&.bio_raw.to_s,
            avatar_template: user&.avatar_template,
          },
          text: text,
          uploads: uploads,
          created_at: message.created_at&.iso8601,
        }

        Jobs.enqueue(:matrix_bridge_send_event, payload: payload.to_json)
      rescue StandardError => e
        Rails.logger.warn("discourse-matrix-bridge: outbound failed: #{e.class}: #{e.message}")
      end
    end
  end

  on(:chat_message_created) do |message, channel, user, _extra|
    DiscourseMatrixBridge::ChatHooks.handle_created(message, channel, user)
  end

  begin
    unless ::AdminUserIndexQuery.ancestors.include?(
      DiscourseMatrixBridge::VirtualUsers::AdminUserIndexExtension,
    )
      ::AdminUserIndexQuery.prepend(
        DiscourseMatrixBridge::VirtualUsers::AdminUserIndexExtension,
      )
    end
  rescue StandardError => e
    Rails.logger.warn(
      "discourse-matrix-bridge: could not patch admin user list: #{e.class}: #{e.message}",
    )
  end

  begin
    unless ::User.ancestors.include?(DiscourseMatrixBridge::VirtualUsers::UserLoginGuard)
      ::User.prepend(DiscourseMatrixBridge::VirtualUsers::UserLoginGuard)
    end
  rescue StandardError => e
    Rails.logger.warn(
      "discourse-matrix-bridge: could not patch virtual user login guard: #{e.class}: #{e.message}",
    )
  end

  Discourse::Application.routes.append do
    post "/matrix-bridge/events" => "discourse_matrix_bridge/events#create"
  end
end
