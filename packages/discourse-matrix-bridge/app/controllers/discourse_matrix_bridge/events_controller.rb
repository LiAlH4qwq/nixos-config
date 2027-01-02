# frozen_string_literal: true

require "base64"
require "tempfile"
require_relative "../../../lib/discourse_matrix_bridge/config"
require_relative "../../../lib/discourse_matrix_bridge/client"
require_relative "../../../lib/discourse_matrix_bridge/virtual_users"

module DiscourseMatrixBridge
  class EventsController < ::ApplicationController
    skip_before_action :verify_authenticity_token,
                       :redirect_to_login_if_required,
                       :block_if_requires_login,
                       :redirect_to_profile_if_required,
                       :preload_json,
                       :check_xhr

    before_action :ensure_enabled

    def create
      raw_body = request.raw_post.to_s
      signature = request.headers["HTTP_X_LIUXU_BRIDGE_SIGNATURE"]

      unless Client.verify_signature(raw_body, signature)
        render json: { error: "invalid signature" }, status: :unauthorized
        return
      end

      payload = JSON.parse(raw_body)
      event = payload["event"].to_s

      if event == "profile_updated"
        handle_profile_updated(payload["profile"])
      elsif event == "message_created" && payload["origin"].is_a?(Hash)
        handle_virtual_message(payload)
      else
        handle_bot_message(payload)
      end
    rescue JSON::ParserError
      render json: { error: "invalid JSON" }, status: :bad_request
    rescue StandardError => e
      Rails.logger.error("discourse-matrix-bridge: inbound failed: #{e.class}: #{e.message}")
      render json: { error: "internal error" }, status: :internal_server_error
    end

    private

    def handle_profile_updated(profile)
      unless profile.is_a?(Hash)
        render json: { error: "profile is required" }, status: :bad_request
        return
      end

      platform = profile["platform"].to_s
      origin_id = profile["origin_id"].to_s
      if platform.empty? || origin_id.empty?
        render json: { error: "profile platform and origin_id are required" }, status: :bad_request
        return
      end

      user =
        VirtualUsers.ensure_virtual_user!(
          platform: platform,
          origin_id: origin_id,
          username: profile["username"],
        )
      VirtualUsers.update_profile!(user, profile)

      render json: {
               ok: true,
               user_id: user.id,
               username: user.username,
             },
             status: :ok
    end

    MEDIA_EXTENSIONS = {
      "image/png" => "png",
      "image/jpeg" => "jpg",
      "image/webp" => "webp",
      "image/gif" => "gif",
    }.freeze
    MAX_ATTACHMENT_BYTES = 10 * 1024 * 1024

    def handle_virtual_message(payload)
      text = payload["text"].to_s
      attachment = payload["attachment"]
      if text.blank? && attachment.blank?
        render json: { error: "text or attachment is required" }, status: :bad_request
        return
      end

      origin = payload["origin"]
      platform = origin["platform"].to_s
      origin_id = origin["id"].to_s
      if platform.empty? || origin_id.empty?
        render json: { error: "origin platform and id are required" }, status: :bad_request
        return
      end

      username = VirtualUsers.username_for(platform, origin_id)
      user = VirtualUsers.find_virtual_user(username)
      if user.nil?
        render json: { error: "virtual user not found" }, status: :not_found
        return
      end

      create_chat_message(user, text, attachment)
    end

    def handle_bot_message(payload)
      text = payload["text"].to_s
      attachment = payload["attachment"]
      if text.blank? && attachment.blank?
        render json: { error: "text or attachment is required" }, status: :bad_request
        return
      end

      bot_user = Config.ensure_bot_user!
      if bot_user.nil?
        render json: { error: "bridge bot user is not configured" }, status: :service_unavailable
        return
      end

      create_chat_message(bot_user, text, attachment)
    end

    def create_media_upload(user, attachment)
      raise "attachment must be an object" unless attachment.is_a?(Hash)

      encoded = attachment["base64"].to_s
      raise "attachment base64 is required" if encoded.empty?

      bytes = Base64.strict_decode64(encoded)
      raise "attachment too large" if bytes.bytesize > MAX_ATTACHMENT_BYTES

      content_type = attachment["content_type"].to_s.split(";").first.to_s.strip.downcase
      ext = MEDIA_EXTENSIONS[content_type]
      if ext.nil?
        ext = File.extname(attachment["filename"].to_s).delete(".").downcase
        ext = "png" if ext.blank?
      end
      filename = File.basename(attachment["filename"].to_s)
      filename = "matrix-bridge-image.#{ext}" if filename.blank?
      filename = "#{filename}.#{ext}" if File.extname(filename).blank?
      if attachment["kind"].to_s == "sticker" && !filename.match?(/\Asticker[-_]/i)
        filename = "sticker-#{filename}"
      end

      tempfile = Tempfile.new(["matrix-bridge-media", ".#{ext}"])
      begin
        tempfile.binmode
        tempfile.write(bytes)
        tempfile.rewind
        upload = UploadCreator.new(tempfile, filename, type: "chat").create_for(user.id)
        unless upload&.persisted? && upload.errors.empty?
          details = upload&.errors&.full_messages&.join(", ")
          raise "upload creation failed#{details.present? ? ": #{details}" : ""}"
        end
        upload
      ensure
        tempfile.close!
      end
    end

    def create_chat_message(user, text, attachment = nil)
      upload =
        if attachment.present?
          begin
            create_media_upload(user, attachment)
          rescue StandardError => e
            Rails.logger.warn(
              "discourse-matrix-bridge: inbound upload failed: #{e.class}: #{e.message}",
            )
            render json: { error: "could not create upload" }, status: :unprocessable_entity
            return
          end
        end

      channel = Config.target_channel
      if channel.nil?
        render json: { error: "bridge channel is not configured" },
               status: :service_unavailable
        return
      end

      channel.add(user) unless channel.joined_by?(user)

      params = { chat_channel_id: channel.id, message: text }
      params[:upload_ids] = [upload.id] if upload

      rendered = false
      Chat::CreateMessage.call(
        params: params,
        guardian: user.guardian,
        options: { enforce_membership: true },
      ) do
        on_success do |message_instance:|
          render json: {
                   ok: true,
                   message_id: message_instance.id,
                   user_id: user.id,
                   username: user.username,
                 },
                 status: :created
          rendered = true
        end
        on_failure do
          render json: { error: "could not create chat message" }, status: :unprocessable_entity
          rendered = true
        end
      end
      render json: { error: "could not create chat message" }, status: :unprocessable_entity unless rendered
    end

    def ensure_enabled
      raise Discourse::NotFound unless Config.enabled?
    end
  end
end
