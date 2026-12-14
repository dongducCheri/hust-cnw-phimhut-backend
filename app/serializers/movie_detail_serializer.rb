class MovieDetailSerializer < MovieSummarySerializer
  attributes :vote_count, :age_rating, :overview, :trailer_url
  many :episodes, resource: EpisodeSerializer

  attribute :is_vip do |movie|
    user = params[:current_user]
    user.present? && user.vip_for?(movie)
  end

  attribute :vip_expires_at do |movie|
    params[:current_user]&.active_vip_purchase_for(movie)&.expires_at
  end

  attribute :creators do |movie|
    movie.movie_credits.select(&:crew?).map do |c|
      { person_id: c.person_id, name: c.person.name, job: c.job }
    end
  end

  attribute :casts do |movie|
    movie.movie_credits.select(&:cast?).map do |c|
      {
        person_id: c.person_id,
        name: c.person.name,
        character_name: c.character_name,
        profile_url: c.person.profile_url,
        order_index: c.order_index
      }
    end
  end
end