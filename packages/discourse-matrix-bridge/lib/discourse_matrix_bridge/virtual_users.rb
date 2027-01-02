# frozen_string_literal: true

require "base64"
require "digest"
require "tempfile"

module DiscourseMatrixBridge
  module VirtualUsers
    VIRTUAL_FIELD = "matrix_bridge_virtual"
    ORIGIN_PLATFORM_FIELD = "matrix_bridge_origin_platform"
    ORIGIN_ID_FIELD = "matrix_bridge_origin_id"
    TRUE_VALUES = %w[1 t true T True TRUE].freeze
    AVATAR_EXTENSIONS = {
      "image/png" => "png",
      "image/jpeg" => "jpg",
      "image/webp" => "webp",
      "image/gif" => "gif",
    }.freeze
    MAX_AVATAR_BYTES = 5 * 1024 * 1024

    module_function

    def username_for(platform, origin_id)
      platform = platform.to_s
      origin_id = origin_id.to_s

      case platform
      when "telegram", "discourse"
        raise ArgumentError, "invalid origin id" unless origin_id.match?(/\A\d+\z/)

        "bridge_#{platform}_#{origin_id}"
      when "matrix"
        matrix_username(origin_id)
      else
        raise ArgumentError, "unsupported virtual user platform: #{platform.inspect}"
      end
    end

    def matrix_username(mxid)
      normalized = mxid.to_s.downcase
      hash = Digest::SHA256.hexdigest(normalized)[0, 8]
      raw =
        normalized
          .sub(/\A@/, "")
          .gsub(/[:._-]+/, "_")
          .gsub(/[^a-z0-9]+/, "_")
          .gsub(/\A_+|_+\z/, "")
      raw = "user" if raw.empty?
      prefix = "bridge_matrix_"
      max_readable = 60 - prefix.length - 1 - hash.length
      readable = raw[0, max_readable].to_s.sub(/_+\z/, "")
      readable = "user" if readable.empty?
      "#{prefix}#{readable}_#{hash}"
    end

    def virtual?(user)
      return false unless user

      value = user.custom_fields[VIRTUAL_FIELD]
      TRUE_VALUES.include?(value.to_s)
    end

    def virtual_user_ids_relation
      UserCustomField
        .where(name: VIRTUAL_FIELD, value: TRUE_VALUES)
        .select(:user_id)
    end

    def include_virtual_users?(params)
      value = params[:include_virtual]
      value == true || %w[1 true].include?(value.to_s.downcase)
    end

    def find_virtual_user(username)
      user = User.find_by(username_lower: User.normalize_username(username))
      return nil unless user && virtual?(user)

      user
    end

    def ensure_virtual_user!(platform:, origin_id:, username: nil)
      expected_username = username_for(platform, origin_id)
      if username.present? && username.to_s != expected_username
        Rails.logger.warn(
          "discourse-matrix-bridge: ignored virtual username #{username.inspect}, expected #{expected_username.inspect}",
        )
      end

      DistributedMutex.synchronize(
        "discourse-matrix-bridge:virtual-user:#{expected_username}",
      ) do
        existing = User.find_by(username_lower: User.normalize_username(expected_username))
        if existing
          unless virtual?(existing)
            raise "username #{expected_username.inspect} is already used by a non-virtual user"
          end
          return existing
        end

        user =
          User.transaction do
            User.create!(
              id: [User.minimum(:id).to_i, -1].min - 1,
              username: expected_username,
              name: expected_username,
              email: "#{SecureRandom.hex(16)}@invalid.invalid",
              active: true,
              approved: true,
              trust_level: TrustLevel[1],
            )
          end

        user.custom_fields[VIRTUAL_FIELD] = true
        user.custom_fields[ORIGIN_PLATFORM_FIELD] = platform.to_s
        user.custom_fields[ORIGIN_ID_FIELD] = origin_id.to_s
        user.save!

        begin
          user.user_option&.update!(chat_enabled: true)
        rescue StandardError
          nil
        end

        channel = Config.target_channel
        if channel && !channel.joined_by?(user)
          channel.add(user)
        end

        user
      end
    rescue StandardError => e
      Rails.logger.warn(
        "discourse-matrix-bridge: could not ensure virtual user #{expected_username}: #{e.class}: #{e.message}",
      )
      raise
    end

    def update_profile!(user, profile)
      name = profile["name"].to_s
      if name.present? && name != user.name
        begin
          user.update!(name: name[0, 255])
        rescue StandardError => e
          Rails.logger.warn(
            "discourse-matrix-bridge: could not update name for #{user.username}: #{e.class}: #{e.message}",
          )
        end
      end

      if profile.key?("bio") && profile["bio"].is_a?(String)
        bio = profile["bio"][0, 3000]
        begin
          user_profile = user.user_profile || user.create_user_profile!
          user_profile.update!(bio_raw: bio) if user_profile.bio_raw != bio
        rescue StandardError => e
          Rails.logger.warn(
            "discourse-matrix-bridge: could not update bio for #{user.username}: #{e.class}: #{e.message}",
          )
        end
      end

      if profile.key?("avatar")
        begin
          apply_avatar!(user, profile["avatar"])
        rescue StandardError => e
          Rails.logger.warn(
            "discourse-matrix-bridge: could not update avatar for #{user.username}: #{e.class}: #{e.message}",
          )
        end
      end

      user
    end

    def apply_avatar!(user, avatar)
      if avatar.nil?
        UserAvatar.remove_for_user!(user) if user.uploaded_avatar_id.present?
        return
      end
      return unless avatar.is_a?(Hash)

      encoded = avatar["base64"].to_s
      return if encoded.empty?

      bytes = Base64.strict_decode64(encoded)
      raise "avatar too large" if bytes.bytesize > MAX_AVATAR_BYTES

      content_type = avatar["content_type"].to_s.split(";").first.to_s.strip.downcase
      ext = AVATAR_EXTENSIONS.fetch(content_type, "png")
      tempfile = Tempfile.new(["matrix-bridge-avatar", ".#{ext}"])
      begin
        tempfile.binmode
        tempfile.write(bytes)
        tempfile.rewind
        upload =
          UploadCreator.new(
            tempfile,
            "matrix-bridge-avatar.#{ext}",
            type: "avatar",
          ).create_for(user.id)
        if upload&.persisted?
          UserAvatar.pick_for_user!(user, upload.id, type: :custom)
        else
          Rails.logger.warn(
            "discourse-matrix-bridge: avatar upload was not persisted for #{user.username}",
          )
        end
      ensure
        tempfile.close!
      end
    end

    module AdminUserIndexExtension
      def find_users_query
        relation = super
        return relation if DiscourseMatrixBridge::VirtualUsers.include_virtual_users?(params)

        relation.where.not(
          id: DiscourseMatrixBridge::VirtualUsers.virtual_user_ids_relation,
        )
      end
    end

    module UserLoginGuard
      def confirm_password?(password)
        return false if DiscourseMatrixBridge::VirtualUsers.virtual?(self)

        super
      end
    end
  end
end
