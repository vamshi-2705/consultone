/**
 * Dependency-free sliding-window in-memory rate limiter for Auth & AI endpoints.
 */
function createRateLimiter({ windowMs = 60 * 1000, max = 120, message = "Too many requests, please retry shortly." } = {}) {
  const hits = new Map();

  // Periodic cleanup to keep memory bounded
  const timer = setInterval(() => {
    const cutoff = Date.now() - windowMs;
    for (const [key, timestamps] of hits.entries()) {
      const fresh = timestamps.filter((ts) => ts > cutoff);
      if (fresh.length === 0) hits.delete(key);
      else hits.set(key, fresh);
    }
  }, windowMs);
  if (timer.unref) timer.unref();

  return (req, res, next) => {
    const key = `${req.ip || "local"}:${req.baseUrl || ""}${req.path || ""}`;
    const now = Date.now();
    const cutoff = now - windowMs;
    const recent = (hits.get(key) || []).filter((ts) => ts > cutoff);

    if (recent.length >= max) {
      return res.status(429).json({ error: message });
    }
    recent.push(now);
    hits.set(key, recent);
    next();
  };
}

module.exports = { createRateLimiter };
