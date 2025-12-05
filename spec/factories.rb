FactoryBot.define do
  factory :user do
    email { Faker::Internet.unique.email }
    password { 'password123' }
    password_confirmation { 'password123' }
    jti { SecureRandom.uuid }

    after(:create) do |user|
      user.create_cart unless user.cart
    end
  end

  factory :product do
    name { Faker::Commerce.product_name }
    price { rand(10..1000) }
    category_name { Faker::Commerce.department }
  end

  factory :stock do
    product
    quantity { rand(5..50) }
  end

  factory :cart do
    user
  end

  factory :cart_item do
    cart
    product
    quantity { rand(1..5) }
  end

  factory :order do
    user
    status { 'pending' }
    total_price { rand(100..5000) }
  end

  factory :order_item do
    order
    product
    quantity { rand(1..5) }
    price { product.price }
  end
end
