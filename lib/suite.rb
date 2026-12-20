require "yaml"

module Professor
  class Suite
    Workload = Struct.new(:path, :params)

    def initialize
      paths = Dir.glob("benchmark/*.vim").to_h { |path| [File.basename(path, ".vim"), File.expand_path(path)] }
      raise "No benchmark/*.vim files in #{Dir.pwd}" if paths.empty?
      manifest = "benchmark/cases.yml"
      groups = File.file?(manifest) ? YAML.safe_load_file(manifest) : {}
      raise "#{manifest} must map scripts to cases" unless groups.is_a?(Hash)
      unknown = groups.keys - paths.keys
      raise "Unknown benchmark scripts: #{unknown.join(', ')}" unless unknown.empty?

      @cases = {}
      @groups = {}
      paths.each do |script, path|
        unless groups.key?(script)
          @cases[script] = Workload.new(path, {})
          next
        end
        variants = groups.fetch(script)
        raise "Expected named cases for #{script}" unless variants.is_a?(Hash) && !variants.empty?
        variants.each do |name, params|
          unless name.is_a?(String) && name.match?(/\A[a-zA-Z0-9_][a-zA-Z0-9_.-]*\z/)
            raise "Invalid case name: #{name.inspect}"
          end
          raise "Duplicate benchmark: #{name}" if paths.key?(name) || @cases.key?(name)
          raise "Parameters for #{name} must be a mapping" unless params.is_a?(Hash)
          @cases[name] = Workload.new(path, params)
        end
        @groups[script] = variants.keys
      end
    rescue Psych::Exception => e
      raise "Invalid benchmark/cases.yml: #{e.message}"
    end

    def names
      @cases.keys
    end

    def select(requested)
      return @cases if requested.empty?
      unknown = requested - names - @groups.keys
      unless unknown.empty?
        raise "Unknown benchmark: #{unknown.join(', ')}. Available: #{(@groups.keys + names).join(', ')}"
      end
      @cases.slice(*requested.flat_map { |name| @groups.fetch(name, [name]) })
    end
  end
end
