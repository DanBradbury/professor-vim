require "yaml"

module Professor
  class Budget
    DEFAULTS = {"regression_pct" => 15, "minimum_delta_ms" => 1}.freeze

    def initialize(path)
      config = path ? YAML.safe_load_file(path) : {}
      validate_keys(config, %w[defaults benchmarks samples warmups], path)
      @defaults = DEFAULTS.merge(limits(config.fetch("defaults", {}), "defaults"))
      @cases = config.fetch("benchmarks", {})
      raise "benchmarks must be a mapping" unless @cases.is_a?(Hash)
      @cases.each { |name, rules| limits(rules, name) }
      @options = config.slice("samples", "warmups").transform_keys(&:to_sym)
      raise "samples and warmups must be integers" unless @options.values.all?(Integer)
    rescue Psych::Exception => e
      raise "Invalid budget: #{e.message}"
    end

    attr_reader :options

    def validate_cases(names)
      unknown = @cases.keys - names
      raise "Unknown budget cases: #{unknown.join(', ')}" unless unknown.empty?
    end

    def check(row)
      rules = @defaults.merge(@cases.fetch(row[:name], {}))
      violations = reasons(row, rules)
      row[:limits] = rules
      row[:status] = "pass"
      return if violations.empty?

      retry_row = yield
      repeated = reasons(retry_row, rules)
      row[:retry] = retry_row.merge(reasons: repeated)
      row[:reasons] = violations
      row[:status] = (violations & repeated).empty? ? "noisy" : "fail"
    end

    private

    def validate_keys(mapping, allowed, name)
      raise "#{name} must be a mapping" unless mapping.is_a?(Hash)
      unknown = mapping.keys - allowed
      raise "Unknown keys for #{name}: #{unknown.join(', ')}" unless unknown.empty?
    end

    def limits(mapping, name)
      validate_keys(mapping, DEFAULTS.keys + ["max_ms"], name)
      mapping.each do |key, value|
        raise "Invalid #{name}.#{key}" unless value.is_a?(Numeric) && value.finite? && value >= 0
      end
    end

    def reasons(row, rules)
      base, candidate = row.fetch(:results)
      delta = candidate[:median_ms] - base[:median_ms]
      minimum = [rules["minimum_delta_ms"], base[:median_ms] * rules["regression_pct"] / 100.0].max
      pairs = candidate[:samples_ms].zip(base[:samples_ms])
      result = []
      if delta > minimum && pairs.count { |b, a| b - a > minimum } * 4 >= pairs.size * 3
        result << "relative regression"
      end
      result << "absolute ceiling" if rules["max_ms"] && candidate[:median_ms] > rules["max_ms"]
      result
    end
  end
end
