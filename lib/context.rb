require "digest"
require "etc"
require "socket"

module Professor
  module Context
    def self.capture
      ci = ENV["GITHUB_ACTIONS"] == "true"
      head = ENV["GITHUB_HEAD_REF"].to_s
      {
        suite: suite_digest,
        runner: ci ? runner_identity : ["local", Digest::SHA256.hexdigest(Socket.gethostname)[0, 12]],
        cpus: Etc.nprocessors,
        branch: ci ? (head.empty? ? ENV["GITHUB_REF_NAME"] : head) : local_branch,
        repository: ENV["GITHUB_REPOSITORY"],
        run_id: ENV["GITHUB_RUN_ID"],
        pr: ENV["GITHUB_REF"].to_s[%r{\Arefs/pull/(\d+)/}, 1]
      }.compact
    end

    def self.runner_identity
      values = ENV.values_at("RUNNER_OS", "RUNNER_ARCH", "RUNNER_ENVIRONMENT", "ImageOS", "PROFESSOR_RUNNER")
      if File.readable?("/proc/cpuinfo")
        model = File.foreach("/proc/cpuinfo").find { |line| line.start_with?("model name") }
        values << model.split(":", 2).last.strip if model
      end
      values.compact.reject(&:empty?)
    end

    # Exclude plugin implementation files. Both revisions use the checkout's suite.
    def self.suite_digest
      digest = Digest::SHA256.new
      Dir.glob("benchmark/**/*", File::FNM_DOTMATCH).sort.each do |path|
        next unless File.file?(path)
        digest << path << "\0" << Digest::SHA256.file(path).digest
      end
      digest << Digest::SHA256.file(Runner::DRIVER).digest
      digest.hexdigest
    end

    def self.local_branch
      branch = IO.popen(["git", "branch", "--show-current"], err: File::NULL, &:read).strip
      branch unless branch.empty?
    rescue Errno::ENOENT
      nil
    end
  end
end
