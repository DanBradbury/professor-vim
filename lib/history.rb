require "digest"
require "json"

module Professor
  # A snapshot contains just the candidate medians and provenance. Never
  # import HTML, raw profiles or executable paths from another workflow.
  module History
    def self.points(run)
      context = run.fetch(:context, {})
      target = run.fetch(:targets).last
      run.fetch(:benchmarks).map do |row|
        limits = row.fetch(:limits, {}).transform_keys(&:to_s)
        identity = [
          context.slice(:repository, :branch, :pr, :runner, :cpus, :suite),
          run.values_at(:platform, :vim, :samples, :warmups), run[:targets].length,
          row.values_at(:name, :iterations, :params), limits.sort
        ]
        {
          series: Digest::SHA256.hexdigest(JSON.generate(identity)),
          name: row[:name], at: run[:created_at], commit: target[:commit], ref: target[:ref],
          branch: context[:branch], repository: context[:repository], pr: context[:pr],
          run_id: context[:run_id], runner: Array(context[:runner]).compact.join(" "),
          vim: run[:vim].join(" · "), suite: context[:suite], status: row[:status],
          ms: row.dig(:results, -1, :median_ms),
          pct: limits.fetch("regression_pct", 15), minimum: limits.fetch("minimum_delta_ms", 1)
        }
      end
    end

    def self.read(dir)
      return [] unless dir
      Dir.glob("*.json", base: dir).flat_map do |file|
        data = JSON.parse(File.read(File.join(dir, file)), symbolize_names: true)
        raise "Invalid snapshot" unless data.is_a?(Array) && data.all? { |p| valid?(p) }
        data
      rescue JSON::ParserError, RuntimeError, SystemCallError
        warn "Ignoring invalid Professor Vim history artifact"
        []
      end
    end

    def self.valid?(point)
      point.is_a?(Hash) && point.values.all? { |v| v.nil? || v.is_a?(String) || v.is_a?(Numeric) } &&
        %i[series name at suite].all? { |key| point[key].is_a?(String) } &&
        %i[ms pct minimum].all? { |key| point[key].is_a?(Numeric) && point[key].finite? && point[key] >= 0 }
    end

    def self.trends(points)
      points.sort_by { |p| p[:at].to_s }.group_by { |p| p[:series] }.values.map do |group|
        latest = group.last
        trend = {points: group, latest: latest}
        # Old reports lack environment/fixture identity. Display only.
        next trend unless latest[:suite] && group.size >= 4
        base = group.first(3).map { |p| p[:ms] }.sort[1]
        trend[:base] = base
        trend[:change] = (latest[:ms] - base) * 100.0 / base if base.positive?
        threshold = base + [latest[:minimum], base * latest[:pct] / 100.0].max
        streak = group.drop(3).reverse.take_while { |p| p[:ms] > threshold }
        trend[:since] = streak.last if streak.size >= 3
        trend
      end
    end
  end
end
