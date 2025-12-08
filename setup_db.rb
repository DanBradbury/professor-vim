require "sqlite3"

db = SQLite3::Database.new("performance.db")

db.execute <<-SQL
  CREATE TABLE IF NOT EXISTS session (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
  );
SQL

db.execute <<-SQL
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
