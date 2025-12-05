class WebhooksController < ApplicationController
  skip_before_action :authenticate_request

  def stripe
    payload = request.body.read
    sig_header = request.env['HTTP_STRIPE_SIGNATURE']
    endpoint_secret = Rails.application.credentials.dig(:stripe, :webhook_secret)

    begin
      event = Stripe::Webhook.construct_event(payload, sig_header, endpoint_secret)
    rescue JSON::ParserError
      return render json: { error: "Invalid payload" }, status: 400
    rescue Stripe::SignatureVerificationError
      return render json: { error: "Invalid signature" }, status: 400
    end

    if event['type'] == 'checkout.session.completed'
      session = event.data.object

      line_items = Stripe::Checkout::Session.list_line_items(session.id)
      Rails.logger.info "WEBHOOK SESSION METADATA: #{session.metadata.to_json}"
      Rails.logger.info "WEBHOOK LINE ITEMS: #{line_items.data.to_json}"

      user_id = session.metadata["user_id"]

      ActiveRecord::Base.transaction do
        order = Order.create!(
          user_id: user_id,
          total_price: session.amount_total,
          stripe_session_id: session.id,
          stripe_payment_intent_id: session.payment_intent,
          status: session.payment_status,
          payment_method: "card"
        )

        line_items.data.each do |li|
          product_details = Stripe::Product.retrieve(li.price.product)

          product_id = product_details.metadata["product_id"]

          Rails.logger.info "EXTRACTED PRODUCT_ID => #{product_id}"

          order.order_items.create!(
            product_id: product_id,
            quantity: li.quantity,
            price: li.amount_total
          )
        end
      end
       Cart.where(user_id: user_id).destroy_all
      Rails.logger.info "Order + OrderItems created successfully."
    end

    render json: { message: "Event processed" }
  end
end
