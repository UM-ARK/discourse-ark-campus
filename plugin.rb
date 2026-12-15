# frozen_string_literal: true

# name: discourse-ark-campus
# about: Tell the ARK backend which public topics may be recommended to one Harbor user.
# version: 0.1.0
# authors: UM-ARK
# url: https://github.com/UM-ARK/discourse-ark-campus
# required_version: 3.2.0

after_initialize do
  class ::ArkCampusController < ::ApplicationController
    skip_before_action :verify_authenticity_token, only: :eligible
    skip_before_action :check_xhr, only: :eligible

    def eligible
      token = ENV["CAMPUS_HARBOR_TOKEN"].to_s
      supplied = request.headers["Authorization"].to_s
      return head :forbidden if token.bytesize < 32 ||
        !ActiveSupport::SecurityUtils.secure_compare(supplied, "Bearer #{token}")

      user = User.find_by(id: params[:user_id].to_i, active: true)
      return head :forbidden unless user && !user.suspended?
      ids = params[:ids]
      return head :bad_request unless ids.is_a?(Array) && ids.size <= 100 && ids.all? { |id| id.is_a?(Integer) }
      states = TopicUser.where(user_id: user.id, topic_id: ids)
      excluded = states.where("last_read_post_number > 0 OR notification_level = 0").select(:topic_id)
      muted = CategoryUser.where(user_id: user.id, notification_level: 0).select(:category_id)
      topics = Topic.where(id: ids, visible: true, archetype: "regular", deleted_at: nil)
                    .where.not(user_id: user.id).where.not(id: excluded).where.not(category_id: muted)
      guest = Guardian.new
      viewer = Guardian.new(user)
      response.headers["Cache-Control"] = "no-store"
      render json: { eligible: topics.select { |t| guest.can_see?(t) && viewer.can_see?(t) }.map(&:id) }
    end
  end

  Discourse::Application.routes.prepend do
    post "/ark-campus/eligible" => "ark_campus#eligible"
  end
end
