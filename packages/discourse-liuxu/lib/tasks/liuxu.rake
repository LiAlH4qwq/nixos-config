# frozen_string_literal: true

namespace :liuxu do
  desc "Publish the configured default avatar"
  task setup: :environment do
    avatar_path = ENV["LIUXU_DEFAULT_AVATAR_PATH"]
    next if avatar_path.blank? || !File.exist?(avatar_path)

    filename = File.basename(avatar_path)

    # Reuse the upload created by an earlier boot. UploadCreator runs the image
    # optimization pipeline, which writes next to its input, so calling it on
    # every boot is both wasteful and fragile.
    upload = Upload.where(original_filename: filename).order(id: :desc).first
    upload = nil if upload && !File.exist?(Discourse.store.path_for(upload))

    if upload.nil?
      # Work on a writable copy: the configured path lives in the read-only
      # Nix store, and optimization rewrites the file in place.
      copy = Rails.root.join("tmp", filename)
      FileUtils.cp(avatar_path, copy)

      begin
        upload =
          File.open(copy) do |file|
            UploadCreator.new(file, filename, type: "avatar").create_for(Discourse.system_user.id)
          end
      ensure
        FileUtils.rm_f(copy)
      end
    end

    next if !upload&.persisted?

    url = upload.url
    url = "#{Discourse.base_url}#{url}" unless url.start_with?("http")
    SiteSetting.default_avatars = url if SiteSetting.default_avatars != url
  rescue StandardError => e
    # The default avatar is cosmetic; never block the service from starting.
    warn "liuxu:setup failed to publish the default avatar: #{e.class}: #{e.message}"
  end
end
