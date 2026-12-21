require "fileutils"
require "pathname"

module Professor
  module Init
    def self.run(workflow)
      files = ["professor.yml"]
      files << "benchmark/startup.vim" if Dir.glob("benchmark/*.vim").empty?
      files << ".github/workflows/performance.yml" if workflow
      files.each do |path|
        dir = File.dirname(path)
        raise "Refusing symlink in #{path}" if Pathname(dir).ascend.any?(&:symlink?)
        FileUtils.mkdir_p(dir)
        template = File.expand_path("../templates/#{File.basename(path)}", __dir__)
        File.open(path, "wx") { |file| file.write(File.read(template)) }
        puts "Created #{path}"
      rescue Errno::EEXIST
        puts "Kept existing #{path}"
      end
      puts "Customize your benchmark and Verify(), then run professor bench."
    end
  end
end
