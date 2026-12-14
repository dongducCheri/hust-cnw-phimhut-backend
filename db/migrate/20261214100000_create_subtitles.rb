class CreateSubtitles < ActiveRecord::Migration[8.1]
  def change
    create_table :subtitles do |t|
      t.references :episode, null: false, foreign_key: true
      t.references :user, null: false, foreign_key: true
      t.string :language, null: false # mã ngôn ngữ: vi, en, ja, ...
      t.string :label, null: false    # tên hiển thị trong menu CC, vd "Tiếng Việt (fansub)"
      t.text :content, null: false    # nội dung WebVTT đã chuẩn hoá
      t.integer :cue_count, null: false, default: 0

      t.timestamps
    end

    # Mỗi user chỉ có 1 bản phụ đề cho mỗi ngôn ngữ của 1 tập
    add_index :subtitles, [:episode_id, :user_id, :language], unique: true
  end
end
