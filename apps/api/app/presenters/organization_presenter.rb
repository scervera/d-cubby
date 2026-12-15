module OrganizationPresenter
  module_function

  def call(org)
    public(org).merge(retention_days: org.retention_days, watermark: watermark(org), beta: beta(org))
  end

  # The public-beta acknowledgment (see Organization#acknowledge_beta!).
  def beta(org)
    { acknowledged: org.beta_acknowledged?, acknowledged_at: org.beta_acknowledged_at&.iso8601,
      acknowledged_by: org.beta_acknowledged_by&.name }
  end

  def watermark(org)
    { enabled: org.watermark_enabled, opacity: org.watermark_opacity, scale: org.watermark_scale,
      position: org.watermark_position, logo_usable: org.watermark_logo?, available: org.watermark_available? }
  end

  # Shown on the sign-in page. The logo URL is relative: the app is served from one origin.
  def public(org)
    logo = Rails.application.routes.url_helpers.rails_blob_path(org.logo, only_path: true) if org.logo.attached?
    { name: org.name, default_locale: org.default_locale, logo_url: logo }
  end
end
