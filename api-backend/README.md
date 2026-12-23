# CB3 API Backend (Golang -> MariaDB)

Backend terpisah berbasis **Go** untuk aplikasi frontend Flutter **CB3** (Android APK & Windows EXE).

## Cara Build & Jalankan di Server MariaDB
1. Import database awal dari `../sql/cb3_mariadb_dump.sql` ke MariaDB.
2. Sesuaikan `api-backend/.env` (host/user/password MariaDB & `API_SECRET_KEY`).
3. Build & jalankan:
   ```bash
   cd api-backend
   go mod tidy
   go build -o cb3-api .
   ./cb3-api
   ```
   *(Di Windows: `go build -o cb3-api.exe .` lalu jalankan `.\cb3-api.exe`).*
4. Di **Cloudflare Zero Trust -> Tunnels -> Public Hostname**, arahkan subdomain (misal `https://api-cb3.awlify.men`) ke:
   - **Type:** `HTTP`
   - **URL:** `http://127.0.0.1:1946`
5. Buka `https://api-cb3.awlify.men` di browser — jika muncul `"database": "connected"`, backend siap dipakai!

