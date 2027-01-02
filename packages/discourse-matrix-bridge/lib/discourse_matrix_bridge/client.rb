# frozen_string_literal: true

require "json"
require "net/http"
require "openssl"
require "uri"

module DiscourseMatrixBridge
  module Client
    module_function

    def signature(body)
      secret = Config.secret.to_s
      "sha256=#{OpenSSL::HMAC.hexdigest("sha256", secret, body)}"
    end

    def verify_signature(body, header)
      secret = Config.secret.to_s
      return false if secret.empty? || header.blank?

      expected = "sha256=#{OpenSSL::HMAC.hexdigest("sha256", secret, body)}"
      ActiveSupport::SecurityUtils.secure_compare(expected, header.to_s)
    end

    def deliver(payload)
      url = URI(Config.service_url.to_s)
      raise "invalid bridge service URL" unless url.is_a?(URI::HTTP) && url.host.present?

      http = Net::HTTP.new(url.host, url.port)
      http.use_ssl = url.scheme == "https"
      http.open_timeout = 5
      http.read_timeout = 10

      request = Net::HTTP::Post.new(url.request_uri)
      request["Content-Type"] = "application/json"
      request["X-Liuxu-Bridge-Signature"] = signature(payload)
      request.body = payload

      response = http.request(request)
      unless response.is_a?(Net::HTTPSuccess)
        raise "bridge service returned HTTP #{response.code}: #{response.body.to_s[0, 200]}"
      end

      response
    end
  end
end
