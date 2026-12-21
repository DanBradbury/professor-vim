require "sqlite3"

module ProfileDatabase
  def self.open(path)
    SQLite3::Database.new(path) do |db|
      db.busy_timeout = 3000
      db.results_as_hash = true
      yield db
    end
  end

  def self.setup(path)
    open(path) do |db|
      db.execute_batch <<~SQL
        CREATE TABLE IF NOT EXISTS session (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
        );
        CREATE TABLE IF NOT EXISTS function_call (
          name TEXT NOT NULL,
          definition TEXT NOT NULL,
          times_called INTEGER NOT NULL,
          total_time FLOAT NOT NULL,
          self_time FLOAT NOT NULL,
          run_details TEXT,
          session_id INTEGER NOT NULL,
          FOREIGN KEY (session_id) REFERENCES session(id)
        );
      SQL
    end
  end
end

ProfileDatabase.setup("performance.db") if $PROGRAM_NAME == __FILE__
