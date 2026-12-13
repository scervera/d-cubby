require "base64"
require "json"
require "openssl"

module Backups
  # Encrypts the copy of .env kept in each backup with the backup passphrase.
  # AES-256-GCM, with the key derived from the passphrase by scrypt. The file is JSON, so
  # someone who finds it can tell what it is.
  #
  # Plain Ruby (no Rails): bin/backup-tool loads it to read backups on a server where
  # D-cubby isn't running.
  module SettingsCrypto
    FORMAT = "d-cubby-settings".freeze
    VERSION = 1
    NOTE = "D-cubby settings (.env), encrypted with the backup passphrase. Without the passphrase " \
           "they can't be opened: there is no reset.".freeze
    SCRYPT = { N: 2**17, r: 8, p: 1 }.freeze
    MIN_PASSPHRASE_LENGTH = 12

    class Error < StandardError; end
    class WrongPassphrase < Error; end

    module_function

    def encrypt(plaintext, passphrase)
      raise Error, "no backup passphrase" if passphrase.to_s.empty?

      salt = OpenSSL::Random.random_bytes(16)
      cipher = OpenSSL::Cipher.new("aes-256-gcm").encrypt
      cipher.key = derive_key(passphrase, salt, SCRYPT)
      iv = cipher.random_iv
      cipher.auth_data = FORMAT
      data = cipher.update(plaintext) + cipher.final
      JSON.pretty_generate(
        format: FORMAT, version: VERSION, note: NOTE,
        kdf: { name: "scrypt", **SCRYPT, salt: b64(salt) },
        cipher: { name: "aes-256-gcm", iv: b64(iv), tag: b64(cipher.auth_tag) },
        data: b64(data)
      ) + "\n"
    end

    def decrypt(document, passphrase)
      doc = parse(document)
      kdf = doc.fetch("kdf")
      cipher = OpenSSL::Cipher.new("aes-256-gcm").decrypt
      cipher.key = derive_key(passphrase, unb64(kdf.fetch("salt")),
                              { N: Integer(kdf.fetch("N")), r: Integer(kdf.fetch("r")), p: Integer(kdf.fetch("p")) })
      cipher.iv = unb64(doc.dig("cipher", "iv"))
      cipher.auth_tag = unb64(doc.dig("cipher", "tag"))
      cipher.auth_data = FORMAT
      (cipher.update(unb64(doc.fetch("data"))) + cipher.final).force_encoding(Encoding::UTF_8)
    rescue OpenSSL::Cipher::CipherError
      raise WrongPassphrase, "wrong passphrase"
    rescue KeyError, TypeError, ArgumentError => e
      raise Error, "not a D-cubby settings file (#{e.message})"
    end

    def parse(document)
      doc = JSON.parse(document)
      raise Error, "not a D-cubby settings file" unless doc.is_a?(Hash) && doc["format"] == FORMAT
      raise Error, "made by a newer D-cubby (settings format #{doc['version']})" unless doc["version"] == VERSION

      doc
    rescue JSON::ParserError
      raise Error, "not a D-cubby settings file"
    end

    def derive_key(passphrase, salt, cost)
      OpenSSL::KDF.scrypt(passphrase.to_s, salt: salt, N: cost[:N], r: cost[:r], p: cost[:p], length: 32)
    end

    def b64(bytes) = Base64.strict_encode64(bytes)

    def unb64(text) = Base64.strict_decode64(text.to_s)
  end
end
