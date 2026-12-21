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

module LiuxuReconcile
  module_function

  def actor
    User.where(admin: true).order(:id).first || Discourse.system_user
  end

  # Categories are matched by slug (or by name for categories without one).
  # Only declared categories are touched; anything created by hand survives.
  def reconcile_categories(manifest)
    entries = Array(manifest["categories"])
    by_key = {}

    entries.each do |entry|
      key = entry["key"].to_s
      slug = entry["slug"].to_s
      name = entry["name"].to_s
      next if name.empty?

      category =
        if slug.present?
          Category.find_by(slug: slug) || Category.find_by(name: name)
        else
          Category.find_by(name: name) || (Category.find_by(slug: key) if key.present?)
        end

      attributes = {
        name: name,
        color: entry["color"],
        text_color: entry["textColor"],
        style_type: entry["styleType"],
        icon: entry["icon"],
        emoji: entry["emoji"],
        description: entry["description"],
      }.compact
      attributes[:slug] = slug if slug.present?

      if category
        category.assign_attributes(attributes)
      else
        category = Category.new(attributes.merge(user: actor))
      end

      if entry["permissions"].present?
        # JSON gives us strings; the Category permission resolver expects
        # symbols (or integers).
        category.permissions =
          entry["permissions"].transform_values { |permission| permission.to_sym }
      end
      if entry["customFields"].is_a?(Hash)
        entry["customFields"].each { |field, value| category.custom_fields[field] = value }
      end

      category.save!
      position = entry["position"]
      category.move_to(position.to_i) if !position.nil? && category.position != position.to_i
      mute_category_for_all_users(category) if entry["muteForAllUsers"]
      by_key[key] = category if key.present?
    rescue StandardError => e
      warn "liuxu:categories could not reconcile #{name.presence || key}: #{e.class}: #{e.message}"
    end

    entries.each do |entry|
      parent_key = entry["parent"].to_s
      next if parent_key.empty?

      category = by_key[entry["key"].to_s]
      parent = by_key[parent_key]
      next unless category && parent

      category.update!(parent_category_id: parent.id) if category.parent_category_id != parent.id
    rescue StandardError => e
      warn "liuxu:categories could not nest #{entry["key"]}: #{e.class}: #{e.message}"
    end
  end

  # Site settings declared in Nix are defaults; a database override would win
  # over them.  Drop those overrides so the Nix expression stays authoritative.
  def reconcile_site_settings(manifest)
    names =
      manifest
        .values
        .flat_map { |settings| settings.is_a?(Hash) ? settings.keys : [] }
        .map(&:to_s)
        .uniq

    names.each do |name|
      next if !SiteSetting.has_setting?(name)

      SiteSetting.remove_override!(name)
    end
  end

  def mute_category_for_all_users(category)
    level = CategoryUser.notification_levels[:muted]

    User.where("id > 0").find_each do |user|
      CategoryUser.set_notification_level_for_category(user, level, category.id)
    end
  rescue StandardError => e
    warn "liuxu:categories could not mute #{category.slug.presence || category.name} for all users: #{e.class}: #{e.message}"
  end

  # Custom user fields are matched by their display name, which is stable in
  # this repository and lets the existing hand-created fields be adopted.
  def reconcile_user_fields(manifest)
    Array(manifest["fields"]).each do |entry|
      name = entry["name"].to_s
      next if name.empty?

      field = UserField.find_by(name: name) || UserField.new(name: name)
      attributes = {
        description: entry["description"],
        field_type: entry["type"],
        requirement: entry["requirement"],
        editable: entry["editable"],
        show_on_profile: entry["showOnProfile"],
        show_on_user_card: entry["showOnUserCard"],
        show_on_signup: entry["showOnSignup"],
        searchable: entry["searchable"],
        position: entry["position"],
      }.compact
      field.assign_attributes(attributes)

      field.user_field_options.destroy_all if field.persisted?
      Array(entry["options"]).each { |value| field.user_field_options.build(value: value) }

      field.save!
    rescue StandardError => e
      warn "liuxu:user_fields could not reconcile #{name.presence || entry["key"]}: #{e.class}: #{e.message}"
    end
  end
end

namespace :liuxu do
  desc "Publish the configured avatar, custom emoji, user fields and categories"
  task setup: :environment do
    Rake::Task["liuxu:avatar"].invoke
    Rake::Task["liuxu:emoji"].invoke
    Rake::Task["liuxu:site_settings"].invoke
    Rake::Task["liuxu:user_fields"].invoke
    Rake::Task["liuxu:categories"].invoke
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

  desc "Drop database overrides for site settings declared in Nix"
  task site_settings: :environment do
    manifest_path = ENV["LIUXU_SITE_SETTINGS_MANIFEST"].to_s
    next if manifest_path.empty? || !File.exist?(manifest_path)

    LiuxuReconcile.reconcile_site_settings(JSON.parse(File.read(manifest_path)))
  rescue StandardError => e
    # A stale override must not prevent the forum from starting.
    warn "liuxu:site_settings failed to reconcile site settings: #{e.class}: #{e.message}"
  end

  desc "Reconcile the configured custom user fields"
  task user_fields: :environment do
    manifest_path = ENV["LIUXU_USER_FIELDS_MANIFEST"].to_s
    next if manifest_path.empty? || !File.exist?(manifest_path)

    LiuxuReconcile.reconcile_user_fields(JSON.parse(File.read(manifest_path)))
  rescue StandardError => e
    # A broken profile field must not prevent the forum from starting.
    warn "liuxu:user_fields failed to reconcile user fields: #{e.class}: #{e.message}"
  end

  desc "Reconcile the configured categories"
  task categories: :environment do
    manifest_path = ENV["LIUXU_CATEGORIES_MANIFEST"].to_s
    next if manifest_path.empty? || !File.exist?(manifest_path)

    LiuxuReconcile.reconcile_categories(JSON.parse(File.read(manifest_path)))
  rescue StandardError => e
    # A broken category definition must not prevent the forum from starting.
    warn "liuxu:categories failed to reconcile categories: #{e.class}: #{e.message}"
  end
end
