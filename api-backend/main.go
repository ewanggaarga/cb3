package main

import (
	"bufio"
	"crypto/subtle"
	"database/sql"
	"encoding/json"
	"fmt"
	"log"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"time"

	_ "github.com/go-sql-driver/mysql"
)

type queryRequest struct {
	SQL    string        `json:"sql"`
	Params []interface{} `json:"params"`
}

type queryResponse struct {
	Success      bool                     `json:"success"`
	Rows         []map[string]interface{} `json:"rows,omitempty"`
	AffectedRows int64                    `json:"affected_rows,omitempty"`
	LastInsertID int64                    `json:"last_insert_id,omitempty"`
	Message      string                   `json:"message,omitempty"`
}

func loadDotEnv(path string) {
	f, err := os.Open(path)
	if err != nil {
		return
	}
	defer f.Close()

	scanner := bufio.NewScanner(f)
	for scanner.Scan() {
		line := strings.TrimSpace(scanner.Text())
		if line == "" || strings.HasPrefix(line, "#") || !strings.Contains(line, "=") {
			continue
		}
		parts := strings.SplitN(line, "=", 2)
		key := strings.TrimSpace(parts[0])
		val := strings.TrimSpace(parts[1])
		if _, exists := os.LookupEnv(key); !exists {
			_ = os.Setenv(key, val)
		}
	}
}

func envOr(key, fallback string) string {
	if v := strings.TrimSpace(os.Getenv(key)); v != "" {
		return v
	}
	return fallback
}

func writeJSON(w http.ResponseWriter, status int, payload interface{}) {
	w.Header().Set("Content-Type", "application/json; charset=utf-8")
	w.Header().Set("Access-Control-Allow-Origin", "*")
	w.Header().Set("Access-Control-Allow-Headers", "Content-Type, X-API-Key, Authorization")
	w.Header().Set("Access-Control-Allow-Methods", "POST, GET, OPTIONS")
	w.WriteHeader(status)
	_ = json.NewEncoder(w).Encode(payload)
}

func isSelectLike(sqlStr string) bool {
	upper := strings.ToUpper(strings.TrimSpace(sqlStr))
	return strings.HasPrefix(upper, "SELECT") ||
		strings.HasPrefix(upper, "SHOW") ||
		strings.HasPrefix(upper, "DESCRIBE") ||
		strings.HasPrefix(upper, "WITH")
}

func normalizeValue(v interface{}) interface{} {
	if v == nil {
		return nil
	}
	if b, ok := v.([]byte); ok {
		return string(b)
	}
	return v
}

func main() {
	// Muat .env di working directory atau di folder binary
	loadDotEnv(".env")
	if exePath, err := os.Executable(); err == nil {
		loadDotEnv(filepath.Join(filepath.Dir(exePath), ".env"))
	}

	dbHost := envOr("DB_HOST", "127.0.0.1")
	dbPort := envOr("DB_PORT", "3306")
	dbName := envOr("DB_NAME", "cb3")
	dbUser := envOr("DB_USER", "root")
	dbPass := os.Getenv("DB_PASSWORD")
	apiSecret := strings.TrimSpace(os.Getenv("API_SECRET_KEY"))
	listenAddr := envOr("LISTEN_ADDR", "127.0.0.1:1946")

	dsn := fmt.Sprintf(
		"%s:%s@tcp(%s:%s)/%s?charset=utf8mb4&parseTime=false&timeout=10s&readTimeout=20s&writeTimeout=20s",
		dbUser, dbPass, dbHost, dbPort, dbName,
	)

	db, err := sql.Open("mysql", dsn)
	if err != nil {
		log.Fatalf("Gagal konfigurasi MariaDB: %v", err)
	}
	defer db.Close()

	db.SetMaxOpenConns(20)
	db.SetMaxIdleConns(10)
	db.SetConnMaxLifetime(5 * time.Minute)

	if err := db.Ping(); err != nil {
		log.Printf("PERINGATAN: Ping awal MariaDB gagal (%v) — server tetap berjalan dan akan retry per request.", err)
	} else {
		log.Printf("Terhubung ke MariaDB %s:%s/%s", dbHost, dbPort, dbName)
	}

	mux := http.NewServeMux()
	mux.HandleFunc("/", func(w http.ResponseWriter, r *http.Request) {
		if r.Method == http.MethodOptions {
			w.Header().Set("Access-Control-Allow-Origin", "*")
			w.Header().Set("Access-Control-Allow-Headers", "Content-Type, X-API-Key, Authorization")
			w.Header().Set("Access-Control-Allow-Methods", "POST, GET, OPTIONS")
			w.WriteHeader(http.StatusNoContent)
			return
		}

		// Health check: GET /
		if r.Method == http.MethodGet {
			var version string
			if err := db.QueryRow("SELECT VERSION()").Scan(&version); err != nil {
				writeJSON(w, http.StatusInternalServerError, map[string]interface{}{
					"success":  false,
					"service":  "CB3 API Backend (Go)",
					"database": "error",
					"message":  err.Error(),
				})
				return
			}
			writeJSON(w, http.StatusOK, map[string]interface{}{
				"success":  true,
				"service":  "CB3 API Backend (Go)",
				"database": "connected",
				"db_name":  dbName,
				"version":  version,
			})
			return
		}

		if r.Method != http.MethodPost {
			writeJSON(w, http.StatusMethodNotAllowed, queryResponse{
				Success: false,
				Message: "Method not allowed",
			})
			return
		}

		// Validasi API Secret Key
		if apiSecret != "" {
			provided := strings.TrimSpace(r.Header.Get("X-API-Key"))
			if provided == "" {
				auth := strings.TrimSpace(r.Header.Get("Authorization"))
				if len(auth) > 7 && strings.EqualFold(auth[:7], "Bearer ") {
					provided = strings.TrimSpace(auth[7:])
				}
			}
			if subtle.ConstantTimeCompare([]byte(apiSecret), []byte(provided)) != 1 {
				writeJSON(w, http.StatusUnauthorized, queryResponse{
					Success: false,
					Message: "Unauthorized API secret",
				})
				return
			}
		}

		r.Body = http.MaxBytesReader(w, r.Body, 2<<20) // max 2 MB
		var req queryRequest
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			writeJSON(w, http.StatusBadRequest, queryResponse{
				Success: false,
				Message: "Invalid JSON body",
			})
			return
		}

		sqlStr := strings.TrimSpace(req.SQL)
		if sqlStr == "" {
			writeJSON(w, http.StatusBadRequest, queryResponse{
				Success: false,
				Message: "Missing SQL query",
			})
			return
		}

		if isSelectLike(sqlStr) {
			rows, err := db.QueryContext(r.Context(), sqlStr, req.Params...)
			if err != nil {
				writeJSON(w, http.StatusInternalServerError, queryResponse{
					Success: false,
					Message: err.Error(),
				})
				return
			}
			defer rows.Close()

			cols, err := rows.Columns()
			if err != nil {
				writeJSON(w, http.StatusInternalServerError, queryResponse{
					Success: false,
					Message: err.Error(),
				})
				return
			}

			result := make([]map[string]interface{}, 0)
			for rows.Next() {
				values := make([]interface{}, len(cols))
				scanArgs := make([]interface{}, len(cols))
				for i := range values {
					scanArgs[i] = &values[i]
				}
				if err := rows.Scan(scanArgs...); err != nil {
					writeJSON(w, http.StatusInternalServerError, queryResponse{
						Success: false,
						Message: err.Error(),
					})
					return
				}
				rowMap := make(map[string]interface{}, len(cols))
				for i, col := range cols {
					rowMap[col] = normalizeValue(values[i])
				}
				result = append(result, rowMap)
			}
			if err := rows.Err(); err != nil {
				writeJSON(w, http.StatusInternalServerError, queryResponse{
					Success: false,
					Message: err.Error(),
				})
				return
			}

			writeJSON(w, http.StatusOK, queryResponse{
				Success: true,
				Rows:    result,
			})
			return
		}

		execRes, err := db.ExecContext(r.Context(), sqlStr, req.Params...)
		if err != nil {
			writeJSON(w, http.StatusInternalServerError, queryResponse{
				Success: false,
				Message: err.Error(),
			})
			return
		}
		affected, _ := execRes.RowsAffected()
		lastID, _ := execRes.LastInsertId()

		writeJSON(w, http.StatusOK, queryResponse{
			Success:      true,
			Rows:         []map[string]interface{}{},
			AffectedRows: affected,
			LastInsertID: lastID,
		})
	})

	srv := &http.Server{
		Addr:              listenAddr,
		Handler:           mux,
		ReadHeaderTimeout: 10 * time.Second,
	}

	log.Printf("CB3 API Backend (Go) berjalan di http://%s", listenAddr)
	if err := srv.ListenAndServe(); err != nil {
		log.Fatalf("Server berhenti: %v", err)
	}
}
