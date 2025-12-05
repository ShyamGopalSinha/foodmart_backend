# app/controllers/users/registrations_controller.rb
class Users::RegistrationsController < Devise::RegistrationsController
  skip_before_action :authenticate_request, only: [:create]
  respond_to :json

  def create
    Rails.logger.info"signup params #{sign_up_params.inspect}"
    build_resource(sign_up_params)

    resource.save
    Rails.logger.info"resource errors #{resource.errors.full_messages}"
    Rails.logger.info"resource persisted? #{resource.persisted?}"
    if resource.persisted?
      render json: {
        status: { code: 200, message: 'Signed up successfully.' },
        data: resource
      }, status: :ok
    else
      render json: {
        status: { code: 422, message: 'User could not be created successfully.', errors: resource.errors.full_messages }
      }, status: :unprocessable_entity
    end
  end

  private

  def sign_up_params
    params.require(:user).permit(:email, :password, :password_confirmation,:phone_number)
  end
end
