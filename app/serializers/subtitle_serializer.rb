class SubtitleSerializer < BaseSerializer
  attributes :id, :episode_id, :user_id, :language, :label, :cue_count, :created_at

  attribute :user_name do |subtitle|
    subtitle.user&.name
  end
end
