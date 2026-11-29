-- Migration 003: Create sales_history table for CB3
-- entry_type:
--   'order'      = Order Produk / Closing (uang masuk)
--   'capital_in' = Tambah Modal (uang masuk)
--   'withdrawal' = WD / Penarikan (uang keluar)
CREATE TABLE IF NOT EXISTS sales_history (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  entry_type TEXT NOT NULL CHECK (entry_type IN ('order', 'capital_in', 'withdrawal')) DEFAULT 'order',
  product_id INTEGER,
  product_name TEXT,
  product_type TEXT CHECK (product_type IN ('goods', 'service')),
  quantity INTEGER NOT NULL DEFAULT 1,
  unit TEXT,
  unit_price INTEGER NOT NULL DEFAULT 0,
  total_amount INTEGER NOT NULL DEFAULT 0,
  customer_name TEXT,
  customer_phone TEXT,
  notes TEXT,
  attachment_url TEXT,
  attachment_name TEXT,
  created_by INTEGER NOT NULL,
  created_by_name TEXT,
  transaction_date TEXT NOT NULL DEFAULT (datetime('now')),
  created_at TEXT NOT NULL DEFAULT (datetime('now')),
  updated_at TEXT NOT NULL DEFAULT (datetime('now')),
  FOREIGN KEY (product_id) REFERENCES products(id) ON DELETE SET NULL,
  FOREIGN KEY (created_by) REFERENCES users(id)
);

CREATE INDEX IF NOT EXISTS idx_sales_history_type_date
  ON sales_history (entry_type, transaction_date DESC);
