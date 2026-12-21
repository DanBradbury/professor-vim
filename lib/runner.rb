require "json"
require "open3"
require "tmpdir"
require "time"
require_relative "profile"
require_relative "suite"
require_relative "context"

module Professor
  class Runner
    DRIVER = File.expand_path("../runtime/benchmark.vim", __dir__)

    def initialize(vim:, samples:, warmups:, timeout:)
      @vim = vim.include?(File::SEPARATOR) ? File.expand_path(vim) : vim
      @samples, @warmups, @timeout = samples, warmups, timeout
    end

    def run(refs, names, budget: nil, output: nil, profile: false)
      suite = Suite.new
      budget&.validate_cases(suite.names)
      workloads = suite.select(names)

      version = vim_version(profile || budget)
      context = Context.capture
      Dir.mktmpdir("professor-") do |dir|
        refs = ["WORKTREE"] if refs.empty?
        targets = refs.each_with_index.map { |ref, i| export(ref, dir, i) }
        results = workloads.map do |name, workload|
          row = measure(name, workload, targets)
          budget&.check(row) { measure(name, workload, targets) }
          if output && (profile || row[:status] == "fail")
            profiles = targets.each_with_index.map do |target, index|
              path = File.join(output, "#{name}-#{index}.profile")
              sample(workload, target[:path], path)
              Profile.read(path, target[:path])
            end
            row[:functions] = Profile.compare(profiles)
          end
          row
        end
        {created_at: Time.now.utc.iso8601(6), vim: version, context: context, platform: RUBY_PLATFORM, samples: @samples, warmups: @warmups,
         targets: targets.map { |t| t.except(:path) }, benchmarks: results}
      end
    end

    private

    def vim_version(profiling)
      info = capture(@vim, "--version")
      raise "Expected mainline Vim (--vim PATH)" unless info.start_with?("VIM - Vi IMproved")
      features = %w[+reltime +float +eval]
      features << "+profile" if profiling
      missing = features - info.split
      raise "Vim lacks #{missing.join(', ')}. Install vim-nox or a huge Vim build." unless missing.empty?
      info.lines.grep(/^(VIM - |Included patches:|.* version - )/).map(&:strip)
    rescue Errno::ENOENT
      raise "Vim executable #{@vim.inspect} not found. Install Vim or use --vim PATH."
    end

    def capture(*args)
      out, err, status = Open3.capture3(*args)
      raise "#{args.first}: #{err.strip}" unless status.success?
      out
    end

    def export(ref, dir, index)
      return {ref: ref, path: Dir.pwd} if ref == "WORKTREE"

      begin
        sha = capture("git", "rev-parse", "--verify", "--end-of-options", "#{ref}^{commit}").strip
      rescue RuntimeError
        raise "Cannot resolve #{ref.inspect}. Fetch both revisions (checkout fetch-depth: 0)."
      end
      path = File.join(dir, index.to_s)
      Dir.mkdir(path)
      archive = File.join(dir, "revision.tar")
      capture("git", "archive", "--format=tar", "--output=#{archive}", sha)
      capture("tar", "-xf", archive, "-C", path)
      {ref: ref, commit: sha, path: path}
    end

    def measure(name, workload, targets)
      values = targets.map { [] }
      iterations = nil
      (-@warmups...@samples).each do |round|
        # Reverse order each round so neither revision always runs first.
        order = targets.each_index.to_a
        order.reverse! if round.odd?
        order.each do |index|
          target = targets[index]
          result = sample(workload, target.fetch(:path))
          iterations ||= result.fetch("iterations")
          raise "Iteration count changed" unless iterations == result.fetch("iterations")
          values[index] << result.fetch("ms") unless round.negative?
        rescue RuntimeError, SystemCallError, JSON::ParserError, KeyError => e
          phase = round.negative? ? "warmup #{round + @warmups + 1}" : "sample #{round + 1}"
          raise "#{name} (#{target[:ref]}, #{phase}): #{e.message}"
        end
      end
      row = {name: name, iterations: iterations, results: values.map { |times| summarize(times) }}
      row[:params] = workload.params unless workload.params.empty?
      if values.size == 2
        base, candidate = row[:results].map { |r| r[:median_ms] }
        row[:change_pct] = base.zero? ? nil : (candidate - base) * 100.0 / base
        row[:paired_delta_ms] = median(values[1].zip(values[0]).map { |b, a| b - a })
      end
      row
    end

    def median(values)
      sorted = values.sort
      n = sorted.length
      (sorted[(n - 1) / 2] + sorted[n / 2]) / 2.0
    end

    def summarize(values)
      center = median(values)
      {median_ms: center, mad_ms: median(values.map { |x| (x - center).abs }), samples_ms: values}
    end

    def sample(workload, project, profile = nil)
      Dir.mktmpdir("vim-sample-") do |dir|
        home = File.join(dir, "home")
        Dir.mkdir(home)
        path = File.join(dir, "result.json")
        env = {"PROFESSOR_RESULT" => path, "HOME" => home, "USERPROFILE" => home, "PATH" => ENV.fetch("PATH"),
               "LANG" => "C", "GIT_CONFIG_NOSYSTEM" => "1", "GIT_TERMINAL_PROMPT" => "0",
               "PROFESSOR_PROJECT" => project, "PROFESSOR_CASE" => workload.path,
               "PROFESSOR_PARAMS" => JSON.generate(workload.params),
               "PROFESSOR_SUITE" => File.dirname(workload.path)}
        env["PROFESSOR_PROFILE"] = profile if profile
        log = File.join(dir, "vim.log")
        pid = spawn(env, @vim, "-Nu", "NONE", "-U", "NONE", "-i", "NONE", "-n", "-es", "-S", DRIVER,
                    unsetenv_others: true, chdir: home, pgroup: true, in: File::NULL, out: log, err: [:child, :out])
        waiter = Process.detach(pid)
        unless waiter.join(@timeout)
          begin
            Process.kill("KILL", -pid)
          rescue Errno::ESRCH
            # Vim exited just after the timeout.
          end
          waiter.join
          raise "Vim timed out after #{@timeout}s"
        end
        result = File.file?(path) && JSON.parse(File.read(path))
        raise result["error"] if result && result["error"]
        raise "Vim exited without a valid sample (#{waiter.value}): #{File.read(log)}" unless result && waiter.value.success?
        result
      end
    end
  end
end
