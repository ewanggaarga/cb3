-- Migration 001: Create users table for CB3 (roles: admin, member)
CREATE TABLE IF NOT EXISTS users (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  username TEXT NOT NULL UNIQUE,
  full_name TEXT NOT NULL,
  password_hash TEXT NOT NULL,
  role TEXT NOT NULL CHECK (role IN ('admin', 'member')) DEFAULT 'member',
  is_active INTEGER NOT NULL DEFAULT 1,
  created_at TEXT NOT NULL DEFAULT (datetime('now')),
  updated_at TEXT NOT NULL DEFAULT (datetime('now'))
);

-- Default seed accounts (password_hash = SHA-256 of "cb3_salt:<password>")
-- admin  / admin123  (role: admin)
-- member / member123 (role: member)
INSERT OR IGNORE INTO users (username, full_name, password_hash, role, is_active)
VALUES
  ('admin', 'Administrator CB3', '8f396c5ba0870c3864ece5f8bf3df74c9b6cae0580b580f5fd8a3ca5ec68a93c', 'admin', 1),
  ('member', 'Member CB3', 'f05ec444920349baa1f4b39cedf6dc0ab76e51029ccbac4290b5753c89b32c83', 'member', 1);
