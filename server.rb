require "sqlite3"
require "./setup_db"
require "sinatra"

DB_FILE = "performance.db"
db = SQLite3::Database.new(DB_FILE)
db.results_as_hash = true

get "/" do
  results = db.execute("SELECT rowid, * FROM function_call ORDER BY self_time DESC")

  erb :report, locals: { functions: results }
end

post '/upload' do
  if params[:file]
    filename = params[:file][:filename]
    file = params[:file][:tempfile]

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
    File.readlines(file).each do |line|
      if line.start_with?("FUNCTION") and !line.include?("SORTED ON")
        function_name = line.gsub!("FUNCTION", "").gsub!(" ", "")
        entry[:function_name] = function_name
      elsif line.include?("Defined:")
        definition = line.gsub!("Defined:", "").strip
        entry[:definition] = definition
      elsif line.start_with?("Called")
        entry[:called] = line.match(/\d+/)[0]
      elsif line.include?("Total time")
        entry[:total_time] = line.match(/(\d+\.\d+)/)[0]
      elsif line.include?("Self time")
        entry[:self_time] = line.match(/(\d+\.\d+)/)[0]
      elsif line.include?("count  total (s)   self (s)")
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

            db.execute("INSERT INTO function_call (name, definition, times_called, total_time, self_time, run_details)
                        VALUES (?, ?, ?, ?, ?, ?)", [entry[:function_name], entry[:definition], entry[:called], entry[:total_time], entry[:self_time], entry[:details]])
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
  else
    "No file uploaded."
  end
end

post "/clear" do
  db.execute("DELETE FROM function_call")
  "Database cleared"
end