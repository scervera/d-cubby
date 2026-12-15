# The organization that owns this install. There is exactly one (created by /setup);
# it is the DAM's tenant.
class Organization < ApplicationRecord
  LOCALES = %w[en es pt ht fr de it].freeze
  MAX_LOGO_SIZE = 2.megabytes
  LOGO_TYPES = %w[image/png image/jpeg image/webp image/svg+xml].freeze
  # The logo types the watermark can use: the server doesn't draw SVG (Active Storage turns
  # off libvips's SVG loader).
  WATERMARK_LOGO_TYPES = %w[image/png image/jpeg image/webp].freeze
  WATERMARK_POSITIONS = Dam::ApplyWatermark::POSITIONS

  has_many :users, dependent: :restrict_with_exception
  has_one_attached :logo

  validates :name, presence: true, length: { maximum: 120 }
  validates :default_locale, inclusion: { in: LOCALES }
  validates :retention_days, numericality: { only_integer: true, in: 1..3650 }
  validate :only_one_organization, on: :create
  validate :logo_is_a_small_image
  validates :watermark_opacity, numericality: { only_integer: true, in: 5..100 }
  validates :watermark_scale, numericality: { only_integer: true, in: 5..100 }
  validates :watermark_position, inclusion: { in: WATERMARK_POSITIONS }
  validate :watermark_needs_a_raster_logo, if: -> { watermark_enabled? && will_save_change_to_watermark_enabled? }
  validates :backup_hour, numericality: { only_integer: true, in: 0..23 }, allow_nil: true
  validates :backup_keep, numericality: { only_integer: true, in: 1..365 }

  def self.current = first

  def owner = users.find_by(role: "owner")

  def watermark_logo? = logo.attached? && logo.blob.content_type.in?(WATERMARK_LOGO_TYPES)

  # Whether image downloads can be watermarked: turned on, with a logo the server can draw.
  def watermark_available? = watermark_enabled? && watermark_logo?

  # The watermark for Dam.config.watermark_for (see Dam::ApplyWatermark), or nil.
  def watermark
    return unless watermark_available?

    { image: logo.download, opacity: watermark_opacity / 100.0, scale: watermark_scale / 100.0, position: watermark_position }
  end

  private

  def only_one_organization
    errors.add(:base, "An organization already exists") if Organization.exists?
  end

  def logo_is_a_small_image
    return unless logo.attached?

    errors.add(:logo, "must be a PNG, JPEG, WebP or SVG image") unless logo.blob.content_type.in?(LOGO_TYPES)
    errors.add(:logo, "must be smaller than 2 MB") if logo.blob.byte_size > MAX_LOGO_SIZE
  end

  def watermark_needs_a_raster_logo
    errors.add(:watermark_enabled, "needs a PNG, JPEG or WebP logo") unless watermark_logo?
  end
end
