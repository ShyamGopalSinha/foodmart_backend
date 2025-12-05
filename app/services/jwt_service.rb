require 'jwt'

class JwtService
  ALG = 'HS256'.freeze

  def self.secret
    # Use credentials secret_key_base or fallback to Rails.application.secrets.secret_key_base
    Rails.application.credentials.secret_key_base || Rails.application.secrets.secret_key_base
  end

  def self.encode(payload = {}, exp: 120.minutes.from_now)
    payload = payload.dup
    # normalize common claim names: use 'sub' (subject) for user id if provided as :user_id
    if payload.key?(:user_id)
      payload[:sub] = payload.delete(:user_id)
    end
    payload[:exp] = exp.to_i
    JWT.encode(payload, secret, ALG)
  end

  def self.decode(token)
    decoded = JWT.decode(token, secret, true, algorithm: ALG)
    decoded[0].with_indifferent_access
  rescue JWT::DecodeError => e
    Rails.logger.error "JWT decode error: #{e.message}"
    nil
  end
end
