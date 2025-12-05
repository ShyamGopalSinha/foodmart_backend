class DashboardsController < ApplicationController
    before_action :authenticate_request
  include Rails.application.routes.url_helpers
  before_action :set_product, only: [:update, :destroy, :edit]

  def summary
       Rails.logger.debug "Authorization Header: #{request.headers['Authorization']}"

    #authorize Product, :summary?, policy_class: ProductPolicy
    products = Product.order(id: :desc)
    products_with_images = products.map do |product|
      product.as_json(only: [:id, :name, :price, :category_name]).merge(
        image_url: product.image.attached? ? url_for(product.image) : nil,
        stock_quantity: product.stock&.quantity || 0
      )
    end
    render json: products_with_images
  end

  def show
    @product = Product.find_by(id: params[:id])
    unless @product
      render json: { error: 'Product not found' }, status: :not_found and return
    end

    render json: @product.as_json(only: [:id, :name, :price, :category_name]).merge(
      image_url: @product.image.attached? ? url_for(@product.image) : nil,
      stock_quantity: @product.stock&.quantity || 0
    ), status: :ok
  end

  def count
  render json: { count: Product.count }
  end
  def create_or_update_stock
  product_id = params[:stock][:product_id]
  quantity = params[:stock][:quantity]
  
  @stock = Stock.find_or_create_by(product_id: product_id)
  @stock.update(quantity: quantity)
  
  render json: @stock
  end

  def create
    #authorize Product, :create?, policy_class: ProductPolicy
    product = Product.new(product_params.except(:quantity))
   # product.user = current_user if product.respond_to?(:user=)
    if product.save
      # create or update stock if quantity provided
      if product_params[:quantity].present?
        qty = product_params[:quantity].to_i
        if product.stock
          product.stock.update(quantity: qty)
        else
          product.create_stock(quantity: qty)
        end
      end
      render json: product.as_json.merge(image_url: product.image.attached? ? url_for(product.image) : nil), status: :ok
    else
      render json: { errors: product.errors.full_messages }, status: :unprocessable_entity
    end
  end

  def edit
    #authorize @product, :edit?, policy_class: ProductPolicy
    if @product
      render json: @product.as_json.merge(image_url: @product.image.attached? ? url_for(@product.image) : nil), status: :ok
    else
      render json: { error: 'Product not found' }, status: :not_found
    end
  end

  def update
  @product = Product.find(params[:id])
  if product_params[:image].present?
    @product.image.attach(product_params[:image])
  end

  if @product.update(product_params.except(:image))
    render json: @product
  else
    render json: @product.errors, status: :unprocessable_entity
  end
end


  def destroy
    @product = Product.find(params[:id])
    #authorize @product, :destroy?, policy_class: ProductPolicy if @product
    if @product
      @product.destroy
      render json: { message: 'Product deleted successfully' }, status: :ok
    else
      render json: { error: 'Product not found' }, status: :not_found
    end
  end

  private

  def set_product
    @product = Product.find_by(id: params[:id])
    render json: { error: 'Product not found' }, status: :not_found unless @product
  end

  def product_params
    params.require(:product).permit(:name, :price, :category_name, :image, :quantity)
  end
end
 