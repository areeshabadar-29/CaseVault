// routes_fyp_b.js - FYP Member B API Module (Citizen E-Tag Tracker, Art. 18-A, Challan SLA, AI Legal & Case Graph)
// Mounted via a single line in report_app/api.js before requireAuth so public read-only routes work without a token,
// while authenticated Member B routes explicitly attach requireAuth + RBAC middleware.

module.exports = function mountFypB(router, ctx) {
  const { sql, execRows, h } = ctx;
  const VC = sql.VarChar;

  // ---- Sliding-window rate limiter for public citizen lookup (zero external dependencies) ----
  const RATE_WINDOW_MS = 60 * 1000;
  const RATE_MAX_REQ = 20;
  const buckets = new Map();

  const publicTrackLimiter = (req, res, next) => {
    const ip = req.ip || req.socket?.remoteAddress || 'unknown';
    const now = Date.now();
    const cutoff = now - RATE_WINDOW_MS;

    let hits = buckets.get(ip);
    if (!hits) {
      hits = [];
      buckets.set(ip, hits);
    }
    while (hits.length && hits[0] <= cutoff) hits.shift();

    if (hits.length >= RATE_MAX_REQ) {
      const retrySec = Math.max(1, Math.ceil((hits[0] + RATE_WINDOW_MS - now) / 1000));
      res.setHeader('Retry-After', String(retrySec));
      return res.status(429).json({
        error: `Too many lookup attempts. Please wait ${retrySec} second(s) and try again.`
      });
    }

    hits.push(now);

    // Occasional cleanup to prevent unbounded memory growth
    if (buckets.size > 500) {
      for (const [k, arr] of buckets.entries()) {
        if (!arr.length || arr[arr.length - 1] <= cutoff) buckets.delete(k);
      }
    }
    return next();
  };

  // ---- Task B1: Unauthenticated, strictly read-only Citizen E-Tag & CNIC/PIN Tracker ----
  // Invalid E-Tag OR wrong CNIC/PIN both return an identical generic HTTP 404 to prevent enumeration.
  router.post('/public/track', publicTrackLimiter, h(async (req, res) => {
    const b = req.body || {};
    const etag = String(b.etag_code ?? b.etag ?? '').trim().toUpperCase();
    const cred = String(b.cnic_last4_or_pin ?? b.credential ?? b.pin ?? b.cnic ?? '').trim();

    if (!etag || !cred) {
      return res.status(400).json({
        error: 'Enter both your Complaint E-Tag and CNIC last 4 digits (or 6-digit receipt PIN).'
      });
    }
    if (etag.length > 30 || cred.length > 30) {
      return res.status(404).json({
        error: 'No matching complaint record found. Please verify your E-Tag and CNIC last 4 digits or 6-digit PIN.'
      });
    }

    const list = await execRows('sp_track_citizen_etag', [
      ['etag_code', VC(30), etag],
      ['cnic_last4_or_pin', VC(30), cred]
    ]);

    if (!list || list.length === 0) {
      return res.status(404).json({
        error: 'No matching complaint record found. Please verify your E-Tag and CNIC last 4 digits or 6-digit PIN.'
      });
    }

    const r = list[0];
    // Explicitly whitelist ONLY the privacy-safe public fields from v_citizen_case_tracker
    return res.json({
      etag_code: r.etag_code,
      station_name: r.station_name,
      filing_date: r.filing_date,
      incident_status: r.incident_status,
      fir_no: r.fir_no || null,
      case_status: r.case_status || null,
      assigned_io_name: r.assigned_io_name || null,
      assigned_io_rank: r.assigned_io_rank || null,
      next_court_hearing_date: r.next_court_hearing_date || null
    });
  }));
};
