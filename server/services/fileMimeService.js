const path = require("path");

const EXT_TO_MIME = {
  ".pdf": "application/pdf",
  ".png": "image/png",
  ".jpg": "image/jpeg",
  ".jpeg": "image/jpeg",
  ".webp": "image/webp",
  ".gif": "image/gif",
  ".txt": "text/plain",
  ".csv": "text/csv",
  ".doc": "application/msword",
  ".docx": "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
};

const GEMINI_INLINE_SUPPORTED = new Set([
  "application/pdf",
  "image/png",
  "image/jpeg",
  "image/webp",
  "image/gif",
  "text/plain",
  "text/csv",
]);

function detectMimeFromMagicBytes(buffer) {
  if (!Buffer.isBuffer(buffer) || buffer.length < 4) return "";
  // %PDF
  if (buffer[0] === 0x25 && buffer[1] === 0x50 && buffer[2] === 0x44 && buffer[3] === 0x46) {
    return "application/pdf";
  }
  // PNG: 89 50 4E 47
  if (buffer[0] === 0x89 && buffer[1] === 0x50 && buffer[2] === 0x4e && buffer[3] === 0x47) {
    return "image/png";
  }
  // JPEG: FF D8 FF
  if (buffer[0] === 0xff && buffer[1] === 0xd8 && buffer[2] === 0xff) {
    return "image/jpeg";
  }
  // GIF8
  if (buffer[0] === 0x47 && buffer[1] === 0x49 && buffer[2] === 0x46 && buffer[3] === 0x38) {
    return "image/gif";
  }
  // RIFF....WEBP
  if (
    buffer.length >= 12 &&
    buffer.subarray(0, 4).toString("ascii") === "RIFF" &&
    buffer.subarray(8, 12).toString("ascii") === "WEBP"
  ) {
    return "image/webp";
  }
  return "";
}

/**
 * Resolves a reliable MIME type for Multer uploads even when mobile/web clients
 * omit multipart Content-Type (which defaults to application/octet-stream).
 */
function resolveUploadMimeType(file) {
  if (!file) return "";
  const raw = String(file.mimetype || "").toLowerCase().trim();
  if (raw && raw !== "application/octet-stream" && raw !== "binary/octet-stream") {
    return raw;
  }
  const byBytes = detectMimeFromMagicBytes(file.buffer);
  if (byBytes) return byBytes;

  const ext = path.extname(String(file.originalname || "")).toLowerCase();
  if (ext && EXT_TO_MIME[ext]) return EXT_TO_MIME[ext];

  return raw || "application/octet-stream";
}

function isGeminiInlineSupportedMime(mime) {
  return GEMINI_INLINE_SUPPORTED.has(String(mime || "").toLowerCase().trim());
}

module.exports = {
  resolveUploadMimeType,
  isGeminiInlineSupportedMime,
};
