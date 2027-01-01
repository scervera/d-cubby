module Events
  # An invitation link as a QR code, large enough to print.
  module QrCode
    MODULE_PIXELS = 24

    def self.png(url)
      RQRCode::QRCode.new(url, level: :m).as_png(module_px_size: MODULE_PIXELS, border_modules: 4).to_blob
    end
  end
end
