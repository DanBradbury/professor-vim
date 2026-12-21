require "sinatra/base"
require "tempfile"
require_relative "setup_db"
require_relative "lib/report"

# Check headers before Sinatra or Rack::Protection can parse a multipart body.
class LocalRequests
  LIMIT = 16 * 1024 * 1024

  def self.check(env)
    host = env["HTTP_HOST"].to_s
    return reject(403) unless /\A(?:localhost|127\.0\.0\.1)(?::\d+)?\z/i.match?(host)
    if env["REQUEST_METHOD"] == "POST"
      return reject(403) unless env["HTTP_X_PROFESSOR_VIM"] == "1"
      return reject(403) if env["HTTP_ORIGIN"] && env["HTTP_ORIGIN"] != "http://#{host}"
      length = env["CONTENT_LENGTH"].to_s
      return reject(411) unless /\A\d+\z/.match?(length) && !env["HTTP_TRANSFER_ENCODING"]
      return reject(413) if length.to_i > LIMIT
    elsif !%w[GET HEAD].include?(env["REQUEST_METHOD"])
      return reject(405)
    end
    yield
  end

  def self.reject(status)
    [status, {"content-type" => "text/plain"}, [Rack::Utils::HTTP_STATUS_CODES.fetch(status)]]
  end
end

class Profiler < Sinatra::Base
  set :bind, "127.0.0.1"
  set :server, :puma
  set :server_settings, http_content_length_limit: LocalRequests::LIMIT
  set :database, File.expand_path("performance.db")
  set :host_authorization, permitted_hosts: %w[localhost 127.0.0.1]
  disable :show_exceptions, :raise_errors, :static, :method_override

  def self.call(env)
    LocalRequests.check(env) { super }
  end

  before do
    cache_control :no_store
    headers "X-Content-Type-Options" => "nosniff", "X-Frame-Options" => "DENY"
  end

  get "/benchmarks" do
    dir = ENV.fetch("PROFESSOR_HISTORY", "professor-results/history")
    files = Dir.glob("*.json", base: dir).map { |f| File.join(dir, f) }
    halt 200, "No benchmark history yet. Run professor compare with --output professor-results." if files.empty?
    Professor::Report.load(files).html
  end

  get "/" do
    filter = params[:session]
    halt 400 unless filter.nil? || filter == "all" || /\A\d+\z/.match?(filter.to_s)
    ProfileDatabase.open(settings.database) do |db|
      sessions = db.execute("SELECT id, created_at FROM session ORDER BY id DESC")
      sql = "SELECT rowid, * FROM function_call"
      args = []
      if filter && filter != "all"
        sql += " WHERE session_id = ?"
        args << filter
      end
      results = db.execute(sql + " ORDER BY self_time DESC", args)
      return erb :report, locals: {functions: results, sessions: sessions, selected_session: filter}
    end
  end

  post "/upload" do
    upload = request.POST["file"]
    halt 400, "Expected a multipart profile file" unless upload.is_a?(Hash) && upload[:tempfile].is_a?(Tempfile)
    file = upload[:tempfile]
    halt 413 if file.size > LocalRequests::LIMIT
    entries = parse_profile(file.read.force_encoding("UTF-8").scrub)
    halt 422, "No complete Vim function profiles found" if entries.empty?
    ProfileDatabase.open(settings.database) do |db|
      db.transaction do
        db.execute("INSERT INTO session DEFAULT VALUES")
        session = db.last_insert_row_id
        db.prepare("INSERT INTO function_call VALUES (?, ?, ?, ?, ?, ?, ?)") do |stmt|
          entries.each { |entry| stmt.execute!(*entry, session) }
        end
      end
    end
    "Imported #{entries.size} function profiles"
  end

  post "/clear" do
    ProfileDatabase.open(settings.database) do |db|
      db.transaction do
        db.execute("DELETE FROM function_call")
        db.execute("DELETE FROM session")
      end
    end
    "Database cleared"
  end

  private

  def parse_profile(text)
    text.split(/^FUNCTION  /).drop(1).filter_map do |block|
      header, details = block.split(/^count\s+total \(s\)\s+self \(s\).*\n/, 2)
      next if header.to_s.empty? || details.to_s.empty? || header.include?("\0")
      name = header.lines.first.strip
      definition = header[/^\s*Defined:\s*(.+)$/, 1].to_s.strip
      calls = header[/^Called (\d{1,18}) time/, 1]
      total = header[/^Total time:[ \t]*(\d{1,18}\.\d+)[ \t\r]*$/, 1]
      own = header[/^[ \t]*Self time:[ \t]*(\d{1,18}\.\d+)[ \t\r]*$/, 1]
      next unless calls && total && own
      script = File.basename(definition.tr("\\", "/").sub(/:\d+$/, ""), ".vim")
      name = name.sub(/\A<SNR>\d+_/) { "#{script}#" }
      [name, definition, calls.to_i, total.to_f, own.to_f, details.split(/^\s*FUNCTIONS SORTED ON/, 2).first]
    end
  end
end

if $PROGRAM_NAME == __FILE__
  File.umask(0o077)
  ProfileDatabase.setup(Profiler.database)
  Profiler.run!
end
