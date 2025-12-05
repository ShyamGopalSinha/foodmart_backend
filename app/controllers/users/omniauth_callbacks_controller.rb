class Users::OmniauthCallbacksController < Devise::OmniauthCallbacksController
  # This should prevent your JWT middleware or other custom logic from blocking the OAuth callback
  skip_before_action :authenticate_request, only: [:google_oauth2,:failure]

  def google_oauth2
    auth = request.env['omniauth.auth']
    Rails.logger.debug "Received OmniAuth data: #{auth.inspect}"

    if auth.nil?
      Rails.logger.error "OmniAuth data missing. Redirecting to root."
      redirect_to root_path, alert: "Authentication failed. No data received."
      return
    end

    # Prefer model helper which sets provider/uid and avoids non-existent attributes
    user = User.from_omniauth(auth)
    if user.nil?
      user = User.find_or_create_by(email: auth.info.email) do |u|
        u.password = Devise.friendly_token[0, 20]
        u.provider = auth.provider if u.respond_to?(:provider=)
        u.uid = auth.uid if u.respond_to?(:uid=)
      end
    end

    if user.persisted?
      # Set your own JWT token here if needed
      token = JwtService.encode(user_id: user.id) # assuming you have a JwtService
      Rails.logger.info "Generated token for user #{user.email}: #{token}"

      redirect_to "http://localhost:3001/oauth_success?token=#{token}&email=#{user.email}"
    else
      Rails.logger.error "User couldn't be persisted: #{user.errors.full_messages}"
      redirect_to root_path, alert: "Failed to login via Google."
    end
  end

  def failure
    # Diagnostic logging to capture why OmniAuth failed (helps find nil `token` calls)
    begin
      omniauth_auth = request.env['omniauth.auth']
      omniauth_error = request.env['omniauth.error']
      omniauth_error_type = request.env['omniauth.error.type']
      Rails.logger.error "OmniAuth failure -- omniauth.auth=#{omniauth_auth.inspect}, omniauth.error=#{omniauth_error.inspect}, omniauth.error.type=#{omniauth_error_type.inspect}, params=#{params.to_unsafe_h.except('omniauth.auth','omniauth.error','omniauth_callback').inspect}"
      # log a backtrace if an exception object is present
      if omniauth_error.respond_to?(:backtrace)
        Rails.logger.error "OmniAuth error backtrace: #{omniauth_error.backtrace.join("\n")}" rescue nil
      end
    rescue => e
      Rails.logger.error "Error while logging omniauth failure diagnostics: #{e.class} #{e.message}\n#{e.backtrace&.join("\n")}" rescue nil
    ensure
      render json: { error: "OAuth failed" }, status: :unprocessable_entity
    end
  end

end


