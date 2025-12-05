class AddRatingToOrders < ActiveRecord::Migration[7.2]
  def change
    add_column :orders, :rating, :integer
  end
end
