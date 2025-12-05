# config/initializers/omniauth_patch.rb

require 'omniauth-oauth2'

OmniAuth::Strategies::OAuth2.class_eval do
  def callback_phase
    if request.params['error']
      fail!(request.params['error'], OmniAuth::Strategies::OAuth2::CallbackError.new(
        request.params['error'],
        request.params['error_description'],
        request.params['error_uri']
      ))
    else
      # Only try to exchange a code for an access token when the callback includes a 'code' param.
      # If the request comes from a client that POSTs a token (or other flow), skip build_access_token
      # to avoid nil access_token errors inside strategy credential handling.
      if request.params['code'].present?
        self.access_token = build_access_token
      end

      if access_token && access_token.respond_to?(:expired?) && access_token.expired?
        fail!(:token_expired, OmniAuth::Strategies::OAuth2::CallbackError.new(:token_expired, 'The OAuth2 token has expired'))
      else
        super
      end
    end
  rescue ::OAuth2::Error, OmniAuth::Strategies::OAuth2::CallbackError => e
    fail!(:invalid_credentials, e)
  end
end
