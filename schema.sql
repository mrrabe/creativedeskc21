-- C21 Masters - Creative Desk
-- Cloudflare D1 / SQLite schema
-- Run this file against your D1 database using Wrangler or the Cloudflare dashboard.
-- SQLite stores dates/timestamps as TEXT and JSON documents as TEXT.
-- D1 timestamps use UTC by default; format/convert them in the application as needed.

PRAGMA foreign_keys = ON;

CREATE TABLE IF NOT EXISTS users (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  display_name TEXT NOT NULL,
  username TEXT NOT NULL UNIQUE,
  password_hash TEXT NOT NULL,
  role TEXT NOT NULL DEFAULT 'Designer' CHECK (role IN ('Admin', 'Designer')),
  is_active INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0, 1)),
  created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- Initial Super Admin account. Password is stored as a PHP password_hash() bcrypt hash.
-- Change this password after the first successful login.
INSERT INTO users (display_name, username, password_hash, role, is_active)
VALUES (
  'Super Admin',
  'superadmin',
  '$2y$12$g6BFapcoUTuHXtjECHIg7eSJS4FZz7o.ablmp1O7fIGZcMglqmV9C',
  'Admin',
  1
)
ON CONFLICT(username) DO UPDATE SET
  display_name = excluded.display_name,
  password_hash = excluded.password_hash,
  role = excluded.role,
  is_active = excluded.is_active;

CREATE TABLE IF NOT EXISTS designers (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  user_id INTEGER NULL,
  display_name TEXT NOT NULL UNIQUE,
  is_active INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0, 1)),
  created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE SET NULL
);

CREATE TABLE IF NOT EXISTS request_sources (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  source_name TEXT NOT NULL UNIQUE,
  is_default INTEGER NOT NULL DEFAULT 0 CHECK (is_default IN (0, 1)),
  is_active INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0, 1)),
  created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS task_types (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  type_name TEXT NOT NULL UNIQUE,
  is_active INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0, 1))
);

CREATE TABLE IF NOT EXISTS tasks (
  id TEXT PRIMARY KEY,
  task_name TEXT NOT NULL,
  client_name TEXT NULL,
  assigned_designer_id INTEGER NULL,
  assigned_designer_name TEXT NULL,
  request_source_id INTEGER NULL,
  request_source_name TEXT NULL,
  request_date TEXT NOT NULL,
  due_date TEXT NULL,
  completed_date TEXT NULL,
  status TEXT NOT NULL DEFAULT 'Not Started',
  priority TEXT NOT NULL DEFAULT 'Normal',
  print_requested INTEGER NOT NULL DEFAULT 0 CHECK (print_requested IN (0, 1)),
  print_pieces INTEGER NOT NULL DEFAULT 0 CHECK (print_pieces >= 0),
  print_payer TEXT NULL CHECK (print_payer IS NULL OR print_payer IN ('Company', 'Agent')),
  print_status TEXT NOT NULL DEFAULT 'N/A',
  revision_count INTEGER NOT NULL DEFAULT 0 CHECK (revision_count >= 0),
  notes TEXT NULL,
  created_by INTEGER NULL,
  updated_by INTEGER NULL,
  created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (assigned_designer_id) REFERENCES designers(id) ON DELETE SET NULL,
  FOREIGN KEY (request_source_id) REFERENCES request_sources(id) ON DELETE SET NULL,
  FOREIGN KEY (created_by) REFERENCES users(id) ON DELETE SET NULL,
  FOREIGN KEY (updated_by) REFERENCES users(id) ON DELETE SET NULL
);

CREATE INDEX IF NOT EXISTS idx_tasks_request_date ON tasks(request_date);
CREATE INDEX IF NOT EXISTS idx_tasks_due_date ON tasks(due_date);
CREATE INDEX IF NOT EXISTS idx_tasks_status ON tasks(status);
CREATE INDEX IF NOT EXISTS idx_tasks_designer ON tasks(assigned_designer_id);

CREATE TABLE IF NOT EXISTS task_task_types (
  task_id TEXT NOT NULL,
  task_type_id INTEGER NOT NULL,
  PRIMARY KEY (task_id, task_type_id),
  FOREIGN KEY (task_id) REFERENCES tasks(id) ON DELETE CASCADE,
  FOREIGN KEY (task_type_id) REFERENCES task_types(id) ON DELETE RESTRICT
);

CREATE TABLE IF NOT EXISTS activity_logs (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  user_id INTEGER NULL,
  user_display_name TEXT NOT NULL DEFAULT 'System',
  action_name TEXT NOT NULL,
  task_id TEXT NULL,
  task_name TEXT NULL,
  details TEXT NULL,
  occurred_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE SET NULL
);

CREATE INDEX IF NOT EXISTS idx_activity_occurred ON activity_logs(occurred_at);
CREATE INDEX IF NOT EXISTS idx_activity_task ON activity_logs(task_id);

CREATE TABLE IF NOT EXISTS weekly_reports (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  period_start TEXT NOT NULL,
  period_end TEXT NOT NULL,
  generated_by INTEGER NULL,
  generated_by_name TEXT NOT NULL DEFAULT 'System',
  report_data TEXT NOT NULL CHECK (json_valid(report_data)),
  generated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
  UNIQUE (period_start, period_end),
  FOREIGN KEY (generated_by) REFERENCES users(id) ON DELETE SET NULL
);

CREATE TABLE IF NOT EXISTS app_settings (
  setting_key TEXT PRIMARY KEY,
  setting_value TEXT NOT NULL CHECK (json_valid(setting_value)),
  updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);

INSERT OR IGNORE INTO request_sources (source_name, is_default) VALUES
  ('Asana', 1), ('Email', 0), ('Chat', 0);

INSERT OR IGNORE INTO task_types (type_name) VALUES
  ('Open House Flyer'),
  ('Just Listed Flyer'),
  ('Business Card'),
  ('Postcard'),
  ('Brochures'),
  ('Open House Sign'),
  ('For Sale Sign'),
  ('Custom Marketing Materials');

INSERT OR IGNORE INTO app_settings (setting_key, setting_value) VALUES
  ('app_name', json_quote('C21 Masters - Creative Desk')),
  ('timezone', json_quote('Asia/Manila'));

-- Centralized application state for settings, task records, activity and report archives.
CREATE TABLE IF NOT EXISTS app_state (
  state_key TEXT NOT NULL PRIMARY KEY,
  state_json TEXT NOT NULL CHECK (json_valid(state_json)),
  updated_by INTEGER NULL,
  updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (updated_by) REFERENCES users(id) ON DELETE SET NULL
);

CREATE TABLE IF NOT EXISTS login_attempts (
  attempt_key TEXT NOT NULL PRIMARY KEY,
  attempts INTEGER NOT NULL DEFAULT 0,
  locked_until TEXT NULL,
  updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- SQLite equivalent of MySQL's ON UPDATE CURRENT_TIMESTAMP behavior.
CREATE TRIGGER IF NOT EXISTS trg_users_updated_at
AFTER UPDATE ON users
FOR EACH ROW WHEN NEW.updated_at = OLD.updated_at
BEGIN
  UPDATE users SET updated_at = CURRENT_TIMESTAMP WHERE id = NEW.id;
END;

CREATE TRIGGER IF NOT EXISTS trg_designers_updated_at
AFTER UPDATE ON designers
FOR EACH ROW WHEN NEW.updated_at = OLD.updated_at
BEGIN
  UPDATE designers SET updated_at = CURRENT_TIMESTAMP WHERE id = NEW.id;
END;

CREATE TRIGGER IF NOT EXISTS trg_tasks_updated_at
AFTER UPDATE ON tasks
FOR EACH ROW WHEN NEW.updated_at = OLD.updated_at
BEGIN
  UPDATE tasks SET updated_at = CURRENT_TIMESTAMP WHERE id = NEW.id;
END;

CREATE TRIGGER IF NOT EXISTS trg_app_settings_updated_at
AFTER UPDATE ON app_settings
FOR EACH ROW WHEN NEW.updated_at = OLD.updated_at
BEGIN
  UPDATE app_settings SET updated_at = CURRENT_TIMESTAMP
  WHERE setting_key = NEW.setting_key;
END;

CREATE TRIGGER IF NOT EXISTS trg_app_state_updated_at
AFTER UPDATE ON app_state
FOR EACH ROW WHEN NEW.updated_at = OLD.updated_at
BEGIN
  UPDATE app_state SET updated_at = CURRENT_TIMESTAMP
  WHERE state_key = NEW.state_key;
END;

CREATE TRIGGER IF NOT EXISTS trg_login_attempts_updated_at
AFTER UPDATE ON login_attempts
FOR EACH ROW WHEN NEW.updated_at = OLD.updated_at
BEGIN
  UPDATE login_attempts SET updated_at = CURRENT_TIMESTAMP
  WHERE attempt_key = NEW.attempt_key;
END;


-- Cloudflare Worker authentication sessions
CREATE TABLE IF NOT EXISTS sessions (
  token_hash TEXT NOT NULL PRIMARY KEY,
  user_id INTEGER NOT NULL,
  csrf_token TEXT NOT NULL,
  expires_at TEXT NOT NULL,
  created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
);
CREATE INDEX IF NOT EXISTS idx_sessions_user_id ON sessions(user_id);
CREATE INDEX IF NOT EXISTS idx_sessions_expires_at ON sessions(expires_at);
