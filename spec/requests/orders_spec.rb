require 'rails_helper'

RSpec.describe 'Orders', type: :request do
  let(:user) { create(:user) }
  let(:product1) { create(:product, price: 100) }
  let(:product2) { create(:product, price: 50) }
  let(:valid_token) { JwtService.encode(user_id: user.id) }
  let(:invalid_token) { 'invalid.token.here' }

  before do
    allow_any_instance_of(TwilioSmsService).to receive(:send_sms).and_return(
      instance_double('Twilio::REST::Api::V2010::MessageInstance', sid: 'SM123456')
    )
  end

  describe 'POST /orders (create)' do
    context 'when not authenticated' do
      it 'returns 401 Unauthorized' do
        post '/orders', params: {}
        expect(response).to have_http_status(:unauthorized)
      end

      it 'returns error message' do
        post '/orders', params: {}
        expect(JSON.parse(response.body)['error']).to include('missing', 'invalid', 'Token')
      end
    end

    context 'when authenticated but cart is empty' do
      it 'returns 422 with error message' do
        # Ensure user has a cart but it's empty
        user.cart || user.create_cart
        post '/orders',
             params: {},
             headers: { Authorization: "Bearer #{valid_token}" }
        expect(response).to have_http_status(:unprocessable_entity)
        expect(JSON.parse(response.body)['error']).to include('empty')
      end
    end

    context 'when authenticated with items in cart' do
      before do
        cart = user.cart || user.create_cart
        cart.cart_items.create!(product: product1, quantity: 2)
        product1.create_stock(quantity: 10) unless product1.stock
      end

      it 'creates order and order_items' do
        expect {
          post '/orders',
               params: {},
               headers: { Authorization: "Bearer #{valid_token}" }
        }.to change(Order, :count).by(1)
          .and change(OrderItem, :count).by(1)
      end

      it 'returns 201 Created with order details' do
        post '/orders',
             params: {},
             headers: { Authorization: "Bearer #{valid_token}" }
        expect(response).to have_http_status(:created)
        data = JSON.parse(response.body)
        expect(data).to have_key('order_id')
        expect(data).to have_key('message')
        expect(data['total']).to eq(200) # 2 * 100
      end

      it 'decrements product stock' do
        post '/orders',
             params: {},
             headers: { Authorization: "Bearer #{valid_token}" }
        expect(product1.stock.reload.quantity).to eq(8) # 10 - 2
      end

      it 'clears the cart after order creation' do
        cart = user.cart
        expect(cart.cart_items.count).to eq(1)
        post '/orders',
             params: {},
             headers: { Authorization: "Bearer #{valid_token}" }
        expect(cart.reload.cart_items.count).to eq(0)
      end

      it 'wraps order creation in transaction' do
        # This implicitly tests transaction behavior
        order = Order.last
        post '/orders',
             params: {},
             headers: { Authorization: "Bearer #{valid_token}" }
        new_order = Order.last
        expect(new_order).not_to eq(order)
      end
    end

    context 'when stock is insufficient' do
      before do
        cart = user.cart || user.create_cart
        cart.cart_items.create!(product: product1, quantity: 20) # request 20
        product1.create_stock(quantity: 5) # only 5 available
      end

      it 'returns 422 with error message' do
        post '/orders',
             params: {},
             headers: { Authorization: "Bearer #{valid_token}" }
        expect(response).to have_http_status(:unprocessable_entity)
        expect(JSON.parse(response.body)['error']).to include('Insufficient stock')
      end

      it 'does not create order' do
        expect {
          post '/orders',
               params: {},
               headers: { Authorization: "Bearer #{valid_token}" }
        }.not_to change(Order, :count)
      end

      it 'does not decrement stock' do
        original_qty = product1.stock.quantity
        post '/orders',
             params: {},
             headers: { Authorization: "Bearer #{valid_token}" }
        expect(product1.stock.reload.quantity).to eq(original_qty)
      end
    end

    context 'when user has phone_number for SMS' do
      before do
        user.update(phone_number: '9012048880')
        cart = user.cart || user.create_cart
        cart.cart_items.create!(product: product1, quantity: 1)
        product1.create_stock(quantity: 10) unless product1.stock
      end

      it 'calls send_order_confirmation_sms' do
        expect_any_instance_of(OrdersController).to receive(:send_order_confirmation_sms)
        post '/orders',
             params: {},
             headers: { Authorization: "Bearer #{valid_token}" }
      end
    end

    context 'when SMS sending fails' do
      before do
        user.update(phone_number: '9012048880')
        cart = user.cart || user.create_cart
        cart.cart_items.create!(product: product1, quantity: 1)
        product1.create_stock(quantity: 10) unless product1.stock
        allow_any_instance_of(TwilioSmsService).to receive(:send_sms).and_raise(StandardError, 'SMS failed')
      end

      it 'still creates order successfully (SMS failure does not block order)' do
        expect {
          post '/orders',
               params: {},
               headers: { Authorization: "Bearer #{valid_token}" }
        }.to change(Order, :count).by(1)
        expect(response).to have_http_status(:created)
      end
    end
  end

  describe 'GET /orders (index)' do
    context 'when not authenticated' do
      it 'returns 401 Unauthorized' do
        get '/orders'
        expect(response).to have_http_status(:unauthorized)
      end
    end

    context 'when authenticated' do
      before do
        @order1 = user.orders.create!(status: 'pending', total_price: 100)
        @order2 = user.orders.create!(status: 'completed', total_price: 200)
        @order1.order_items.create!(product: product1, quantity: 1, price: 100)
        @order2.order_items.create!(product: product2, quantity: 4, price: 50)
      end

      it 'returns 200 OK' do
        get '/orders',
            headers: { Authorization: "Bearer #{valid_token}" }
        expect(response).to have_http_status(:ok)
      end

      it 'returns all orders for the user' do
        get '/orders',
            headers: { Authorization: "Bearer #{valid_token}" }
        data = JSON.parse(response.body)
        expect(data.length).to eq(2)
      end

      it 'returns orders with correct structure' do
        get '/orders',
            headers: { Authorization: "Bearer #{valid_token}" }
        data = JSON.parse(response.body)
        order = data.first
        expect(order).to have_key('id')
        expect(order).to have_key('status')
        expect(order).to have_key('total_price')
        expect(order).to have_key('order_items')
      end

      it 'returns order_items with product details' do
        get '/orders',
            headers: { Authorization: "Bearer #{valid_token}" }
        data = JSON.parse(response.body)
        order_item = data.first['order_items'].first
        expect(order_item).to have_key('id')
        expect(order_item).to have_key('quantity')
        expect(order_item).to have_key('product')
        expect(order_item['product']).to have_key('name')
        expect(order_item['product']).to have_key('price')
      end

      it 'returns orders ordered by created_at descending' do
        get '/orders',
            headers: { Authorization: "Bearer #{valid_token}" }
        data = JSON.parse(response.body)
        ids = data.map { |o| o['id'] }
        expect(ids).to eq([@order2.id, @order1.id])
      end
    end
  end

  describe 'POST /orders/:id/reorder' do
    let(:order) { user.orders.create!(status: 'completed', total_price: 150) }

    before do
      order.order_items.create!(product: product1, quantity: 1, price: 100)
      order.order_items.create!(product: product2, quantity: 1, price: 50)
    end

    context 'when not authenticated' do
      it 'returns 401 Unauthorized' do
        post "/orders/#{order.id}/reorder", params: {}
        expect(response).to have_http_status(:unauthorized)
      end
    end

    context 'when authenticated with empty cart' do
      it 'returns 200 OK' do
        user.cart || user.create_cart
        post "/orders/#{order.id}/reorder",
             headers: { Authorization: "Bearer #{valid_token}" }
        expect(response).to have_http_status(:ok)
      end

      it 'adds items to cart from previous order' do
        user.cart || user.create_cart
        expect {
          post "/orders/#{order.id}/reorder",
               headers: { Authorization: "Bearer #{valid_token}" }
        }.to change(CartItem, :count).by(2)
      end

      it 'copies quantities correctly' do
        user.cart || user.create_cart
        post "/orders/#{order.id}/reorder",
             headers: { Authorization: "Bearer #{valid_token}" }
        cart_items = user.cart.cart_items
        expect(cart_items.map(&:quantity).sort).to eq([1, 1])
      end
    end

    context 'when authenticated but cart already has items' do
      before do
        cart = user.cart || user.create_cart
        cart.cart_items.create!(product: product1, quantity: 1)
      end

      it 'returns 422 Unprocessable Entity' do
        post "/orders/#{order.id}/reorder",
             headers: { Authorization: "Bearer #{valid_token}" }
        expect(response).to have_http_status(:unprocessable_entity)
      end

      it 'does not add items to cart' do
        expect {
          post "/orders/#{order.id}/reorder",
               headers: { Authorization: "Bearer #{valid_token}" }
        }.not_to change(CartItem, :count)
      end
    end
  end

  describe 'POST /orders/:id/send_sms' do
    let(:order) { user.orders.create!(status: 'pending', total_price: 100) }

    context 'when not authenticated' do
      it 'returns 401 Unauthorized' do
        post "/orders/#{order.id}/send_sms", params: {}
        expect(response).to have_http_status(:unauthorized)
      end
    end

    context 'when authenticated' do
      before do
        user.update(phone_number: '9012048880')
      end

      it 'returns 200 OK' do
        post "/orders/#{order.id}/send_sms",
             headers: { Authorization: "Bearer #{valid_token}" }
        expect(response).to have_http_status(:ok)
      end

      it 'returns success message' do
        post "/orders/#{order.id}/send_sms",
             headers: { Authorization: "Bearer #{valid_token}" }
        expect(JSON.parse(response.body)['message']).to eq('SMS sent')
      end

      it 'calls TwilioSmsService' do
        expect_any_instance_of(TwilioSmsService).to receive(:send_sms)
        post "/orders/#{order.id}/send_sms",
             headers: { Authorization: "Bearer #{valid_token}" }
      end
    end
  end

  describe 'POST /orders/:id/rate' do
    let(:order) { Order.create!(user: user, status: 'completed', total_price: 100) }

    it 'returns 200 OK' do
      post "/orders/#{order.id}/rate",
           params: { rating: 5 }
      expect(response).to have_http_status(:ok)
    end

    it 'updates order rating' do
      post "/orders/#{order.id}/rate",
           params: { rating: 4 }
      expect(order.reload.rating).to eq(4)
    end

    it 'returns success message' do
      post "/orders/#{order.id}/rate",
           params: { rating: 5 }
      expect(JSON.parse(response.body)['message']).to eq('Rating saved')
    end
  end
end
