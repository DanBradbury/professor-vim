module Professor
  module Profile
    # Use the definition path to match script-local functions across Vim processes.
    def self.read(path, project)
      functions = {}
      File.read(path, encoding: "UTF-8").scrub.split(/^FUNCTION  /).each do |block|
        calls = block[/^Called (\d+) time/, 1].to_i
        next if calls.zero?
        name = block.lines.first.strip
        file = block[/^\s*Defined:\s+(.+?):\d+\s*$/, 1].to_s.delete_prefix("#{File.realpath(project)}/")
        name = name.sub(/\A<SNR>\d+_/, "#{file}#")
        functions[name] = {calls: calls, self_ms: block[/^\s*Self time:\s+([\d.]+)/, 1].to_f * 1000}
      end
      functions
    end

    def self.compare(profiles)
      names = profiles.flat_map(&:keys).uniq
      names.map do |name|
        stats = profiles.map { |p| p.fetch(name, {calls: 0, self_ms: 0.0}) }
        {name: name, results: stats, delta_ms: stats.last[:self_ms] - stats.first[:self_ms]}
      end.sort_by { |f| -f[:delta_ms].abs }
    end
  end
end
