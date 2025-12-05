class OrdersController < ApplicationController
 before_action :authenticate_request, only: [:create, :index,:reorder, :rate  ]
include Rails.application.routes.url_helpers
  def create
    cart = current_user.cart
    cart_items = cart.cart_items.includes(:product)

    if cart_items.empty?
      render json: { error: 'Cart is empty' }, status: :unprocessable_entity
      return
    end
     Rails.logger.info "stock check for order creation"
     Rails.logger.info "Current user phone number: #{current_user.phone_number.inspect}"
    # Wrap in transaction to ensure atomicity: create order + decrement stock or rollback
    begin
      Order.transaction do
        # First, validate that all products have sufficient stock
        cart_items.each do |cart_item|
          stock = cart_item.product.stock
          if !stock || stock.quantity < cart_item.quantity
            raise "Insufficient stock for #{cart_item.product.name}. Available: #{stock&.quantity || 0}, Requested: #{cart_item.quantity}"
          end
        end

        # Create the order
        order = current_user.orders.create!(
          status: 'pending',
          total_price: cart_items.sum { |item| item.quantity * item.product.price }
        )

        # Create order items and decrement stock
        cart_items.each do |cart_item|
          order.order_items.create!(
            product: cart_item.product,
            quantity: cart_item.quantity,
            price: cart_item.product.price
          )

          # Decrement stock for the product
          stock = cart_item.product.stock
          stock.update!(quantity: stock.quantity - cart_item.quantity)
        end

        # Clear cart after successful order and stock decrement
        current_user.cart.cart_items.destroy_all

        # Send SMS confirmation if phone_number is available
        Rails.logger.info "Current user phone number: #{current_user.phone_number.inspect}"
        if current_user.phone_number.present?
          begin
            send_order_confirmation_sms(order)
            Rails.logger.info "Order confirmation SMS sent for order"
          rescue => sms_error
            Rails.logger.error "Failed to send SMS for order"
            # Don't fail the order if SMS fails, just log it
          end
        else
          Rails.logger.warn "No phone number available for user #{current_user.id}, skipping SMS"
        end

        render json: {
          order_id: order.id,
          message: 'Order created successfully',
          total: order.total_price
        }, status: :created
      end
    rescue => e
      Rails.logger.error "Order creation failed: #{e.message}"
      render json: { error: e.message }, status: :unprocessable_entity
    end
  end

 def index
  orders = current_user.orders
    .includes(order_items: { product: { image_attachment: :blob } })
    .order(created_at: :desc)

  render json: orders.map { |order|
    {
      id: order.id,
      status: order.status,
      total_price: order.total_price,
      created_at: order.created_at,
      rating: order.rating,
      order_items: order.order_items.map do |item|
        product = item.product
        {
          id: item.id,
          quantity: item.quantity,
          price: item.price,
          product: {
            id: product.id,
            name: product.name,
            price: product.price,
            image_url: product.image.attached? ? url_for(product.image) : nil
          }
        }
      end   
    }
  }
end

  def send_sms
    order = current_user.orders.find(params[:id])
    send_order_confirmation_sms(order)
    render json: { message: "SMS sent" }
  end
def reorder
  Rails.logger.info "user ID: #{current_user.inspect}"
    order = current_user.orders.find(params[:id])
    cart = current_user.cart || current_user.create_cart
    if cart.cart_items.exists?
      render json: { error: "Cart is not empty. Please clear your cart before reordering." }, status: :unprocessable_entity
      return
    end
    order.order_items.each do |item|
      cart.cart_items.create!(
        product_id: item.product_id,
        quantity: item.quantity
      )
    end

    render json: { message: "Items added to cart" }, status: :ok
end

def rate
  order = Order.find(params[:id])
  order.update!(rating: params[:rating])

  render json: { message: "Rating saved" }, status: 200
end
private

def send_order_confirmation_sms(order)
  Rails.logger.info "send_order_confirmation_sms called for order #{order.id}"
  to_number = current_user&.phone_number
  Rails.logger.info "Current user id=#{current_user&.id} phone_number=#{to_number.inspect}"

  unless to_number.present?
    Rails.logger.warn "No phone number for user #{current_user&.id}; skipping SMS"
    return
  end
  # Normalize to E.164: if number does not start with '+', prepend default country code
  default_cc = Rails.application.credentials.dig(:twilio, :default_country_code) || '+91'
  normalized_to = to_number.start_with?('+') ? to_number : "#{default_cc}#{to_number}"
  Rails.logger.info "Normalized phone number for SMS: #{normalized_to}"

  twilio = TwilioSmsService.new(
    account_sid: Rails.application.credentials.dig(:twilio, :account_sid),
    auth_token: Rails.application.credentials.dig(:twilio, :auth_token),
    from_phone_number: Rails.application.credentials.dig(:twilio, :phone_number)
  )

  message = "Thank you for your order ##{order.id}! Your total is $#{order.total_price}."

  begin
    result = twilio.send_sms(
      to_phone_number: normalized_to,
      body: message
    )
    Rails.logger.info "Twilio send_sms result: #{result&.sid || result.inspect}"
    result
  rescue => ex
    Rails.logger.error "Twilio send failed: #{ex.class} #{ex.message}\n#{ex.backtrace&.first(5)&.join("\n")}" rescue nil
    nil
  end
  end
end
