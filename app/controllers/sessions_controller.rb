class SessionsController < ApplicationController
  skip_before_action :authenticate_request, only: [:google_token]
  # In API controllers verify_authenticity_token may not be defined; skip it if available.
  begin
    skip_before_action :verify_authenticity_token, only: [:google_token]
  rescue ArgumentError
    # ignore if the callback isn't defined (e.g., ActionController::API)
  end

  require 'net/http'
  require 'uri'
  require 'json'

  # POST /auth/google/token
  # Accepts { token: "<google id_token>" } from client and returns app JWT
  def google_token
    id_token = params[:token] || params[:id_token]
    unless id_token.present?
      render json: { error: 'Missing id_token' }, status: :bad_request and return
    end

    uri = URI("https://oauth2.googleapis.com/tokeninfo?id_token=#{URI.encode_www_form_component(id_token)}")
    res = Net::HTTP.get_response(uri)

    unless res.is_a?(Net::HTTPSuccess)
      render json: { error: 'Invalid Google token' }, status: :unauthorized and return
    end

    info = JSON.parse(res.body)
    email = info['email']
    name = info['name']

    unless email.present?
      render json: { error: 'Email not present in token' }, status: :unprocessable_entity and return
    end

    # Only set attributes that exist on the users table. There is no `name` column,
    # so store provider/uid for future OAuth lookups instead.
    user = User.find_or_create_by(email: email) do |u|
      u.password = Devise.friendly_token[0,20]
      u.provider = 'google' if u.respond_to?(:provider=)
      u.uid = info['sub'] if u.respond_to?(:uid=)
    end

    if user.persisted?
      token = JwtService.encode(user_id: user.id) rescue nil
      if token.present?
        render json: { token: token, email: user.email }, status: :ok
      else
        render json: { error: 'Failed to generate app token' }, status: :internal_server_error
      end
    else
      render json: { error: user.errors.full_messages }, status: :unprocessable_entity
    end
  end
end
