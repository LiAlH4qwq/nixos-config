# frozen_string_literal: true

require "json"

module DiscourseMatrixBridge
  PLUGIN_NAME = "discourse-matrix-bridge"

  module Config
    module_function

    def manifest
      @manifest ||= load_manifest
    end

    def reset!
      @manifest = nil
    end

    def load_manifest
      path = ENV["LIUXU_MATRIX_BRIDGE_MANIFEST"].to_s
      return nil if path.empty? || !File.exist?(path)

      JSON.parse(File.read(path))
    rescue StandardError => e
      Rails.logger.warn("discourse-matrix-bridge: invalid manifest: #{e.class}: #{e.message}")
      nil
    end

    def enabled?
      manifest.present? && secret.present?
    end

    def service_url
      manifest&.fetch("serviceUrl", nil)
    end

    def category_slug
      manifest&.fetch("categorySlug", nil)
    end

    def channel_name
      manifest&.fetch("channelName", nil)
    end

    def channel_slug
      manifest&.fetch("channelSlug", nil)
    end

    def auto_join_users?
      manifest.nil? || manifest.fetch("autoJoinUsers", true) != false
    end

    def bot_username
      manifest&.fetch("botUsername", nil)&.presence || "matrix_bridge"
    end

    def bot_name
      manifest&.fetch("botName", nil)&.presence || "Matrix/Telegram 桥"
    end

    def secret
      path = ENV["LIUXU_MATRIX_BRIDGE_SECRET_FILE"].to_s
      return nil if path.empty? || !File.exist?(path)

      File.read(path).strip
    end

    def target_channel
      m = manifest
      return nil unless m

      category = Category.find_by(slug: m["categorySlug"])
      return nil unless category

      name = m["channelName"].to_s
      slug = m["channelSlug"].to_s
      channels = Chat::CategoryChannel.where(chatable: category, deleted_at: nil)
      channels.find { |channel| channel.name == name || (slug.present? && channel.slug == slug) }
    end

    def target_channel?(channel)
      target = target_channel
      target.present? && channel.present? && target.id == channel.id
    end

    def bot_user
      User.find_by(username_lower: bot_username.downcase)
    end

    def ensure_bot_user!
      existing = bot_user
      return existing if existing

      DistributedMutex.synchronize("discourse-matrix-bridge:bot-user") do
        user = bot_user
        next user if user

        username = bot_username
        user =
          User.transaction do
            User.create!(
              # Negative ids are Discourse's bot/system users, so the
              # bridge user is treated as a bot and never as a human poster.
              id: [User.minimum(:id).to_i, -1].min - 1,
              username: username,
              name: bot_name,
              email: "#{SecureRandom.hex(16)}@invalid.invalid",
              active: true,
              approved: true,
              trust_level: TrustLevel[1],
            )
          end
        begin
          user.user_option&.update!(chat_enabled: true)
        rescue StandardError
          nil
        end
        user
      end
    rescue StandardError => e
      Rails.logger.warn("discourse-matrix-bridge: could not create bot user: #{e.class}: #{e.message}")
      bot_user
    end
  end
end
