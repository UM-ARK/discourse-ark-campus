# frozen_string_literal: true

# name: discourse-ark-campus
# about: Tell the ARK backend which public topics may be recommended to one Harbor user.
# version: 0.2.0
# authors: UM-ARK
# url: https://github.com/UM-ARK/discourse-ark-campus
# required_version: 3.2.0

after_initialize do
  class ::ArkCampusController < ::ApplicationController
    skip_before_action :verify_authenticity_token, only: %i[eligible eligible_batch]
    skip_before_action :check_xhr, only: %i[eligible eligible_batch]

    before_action :authenticate_campus

    def eligible
      user = User.find_by(id: params[:user_id].to_i, active: true)
      return head :forbidden unless user && !user.suspended?
      return head :bad_request unless valid_ids?(params[:ids], 100)

      render json: { eligible: recommendations([user], params[:ids]).fetch(user.id) }
    end

    def eligible_batch
      uids = params[:user_ids]
      ids = params[:ids]
      return head :bad_request unless valid_ids?(uids, 50) && uids.any? && valid_ids?(ids, 100)

      users = User.where(id: uids, active: true).reject(&:suspended?)
      # 停用、停權或不存在的帳號一律回傳空清單，不公開原因。
      results = uids.index_with { [] }.merge(recommendations(users, ids))
      render json: { eligible_by_user: results }
    end

    private

    def authenticate_campus
      response.headers["Cache-Control"] = "no-store"
      token = ENV["CAMPUS_HARBOR_TOKEN"].to_s
      supplied = request.headers["Authorization"].to_s
      return head :forbidden if token.bytesize < 32 ||
        !ActiveSupport::SecurityUtils.secure_compare(supplied, "Bearer #{token}")
    end

    def valid_ids?(values, limit)
      values.is_a?(Array) && values.size <= limit &&
        values.all? { |id| id.is_a?(Integer) && id.between?(1, 2_147_483_647) }
    end

    def recommendations(users, ids)
      uids = users.map(&:id)
      excluded = TopicUser.where(user_id: uids, topic_id: ids)
                          .where("last_read_post_number > 0 OR notification_level = 0")
                          .pluck(:user_id, :topic_id).to_set
      guest = Guardian.new
      topics = Topic.where(id: ids, visible: true, archetype: "regular", deleted_at: nil)
                    .includes(:category).select { |topic| guest.can_see?(topic) }
      muted = CategoryUser.where(user_id: uids, category_id: topics.map(&:category_id), notification_level: 0)
                          .pluck(:user_id, :category_id).to_set
      users.to_h do |user|
        viewer = Guardian.new(user)
        allowed = topics.filter_map do |topic|
          next if topic.user_id == user.id || excluded.include?([user.id, topic.id])
          next if muted.include?([user.id, topic.category_id])
          topic.id if viewer.can_see?(topic)
        end
        [user.id, allowed]
      end
    end
  end

  Discourse::Application.routes.prepend do
    post "/ark-campus/eligible-batch" => "ark_campus#eligible_batch"
    post "/ark-campus/eligible" => "ark_campus#eligible"
  end
end
