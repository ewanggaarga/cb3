/**
 * CB3 Centralized Google Drive Uploader (Google Apps Script Web App)
 *
 * Cara Setup (cukup sekali di akun Google Drive Anda):
 * 1. Buat folder di Google Drive Anda (misal: "CB3 Bukti Pembayaran"),
 *    lalu salin Folder ID dari URL folder:
 *    https://drive.google.com/drive/folders/<FOLDER_ID_DISINI>
 * 2. Buka https://script.google.com -> New Project -> tempel kode ini.
 * 3. Isi FOLDER_ID dan SECRET_KEY di bawah ini.
 * 4. Klik Deploy -> New deployment -> Type: Web app:
 *    - Execute as: Me (akun Google Anda)
 *    - Who has access: Anyone
 * 5. Salin Web App URL dan masukkan ke .env:
 *    GOOGLE_DRIVE_UPLOAD_URL=<Web App URL>
 *    GOOGLE_DRIVE_UPLOAD_SECRET=<SECRET_KEY yang sama>
 */

const FOLDER_ID = '1ZfOSQZg2vheY8uxTR7YwIHjQVg8Gcsw3';
const SECRET_KEY = 'Semangat1945!';

function doPost(e) {
  try {
    const payload = JSON.parse(e.postData.contents);

    if (SECRET_KEY && payload.secret !== SECRET_KEY) {
      return jsonResponse({ success: false, message: 'Unauthorized secret key' });
    }

    if (!payload.fileBase64 || !payload.fileName) {
      return jsonResponse({ success: false, message: 'Missing file data' });
    }

    const folder = DriveApp.getFolderById(FOLDER_ID);
    const bytes = Utilities.base64Decode(payload.fileBase64);
    const mimeType = payload.mimeType || 'application/octet-stream';
    const blob = Utilities.newBlob(bytes, mimeType, payload.fileName);

    const file = folder.createFile(blob);
    // Agar link bukti bayar bisa langsung dibuka oleh tim dari aplikasi CB3
    file.setSharing(DriveApp.Access.ANYONE_WITH_LINK, DriveApp.Permission.VIEW);

    return jsonResponse({
      success: true,
      fileId: file.getId(),
      fileName: file.getName(),
      fileUrl: file.getUrl(),
    });
  } catch (err) {
    return jsonResponse({
      success: false,
      message: err && err.message ? err.message : String(err),
    });
  }
}

function jsonResponse(obj) {
  return ContentService.createTextOutput(JSON.stringify(obj))
    .setMimeType(ContentService.MimeType.JSON);
}
