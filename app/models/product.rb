class Product < ApplicationRecord
    include Rails.application.routes.url_helpers
    # enum status: { active: "active", pending: "pending", archived: "archived" }
    has_one_attached :image
    belongs_to :user, optional: true
    has_many :order_items
    has_one :stock, dependent: :destroy

    after_create :create_default_stock

    def create_default_stock
      # create stock with 0 quantity if none provided elsewhere
      create_stock(quantity: 0) unless stock
    end

  def image_url
    Rails.application.routes.url_helpers.rails_blob_url(image, only_path: true) if image.attached?
  end
end
