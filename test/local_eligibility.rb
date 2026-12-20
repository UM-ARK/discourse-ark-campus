# frozen_string_literal: true

# 只在獨立的本機 Discourse 測試容器執行。測試帳號和話題會回滾。
abort "Local Harbor required" unless ENV["HARBOR_LOCAL_ONLY"] == "yes" &&
  Discourse.current_hostname.match?(/\A(?:localhost|127\.0\.0\.1)(?::\d+)?\z/) &&
  SiteSetting.disable_emails == "yes"

token = ENV.fetch("CAMPUS_HARBOR_TOKEN")
abort "Local token required" if token.bytesize < 32

ActiveRecord::Base.transaction do
  http = ActionDispatch::Integration::Session.new(Discourse::Application)
  http.host! "localhost"
  request = lambda do |params, status: 200, path: "eligible-batch", auth: true|
    headers = auth ? { "Authorization" => "Bearer #{token}" } : {}
    http.post "/ark-campus/#{path}", params: params, headers: headers, as: :json
    raise "Expected #{status}, got #{http.response.status}" unless http.response.status == status
    JSON.parse(http.response.body) if status == 200
  end

  suffix = SecureRandom.hex(5)
  users = 5.times.map do |i|
    name = "campus#{i}#{suffix}"
    User.create!(username: name, email: "#{name}@example.org", active: true, approved: true)
  end
  author, reader, suspended, inactive, viewer = users
  public_ids = Category.where(read_restricted: false).limit(2).ids
  raise "Need two public categories" unless public_ids.size == 2
  staff = Category.find_by!(read_restricted: true)
  topics = [*([public_ids.first] * 3), public_ids.last, staff.id, public_ids.first].map.with_index do |cat, i|
    PostCreator.create!(
      author, category: cat, title: "Campus eligibility example #{i} #{suffix}",
      raw: "Local example for testing recommendation eligibility #{i} #{suffix}",
      skip_validations: true, skip_jobs: true, skip_rate_limits: true,
    ).topic
  end
  topics.last.update_columns(visible: false)
  TopicUser.find_or_create_by!(topic: topics[1], user: reader).update!(last_read_post_number: 1)
  TopicUser.find_or_create_by!(topic: topics[2], user: reader).update!(notification_level: 0)
  CategoryUser.create!(category_id: public_ids.last, user: reader, notification_level: 0)
  suspended.update_columns(suspended_till: 1.day.from_now)
  inactive.update_columns(active: false)

  ids = topics.map(&:id)
  body = { user_ids: users.map(&:id), ids: ids }
  expected = {
    author.id.to_s => [], reader.id.to_s => [ids.first], suspended.id.to_s => [],
    inactive.id.to_s => [], viewer.id.to_s => ids.first(4).sort,
  }
  actual = request.call(body).fetch("eligible_by_user")
  raise "Unexpected eligibility" unless actual.transform_values(&:sort) == expected
  legacy = request.call({ user_id: reader.id, ids: ids }, path: "eligible")
  raise "Legacy mismatch" unless legacy.fetch("eligible") == [ids.first]
  request.call(body, auth: false, status: 403)
  request.call(body.merge(ids: [true]), status: 400)
  request.call(body.merge(user_ids: [reader.id] * 51), status: 400)
  request.call(body.merge(ids: [ids.first] * 101), status: 400)
  raise ActiveRecord::Rollback
end
puts "PASS local Harbor eligibility"
