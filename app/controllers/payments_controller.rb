class PaymentsController < ApplicationController
  skip_before_action :authenticate_request, only: [:success, :cancel]

  def create
   Rails.logger.info "Creating Stripe checkout session with params: #{params.inspect}"
    items = params[:items] || []

    line_items = items.map do |item|
      {
        price_data: {
          currency: 'inr',
          product_data: {
            name: item[:name] || 'Unnamed Product',
            metadata: {
          product_id: item["product_id"],
          status: item["status"]
        }
          },
          unit_amount: item[:unit_amount].to_i    
        },
        quantity: item[:quantity].to_i
      }
    end
 Rails.logger.debug "Payment create params: #{line_items.inspect}"
    metadata = {
      user_id: current_user.id.to_s,
      items: items.to_json
    }

    session = Stripe::Checkout::Session.create(
      payment_method_types: ['card'],
      mode: 'payment',
      line_items: line_items,
      success_url: 'http://localhost:3001/payment-success',
      cancel_url: 'http://localhost:3001/payment-cancel',
      metadata: metadata
    )

    Rails.logger.debug "Stripe session created: #{session.inspect}"

    render json: { id: session.id }
  end

  def success
    render json: { message: "Payment successful!" }
  end

  def cancel
    render json: { message: "Payment canceled." }
  end
end
