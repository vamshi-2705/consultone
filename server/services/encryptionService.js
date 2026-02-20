// server/services/encryptionService.js

const crypto = require("crypto");

const algorithm = "aes-256-cbc";

// generate random encryption key
function generateKey() {
    return crypto.randomBytes(32).toString("hex");
}

// encrypt file buffer
function encryptBuffer(buffer, key) {
    if (!Buffer.isBuffer(buffer)) {
        buffer = Buffer.from(buffer);
    }
    if (buffer.length === 0) {
        throw new Error("encryptionService: cannot encrypt empty buffer");
    }
    const keyBuf = Buffer.from(key, "hex");
    if (keyBuf.length !== 32) {
        throw new Error("encryptionService: key must be 32 bytes (64 hex chars)");
    }

    const iv = crypto.randomBytes(16);
    const cipher = crypto.createCipheriv(algorithm, keyBuf, iv);

    const encryptedBuffer = Buffer.concat([
        cipher.update(buffer),
        cipher.final()
    ]);

    return {
        encryptedBuffer,
        iv: iv.toString("hex")
    };
}

// decrypt buffer
function decryptBuffer(encryptedBuffer, key, iv) {
    if (!key || typeof key !== "string" || key.length !== 64 || !/^[0-9a-fA-F]+$/.test(key)) {
        throw new Error("encryptionService: invalid key (expected 64 hex chars)");
    }
    if (!iv || typeof iv !== "string" || iv.length !== 32 || !/^[0-9a-fA-F]+$/.test(iv)) {
        throw new Error("encryptionService: invalid iv (expected 32 hex chars)");
    }
    const keyBuf = Buffer.from(key, "hex");
    const ivBuf = Buffer.from(iv, "hex");
    if (keyBuf.length !== 32 || ivBuf.length !== 16) {
        throw new Error("encryptionService: key/iv length mismatch");
    }

    const buf = Buffer.isBuffer(encryptedBuffer) ? encryptedBuffer : Buffer.from(encryptedBuffer);
    const decipher = crypto.createDecipheriv(algorithm, keyBuf, ivBuf);

    const decryptedBuffer = Buffer.concat([
        decipher.update(buf),
        decipher.final()
    ]);

    return decryptedBuffer;
}

module.exports = {
    generateKey,
    encryptBuffer,
    decryptBuffer
};