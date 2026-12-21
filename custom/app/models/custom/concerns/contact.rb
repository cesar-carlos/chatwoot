# frozen_string_literal: true

module Custom::Concerns::Contact
  def avatar_url
    # During a refresh, the contact can still cache a deleted attachment or one whose blob was purged.
    attachment = avatar.attachment
    return '' if attachment && (attachment.destroyed? || attachment.blob.nil?)

    super
  end
end
