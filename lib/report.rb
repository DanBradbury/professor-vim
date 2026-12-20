require "erb"
require "json"
require "fileutils"

module Professor
  class Report
    def initialize(runs)
      @runs = runs.sort_by { |run| run[:created_at].to_s }
      raise "No benchmark reports" if runs.empty?
      @latest = @runs.last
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
      File.write(File.join(output, "summary.md"), new([report]).markdown)
      files = Dir.glob("*.json", base: history).map { |file| File.join(history, file) }
      File.write(File.join(output, "index.html"), load(files).html)
    end

    def html
      ERB.new(File.read(File.expand_path("../views/benchmarks.erb", __dir__))).result(binding)
    end

    def label(target)
      target[:commit]&.slice(0, 12) || target[:ref]
    end

    def h(text)
      ERB::Util.html_escape(text.to_s)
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
      lines.join("\n") + "\n"
    end
  end
end
