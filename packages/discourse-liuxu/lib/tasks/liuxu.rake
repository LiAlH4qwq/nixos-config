# frozen_string_literal: true

require "tmpdir"

# Reconciles assets declared in Nix with the live forum.  Everything here runs
# from `systemd.services.discourse.preStart`, so it must be idempotent and must
# never block start-up for cosmetic problems.
module LiuxuAssets
  PLUGIN_NAME = "discourse-liuxu"
  EMOJI_STATE_KEY = "emoji_state"
  TMP_DIR = "liuxu"

  module_function

  # ---- custom emoji ---------------------------------------------------------

  def reconcile_emoji(manifest)
    state = PluginStore.get(PLUGIN_NAME, EMOJI_STATE_KEY)
    state = {} unless state.is_a?(Hash)
    known = state["digests"] || {}

    wanted =
      manifest
        .fetch("groups", [])
        .flat_map do |group|
          label = CustomEmoji.normalize_group(group.fetch("label"))
          group
            .fetch("emojis", [])
            .map do |emoji|
              file = emoji.fetch("file")
              {
                name: Emoji.sanitize_emoji_name(emoji.fetch("name")),
                group: label,
                file: file,
                # The upload digest is computed after the image pipeline rewrites
                # the file, so it cannot be compared with the source.  Remember
                # the source digest instead.
                digest: Upload.generate_digest(file),
              }
            end
        end

    digests = {}
    changed = 0
    wanted.each do |entry|
      changed += 1 if sync_emoji(entry, known[entry[:name]])
      digests[entry[:name]] = entry[:digest]
    rescue StandardError => e
      warn "liuxu:emoji could not import #{entry[:name]}: #{e.class}: #{e.message}"
    end

    changed += prune_emoji(Array(state["names"]) - wanted.map { |entry| entry[:name] })

    next_state = { "names" => digests.keys, "digests" => digests }
    PluginStore.set(PLUGIN_NAME, EMOJI_STATE_KEY, next_state) if state != next_state
    Emoji.clear_cache if changed.positive?
  end

  def sync_emoji(entry, known_digest)
    emoji = CustomEmoji.includes(:upload).find_by(name: entry[:name])

    fresh =
      emoji && emoji.group == entry[:group] && emoji.upload && known_digest == entry[:digest] &&
        stored?(emoji.upload)
    return false if fresh

    upload = create_emoji_upload(entry)
    return false if upload.nil? || !upload.persisted?

    # Upload first: a failed upload must not drop the emoji that already works.
    emoji&.destroy!
    CustomEmoji.create!(name: entry[:name], group: entry[:group], upload: upload)
    true
  end

  # Removes emoji that an earlier run imported but that are no longer declared.
  # Only names recorded in PluginStore are touched, so emoji created by hand in
  # the admin UI survive.
  def prune_emoji(stale)
    stale.count do |name|
      emoji = CustomEmoji.find_by(name: name)
      next false if emoji.nil?

      emoji.destroy!
      Jobs.enqueue(:rebake_custom_emoji_posts, name: name)
      true
    end
  end

  def create_emoji_upload(entry)
    filename = "#{entry[:name]}#{File.extname(entry[:file])}"

    with_writable_copy(entry[:file], filename) do |path|
      File.open(path) do |file|
        upload = UploadCreator.new(file, filename, type: "custom_emoji").create_for(Discourse.system_user.id)
        if !upload.persisted?
          warn "liuxu:emoji could not upload #{entry[:name]}: #{upload.errors.full_messages.join(", ")}"
        end
        upload
      end
    end
  end

  def stored?(upload)
    path = Discourse.store.path_for(upload)
    path.nil? || File.exist?(path)
  rescue StandardError
    true
  end

  # The image pipeline (crop, optimize) rewrites its input in place, so the file
  # cannot be the read-only Nix store path.  Store files are also mode 0444,
  # which would make those in-place writes fail even after a copy.
  def with_writable_copy(source, filename)
    path = File.join(Dir.tmpdir, TMP_DIR, filename)
    FileUtils.mkdir_p(File.dirname(path))
    FileUtils.cp(source, path)
    FileUtils.chmod(0o600, path)

    begin
      yield path
    ensure
      FileUtils.rm_f(path)
    end
  end

  # ---- default avatar -------------------------------------------------------

  def publish_avatar(avatar_path)
    return if avatar_path.blank? || !File.exist?(avatar_path)

    filename = File.basename(avatar_path)

    # Reuse the upload created by an earlier boot. UploadCreator runs the image
    # optimization pipeline, which writes next to its input, so calling it on
    # every boot is both wasteful and fragile.
    upload = Upload.where(original_filename: filename).order(id: :desc).first
    upload = nil if upload && !stored?(upload)

    if upload.nil?
      upload =
        with_writable_copy(avatar_path, filename) do |path|
          File.open(path) do |file|
            UploadCreator.new(file, filename, type: "avatar").create_for(Discourse.system_user.id)
          end
        end
    end

    return if !upload&.persisted?

    url = upload.url
    url = "#{Discourse.base_url}#{url}" unless url.start_with?("http")
    SiteSetting.default_avatars = url if SiteSetting.default_avatars != url
  end
end

namespace :liuxu do
  desc "Publish the configured avatar and custom emoji"
  task setup: :environment do
    Rake::Task["liuxu:avatar"].invoke
    Rake::Task["liuxu:emoji"].invoke
  end

  desc "Publish the configured default avatar"
  task avatar: :environment do
    LiuxuAssets.publish_avatar(ENV["LIUXU_DEFAULT_AVATAR_PATH"])
  rescue StandardError => e
    # The default avatar is cosmetic; never block the service from starting.
    warn "liuxu:avatar failed to publish the default avatar: #{e.class}: #{e.message}"
  end

  desc "Reconcile the configured custom emoji"
  task emoji: :environment do
    manifest_path = ENV["LIUXU_EMOJI_MANIFEST"].to_s
    next if manifest_path.empty? || !File.exist?(manifest_path)

    LiuxuAssets.reconcile_emoji(JSON.parse(File.read(manifest_path)))
  rescue StandardError => e
    # Custom emoji are cosmetic; never block the service from starting.
    warn "liuxu:emoji failed to reconcile custom emoji: #{e.class}: #{e.message}"
  end
end
