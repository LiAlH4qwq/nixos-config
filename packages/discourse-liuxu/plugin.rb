# frozen_string_literal: true

# name: discourse-liuxu
# about: Keep forum email usage limited to essential account messages.
# version: 0.1.0
# authors: LiAlH4
# url: https://github.com/LiAlH4qwq/nixos-config

register_asset "stylesheets/common.scss"

after_initialize do
  module ::DiscourseLiuxu
    # Force every writable email preference to "off" so that only essential
    # account mail (signup, password reset, admin notices) is ever sent.
    def self.lock_email!(user_option)
      never = UserOption.email_level_types[:never]
      user_option.email_level = never if user_option.email_level != never
      if user_option.email_messages_level != never
        user_option.email_messages_level = never
      end
      user_option.email_digests = false if user_option.email_digests
      if user_option.digest_after_minutes.to_i.positive?
        user_option.digest_after_minutes = 0
      end
      if user_option.include_tl0_in_digests
        user_option.include_tl0_in_digests = false
      end
      user_option.mailing_list_mode = false if user_option.read_attribute(:mailing_list_mode)
    end
  end

  UserOption.class_eval do
    before_save { DiscourseLiuxu.lock_email!(self) }
    # The model registers `before_create :set_defaults`; callbacks registered
    # later run later, so this one still wins for brand new users.
    before_create { DiscourseLiuxu.lock_email!(self) }
  end
end
