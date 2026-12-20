require "sqlite3"
require "./setup_db"
require "sinatra"
require_relative "lib/report"

get "/benchmarks" do
  dir = ENV.fetch("PROFESSOR_HISTORY", "professor-results/history")
  files = Dir.glob("*.json", base: dir).map { |f| File.join(dir, f) }
  halt 200, "No benchmark history yet. Run professor compare with --output professor-results." if files.empty?
  Professor::Report.load(files).html
end

DB_FILE = "performance.db"
db = SQLite3::Database.new(DB_FILE)
db.results_as_hash = true

get "/" do
  # Get all sessions
  sessions = db.execute("SELECT id, created_at FROM session ORDER BY created_at DESC")

  # Get results, optionally filtered by session
  session_filter = params[:session]
  if session_filter && session_filter != "all"
    results = db.execute("SELECT rowid, * FROM function_call WHERE session_id = ? ORDER BY self_time DESC", [session_filter])
  else
    results = db.execute("SELECT rowid, * FROM function_call ORDER BY self_time DESC")
  end

  erb :report, locals: { functions: results, sessions: sessions, selected_session: session_filter }
end

post '/upload' do
  if params[:file]
    filename = params[:file][:filename]
    file = params[:file][:tempfile]

    uploaded_file_path = "tmp/#{Time.now.to_i}_#{filename}"
    FileUtils.mkdir_p("tmp")
    FileUtils.cp(file, uploaded_file_path)

    Thread.new do
      process_profile_file(uploaded_file_path)
      File.delete(uploaded_file_path)
    end
    status 202
    "File Upload accepted. Processing in background"
  else
    "No file uploaded."
  end
end

post "/clear" do
  db.execute("DELETE FROM function_call")
  db.execute("DELETE FROM session")
  "Database cleared"
end

def process_profile_file(file_path)
  puts "starting processing profile #{file_path}"
  db = SQLite3::Database.new(DB_FILE)
  db.results_as_hash = true

  # Create a new session for this upload
  db.execute("INSERT INTO session DEFAULT VALUES")
  session_id = db.last_insert_row_id

  entries_to_insert = []

  entry = {
    "function_name": nil,
    "definition": nil,
    "called": nil,
    "total_time": nil,
    "self_time": nil,
    "details": nil
  }

  extracting_details = false
  details = ""
  File.readlines(file_path).each do |line|
    if line.start_with?("FUNCTION") and !line.include?("SORTED ON")
      entry[:function_name] = line.sub("FUNCTION", "").delete(" ")
    elsif line.include?("Defined:")
      entry[:definition] = line.sub("Defined:", "").strip
    elsif line.start_with?("Called")
      entry[:called] = line.match(/\d+/)[0]
    elsif line.include?("Total time")
      entry[:total_time] = line.match(/(\d+\.\d+)/)[0]
    elsif line.include?("Self time")
      entry[:self_time] = line.match(/(\d+\.\d+)/)[0]
    elsif line.include?("total (s)")
      extracting_details = true
      details << line
    elsif extracting_details
      if line == "\n"
        extracting_details = false
        entry[:details] = details
        details = ""
        if entry[:function_name] != nil
          # cleanup the function name of <SID>123_ tagging
          is_script_function = entry[:function_name].match(/\d+_/)
          unless is_script_function.nil?
            defined_filename = entry[:definition].split("\\").last.split(".vim").first
            entry[:function_name].gsub!(is_script_function[0], "#{defined_filename}#")
          end
          entries_to_insert << [entry[:function_name], entry[:definition], entry[:called], entry[:total_time], entry[:self_time], entry[:details], session_id]

          entry = {
            "function_name": nil,
            "definition": nil,
            "called": nil,
            "total_time": nil,
            "self_time": nil,
            "details": nil
          }
        end
      else
        details << line
      end
    end
  end
  db.execute("BEGIN TRANSACTION")

  insert_stmt = db.prepare("INSERT INTO function_call (name, definition, times_called, total_time, self_time, run_details, session_id) VALUES (?, ?, ?, ?, ?, ?, ?)")

  entries_to_insert.each do |entry_data|
    insert_stmt.execute(entry_data)
  end

  insert_stmt.close
  db.execute("COMMIT")
  puts "Done processing #{file_path}"
end
