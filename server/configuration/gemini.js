const { GoogleGenAI } = require("@google/genai");

const apiKey = process.env.GEMINI_API_KEY;
const ai = apiKey ? new GoogleGenAI({ apiKey }) : null;

if (!ai) {
  console.warn("GEMINI_API_KEY not configured. AI endpoints (/home/gemini, /home/analyze-Report) will return 503.");
}

module.exports = { ai };
