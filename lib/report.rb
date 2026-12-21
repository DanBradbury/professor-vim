require "erb"
require "json"
require "fileutils"
require_relative "history"

module Professor
  class Report
    def initialize(runs, prior: [])
      @runs = runs.sort_by { |run| run[:created_at].to_s }
      raise "No benchmark reports" if runs.empty?
      @latest = @runs.last
      @trends = History.trends(prior + @runs.flat_map { |run| History.points(run) })
    end

    def self.load(paths)
      new(paths.map { |path| JSON.parse(File.read(path), symbolize_names: true) })
    end

    def self.save(report, output)
      history = File.join(output, "history")
      FileUtils.mkdir_p(history)
      json = JSON.pretty_generate(report)
      File.write(File.join(output, "results.json"), json)
      File.write(File.join(history, report[:created_at].delete(":") + ".json"), json)
      File.write(File.join(output, "trend.json"), JSON.generate(History.points(report)))
      files = Dir.glob("*.json", base: history).map { |file| File.join(history, file) }
      runs = files.map { |path| JSON.parse(File.read(path), symbolize_names: true) }
      dashboard = new(runs, prior: History.read(ENV["PROFESSOR_PRIOR"]))
      File.write(File.join(output, "summary.md"), dashboard.markdown)
      File.write(File.join(output, "index.html"), dashboard.html)
    end

    def html
      ERB.new(File.read(File.expand_path("../views/benchmarks.erb", __dir__))).result(binding)
    end

    def label(target)
      target[:commit] ? target[:commit].to_s[0, 12] : target[:ref]
    end

    def h(text)
      ERB::Util.html_escape(text.to_s)
    end

    def links(point)
      repo = point[:repository].to_s
      return h(label(point)) unless repo.match?(%r{\A[\w.-]+/[\w.-]+\z})
      root = "https://github.com/#{repo}"
      sha, pr, run = point.values_at(:commit, :pr, :run_id).map(&:to_s)
      links = [sha.match?(/\A[0-9a-f]{40,64}\z/) ? %(<a href="#{root}/commit/#{sha}">#{sha[0, 12]}</a>) : h(label(point))]
      links << %(<a href="#{root}/pull/#{pr}">##{pr}</a>) if pr.match?(/\A\d+\z/)
      links << %(<a href="#{root}/actions/runs/#{run}">run &amp; profiles</a>) if run.match?(/\A\d+\z/)
      links.join(" · ")
    end

    def sparkline(points)
      values = points.map { |p| p[:ms] }
      peak = [values.max, 0.000001].max
      values.each_with_index.map do |ms, i|
        format("%.2f,%.2f", 120.0 * i / (values.size - 1), 28 - 26 * (ms / peak.to_f))
      end.join(" ")
    end

    def change(row)
      row[:change_pct] ? format("%+.1f%%", row[:change_pct]) : "—"
    end

    def markdown
      targets = @latest[:targets].map { |t| label(t) }
      lines = ["## Professor Vim", "", "#{targets.join(' → ')} · #{@latest[:samples]} measured rounds · median ± MAD (ms/op)", "",
               "| Benchmark | #{targets.join(' | ')} | Change | Check |",
               "| --- |" + " ---: |" * (targets.size + 1) + " --- |"]
      @latest[:benchmarks].each do |row|
        times = row[:results].map { |r| format("%.4f ± %.4f", r[:median_ms], r[:mad_ms]) }
        status = [row[:status], *row[:reasons]].compact.join(" · ")
        lines << "| #{h(row[:name])} | #{times.join(' | ')} | #{change(row)} | #{status} |"
      end
      @latest[:benchmarks].each do |row|
        next unless row[:status] == "fail"
        lines << "\n**#{h(row[:name])}** confirmed a budget violation. Largest changes in profiled self time per batch"
        row.fetch(:functions, []).first(5).each do |f|
          lines << format("- %s %+.3f ms", h(f[:name]), f[:delta_ms])
        end
      end
      @trends.each do |trend|
        point = trend[:latest]
        next unless point[:at] == @latest[:created_at] && trend[:since]
        lines << format("\n**Sustained slowdown** · %s · %.4f → %.4f ms since %s (historical, advisory)",
                        h(point[:name]), trend[:base], point[:ms], h(label(trend[:since])))
      end
      lines.join("\n") + "\n"
    end
  end
end
