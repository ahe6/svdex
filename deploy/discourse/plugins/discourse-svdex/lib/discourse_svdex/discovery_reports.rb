# frozen_string_literal: true

module DiscourseSvdex
  class DiscoveryWindow < ActiveRecord::Base
    self.table_name = "svdex_discovery_windows"
  end

  class DiscoveryReport < ActiveRecord::Base
    self.table_name = "svdex_discovery_reports"
    belongs_to :user, optional: true
    belongs_to :window, class_name: "DiscourseSvdex::DiscoveryWindow", optional: true

    KINDS = %w[company fund person security].freeze
    REVIEW_STATES = %w[in_review accepted duplicate disputed declined].freeze
  end

  # Resolve references against the existing records. Finance tips that are not
  # already eligible for public discovery remain text in a private report.
  class DiscoveryTargets
    PROFILE_KINDS = { "company" => "companies", "person" => "people", "fund" => "funds" }.freeze
    def initialize(guardian)
      @guardian = guardian
    end

    def options(kind, query: nil, key: nil)
      return security_options(query, key) if kind == "security"

      prefix, id = key.to_s.split("-", 2)
      results = []
      independent_profiles = defined?(Prototypes::CompanyProfileRecord) && Prototypes::CompanyProfileRecord.table_exists?
      profile_kind = PROFILE_KINDS.fetch(kind)
      if independent_profiles && (!key || prefix == "profile")
        scope = Prototypes::CompanyProfileRecord.where(kind: profile_kind, listed: true)
        results = matching(scope, query, id).map { |record| profile_option(record) }
      end
      return results.first(12) if (key && prefix != "account") || results.size >= 12

      scope = User.where(active: true, staged: false)
      organizations = GroupUser.where(group_id: Group.where(name: SiteSetting.svdex_companies_group_name)).select(:user_id)
      funds = GroupUser.where(group_id: Group.where(name: SiteSetting.svdex_funds_group_name)).select(:user_id)
      scope =
        case kind
        when "company" then scope.where(id: organizations).where.not(id: funds)
        when "fund" then scope.where(id: funds)
        when "person" then scope.where.not(id: organizations)
        end
      matching(scope, query, id).each do |account|
        next unless @guardian.public_can_see_profiles? && @guardian.can_see_profile?(account)
        canonical = Prototypes::CompanyProfiles.canonical_for_account(account, profile_kind) if independent_profiles
        if canonical
          results << profile_option(canonical)
        else
          results << { id: "account-#{account.id}", name: account.name.presence || account.username, url: "#{account.relative_url}/summary" }
        end
      end
      results.uniq { |item| item[:id] }.first(12)
    end

    private

    def profile_option(record)
      { id: "profile-#{record.id}", name: record.name, url: record.profile_url }
    end

    def matching(scope, query, id, field: "name")
      return scope.where(id: id).limit(1) if id.present?
      return scope.none if query.blank?
      scope.where("#{field} ILIKE ?", "%#{ActiveRecord::Base.sanitize_sql_like(query)}%").order(field, :id).limit(30)
    end

    def security_options(query, key)
      prefix, id = key.to_s.split("-", 2)
      return [] if key && prefix != "topic"

      public_guardian = Guardian.new
      scope = CompanyDirectory.offering_scope(public_guardian).where(category_id: SecuritiesDirectory.public_category&.id)
      matching(scope, query, id, field: "title").filter_map do |topic|
        next unless topic.visible? && @guardian.can_see?(topic) && !topic.tags.exists?(name: "506b")
        { id: "topic-#{topic.id}", name: topic.title, url: topic.relative_url }
      end.first(12)
    end
  end

  class DiscoveryReportsController < ::ApplicationController
    requires_plugin PLUGIN_NAME
    requires_login
    before_action { response.headers["Cache-Control"] = "private, no-store" }

    def targets
      kinds = params[:kind] == "issuer" ? %w[company fund] : [kind!]
      query = params[:q].to_s.strip.first(120)
      RateLimiter.new(current_user, "svdex-discovery-lookup", 60, 1.minute).performed!
      targets = DiscoveryTargets.new(guardian)
      options = kinds.flat_map { |kind| targets.options(kind, query: query).map { |item| item.merge(kind: kind) } }
      windows = DiscoveryWindow.where(target_key: options.pluck(:id)).index_by(&:target_key)
      render_json_dump(items: options.map { |item|
        cutoff = windows[item[:id]]&.cutoff_at
        item.merge(cutoff_at: cutoff, closed: cutoff && cutoff <= Time.current)
      })
    end

    def index
      staff = params[:staff] == "1"
      ensure_staff if staff
      records = staff ? DiscoveryReport.all : DiscoveryReport.where(user: current_user)
      records = records.where(kind: kind!) if params[:kind].present?
      render_json_dump(items: records.includes(:window).order(id: :desc).limit(100).map { |report| payload(report, staff: staff) })
    end

    def create
      kind = kind!
      data = params.require(:report).permit(:reference, :target_key, :issuer_key, :name, :issuer_name, :security_class, :round_name, :source_url, :description)
      reference = data[:reference].to_s
      raise Discourse::InvalidParameters.new(:reference) unless reference.match?(/\A[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}\z/)
      current_user.with_lock do
        existing = DiscoveryReport.find_by(reference: reference, user: current_user)
        return render_json_dump(payload(existing)) if existing

        RateLimiter.new(current_user, "svdex-discovery-report", 8, 1.day).performed!
        target = find_target!(kind, data[:target_key]) if data[:target_key].present?
        raise Discourse::InvalidParameters.new(:target_key) if target &&
          DiscoveryWindow.where(target_key: target[:id]).where("cutoff_at <= ?", Time.current).exists?

        issuer = find_issuer!(data[:issuer_key]) if kind == "security" && data[:issuer_key].present?
        attributes = {
          name: target ? target[:name] : text!(data[:name], :name, 120),
          description: text!(data[:description], :description, 4000, min: 10),
          source_url: (CompanyDirectory.validate_public_url!(:source_url, data[:source_url]) if data[:source_url].present?),
        }
        if kind == "security"
          attributes.merge!(
            issuer_key: issuer&.fetch(:id), issuer_name: issuer&.fetch(:name) || text!(data[:issuer_name], :issuer_name, 120, min: target ? 0 : 1),
            security_class: text!(data[:security_class], :security_class, 120, min: target ? 0 : 1),
            round_name: text!(data[:round_name], :round_name, 120, min: 0),
          )
        end
        report = DiscoveryReport.create!(**attributes, kind: kind, reference: reference, user_id: current_user.id, target_key: target&.fetch(:id))
        render_json_dump(payload(report))
      end
    rescue ActiveRecord::RecordNotUnique
      raise Discourse::InvalidParameters.new(:reference)
    end

    def update
      ensure_staff
      report = DiscoveryReport.find_by!(reference: params[:reference])
      data = params.require(:review).permit(:status, :target_key, :reason, :cutoff_at, :carry_pool_bps)
      status = data[:status]
      raise Discourse::InvalidParameters.new(:status) unless DiscoveryReport::REVIEW_STATES.include?(status)
      reason = text!(data[:reason], :reason, 1000, min: 5)
      report.with_lock do
        old_key = report.target_key
        target = find_target!(report.kind, data[:target_key]) if data[:target_key].present?
        key = target&.fetch(:id) || old_key
        if status == "accepted"
          key = find_target!(report.kind, key)[:id]
          window = DiscoveryWindow.find_by(target_key: key)
          if window.nil?
            cutoff = Time.iso8601(data[:cutoff_at].to_s)
            cap = data[:carry_pool_bps].presence
            raise Discourse::InvalidParameters.new(:carry_pool_bps) if cap && !cap.to_s.match?(/\A(?:\d{1,4}|10000)\z/)
            window = DiscoveryWindow.create_or_find_by!(target_key: key) do |record|
              record.cutoff_at = cutoff
              record.carry_pool_bps = cap
            end
          end
          window.with_lock do
            unless report.created_at < window.cutoff_at && report.user_id
              raise Discourse::InvalidParameters.new(:cutoff_at)
            end
            review!(report, status, key, reason, window.id)
          end
        else
          review!(report, status, key, reason, key == old_key ? report.window_id : nil)
        end
      end
      render_json_dump(payload(report.reload, staff: true))
    rescue ArgumentError
      raise Discourse::InvalidParameters.new(:cutoff_at)
    rescue ActiveRecord::RecordNotUnique
      raise Discourse::InvalidParameters.new(:duplicate_contributor)
    end

    private

    def review!(report, status, key, reason, window_id)
      event = { from: report.status, to: status, prior_target: report.target_key, target: key,
        reviewer_id: current_user.id, reason: reason, at: Time.current.iso8601 }
      report.update!(status: status, target_key: key, window_id: window_id, review_events: report.review_events + [event])
    end

    def kind!
      kind = params[:kind].to_s
      raise Discourse::InvalidParameters.new(:kind) unless DiscoveryReport::KINDS.include?(kind)
      kind
    end

    def text!(value, field, max, min: 1)
      text = value.to_s.strip
      raise Discourse::InvalidParameters.new(field) unless text.length.between?(min, max)
      text.presence
    end

    def find_issuer!(key)
      %w[company fund].each do |kind|
        target = DiscoveryTargets.new(guardian).options(kind, key: key).first
        return target if target
      end
      raise Discourse::InvalidParameters.new(:issuer_key)
    end

    def find_target!(kind, key)
      raise Discourse::InvalidParameters.new(:target_key) unless key.to_s.match?(/\A(?:profile|account|topic)-[1-9]\d{0,14}\z/)
      DiscoveryTargets.new(guardian).options(kind, key: key).first || raise(Discourse::NotFound)
    end

    def payload(report, staff: false)
      result = report.attributes.slice("reference", "kind", "name", "created_at", "status").symbolize_keys
      result[:cutoff_at] = report.window&.cutoff_at
      if report.status == "accepted" && report.target_key
        result[:url] = DiscoveryTargets.new(guardian).options(report.kind, key: report.target_key).first&.fetch(:url)
      end
      if staff
        result.merge!(report.attributes.slice("target_key", "issuer_key", "issuer_name", "security_class", "round_name", "description", "source_url", "review_events", "user_id").symbolize_keys)
      end
      result
    end
  end
end
