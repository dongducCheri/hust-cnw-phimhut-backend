class CreateMoviePurchases < ActiveRecord::Migration[8.1]
  def change
    create_table :movie_purchases do |t|
      t.references :user, null: false, foreign_key: true
      t.references :movie, null: false, foreign_key: true
      t.integer :price, null: false, default: 800
      t.datetime :purchased_at, null: false
      t.datetime :expires_at, null: false

      t.timestamps
    end
  end
end