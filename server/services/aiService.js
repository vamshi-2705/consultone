const { ai } = require("../configuration/gemini");

const DEFAULT_MODEL = "gemini-2.5-flash";
const FALLBACK_MODELS = ["gemini-2.5-flash-lite"];

function isTransientError(err) {
  const status = err?.status || err?.code;
  const msg = String(err?.message || "");
  return (
    status === 503 ||
    status === 429 ||
    status === 404 ||
    msg.includes("503") ||
    msg.includes("429") ||
    msg.includes("RESOURCE_EXHAUSTED") ||
    msg.includes("UNAVAILABLE") ||
    msg.includes("high demand")
  );
}

async function callWithFallback(buildRequest, primaryModel = DEFAULT_MODEL) {
  const models = [primaryModel, ...FALLBACK_MODELS.filter((m) => m !== primaryModel)];
  let lastErr;
  for (let i = 0; i < models.length; i++) {
    const model = models[i];
    for (let attempt = 0; attempt < 2; attempt++) {
      try {
        return await ai.models.generateContent(buildRequest(model));
      } catch (err) {
        lastErr = err;
        if (!isTransientError(err)) throw err;
        if (attempt === 0) {
          await new Promise((r) => setTimeout(r, 700));
        }
      }
    }
  }
  throw lastErr;
}

function getLanguageInstruction(language = "en") {
  if (language === "hi") {
    return "IMPORTANT: Respond ONLY in Hindi (हिन्दी) using Devanagari script.";
  }
  if (language === "te") {
    return "IMPORTANT: Respond ONLY in Telugu (తెలుగు) using Telugu script.";
  }
  return "IMPORTANT: Respond ONLY in clear, simple English.";
}

function isAiConfigured() {
  return Boolean(ai);
}

/**
 * Generates text using Gemini with optional conversation history [{ role: 'user'|'assistant', content }].
 */
async function generateText(systemInstruction, userMessage, history = [], options = {}) {
  if (!ai) {
    throw new Error("GEMINI_API_KEY is not configured on the server");
  }

  const contents = [
    ...history.map((msg) => ({
      role: msg.role === "assistant" ? "model" : "user",
      parts: [{ text: String(msg.content || "") }],
    })),
    {
      role: "user",
      parts: [{ text: String(userMessage || "") }],
    },
  ];

  const response = await callWithFallback(
    (model) => ({
      model,
      contents,
      config: {
        systemInstruction,
        temperature: options.temperature ?? 0.3,
      },
    }),
    options.model || DEFAULT_MODEL
  );

  return response.text || "";
}

/**
 * Analyzes an uploaded image or PDF buffer (base64) using Gemini multimodal vision.
 */
async function analyzeInlineMedia(systemInstruction, promptText, mimeType, base64Data, options = {}) {
  if (!ai) {
    throw new Error("GEMINI_API_KEY is not configured on the server");
  }

  const response = await callWithFallback(
    (model) => ({
      model,
      contents: [
        {
          role: "user",
          parts: [
            {
              inlineData: {
                mimeType,
                data: base64Data,
              },
            },
            { text: promptText },
          ],
        },
      ],
      config: {
        systemInstruction,
        temperature: options.temperature ?? 0.2,
      },
    }),
    options.model || DEFAULT_MODEL
  );

  return response.text || "";
}

/**
 * Safely extracts the first JSON object or array from an LLM text response.
 */
function extractJson(text) {
  if (!text || typeof text !== "string") return null;
  try {
    const cleaned = text.replace(/```json\s*/gi, "").replace(/```/g, "").trim();
    const firstBrace = cleaned.indexOf("{");
    const lastBrace = cleaned.lastIndexOf("}");
    if (firstBrace !== -1 && lastBrace > firstBrace) {
      return JSON.parse(cleaned.slice(firstBrace, lastBrace + 1));
    }
  } catch (_) {
    return null;
  }
  return null;
}

module.exports = {
  isAiConfigured,
  getLanguageInstruction,
  generateText,
  analyzeInlineMedia,
  extractJson,
};
