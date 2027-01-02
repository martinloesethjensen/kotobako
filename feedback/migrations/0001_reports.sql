-- One row per report. `issue_number` is null until GitHub has it; `email` never leaves this table.
CREATE TABLE reports (
  id TEXT PRIMARY KEY,
  created_at INTEGER NOT NULL,
  kind TEXT NOT NULL,
  message TEXT NOT NULL,
  email TEXT,
  item TEXT NOT NULL,
  versions TEXT NOT NULL,
  device TEXT NOT NULL,
  last_attempt_at INTEGER NOT NULL,
  issue_number INTEGER
);
CREATE INDEX reports_created_at ON reports (created_at);
