# frozen_string_literal: true

require "json"
require_relative "../discourse_matrix_bridge/config"

namespace :matrix_bridge do
  desc "Create or reconcile the bridged Discourse Chat channel and bot user"
  task setup: :environment do
    manifest_path = ENV["LIUXU_MATRIX_BRIDGE_MANIFEST"].to_s
    next if manifest_path.empty? || !File.exist?(manifest_path)

    begin
      manifest = JSON.parse(File.read(manifest_path))
      DiscourseMatrixBridge::Config.reset!

      category_slug = manifest["categorySlug"].to_s
      channel_name = manifest["channelName"].to_s
      channel_slug = manifest["channelSlug"].to_s.presence
      auto_join = manifest.fetch("autoJoinUsers", true) != false

      category = Category.find_by(slug: category_slug) || Category.find_by(name: category_slug)
      raise "category #{category_slug.inspect} not found" unless category
      raise "channel name is empty" if channel_name.empty?

      channels = Chat::CategoryChannel.where(chatable: category, deleted_at: nil)
      channel =
        channels.find { |candidate|
          candidate.name == channel_name ||
            (channel_slug.present? && candidate.slug == channel_slug)
        }
      if channel.nil?
        attrs = { name: channel_name, auto_join_users: auto_join, user_count: 1 }
        attrs[:slug] = channel_slug if channel_slug.present?
        channel = category.create_chat_channel!(**attrs)
      else
        changes = {}
        changes[:name] = channel_name if channel.name != channel_name
        changes[:auto_join_users] = auto_join if channel.auto_join_users != auto_join
        changes[:slug] = channel_slug if channel_slug.present? && channel.slug.blank?
        channel.update!(changes) if changes.any?
      end

      unless category.custom_fields["has_chat_enabled"]
        category.custom_fields["has_chat_enabled"] = true
        category.save!
      end

      if auto_join
        begin
          Chat::AutoJoinChannels.call(params: { channel_id: channel.id })
        rescue StandardError => e
          warn "matrix_bridge:setup could not auto-join users: #{e.class}: #{e.message}"
        end
      end

      bot = DiscourseMatrixBridge::Config.ensure_bot_user!
      if bot && !channel.joined_by?(bot)
        channel.add(bot)
      end

      puts "matrix_bridge:setup: channel ##{channel.id} #{channel.name.inspect} (category #{category.slug}), bot #{DiscourseMatrixBridge::Config.bot_username}"
    rescue StandardError => e
      warn "matrix_bridge:setup failed: #{e.class}: #{e.message}"
    end
  end
end
