// server/services/encryptionService.js

const crypto = require("crypto");

const algorithm = "aes-256-cbc";

// generate random encryption key
function generateKey() {
    return crypto.randomBytes(32).toString("hex");
}

// encrypt file buffer
function encryptBuffer(buffer, key) {

    const iv = crypto.randomBytes(16);

    const cipher = crypto.createCipheriv(
        algorithm,
        Buffer.from(key, "hex"),
        iv
    );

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

    const decipher = crypto.createDecipheriv(
        algorithm,
        Buffer.from(key, "hex"),
        Buffer.from(iv, "hex")
    );

    const decryptedBuffer = Buffer.concat([
        decipher.update(encryptedBuffer),
        decipher.final()
    ]);

    return decryptedBuffer;
}

module.exports = {
    generateKey,
    encryptBuffer,
    decryptBuffer
};