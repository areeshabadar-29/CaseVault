// api.js - CaseVault web API (Phase 11, Member B).
// Data-driven Punjab Police (1934 Rules, ch. 22) RBAC enforced identically in SQL (dbo.fn_officer_can),
// Express API middleware (can / canAny -> HTTP 403), and React UI (GET /api/me/permissions).
const crypto = require('crypto');
const fs = require('fs');
const path = require('path');
const { AsyncLocalStorage } = require('async_hooks');
const sql = require('mssql');
const express = require('express');
const bcrypt = require('bcryptjs');

const reqContext = new AsyncLocalStorage();

const BCRYPT_ROUNDS = 10;
const MIN_PASSWORD_LEN = 8;
const LOGIN_RATE_WINDOW_MS = 15 * 60 * 1000; // 15 minutes
const LOGIN_RATE_MAX_FAILS = 10;             // 10 attempts per 15 min per IP and per username

const UPLOAD_DIR = path.join(__dirname, 'uploads');
const MAX_UPLOAD_BYTES = 15 * 1024 * 1024; // 15 MB per forensic attachment
const MIME_ALLOW = {
  'image/jpeg':       { ext: '.jpg',  type: 'Photo' },
  'image/jpg':        { ext: '.jpg',  type: 'Photo' },
  'image/png':        { ext: '.png',  type: 'Photo' },
  'image/webp':       { ext: '.webp', type: 'Photo' },
  'application/pdf':  { ext: '.pdf',  type: 'Document' },
  'audio/webm':       { ext: '.webm', type: 'Audio' },
  'audio/ogg':        { ext: '.ogg',  type: 'Audio' },
  'audio/mpeg':       { ext: '.mp3',  type: 'Audio' },
  'audio/mp3':        { ext: '.mp3',  type: 'Audio' },
  'audio/wav':        { ext: '.wav',  type: 'Audio' },
  'audio/x-wav':      { ext: '.wav',  type: 'Audio' },
  'audio/mp4':        { ext: '.m4a',  type: 'Audio' },
  'audio/x-m4a':      { ext: '.m4a',  type: 'Audio' },
  'video/mp4':        { ext: '.mp4',  type: 'Video' },
  'video/webm':       { ext: '.webm', type: 'Video' }
};

module.exports = function mountApi(app, pool, connected, reports = {}) {
  const SECRET = process.env.SESSION_SECRET;
  if (!SECRET || String(SECRET).trim().length < 16) {
    throw new Error('SESSION_SECRET environment variable is required (minimum 16 characters). Configure it in report_app/.env.');
  }

  const router = express.Router();
  const jsonDefault = express.json({ limit: '1mb' });
  const jsonUpload  = express.json({ limit: '25mb' });
  router.use((req, res, next) => {
    const isAttachmentUpload = req.method === 'POST' && /^\/cases\/\d+\/attachments\/?$/.test(req.path);
    return (isAttachmentUpload ? jsonUpload : jsonDefault)(req, res, next);
  });

  // ---- session token: base64(payload).hmac ----
  const sign = p => {
    const b = Buffer.from(JSON.stringify(p)).toString('base64url');
    return b + '.' + crypto.createHmac('sha256', SECRET).update(b).digest('base64url');
  };
  const verify = t => {
    const [b, s] = String(t || '').split('.');
    if (!b || !s) return null;
    const good = crypto.createHmac('sha256', SECRET).update(b).digest('base64url');
    if (s.length !== good.length || !crypto.timingSafeEqual(Buffer.from(s), Buffer.from(good))) return null;
    const p = JSON.parse(Buffer.from(b, 'base64url').toString());
    return p.exp > Date.now() ? p : null;
  };

  // ---- SQL helpers (with Option A single-batch SESSION_CONTEXT propagation on pooled connections) ----
  const SAFE_IDENT = /^[a-zA-Z0-9_]+$/;
  const sqlTypeToTsql = t => {
    if (t === sql.Int) return 'INT';
    if (t === sql.BigInt) return 'BIGINT';
    if (t === sql.Bit) return 'BIT';
    if (t === sql.TinyInt) return 'TINYINT';
    if (t === sql.Date) return 'DATE';
    if (t === sql.DateTime2) return 'DATETIME2(0)';
    if (t && t.type === sql.VarChar) return `VARCHAR(${t.length === sql.MAX ? 'MAX' : (t.length || 255)})`;
    if (t && t.type === sql.NVarChar) return `NVARCHAR(${t.length === sql.MAX ? 'MAX' : (t.length || 255)})`;
    return 'NVARCHAR(MAX)';
  };

  const runProcBatch = async (proc, inputs = [], outputs = []) => {
    if (!SAFE_IDENT.test(proc)) throw new Error('Invalid procedure name.');
    await connected;
    const ctx = reqContext.getStore();
    const r = pool.request();
    for (const [k, t, v] of inputs) {
      if (!SAFE_IDENT.test(k)) throw new Error('Invalid parameter name.');
      r.input(k, t, v === undefined || v === '' ? null : v);
    }
    if (!ctx || !ctx.officerId) {
      for (const [k, t] of outputs) r.output(k, t);
      const res = await r.execute('dbo.' + proc);
      return { output: res.output || {}, recordset: res.recordset || [] };
    }

    r.input('_ctx_oid', sql.Int, ctx.officerId);
    r.input('_ctx_uid', sql.Int, ctx.userId || null);
    r.input('_ctx_post', sql.VarChar(200), ctx.postCode || null);

    const decls = [];
    const args = inputs.map(([k]) => `@${k} = @${k}`);
    const outSelects = [];
    for (const [k, t] of outputs) {
      if (!SAFE_IDENT.test(k)) throw new Error('Invalid output parameter name.');
      decls.push(`DECLARE @_out_${k} ${sqlTypeToTsql(t)};`);
      args.push(`@${k} = @_out_${k} OUTPUT`);
      outSelects.push(`@_out_${k} AS [${k}]`);
    }

    const batch = [
      `EXEC sys.sp_set_session_context @key = N'officer_id', @value = @_ctx_oid;`,
      `EXEC sys.sp_set_session_context @key = N'user_id', @value = @_ctx_uid;`,
      `EXEC sys.sp_set_session_context @key = N'post_code', @value = @_ctx_post;`,
      ...decls,
      `BEGIN TRY`,
      `  EXEC dbo.${proc}${args.length ? ' ' + args.join(', ') : ''};`,
      `END TRY`,
      `BEGIN CATCH`,
      `  EXEC sys.sp_set_session_context @key = N'officer_id', @value = NULL;`,
      `  EXEC sys.sp_set_session_context @key = N'user_id', @value = NULL;`,
      `  EXEC sys.sp_set_session_context @key = N'post_code', @value = NULL;`,
      `  THROW;`,
      `END CATCH;`,
      `EXEC sys.sp_set_session_context @key = N'officer_id', @value = NULL;`,
      `EXEC sys.sp_set_session_context @key = N'user_id', @value = NULL;`,
      `EXEC sys.sp_set_session_context @key = N'post_code', @value = NULL;`,
      ...(outSelects.length ? [`SELECT ${outSelects.join(', ')};`] : [])
    ].join('\n');

    const res = await r.query(batch);
    const sets = res.recordsets || [];
    const outRow = outSelects.length && sets.length ? (sets[sets.length - 1][0] || {}) : {};
    const rowsOut = outSelects.length ? (sets.length > 1 ? sets[0] : []) : (res.recordset || []);
    return { output: outRow, recordset: rowsOut };
  };

  const rows = async (text, params = {}) => {
    await connected;
    const r = pool.request();
    for (const [k, v] of Object.entries(params)) r.input(k, v);
    return (await r.query(text)).recordset;
  };
  const one = async (text, params) => (await rows(text, params))[0] || null;
  const exec = async (proc, inputs = [], outputs = []) => (await runProcBatch(proc, inputs, outputs)).output;
  const execRows = async (proc, inputs = []) => (await runProcBatch(proc, inputs, [])).recordset;
  const h = fn => async (req, res) => {
    try { await fn(req, res); } catch (e) {
      const n = e.number || (e.originalError && e.originalError.info && e.originalError.info.number);
      const msg = String(e.message || '');
      const isAuth = [50360, 50361, 50607].includes(n)
        || /^(Permission denied|Scope denied|Authority denied|Assignment denied|Competent Authority denied|Conflict of interest)/i.test(msg);
      const status = isAuth ? 403 : (n >= 50000 ? 400 : 500);
      res.status(status).json({ error: e.message, code: n });
    }
  };
  const INT = sql.Int, BIGINT = sql.BigInt, BIT = sql.Bit, DEC = sql.Decimal(14, 2), VC = sql.VarChar, NVC = sql.NVarChar, DT = sql.Date, DT2 = sql.DateTime2;
  const date = s => (s ? new Date(String(s).slice(0, 10) + 'T00:00:00Z') : null);
  const stamp = s => (s ? new Date(String(s).length === 16 ? s + ':00Z' : s + 'Z') : null);
  const num = v => (v === undefined || v === null || v === '' ? null : Number(v));

  // ---- Single source of truth: SQL dbo.fn_officer_can & sp_officer_permissions ----
  const checkOfficerCan = async (officerId, code) => {
    const r = await one('SELECT dbo.fn_officer_can(@oid, @code) AS ok', { oid: officerId, code });
    return Boolean(r && r.ok);
  };

  const getOfficerPermSet = async officerId => {
    const list = await execRows('sp_officer_permissions', [['officer_id', INT, officerId]]);
    return new Set(list.map(x => x.code));
  };

  const can = (code, msg) => async (req, res, next) => {
    try {
      const ok = await checkOfficerCan(req.user.officer_id, code);
      if (ok) return next();
      return res.status(403).json({
        error: msg || `Permission denied (${code}). Your current position (${req.user.designation_name || req.user.role_name}) or rank does not authorize this action.`,
        required_permission: code
      });
    } catch (e) {
      return res.status(500).json({ error: e.message });
    }
  };

  const canAny = (codes, msg) => async (req, res, next) => {
    try {
      const perms = await getOfficerPermSet(req.user.officer_id);
      req.perms = perms;
      if (codes.some(c => perms.has(c))) return next();
      return res.status(403).json({
        error: msg || `Permission denied. Requires one of: ${codes.join(', ')}.`,
        required_permissions: codes
      });
    } catch (e) {
      return res.status(500).json({ error: e.message });
    }
  };

  // Visibility scoping derived from officer's active positions & permissions:
  //   Station -> own station; Sub-Division -> own circle; Division -> own division; District / Province -> whole district
  const scopeFilter = (user, stCol = 'station_id', sdCol = 'sub_division_id', distCol = 'district_id') => {
    const scope = user.visibility_scope || 'Station';
    if (scope === 'Station') return { sql: `${stCol} = @_sc_st`, params: { _sc_st: user.station_id } };
    if (scope === 'Sub-Division' && user.sub_division_id)
      return { sql: `${sdCol} = @_sc_sd`, params: { _sc_sd: user.sub_division_id } };
    if (scope === 'Division') {
      if (!user.division_id) return { sql: '1 = 0', params: {} };
      return {
        sql: `${stCol} IN (SELECT ps.station_id FROM police_stations ps JOIN sub_divisions sdv ON sdv.sub_division_id = ps.sub_division_id WHERE sdv.division_id = @_sc_dv)`,
        params: { _sc_dv: user.division_id }
      };
    }
    if (user.district_id) return { sql: `(${distCol} = @_sc_dt OR ${distCol} IS NULL)`, params: { _sc_dt: user.district_id } };
    return { sql: '1 = 1', params: {} };
  };

  const me = req => req.user.officer_id;
  const OPS_SUMMARY_ONLY_CODES = new Set(['SDPO', 'SP_OPS', 'DIG_OPS']);

  const getOfficerDesigCodes = async officerId => {
    const list = await rows(`
      SELECT DISTINCT d.short_code
      FROM officer_designations od
      JOIN designations d ON d.designation_id = od.designation_id
      WHERE od.officer_id = @oid AND od.is_current = 1`, { oid: officerId });
    return list.map(x => x.short_code);
  };

  // True when the officer holds ONLY Operations command posts (SDPO, SP_OPS, DIG_OPS)
  const isOpsSummaryOnly = async req => {
    if (req._opsSummaryOnly !== undefined) return req._opsSummaryOnly;
    const codes = await getOfficerDesigCodes(req.user.officer_id);
    req._opsSummaryOnly = codes.length > 0 && codes.every(c => OPS_SUMMARY_ONLY_CODES.has(c));
    return req._opsSummaryOnly;
  };

  // Live Beat Officer area resolution from officer_designations.area_id (fails closed if NULL)
  const getLiveBeatArea = async officerId => {
    const row = await one(`
      SELECT TOP 1 od.area_id, ar.area_name, od.station_id
      FROM officer_designations od
      JOIN designations d ON d.designation_id = od.designation_id
      LEFT JOIN areas ar ON ar.area_id = od.area_id
      WHERE od.officer_id = @oid AND od.is_current = 1 AND d.short_code = 'BEAT'
      ORDER BY od.officer_designation_id DESC`, { oid: officerId });
    return row || null;
  };
  const BEAT_AREA_SQL = col => `EXISTS (SELECT 1 FROM officer_designations od JOIN designations d ON d.designation_id = od.designation_id WHERE od.officer_id = @_beat_oid AND od.is_current = 1 AND d.short_code = 'BEAT' AND od.area_id = ${col})`;

  const hasFullCaseRead = (perms, opsSummaryOnly = false) =>
    !opsSummaryOnly && Boolean(perms && (perms.has('station.read') || perms.has('subdivision.read') || perms.has('district.read')));
  const ASSIGNED_SQL = `EXISTS (SELECT 1 FROM case_assignments a WHERE a.case_id = co.case_id AND a.officer_id = @my_off AND (a.end_date IS NULL OR a.end_date >= CAST(SYSDATETIME() AS DATE)))`;

  // Verify a case ID is readable in full within the caller's geographic scope (and active assignment for IO-only callers).
  // Operations command (SDPO, SP_OPS, DIG_OPS) gets case summaries only via v_case_summary and cannot read full case details.
  const canReadCase = async (req, caseId) => {
    if (!caseId) return false;
    if (await isOpsSummaryOnly(req)) return false;
    const sc = scopeFilter(req.user, 'co.station_id', 'co.sub_division_id', 'co.district_id');
    const mineClause = hasFullCaseRead(req.perms, false) ? '' : ` AND ${ASSIGNED_SQL}`;
    const hit = await one(`SELECT 1 AS ok FROM v_case_overview co WHERE co.case_id = @id AND ${sc.sql}${mineClause}`,
      { id: caseId, my_off: me(req), ...sc.params });
    return Boolean(hit);
  };

  // Run one of the report_app/reports/*.js reports while enforcing Station / Sub-Division / Division / District scope
  const runScopedReport = async (req, name, query = {}) => {
    const report = reports[name];
    if (!report) return null;
    if (name === 'evidence' && await isOpsSummaryOnly(req)) {
      const err = new Error('Operations command has summary-only case visibility; evidence report is restricted.');
      err.httpStatus = 403;
      throw err;
    }
    const scope = req.user.visibility_scope || 'Station';
    const q = { ...query };

    if (scope === 'Station') {
      if (name === 'workload' || name === 'cases_by_status' || name === 'incidents_summary') {
        q.station_id = String(req.user.station_id);
        return { report, rows: await report.run(pool, q) };
      }
      if (name === 'evidence') {
        const [allRows, allowed] = await Promise.all([
          report.run(pool, q),
          rows('SELECT case_id FROM v_case_overview WHERE station_id = @st', { st: req.user.station_id })
        ]);
        const okSet = new Set(allowed.map(x => x.case_id));
        return { report, rows: allRows.filter(r => okSet.has(r.case_id)) };
      }
    }

    if (scope === 'Division') {
      if (!req.user.division_id) {
        const err = new Error('Scope denied: no division assigned to your posting.');
        err.httpStatus = 403;
        throw err;
      }
      const divStations = await rows(
        `SELECT ps.station_id, ps.station_name
         FROM police_stations ps
         JOIN sub_divisions sd ON sd.sub_division_id = ps.sub_division_id
         WHERE sd.division_id = @dv`,
        { dv: req.user.division_id }
      );
      const stIds = new Set(divStations.map(s => s.station_id));
      const stNames = new Set(divStations.map(s => s.station_name));

      if (q.station_id && !stIds.has(Number(q.station_id))) {
        const err = new Error('Scope denied: requested station is outside your division.');
        err.httpStatus = 403;
        throw err;
      }
      if (name === 'workload') {
        const allRows = await report.run(pool, q);
        return { report, rows: allRows.filter(r => stNames.has(r.station_name)) };
      }
      if (name === 'evidence') {
        const [allRows, allowed] = await Promise.all([
          report.run(pool, q),
          rows(`SELECT co.case_id FROM v_case_overview co
                JOIN police_stations ps ON ps.station_id = co.station_id
                JOIN sub_divisions sd ON sd.sub_division_id = ps.sub_division_id
                WHERE sd.division_id = @dv`, { dv: req.user.division_id })
        ]);
        const okSet = new Set(allowed.map(x => x.case_id));
        return { report, rows: allRows.filter(r => okSet.has(r.case_id)) };
      }
      if ((name === 'cases_by_status' || name === 'incidents_summary') && !q.station_id) {
        const perStation = await Promise.all(divStations.map(s => report.run(pool, { ...q, station_id: String(s.station_id) })));
        const merged = new Map();
        const sumCols = ['case_count', 'total_incidents', 'cognizable_count', 'non_cognizable_count', 'firs_registered', 'cases_opened', 'pending_review'];
        for (const list of perStation) {
          for (const r of list) {
            const key = r.status_name || r.category_name || r.status_id || r.category_id || JSON.stringify(r);
            const prev = merged.get(key);
            if (!prev) merged.set(key, { ...r });
            else {
              for (const col of sumCols) {
                if (typeof r[col] === 'number') prev[col] = (prev[col] || 0) + r[col];
              }
            }
          }
        }
        const outRows = [...merged.values()];
        const totalKey = name === 'cases_by_status' ? 'case_count' : 'total_incidents';
        const grand = outRows.reduce((acc, r) => acc + (Number(r[totalKey]) || 0), 0);
        for (const r of outRows) {
          if ('percent_of_total' in r) r.percent_of_total = grand > 0 ? Number(((100 * (Number(r[totalKey]) || 0)) / grand).toFixed(1)) : null;
        }
        if (name === 'incidents_summary') outRows.sort((a, b) => (b.total_incidents - a.total_incidents) || (a.category_id - b.category_id));
        return { report, rows: outRows };
      }
      return { report, rows: await report.run(pool, q) };
    }

    if (scope === 'Sub-Division' && req.user.sub_division_id) {
      const circleStations = await rows('SELECT station_id, station_name FROM police_stations WHERE sub_division_id = @sd',
        { sd: req.user.sub_division_id });
      const stIds = new Set(circleStations.map(s => s.station_id));
      const stNames = new Set(circleStations.map(s => s.station_name));

      if (q.station_id && !stIds.has(Number(q.station_id))) {
        const err = new Error('Scope denied: requested station is outside your sub-division.');
        err.httpStatus = 403;
        throw err;
      }
      if (name === 'workload') {
        const allRows = await report.run(pool, q);
        return { report, rows: allRows.filter(r => stNames.has(r.station_name)) };
      }
      if (name === 'evidence') {
        const [allRows, allowed] = await Promise.all([
          report.run(pool, q),
          rows('SELECT case_id FROM v_case_overview WHERE sub_division_id = @sd', { sd: req.user.sub_division_id })
        ]);
        const okSet = new Set(allowed.map(x => x.case_id));
        return { report, rows: allRows.filter(r => okSet.has(r.case_id)) };
      }
      if ((name === 'cases_by_status' || name === 'incidents_summary') && !q.station_id) {
        const perStation = await Promise.all(circleStations.map(s => report.run(pool, { ...q, station_id: String(s.station_id) })));
        const merged = new Map();
        const sumCols = ['case_count', 'total_incidents', 'cognizable_count', 'non_cognizable_count', 'firs_registered', 'cases_opened', 'pending_review'];
        for (const list of perStation) {
          for (const r of list) {
            const key = r.status_name || r.category_name || r.status_id || r.category_id || JSON.stringify(r);
            const prev = merged.get(key);
            if (!prev) merged.set(key, { ...r });
            else {
              for (const col of sumCols) {
                if (typeof r[col] === 'number') prev[col] = (prev[col] || 0) + r[col];
              }
            }
          }
        }
        const outRows = [...merged.values()];
        const totalKey = name === 'cases_by_status' ? 'case_count' : 'total_incidents';
        const grand = outRows.reduce((acc, r) => acc + (Number(r[totalKey]) || 0), 0);
        for (const r of outRows) {
          if ('percent_of_total' in r) r.percent_of_total = grand > 0 ? Number(((100 * (Number(r[totalKey]) || 0)) / grand).toFixed(1)) : null;
        }
        if (name === 'incidents_summary') outRows.sort((a, b) => (b.total_incidents - a.total_incidents) || (a.category_id - b.category_id));
        return { report, rows: outRows };
      }
    }

    return { report, rows: await report.run(pool, q) };
  };

  const requireAuth = (req, res, next) => {
    const p = verify((req.headers.authorization || '').replace(/^Bearer /, ''));
    if (!p) return res.status(401).json({ error: 'Please sign in again.' });
    req.user = p.u;
    const rawPost = String(req.headers['x-active-post'] || p.u.designation_code || '').trim().slice(0, 60);
    reqContext.run({ officerId: p.u.officer_id, userId: p.u.user_id, postCode: rawPost || null }, () => next());
  };

  // ---- Login rate limiting (10 failed attempts per 15 min per IP and per username) ----
  const loginIpBuckets = new Map();
  const loginUserBuckets = new Map();

  const pruneWindow = (map, key, now) => {
    const cutoff = now - LOGIN_RATE_WINDOW_MS;
    const arr = map.get(key) || [];
    while (arr.length && arr[0] <= cutoff) arr.shift();
    if (arr.length) map.set(key, arr);
    else map.delete(key);
    return arr;
  };

  const checkLoginLimit = (ip, uname) => {
    const now = Date.now();
    const ipArr = pruneWindow(loginIpBuckets, ip, now);
    const uArr = uname ? pruneWindow(loginUserBuckets, uname, now) : [];
    const hitArr = ipArr.length >= LOGIN_RATE_MAX_FAILS ? ipArr : (uArr.length >= LOGIN_RATE_MAX_FAILS ? uArr : null);
    if (!hitArr) return 0;
    return Math.max(1, Math.ceil((hitArr[0] + LOGIN_RATE_WINDOW_MS - now) / 1000));
  };

  const recordLoginFailure = (ip, uname) => {
    const now = Date.now();
    const ipArr = pruneWindow(loginIpBuckets, ip, now);
    ipArr.push(now);
    loginIpBuckets.set(ip, ipArr);
    if (uname) {
      const uArr = pruneWindow(loginUserBuckets, uname, now);
      uArr.push(now);
      loginUserBuckets.set(uname, uArr);
    }
    if (loginIpBuckets.size > 1000) {
      for (const k of loginIpBuckets.keys()) pruneWindow(loginIpBuckets, k, now);
    }
    if (loginUserBuckets.size > 1000) {
      for (const k of loginUserBuckets.keys()) pruneWindow(loginUserBuckets, k, now);
    }
  };

  const verifyStoredPassword = async (plain, storedHash, algo) => {
    if (!storedHash || !plain) return false;
    if (String(algo || '').toUpperCase() === 'BCRYPT') {
      return bcrypt.compare(plain, storedHash);
    }
    const shaHex = crypto.createHash('sha256').update(plain, 'utf8').digest('hex').toUpperCase();
    const storedUp = String(storedHash).toUpperCase();
    if (shaHex.length !== storedUp.length) return false;
    return crypto.timingSafeEqual(Buffer.from(shaHex, 'utf8'), Buffer.from(storedUp, 'utf8'));
  };

  // ---- login (no token needed) ----
  router.post('/login', h(async (req, res) => {
    const { username, password } = req.body || {};
    const uname = String(username || '').trim();
    const unameKey = uname.toLowerCase();
    const pwd = String(password || '');
    const ip = req.ip || req.socket?.remoteAddress || 'unknown';

    const retrySec = checkLoginLimit(ip, unameKey);
    if (retrySec > 0) {
      res.setHeader('Retry-After', String(retrySec));
      return res.status(429).json({
        error: `Too many login attempts. Please wait ${retrySec} second(s) and try again.`
      });
    }

    if (!uname || !pwd) return res.status(400).json({ error: 'Enter your username and password.' });

    await connected;
    const r = pool.request();
    r.input('username', VC(50), uname);
    const u = (await r.execute('dbo.sp_app_login')).recordset[0];
    const ok = u ? await verifyStoredPassword(pwd, u.password_hash, u.password_algo) : false;

    if (!ok) {
      recordLoginFailure(ip, unameKey);
      return res.status(401).json({ error: 'Wrong username or password.' });
    }

    // Lazy migration: re-hash legacy SHA256 password with bcrypt on successful login
    if (String(u.password_algo || 'SHA256').toUpperCase() !== 'BCRYPT') {
      const newHash = await bcrypt.hash(pwd, BCRYPT_ROUNDS);
      await exec('sp_upgrade_user_password', [
        ['user_id', INT, u.user_id],
        ['password_hash', VC(255), newHash],
        ['password_algo', VC(10), 'BCRYPT']
      ]);
    }

    // Clear per-username failure bucket on success; strip hash/algo before signing or returning
    loginUserBuckets.delete(unameKey);
    const { password_hash: _ph, password_algo: _pa, ...safeUser } = u;
    const token = sign({ uid: safeUser.user_id, exp: Date.now() + 8 * 3600 * 1000, u: safeUser });
    res.json({ token, user: safeUser });
  }));

  // ---- Member B FYP module (public read-only routes + authenticated endpoints) ----
  require('./routes_fyp_b')(router, { sql, pool, connected, rows, one, exec, execRows, h, requireAuth, can, canAny, scopeFilter, me, canReadCase, isOpsSummaryOnly, num, date, stamp });

  // ---- everything below needs a valid token ----
  router.use(requireAuth);

  router.get('/me', (req, res) => res.json(req.user));

  // ---- GET /api/me/permissions (returns active permission codes + all held positions for switcher) ----
  router.get('/me/permissions', h(async (req, res) => {
    const oid = req.user.officer_id;
    const [permRows, posRows, posPermRows, offRow] = await Promise.all([
      execRows('sp_officer_permissions', [['officer_id', INT, oid]]),
      rows(`SELECT od.officer_designation_id, od.designation_id, d.designation_name, d.short_code, d.scope_level,
                   d.min_rank_level, od.station_id, ps.station_name, od.sub_division_id, sd.sub_division_name,
                   od.district_id, dt.district_name, od.area_id, ar.area_name, od.from_date
            FROM officer_designations od
            JOIN designations d ON d.designation_id = od.designation_id
            LEFT JOIN police_stations ps ON ps.station_id = od.station_id
            LEFT JOIN sub_divisions sd ON sd.sub_division_id = od.sub_division_id
            LEFT JOIN districts dt ON dt.district_id = od.district_id
            LEFT JOIN areas ar ON ar.area_id = od.area_id
            WHERE od.officer_id = @oid AND od.is_current = 1
            ORDER BY od.officer_designation_id`, { oid }),
      rows(`SELECT od.designation_id, p.code
            FROM officers o
            JOIN ranks rk ON rk.rank_id = o.rank_id
            JOIN officer_designations od ON od.officer_id = o.officer_id AND od.is_current = 1
            JOIN designations d ON d.designation_id = od.designation_id
            JOIN designation_permissions dp ON dp.designation_id = d.designation_id
            JOIN permissions p ON p.permission_id = dp.permission_id
            WHERE o.officer_id = @oid AND o.duty_status = 'Active'
              AND (d.min_rank_level IS NULL OR rk.rank_level >= d.min_rank_level)`, { oid }),
      one(`SELECT duty_status, rank_id FROM officers WHERE officer_id = @oid`, { oid })
    ]);

    const byDesig = {};
    for (const row of posPermRows) {
      if (!byDesig[row.designation_id]) byDesig[row.designation_id] = [];
      byDesig[row.designation_id].push(row.code);
    }

    const positions = posRows.map(p => ({
      ...p,
      permissions: byDesig[p.designation_id] || []
    }));

    res.json({
      officer_id: oid,
      duty_status: offRow ? offRow.duty_status : req.user.duty_status,
      permissions: permRows.map(x => x.code),
      positions
    });
  }));

  // ---- dashboard (position-aware, permission-scoped) ----
  router.get('/dashboard', h(async (req, res) => {
    const [perms, opsOnly] = await Promise.all([
      getOfficerPermSet(req.user.officer_id),
      isOpsSummaryOnly(req)
    ]);
    const has = code => perms.has(code);
    const hasAny = (...codes) => codes.some(c => perms.has(c));

    const scCase = scopeFilter(req.user, 'co.station_id', 'co.sub_division_id', 'co.district_id');
    const scInc  = scopeFilter(req.user, 'i.station_id', 'sd.sub_division_id', 'sd.district_id');
    const scFlag = scopeFilter(req.user, 'station_id', 'sub_division_id', 'district_id');
    const scOff  = scopeFilter(req.user, 'w.station_id', 'sd.sub_division_id', 'sd.district_id');
    const scSt   = { _st: req.user.station_id, _me: req.user.officer_id, _beat_oid: req.user.officer_id };

    const canReadCases = hasAny('station.read', 'subdivision.read', 'district.read', 'case.update_diary');
    const ioOnly = has('case.update_diary') && !hasAny('station.read', 'subdivision.read', 'district.read');
    const caseWhere = ioOnly
      ? `EXISTS (SELECT 1 FROM case_assignments ca WHERE ca.case_id = co.case_id AND ca.officer_id = @_me AND (ca.end_date IS NULL OR ca.end_date >= CAST(SYSDATETIME() AS DATE)))`
      : scCase.sql;
    const caseParams = ioOnly ? { _me: req.user.officer_id } : scCase.params;

    const tasks = {
      caseKpi: canReadCases
        ? one(`SELECT SUM(CASE WHEN co.status_name <> 'Closed' THEN 1 ELSE 0 END) AS open_cases,
                      SUM(CASE WHEN co.status_name <> 'Closed' AND co.primary_officer_id IS NULL THEN 1 ELSE 0 END) AS unassigned_cases,
                      SUM(CASE WHEN co.status_name = 'Closed' THEN 1 ELSE 0 END) AS closed_cases,
                      COUNT(*) AS total_cases
               FROM v_case_overview co WHERE ${caseWhere}`, caseParams)
        : Promise.resolve({ open_cases: 0, unassigned_cases: 0, closed_cases: 0, total_cases: 0 }),

      firs: hasAny('fir.view', 'station.read', 'subdivision.read', 'district.read')
        ? one(`SELECT COUNT(*) AS n FROM firs f
               JOIN police_stations ps ON ps.station_id = f.station_id
               LEFT JOIN sub_divisions sd ON sd.sub_division_id = ps.sub_division_id
               WHERE ${scopeFilter(req.user, 'f.station_id', 'sd.sub_division_id', 'sd.district_id').sql}`,
               scopeFilter(req.user, 'f.station_id', 'sd.sub_division_id', 'sd.district_id').params)
        : Promise.resolve({ n: 0 }),

      summonsOpen: hasAny('summons.issue', 'summons.approve', 'station.read', 'subdivision.read', 'district.read')
        ? one(`SELECT COUNT(*) AS n FROM summons s
               JOIN case_participants cp ON cp.participant_id = s.participant_id
               JOIN v_case_overview co ON co.case_id = cp.case_id
               WHERE s.status = 'Issued' AND ${caseWhere}`, caseParams)
        : Promise.resolve({ n: 0 }),

      custodyCount: hasAny('custody.view_board', 'custody.supervise', 'arrest.record', 'station.read', 'subdivision.read', 'district.read')
        ? (ioOnly && !hasAny('custody.view_board', 'custody.supervise')
          ? one(`SELECT COUNT(*) AS n FROM custody_records cr
                 JOIN case_participants cp ON cp.participant_id = cr.participant_id
                 JOIN v_case_overview co ON co.case_id = cp.case_id
                 WHERE cr.status = 'In Custody' AND ${caseWhere}`, caseParams)
          : one(`SELECT COUNT(*) AS n FROM custody_records cr
                 JOIN police_stations ps ON ps.station_id = cr.station_id
                 LEFT JOIN sub_divisions sd ON sd.sub_division_id = ps.sub_division_id
                 WHERE cr.status = 'In Custody' AND ${scopeFilter(req.user, 'cr.station_id', 'sd.sub_division_id', 'sd.district_id').sql}`,
                 scopeFilter(req.user, 'cr.station_id', 'sd.sub_division_id', 'sd.district_id').params))
        : Promise.resolve({ n: 0 }),

      recentFirs: hasAny('fir.view', 'station.read', 'subdivision.read', 'district.read')
        ? rows(`SELECT TOP 8 co.fir_id, co.fir_label, co.category_name, co.sections, co.opened_at AS registered_at,
                       co.case_id, co.status_name AS case_status, co.station_name, co.priority
                FROM v_case_overview co WHERE co.fir_id IS NOT NULL AND ${scCase.sql}
                ORDER BY co.opened_at DESC, co.case_id DESC`, scCase.params)
        : Promise.resolve([]),

      byCategory: hasAny('analytics.station', 'analytics.subdivision', 'analytics.district', 'station.read', 'subdivision.read', 'district.read')
        ? rows(`SELECT cc.category_name, COUNT(i.incident_id) AS incident_count
                FROM incidents i JOIN crime_categories cc ON cc.category_id = i.category_id
                JOIN police_stations ps ON ps.station_id = i.station_id
                LEFT JOIN sub_divisions sd ON sd.sub_division_id = ps.sub_division_id
                WHERE ${scInc.sql} GROUP BY cc.category_id, cc.category_name ORDER BY incident_count DESC`, scInc.params)
        : Promise.resolve([]),

      summonsDue: !opsOnly && hasAny('summons.issue', 'summons.approve', 'station.read', 'subdivision.read', 'district.read')
        ? rows(`SELECT TOP 8 s.summons_id, p.full_name, cp.role_in_case, cp.case_id, s.appear_by,
                       DATEDIFF(DAY, CAST(SYSDATETIME() AS DATE), s.appear_by) AS days_left,
                       (SELECT COUNT(*) FROM summons s2 WHERE s2.participant_id = s.participant_id) AS times_called
                FROM summons s JOIN case_participants cp ON cp.participant_id = s.participant_id
                JOIN persons p ON p.person_id = cp.person_id
                JOIN v_case_overview co ON co.case_id = cp.case_id
                WHERE s.status = 'Issued' AND ${caseWhere}
                ORDER BY s.appear_by, s.summons_id`, caseParams)
        : Promise.resolve([]),

      workload: hasAny('workload.view', 'station.read', 'subdivision.read', 'district.read')
        ? rows(`SELECT TOP 12 w.officer_id, w.full_name, w.station_name, w.open_cases, w.primary_cases, w.support_cases
                FROM v_officer_workload w
                JOIN police_stations ps ON ps.station_id = w.station_id
                LEFT JOIN sub_divisions sd ON sd.sub_division_id = ps.sub_division_id
                WHERE w.open_cases > 0 AND ${scOff.sql}
                ORDER BY w.open_cases DESC, w.full_name`, scOff.params)
        : Promise.resolve([]),

      custodyAlerts: !opsOnly && hasAny('custody.view_board', 'custody.supervise', 'arrest.record', 'station.read', 'subdivision.read', 'district.read')
        ? (ioOnly && !hasAny('custody.view_board', 'custody.supervise')
          ? rows(`SELECT TOP 15 v.custody_id, v.case_id, p.full_name, v.station_name, v.arrested_at, v.must_release_by,
                         v.remand_days, v.current_deadline, v.hours_held, v.hours_left, v.deadline_state,
                         cr.grounds, cr.produced_before_magistrate_at, ct.court_name AS production_court
                  FROM v_custody_status v
                  JOIN persons p ON p.person_id = v.person_id
                  JOIN custody_records cr ON cr.custody_id = v.custody_id
                  LEFT JOIN courts ct ON ct.court_id = cr.production_court_id
                  JOIN v_case_overview co ON co.case_id = v.case_id
                  WHERE v.status = 'In Custody' AND ${caseWhere}
                  ORDER BY v.current_deadline`, caseParams)
          : rows(`SELECT TOP 15 v.custody_id, v.case_id, p.full_name, v.station_name, v.arrested_at, v.must_release_by,
                         v.remand_days, v.current_deadline, v.hours_held, v.hours_left, v.deadline_state,
                         cr.grounds, cr.produced_before_magistrate_at, ct.court_name AS production_court
                  FROM v_custody_status v
                  JOIN persons p ON p.person_id = v.person_id
                  JOIN custody_records cr ON cr.custody_id = v.custody_id
                  LEFT JOIN courts ct ON ct.court_id = cr.production_court_id
                  JOIN police_stations ps ON ps.station_id = cr.station_id
                  LEFT JOIN sub_divisions sd ON sd.sub_division_id = ps.sub_division_id
                  WHERE v.status = 'In Custody' AND ${scopeFilter(req.user, 'cr.station_id', 'sd.sub_division_id', 'sd.district_id').sql}
                  ORDER BY v.current_deadline`,
                  scopeFilter(req.user, 'cr.station_id', 'sd.sub_division_id', 'sd.district_id').params))
        : Promise.resolve([]),

      hearings: hasAny('hearing.record', 'station.read', 'subdivision.read', 'district.read')
        ? rows(`SELECT TOP 8 h.hearing_id, h.case_id, h.court_name, h.hearing_date, h.purpose, h.days_until
                FROM v_court_calendar h JOIN v_case_overview co ON co.case_id = h.case_id
                WHERE h.status = 'Scheduled' AND ${caseWhere} ORDER BY h.hearing_date`, caseParams)
        : Promise.resolve([]),

      flags: hasAny('station.read', 'subdivision.read', 'district.read', 'custody.view_board')
        ? rows(`SELECT TOP 15 flag_type, severity, station_name, sub_division_name, case_id, action_designation, message, flagged_at
                FROM v_system_flags WHERE ${scFlag.sql}
                ORDER BY CASE severity WHEN 'Critical' THEN 0 WHEN 'High' THEN 1 ELSE 2 END, flagged_at DESC`, scFlag.params)
        : Promise.resolve([]),

      overdueChallanFlags: hasAny('station.read', 'subdivision.read', 'district.read')
        ? rows(`SELECT TOP 25 flag_type, severity, station_name, sub_division_name, case_id, action_designation, message, flagged_at
                FROM v_system_flags
                WHERE flag_type = 'OVERDUE_CHALLAN' AND ${scFlag.sql}
                ORDER BY flagged_at ASC, case_id ASC`, scFlag.params)
        : Promise.resolve([]),

      // Position-specific workspaces
      myReportedIncidents: has('incident.view_own')
        ? rows(`SELECT TOP 25 i.incident_id, i.occurred_at, i.reported_at, ist.status_name, cc.category_name,
                       l.address, ar.area_name, pc.full_name AS complainant, i.is_urgent,
                       CONCAT(f.fir_no, '/', f.fir_year) AS fir_label, ci.case_id
                FROM incidents i
                JOIN incident_statuses ist ON ist.incident_status_id = i.incident_status_id
                JOIN crime_categories cc ON cc.category_id = i.category_id
                JOIN locations l ON l.location_id = i.location_id
                JOIN areas ar ON ar.area_id = l.area_id
                LEFT JOIN persons pc ON pc.person_id = i.complainant_id
                LEFT JOIN firs f ON f.incident_id = i.incident_id
                LEFT JOIN case_incidents ci ON ci.incident_id = i.incident_id AND ci.link_type = 'Original'
                WHERE i.reported_by = @_me
                ORDER BY i.reported_at DESC, i.incident_id DESC`, scSt)
        : Promise.resolve([]),

      todayIncidents: has('incident.view_today')
        ? rows(`SELECT i.incident_id, i.occurred_at, i.reported_at, DATEPART(HOUR, i.reported_at) AS report_hour,
                       ist.status_name, cc.category_name, l.address, pc.full_name AS complainant,
                       i.is_urgent, i.urgent_note, i.urgent_marked_at, rep.full_name AS reported_by_name
                FROM incidents i
                JOIN incident_statuses ist ON ist.incident_status_id = i.incident_status_id
                JOIN crime_categories cc ON cc.category_id = i.category_id
                JOIN locations l ON l.location_id = i.location_id
                LEFT JOIN persons pc ON pc.person_id = i.complainant_id
                JOIN officers rep ON rep.officer_id = i.reported_by
                WHERE i.station_id = @_st AND CAST(i.reported_at AS DATE) = CAST(SYSDATETIME() AS DATE)
                ORDER BY i.is_urgent DESC, i.reported_at DESC`, scSt)
        : Promise.resolve([]),

      handoverNotes: hasAny('shift.handover', 'station.read')
        ? rows(`SELECT TOP 12 h.handover_id, h.shift_name, CAST(h.created_at AS DATE) AS handover_date, h.note, h.created_at, o.full_name AS officer_name
                FROM duty_handover_notes h JOIN officers o ON o.officer_id = h.officer_id
                WHERE h.station_id = @_st ORDER BY h.created_at DESC`, scSt)
        : Promise.resolve([]),

      firsAwaitingRegister: hasAny('fir.record_register', 'fir.view')
        ? rows(`SELECT TOP 20 f.fir_id, CONCAT(f.fir_no, '/', f.fir_year) AS fir_label, f.registered_at,
                       f.register_book_no, f.register_recorded_at, cc.category_name,
                       reg.full_name AS registered_by_name, clk.full_name AS clerk_name, ci.case_id
                FROM firs f
                JOIN incidents i ON i.incident_id = f.incident_id
                JOIN crime_categories cc ON cc.category_id = i.category_id
                JOIN officers reg ON reg.officer_id = f.registered_by
                LEFT JOIN officers clk ON clk.officer_id = f.register_recorded_by
                LEFT JOIN case_incidents ci ON ci.incident_id = i.incident_id AND ci.link_type = 'Original'
                WHERE f.station_id = @_st
                ORDER BY CASE WHEN f.register_recorded_at IS NULL THEN 0 ELSE 1 END, f.registered_at DESC`, scSt)
        : Promise.resolve([]),

      propertyRecords: hasAny('property.record', 'station.read')
        ? rows(`SELECT TOP 20 pr.property_id, pr.case_id, pr.item_description, pr.quantity, pr.property_type,
                       pr.malkhana_no, pr.status, pr.recorded_at, o.full_name AS recorded_by_name
                FROM case_property_records pr JOIN officers o ON o.officer_id = pr.recorded_by
                WHERE pr.station_id = @_st ORDER BY pr.recorded_at DESC`, scSt)
        : Promise.resolve([]),

      pendingReviewIncidents: has('incident.review')
        ? rows(`SELECT TOP 20 i.incident_id, i.occurred_at, i.reported_at, cc.category_name, l.address,
                       pc.full_name AS complainant, rep.full_name AS reported_by_name,
                       i.is_urgent, i.urgent_note, i.complaint_summary
                FROM incidents i
                JOIN crime_categories cc ON cc.category_id = i.category_id
                JOIN locations l ON l.location_id = i.location_id
                LEFT JOIN persons pc ON pc.person_id = i.complainant_id
                JOIN officers rep ON rep.officer_id = i.reported_by
                WHERE i.station_id = @_st AND i.incident_status_id IN (1, 2)
                ORDER BY i.is_urgent DESC, i.reported_at ASC`, scSt)
        : Promise.resolve([]),

      unassignedCaseList: hasAny('case.assign', 'case.reassign')
        ? rows(`SELECT TOP 15 co.case_id, co.fir_label, co.category_name, co.priority, co.opened_at, co.station_name, co.status_name
                FROM v_case_overview co
                WHERE co.status_name <> 'Closed' AND co.primary_officer_id IS NULL AND ${scCase.sql}
                ORDER BY CASE co.priority WHEN 'Critical' THEN 0 WHEN 'High' THEN 1 ELSE 2 END, co.opened_at ASC`, scCase.params)
        : Promise.resolve([]),

      reportsQueue: hasAny('finalreport.forward', 'finalreport.review', 'finalreport.approve', 'prosecution.submit')
        ? rows(`SELECT fr.report_id, fr.case_id, fr.report_type, fr.report_stage, fr.prepared_at, fr.forwarded_at, fr.checked_at, fr.approved_at,
                       fr.prosecutor_id, pr.full_name AS prosecutor_name, fr.submitted_to_prosecution_at, fr.prosecution_status,
                       fr.court_submitted_at, fr.court_filing_no, fr.magistrate_decision, fr.summary, v.report_state,
                       po.full_name AS prepared_by_name, fo.full_name AS forwarded_by_name,
                       co2.full_name AS checked_by_name, ao.full_name AS approved_by_name,
                       co.fir_label, co.category_name, co.station_name, co.sub_division_name, co.priority
                FROM final_reports fr
                JOIN v_final_reports v ON v.report_id = fr.report_id
                JOIN v_case_overview co ON co.case_id = fr.case_id
                JOIN officers po ON po.officer_id = fr.prepared_by
                LEFT JOIN officers fo ON fo.officer_id = fr.forwarded_by
                LEFT JOIN officers co2 ON co2.officer_id = fr.checked_by
                LEFT JOIN officers ao ON ao.officer_id = fr.approved_by
                LEFT JOIN prosecutors pr ON pr.prosecutor_id = fr.prosecutor_id
                WHERE fr.is_current = 1 AND fr.magistrate_decision = 'Pending' AND ${scCase.sql}
                ORDER BY fr.prepared_at ASC`, scCase.params)
        : Promise.resolve([]),

      prosecutionQueue: hasAny('prosecution.review', 'prosecution.file_court', 'prosecution.submit')
        ? rows(`SELECT TOP 30 review_id, report_id, case_id, cycle_no, prosecutor_id, prosecutor_officer_id, prosecutor_division_id,
                       prosecutor_name, prosecutor_rank, prosecutor_office,
                       submitted_by_name, submitted_at, scrutiny_due_at, hours_to_scrutiny_due, is_scrutiny_overdue,
                       status, reviewed_at, deficiencies_note, correction_note, review_remarks,
                       interim_delay_assessment, interim_delay_reasons, court_trial_request, reassignment_count,
                       court_id, court_name, court_filing_no, filed_in_court_at,
                       report_type, report_stage, report_summary, magistrate_decision,
                       fir_label, category_name, sections, priority, case_status,
                       station_name, sub_division_name, primary_officer
                FROM v_prosecution_queue
                WHERE ${scopeFilter(req.user, 'station_id', 'sub_division_id', 'district_id').sql}
                ORDER BY CASE status WHEN 'Under Scrutiny' THEN 0 WHEN 'Accepted for Filing' THEN 1 WHEN 'Returned for Correction' THEN 2 ELSE 3 END,
                         scrutiny_due_at ASC`,
                scopeFilter(req.user, 'station_id', 'sub_division_id', 'district_id').params)
        : Promise.resolve([]),

      myCases: has('case.update_diary')
        ? rows(`SELECT co.case_id, co.fir_label, co.category_name, co.priority, co.status_name, co.opened_at,
                       co.station_name, co.latest_bail_decision, ca.assignment_type,
                       (SELECT COUNT(*) FROM statements st JOIN case_participants cp ON cp.participant_id = st.participant_id WHERE cp.case_id = co.case_id) AS statement_count,
                       (SELECT COUNT(*) FROM evidence e WHERE e.case_id = co.case_id) AS evidence_count,
                       (SELECT TOP 1 report_state FROM v_final_reports fr WHERE fr.case_id = co.case_id AND fr.is_current = 1) AS final_report_state,
                       (SELECT MIN(h.hearing_date) FROM court_hearings h WHERE h.case_id = co.case_id AND h.status = 'Scheduled') AS next_hearing_date
                FROM v_case_overview co
                JOIN case_assignments ca ON ca.case_id = co.case_id AND ca.officer_id = @_me
                  AND (ca.end_date IS NULL OR ca.end_date >= CAST(SYSDATETIME() AS DATE))
                WHERE co.status_name <> 'Closed'
                ORDER BY CASE co.priority WHEN 'Critical' THEN 0 WHEN 'High' THEN 1 ELSE 2 END, co.opened_at DESC`, scSt)
        : Promise.resolve([]),

      beatReports: has('beat.report')
        ? rows(`SELECT TOP 15 br.report_id, br.area_id, ar.area_name, br.report_date, br.patrol_summary, br.risk_level, o.full_name AS officer_name
                FROM beat_reports br JOIN areas ar ON ar.area_id = br.area_id JOIN officers o ON o.officer_id = br.officer_id
                WHERE br.station_id = @_st AND ${BEAT_AREA_SQL('br.area_id')}
                ORDER BY br.report_date DESC, br.report_id DESC`, scSt)
        : Promise.resolve([]),

      beatAreaIncidents: hasAny('hotspots.area', 'beat.report')
        ? rows(`SELECT TOP 20 i.incident_id, i.occurred_at, cc.category_name, l.address, l.area_id, ar.area_name, ist.status_name
                FROM incidents i
                JOIN crime_categories cc ON cc.category_id = i.category_id
                JOIN locations l ON l.location_id = i.location_id
                JOIN areas ar ON ar.area_id = l.area_id
                JOIN incident_statuses ist ON ist.incident_status_id = i.incident_status_id
                WHERE i.station_id = @_st AND ${BEAT_AREA_SQL('l.area_id')}
                ORDER BY i.occurred_at DESC`, scSt)
        : Promise.resolve([]),

      stationComparison: hasAny('subdivision.read', 'district.read')
        ? rows(`SELECT ps.station_id, ps.station_name, sd.sub_division_name, sho.full_name AS sho_name,
                       (SELECT COUNT(*) FROM incidents i WHERE i.station_id = ps.station_id) AS incidents,
                       (SELECT COUNT(*) FROM v_case_overview co WHERE co.station_id = ps.station_id AND co.status_name <> 'Closed') AS open_cases,
                       (SELECT COUNT(*) FROM v_case_overview co WHERE co.station_id = ps.station_id AND co.status_name = 'Closed') AS closed_cases
                FROM police_stations ps
                LEFT JOIN sub_divisions sd ON sd.sub_division_id = ps.sub_division_id
                LEFT JOIN officers sho ON sho.officer_id = ps.sho_officer_id
                WHERE ${scopeFilter(req.user, 'ps.station_id', 'sd.sub_division_id', 'sd.district_id').sql}
                ORDER BY open_cases DESC, ps.station_name`,
                scopeFilter(req.user, 'ps.station_id', 'sd.sub_division_id', 'sd.district_id').params)
        : Promise.resolve([]),

      highPriorityCases: hasAny('subdivision.read', 'district.read')
        ? (opsOnly
          ? rows(`SELECT TOP 15 cs.case_id, cs.category_name, cs.status_name, cs.station_name, cs.opened_at
                  FROM v_case_summary cs
                  JOIN cases c ON c.case_id = cs.case_id
                  WHERE c.priority IN ('High', 'Critical') AND cs.status_name <> 'Closed'
                    AND ${scopeFilter(req.user, 'cs.station_id', 'cs.sub_division_id', 'cs.district_id').sql}
                  ORDER BY CASE c.priority WHEN 'Critical' THEN 0 ELSE 1 END, cs.opened_at DESC`,
                  scopeFilter(req.user, 'cs.station_id', 'cs.sub_division_id', 'cs.district_id').params)
          : rows(`SELECT TOP 15 co.case_id, co.fir_label, co.category_name, co.priority, co.status_name, co.station_name, co.primary_officer
                  FROM v_case_overview co
                  WHERE co.priority IN ('High', 'Critical') AND co.status_name <> 'Closed' AND ${scCase.sql}
                  ORDER BY CASE co.priority WHEN 'Critical' THEN 0 ELSE 1 END, co.opened_at DESC`, scCase.params))
        : Promise.resolve([]),

      evidenceQueue: has('evidence.custody')
        ? rows(`SELECT TOP 25 e.evidence_id, e.case_id, e.description, e.disposition_status, e.collected_at,
                       o.full_name AS holder, e.current_holder_id, co.station_name
                FROM evidence e JOIN officers o ON o.officer_id = e.current_holder_id
                JOIN v_case_overview co ON co.case_id = e.case_id
                WHERE co.station_id = @_st
                ORDER BY CASE WHEN e.disposition_status IN ('In Custody', 'In Lab') THEN 0 ELSE 1 END, e.evidence_id DESC`, scSt)
        : Promise.resolve([]),

      auditRecent: has('audit.view')
        ? rows(`SELECT TOP 25 log_id, username, action, table_name, record_id, logged_at FROM v_auditor_activity ORDER BY log_id DESC`)
        : Promise.resolve([]),

      adminSummary: hasAny('admin.users', 'admin.designations')
        ? one(`SELECT (SELECT COUNT(*) FROM officers) AS total_officers,
                      (SELECT COUNT(*) FROM officers WHERE duty_status = 'Active') AS active_officers,
                      (SELECT COUNT(*) FROM police_stations) AS total_stations,
                      (SELECT COUNT(*) FROM sub_divisions) AS total_sub_divisions,
                      (SELECT COUNT(*) FROM designations) AS total_designations,
                      (SELECT COUNT(*) FROM officer_designations WHERE is_current = 1) AS active_postings`)
        : Promise.resolve(null)
    };

    const keys = Object.keys(tasks);
    const vals = await Promise.all(keys.map(k => tasks[k]));
    const d = {};
    keys.forEach((k, i) => { d[k] = vals[i]; });

    res.json({
      scope: req.user.visibility_scope,
      permissions: [...perms],
      kpis: {
        firs: (d.firs && d.firs.n) || 0,
        open_cases: (d.caseKpi && d.caseKpi.open_cases) || 0,
        closed_cases: (d.caseKpi && d.caseKpi.closed_cases) || 0,
        total_cases: (d.caseKpi && d.caseKpi.total_cases) || 0,
        summons_pending: (d.summonsOpen && d.summonsOpen.n) || 0,
        in_custody: (d.custodyCount && d.custodyCount.n) || 0,
        unassigned: (d.caseKpi && d.caseKpi.unassigned_cases) || 0,
        active_flags: d.flags.length
      },
      ...d
    });
  }));

  // ---- GET /api/analytics?station=&category= (SQL-computed, permission & scope enforced) ----
  router.get('/analytics', canAny(['analytics.area', 'analytics.station', 'analytics.subdivision', 'analytics.district']), h(async (req, res) => {
    const perms = req.perms;
    const beatOnly = perms.has('analytics.area') && !perms.has('analytics.station') && !perms.has('analytics.subdivision') && !perms.has('analytics.district');

    const stParam  = req.query.station  ? String(req.query.station).trim()  : '';
    const catParam = req.query.category ? String(req.query.category).trim() : '';

    const scInc  = scopeFilter(req.user, 'i.station_id', 'sd.sub_division_id', 'sd.district_id');
    const scCase = scopeFilter(req.user, 'co.station_id', 'co.sub_division_id', 'co.district_id');
    const scFlag = scopeFilter(req.user, 'station_id', 'sub_division_id', 'district_id');

    const incConds = [scInc.sql];
    const caseConds = [scCase.sql];
    const params = { ...scInc.params, ...scCase.params, _beat_oid: me(req) };
    let liveBeat = null;

    if (beatOnly) {
      liveBeat = await getLiveBeatArea(me(req));
      incConds.push(BEAT_AREA_SQL('l.area_id'));
    }

    if (stParam && !beatOnly) {
      if (/^\d+$/.test(stParam)) {
        incConds.push('i.station_id = @f_st_id');
        caseConds.push('co.station_id = @f_st_id');
        params.f_st_id = Number(stParam);
      } else {
        incConds.push('ps.station_name = @f_st_nm');
        caseConds.push('co.station_name = @f_st_nm');
        params.f_st_nm = stParam;
      }
    }
    if (catParam) {
      if (/^\d+$/.test(catParam)) {
        incConds.push('i.category_id = @f_cat_id');
        caseConds.push('co.category_id = @f_cat_id');
        params.f_cat_id = Number(catParam);
      } else {
        incConds.push('cc.category_name = @f_cat_nm');
        caseConds.push('co.category_name = @f_cat_nm');
        params.f_cat_nm = catParam;
      }
    }

    const incW  = incConds.join(' AND ');
    const caseW = caseConds.join(' AND ');

    const [incTotals, caseTotals, byMonth, byCategory, byStation, byHour, byStatus, evidenceByDisp, workload, flags] = await Promise.all([
      one(`SELECT COUNT(*) AS total_incidents,
                  SUM(CASE WHEN i.incident_status_id = 3 THEN 1 ELSE 0 END) AS fir_incidents,
                  SUM(CASE WHEN i.incident_status_id = 5 THEN 1 ELSE 0 END) AS daily_register_entries
           FROM incidents i
           JOIN locations l ON l.location_id = i.location_id
           JOIN crime_categories cc ON cc.category_id = i.category_id
           JOIN police_stations ps ON ps.station_id = i.station_id
           LEFT JOIN sub_divisions sd ON sd.sub_division_id = ps.sub_division_id
           WHERE ${incW}`, params),
      beatOnly
        ? Promise.resolve({ total_cases: 0, open_cases: 0, closed_cases: 0, unassigned_cases: 0, firs_registered: 0 })
        : one(`SELECT COUNT(*) AS total_cases,
                      SUM(CASE WHEN co.status_name <> 'Closed' THEN 1 ELSE 0 END) AS open_cases,
                      SUM(CASE WHEN co.status_name = 'Closed' THEN 1 ELSE 0 END) AS closed_cases,
                      SUM(CASE WHEN co.status_name <> 'Closed' AND co.primary_officer_id IS NULL THEN 1 ELSE 0 END) AS unassigned_cases,
                      COUNT(co.fir_id) AS firs_registered
               FROM v_case_overview co WHERE ${caseW}`, params),
      rows(`SELECT CONVERT(VARCHAR(7), i.occurred_at, 120) AS [month],
                   CONVERT(VARCHAR(7), i.occurred_at, 120) AS period_month,
                   COUNT(i.incident_id) AS incidents,
                   COUNT(ci.case_id) AS cases_opened,
                   SUM(CASE WHEN cs.status_name = 'Closed' THEN 1 ELSE 0 END) AS closed
            FROM incidents i
            JOIN locations l ON l.location_id = i.location_id
            JOIN crime_categories cc ON cc.category_id = i.category_id
            JOIN police_stations ps ON ps.station_id = i.station_id
            LEFT JOIN sub_divisions sd ON sd.sub_division_id = ps.sub_division_id
            LEFT JOIN case_incidents ci ON ci.incident_id = i.incident_id AND ci.link_type = 'Original'
            LEFT JOIN cases c ON c.case_id = ci.case_id
            LEFT JOIN case_statuses cs ON cs.status_id = c.status_id
            WHERE ${incW}
            GROUP BY CONVERT(VARCHAR(7), i.occurred_at, 120)
            ORDER BY period_month`, params),
      rows(`SELECT cc.category_id, cc.category_name, cc.is_serious,
                   COUNT(i.incident_id) AS incident_count,
                   COUNT(ci.case_id) AS case_count
            FROM incidents i
            JOIN locations l ON l.location_id = i.location_id
            JOIN crime_categories cc ON cc.category_id = i.category_id
            JOIN police_stations ps ON ps.station_id = i.station_id
            LEFT JOIN sub_divisions sd ON sd.sub_division_id = ps.sub_division_id
            LEFT JOIN case_incidents ci ON ci.incident_id = i.incident_id AND ci.link_type = 'Original'
            WHERE ${incW}
            GROUP BY cc.category_id, cc.category_name, cc.is_serious
            ORDER BY incident_count DESC`, params),
      rows(`SELECT ps.station_id, ps.station_name, sd.sub_division_name,
                   COUNT(i.incident_id) AS incidents,
                   SUM(CASE WHEN c.case_id IS NOT NULL AND cs.status_name <> 'Closed' THEN 1 ELSE 0 END) AS open_cases,
                   SUM(CASE WHEN cs.status_name = 'Closed' THEN 1 ELSE 0 END) AS closed_cases
            FROM incidents i
            JOIN locations l ON l.location_id = i.location_id
            JOIN crime_categories cc ON cc.category_id = i.category_id
            JOIN police_stations ps ON ps.station_id = i.station_id
            LEFT JOIN sub_divisions sd ON sd.sub_division_id = ps.sub_division_id
            LEFT JOIN case_incidents ci ON ci.incident_id = i.incident_id AND ci.link_type = 'Original'
            LEFT JOIN cases c ON c.case_id = ci.case_id
            LEFT JOIN case_statuses cs ON cs.status_id = c.status_id
            WHERE ${incW}
            GROUP BY ps.station_id, ps.station_name, sd.sub_division_name
            ORDER BY incidents DESC, ps.station_name`, params),
      rows(`SELECT DATEPART(HOUR, i.occurred_at) AS [hour], COUNT(*) AS incident_count
            FROM incidents i
            JOIN locations l ON l.location_id = i.location_id
            JOIN crime_categories cc ON cc.category_id = i.category_id
            JOIN police_stations ps ON ps.station_id = i.station_id
            LEFT JOIN sub_divisions sd ON sd.sub_division_id = ps.sub_division_id
            WHERE ${incW}
            GROUP BY DATEPART(HOUR, i.occurred_at)
            ORDER BY [hour]`, params),
      beatOnly ? Promise.resolve([]) : rows(`SELECT co.status_id, co.status_name, COUNT(*) AS case_count
            FROM v_case_overview co WHERE ${caseW}
            GROUP BY co.status_id, co.status_name ORDER BY case_count DESC, co.status_id`, params),
      beatOnly ? Promise.resolve([]) : rows(`SELECT e.disposition_status, COUNT(*) AS item_count
            FROM evidence e JOIN v_case_overview co ON co.case_id = e.case_id WHERE ${caseW}
            GROUP BY e.disposition_status`, params),
      perms.has('workload.view')
        ? rows(`SELECT TOP 10 w.officer_id, w.full_name, w.station_name, w.primary_cases, w.support_cases, w.cover_cases, w.open_cases
                FROM v_officer_workload w
                JOIN police_stations ps ON ps.station_id = w.station_id
                LEFT JOIN sub_divisions sd ON sd.sub_division_id = ps.sub_division_id
                WHERE w.open_cases > 0 AND ${scopeFilter(req.user, 'w.station_id', 'sd.sub_division_id', 'sd.district_id').sql}
                ORDER BY w.open_cases DESC`, scopeFilter(req.user, 'w.station_id', 'sd.sub_division_id', 'sd.district_id').params)
        : Promise.resolve([]),
      beatOnly ? Promise.resolve([]) : rows(`SELECT flag_type, severity, station_name, sub_division_name, case_id, action_designation, message, flagged_at
            FROM v_system_flags WHERE ${scFlag.sql}
            ORDER BY CASE severity WHEN 'Critical' THEN 0 WHEN 'High' THEN 1 ELSE 2 END`, scFlag.params)
    ]);

    const totalCases = caseTotals.total_cases || 0;
    const closedCases = caseTotals.closed_cases || 0;
    const clearance = totalCases > 0 ? Number(((closedCases / totalCases) * 100).toFixed(1)) : 0;

    res.json({
      scope: {
        level: beatOnly ? 'Beat Area' : req.user.visibility_scope,
        district: req.user.district_name,
        sub_division: req.user.sub_division_name,
        station: req.user.station_name,
        area: beatOnly ? (liveBeat ? liveBeat.area_name : null) : null
      },
      filters: { station: stParam || null, category: catParam || null },
      kpis: {
        total_incidents: incTotals.total_incidents || 0,
        daily_register_entries: incTotals.daily_register_entries || 0,
        total_cases: totalCases,
        open_cases: caseTotals.open_cases || 0,
        closed_cases: closedCases,
        unassigned_cases: caseTotals.unassigned_cases || 0,
        firs_registered: caseTotals.firs_registered || 0,
        clearance_rate: clearance,
        active_flags: flags.length
      },
      byMonth, byCategory, byStation, byHour, byStatus,
      casesByStatus: byStatus, casesPerMonth: byMonth, incidentsByCategory: byCategory,
      casesByStation: byStation, evidenceByDisposition: evidenceByDisp, workload, flags
    });
  }));

  // ---- GET /api/hotspots?station=&category= (SQL-computed, permission & beat/station/circle/district scoped) ----
  router.get('/hotspots', canAny(['hotspots.area', 'hotspots.station', 'hotspots.subdivision', 'hotspots.district']), h(async (req, res) => {
    const perms = req.perms;
    const beatOnly = perms.has('hotspots.area') && !perms.has('hotspots.station') && !perms.has('hotspots.subdivision') && !perms.has('hotspots.district');

    const stParam  = req.query.station  ? String(req.query.station).trim()  : '';
    const catParam = req.query.category ? String(req.query.category).trim() : '';

    const sc = scopeFilter(req.user, 'i.station_id', 'sd.sub_division_id', 'sd.district_id');
    const conds = [sc.sql, 'l.latitude IS NOT NULL', 'l.longitude IS NOT NULL'];
    const params = { ...sc.params, _beat_oid: me(req) };
    let liveBeat = null;

    if (beatOnly) {
      liveBeat = await getLiveBeatArea(me(req));
      conds.push(BEAT_AREA_SQL('l.area_id'));
    }
    if (stParam && !beatOnly) {
      if (/^\d+$/.test(stParam)) { conds.push('i.station_id = @f_st_id'); params.f_st_id = Number(stParam); }
      else { conds.push('ps.station_name = @f_st_nm'); params.f_st_nm = stParam; }
    }
    if (catParam) {
      if (/^\d+$/.test(catParam)) { conds.push('i.category_id = @f_cat_id'); params.f_cat_id = Number(catParam); }
      else { conds.push('cc.category_name = @f_cat_nm'); params.f_cat_nm = catParam; }
    }
    const W = conds.join(' AND ');

    const stSc = scopeFilter(req.user, 'station_id', 'sub_division_id', 'district_id');
    const [points, byArea, byHour, stations, divisions] = await Promise.all([
      rows(`WITH base AS (
              SELECT l.location_id, l.address, l.latitude, l.longitude,
                     a.area_id, a.area_name, ps.station_id, ps.station_name, sd.sub_division_name,
                     cc.category_name, DATEPART(HOUR, i.occurred_at) AS hr,
                     CASE WHEN c.case_id IS NOT NULL AND cs.status_name <> 'Closed' THEN 1 ELSE 0 END AS is_open
              FROM incidents i
              JOIN locations l        ON l.location_id = i.location_id
              JOIN areas a            ON a.area_id = l.area_id
              JOIN police_stations ps ON ps.station_id = i.station_id
              LEFT JOIN sub_divisions sd ON sd.sub_division_id = ps.sub_division_id
              JOIN crime_categories cc ON cc.category_id = i.category_id
              LEFT JOIN case_incidents ci ON ci.incident_id = i.incident_id AND ci.link_type = 'Original'
              LEFT JOIN cases c ON c.case_id = ci.case_id
              LEFT JOIN case_statuses cs ON cs.status_id = c.status_id
              WHERE ${W}
            )
            SELECT b.location_id, b.area_id, b.area_name, b.address,
                   b.station_id, b.station_name, b.sub_division_name,
                   CAST(b.latitude AS FLOAT) AS latitude, CAST(b.longitude AS FLOAT) AS longitude,
                   COUNT(*) AS incident_count,
                   SUM(b.is_open) AS open_cases,
                   (SELECT TOP 1 b2.category_name FROM base b2 WHERE b2.location_id = b.location_id
                    GROUP BY b2.category_name ORDER BY COUNT(*) DESC, b2.category_name) AS top_category,
                   (SELECT TOP 1 b3.hr FROM base b3 WHERE b3.location_id = b.location_id
                    GROUP BY b3.hr ORDER BY COUNT(*) DESC, b3.hr DESC) AS peak_hour
            FROM base b
            GROUP BY b.location_id, b.area_id, b.area_name, b.address,
                     b.station_id, b.station_name, b.sub_division_name, b.latitude, b.longitude
            ORDER BY incident_count DESC, b.area_name`, params),
      rows(`SELECT a.area_id, a.area_name, ps.station_name,
                   AVG(CAST(l.latitude AS FLOAT)) AS latitude,
                   AVG(CAST(l.longitude AS FLOAT)) AS longitude,
                   COUNT(i.incident_id) AS incident_count
            FROM incidents i
            JOIN locations l        ON l.location_id = i.location_id
            JOIN areas a            ON a.area_id = l.area_id
            JOIN police_stations ps ON ps.station_id = i.station_id
            LEFT JOIN sub_divisions sd ON sd.sub_division_id = ps.sub_division_id
            JOIN crime_categories cc ON cc.category_id = i.category_id
            WHERE ${W}
            GROUP BY a.area_id, a.area_name, ps.station_name
            ORDER BY incident_count DESC`, params),
      rows(`SELECT DATEPART(HOUR, i.occurred_at) AS [hour], COUNT(*) AS incident_count
            FROM incidents i
            JOIN locations l        ON l.location_id = i.location_id
            JOIN police_stations ps ON ps.station_id = i.station_id
            LEFT JOIN sub_divisions sd ON sd.sub_division_id = ps.sub_division_id
            JOIN crime_categories cc ON cc.category_id = i.category_id
            WHERE ${W}
            GROUP BY DATEPART(HOUR, i.occurred_at)
            ORDER BY [hour]`, params),
      rows(`SELECT station_id, station_name, station_address, station_phone,
                   CAST(station_area_sq_km AS FLOAT) AS area_sq_km,
                   CAST(latitude AS FLOAT) AS latitude, CAST(longitude AS FLOAT) AS longitude,
                   division_id, division_name, sub_division_id, sub_division_name, sdpo_office_address,
                   sho_ops_name, ic_inv_name, sdpo_ops_name, dsp_inv_name,
                   ops_officers, inv_officers, incident_count, fir_count, open_cases, closed_cases,
                   CAST(crimes_per_sq_km AS FLOAT) AS crimes_per_sq_km
            FROM v_station_map_markers
            WHERE ${stSc.sql}
            ORDER BY incident_count DESC, station_name`, stSc.params),
      beatOnly ? Promise.resolve([]) : rows(`SELECT division_id, division_name,
                   CAST(area_sq_km AS FLOAT) AS area_sq_km, population_est, division_hq_address,
                   sp_ops_name, sp_inv_name, circle_count, station_count,
                   ops_officers, inv_officers, total_incidents, firs_registered, open_cases, closed_cases,
                   CAST(CASE WHEN area_sq_km > 0 THEN total_incidents / area_sq_km ELSE 0 END AS DECIMAL(8,2)) AS crimes_per_sq_km
            FROM v_wing_comparison
            ORDER BY total_incidents DESC, division_id`)
    ]);

    const maxCnt = Math.max(1, ...points.map(p => p.incident_count));
    const enriched = points.map(p => ({ ...p, intensity: Number((p.incident_count / maxCnt).toFixed(2)) }));

    res.json({
      scope: { level: beatOnly ? 'Beat Area' : req.user.visibility_scope, district: req.user.district_name, area: beatOnly ? (liveBeat ? liveBeat.area_name : null) : null },
      center: { lat: 31.5204, lng: 74.3587 },
      points: enriched,
      byArea,
      byHour,
      stations: beatOnly ? stations.map(s => ({ ...s, incident_count: null, open_cases: null, closed_cases: null, fir_count: null })) : stations,
      divisions
    });
  }));

  // ---- FYP Phase 1 & Compliance: Full 7-Tier Punjab Police Command Hierarchy, Police Posts & Dual-Wing Scorecard ----
  router.get('/hierarchy', canAny(
    ['district.read', 'subdivision.read', 'station.read', 'admin.stations', 'audit.view'],
    'Command Hierarchy & Dual-Wing overview is restricted to SHO, In-Charge Investigation, SDPO, DSP Inv, SP, DIG, CCPO, IGP, Auditor, and Administrator.'
  ), h(async (req, res) => {
    const [province, district, divisions, circles, stations, policePosts, ranks] = await Promise.all([
      one(`SELECT pr.province_id, pr.province_name, pr.capital_city, pr.cpo_address,
                  o.full_name AS igp_name, rk.rank_name AS igp_rank, rk.bps_scale AS igp_bps
           FROM provinces pr
           LEFT JOIN officers o ON o.officer_id = pr.igp_officer_id
           LEFT JOIN ranks rk ON rk.rank_id = o.rank_id`),
      one(`SELECT dt.district_id, dt.district_name, dt.headquarters_city, dt.hq_address,
                  dt.is_capital_city, dt.regional_office_name, dt.total_stations_in_district,
                  CAST(dt.area_sq_km AS FLOAT) AS area_sq_km, dt.population_est,
                  cpo.full_name AS cpo_name, rk1.rank_name AS cpo_rank,
                  dops.full_name AS dig_ops_name, dinv.full_name AS dig_inv_name
           FROM districts dt
           LEFT JOIN officers cpo  ON cpo.officer_id = dt.cpo_officer_id
           LEFT JOIN ranks rk1     ON rk1.rank_id = cpo.rank_id
           LEFT JOIN officers dops ON dops.officer_id = dt.dig_ops_officer_id
           LEFT JOIN officers dinv ON dinv.officer_id = dt.dig_inv_officer_id
           WHERE dt.district_id = 1`),
      rows(`SELECT division_id, division_name, CAST(area_sq_km AS FLOAT) AS area_sq_km,
                   population_est, division_hq_address, sp_ops_name, sp_inv_name,
                   circle_count, station_count, ops_officers, inv_officers,
                   total_incidents, daily_register_entries, firs_registered,
                   open_cases, closed_cases, challans_filed,
                   CAST(CASE WHEN area_sq_km > 0 THEN total_incidents / area_sq_km ELSE 0 END AS DECIMAL(8,2)) AS crimes_per_sq_km,
                   CAST(CASE WHEN (open_cases + closed_cases) > 0 THEN 100.0 * closed_cases / (open_cases + closed_cases) ELSE 0 END AS DECIMAL(5,1)) AS clearance_rate
            FROM v_wing_comparison ORDER BY division_id`),
      rows(`SELECT sd.sub_division_id, sd.division_id, dv.division_name, sd.sub_division_name,
                   sd.sdpo_office_address, CAST(sd.area_sq_km AS FLOAT) AS area_sq_km,
                   ops.full_name AS sdpo_ops_name, rk1.short_code AS sdpo_ops_rank,
                   inv.full_name AS dsp_inv_name, rk2.short_code AS dsp_inv_rank,
                   (SELECT COUNT(*) FROM police_stations ps WHERE ps.sub_division_id = sd.sub_division_id) AS station_count
            FROM sub_divisions sd
            LEFT JOIN police_divisions dv ON dv.division_id = sd.division_id
            LEFT JOIN officers ops ON ops.officer_id = sd.sdpo_officer_id
            LEFT JOIN ranks rk1    ON rk1.rank_id = ops.rank_id
            LEFT JOIN officers inv ON inv.officer_id = sd.dsp_inv_officer_id
            LEFT JOIN ranks rk2    ON rk2.rank_id = inv.rank_id
            ORDER BY sd.division_id, sd.sub_division_id`),
      rows(`SELECT m.station_id, m.station_name, m.station_address, m.station_phone,
                   CAST(m.station_area_sq_km AS FLOAT) AS area_sq_km,
                   CAST(m.latitude AS FLOAT) AS latitude, CAST(m.longitude AS FLOAT) AS longitude,
                   m.division_id, m.division_name, m.sub_division_id, m.sub_division_name, m.sdpo_office_address,
                   m.sho_ops_name, m.ic_inv_name, m.ops_officers, m.inv_officers,
                   m.incident_count, m.fir_count, m.open_cases, m.closed_cases,
                   CAST(m.crimes_per_sq_km AS FLOAT) AS crimes_per_sq_km,
                   (SELECT COUNT(*) FROM police_posts pp WHERE pp.station_id = m.station_id AND pp.is_active = 1) AS police_post_count
            FROM v_station_map_markers m ORDER BY m.division_id, m.station_name`),
      rows(`SELECT pp.post_id, pp.station_id, ps.station_name, pp.post_name, pp.address,
                   CAST(pp.latitude AS FLOAT) AS latitude, CAST(pp.longitude AS FLOAT) AS longitude,
                   o.full_name AS incharge_name
            FROM police_posts pp
            JOIN police_stations ps ON ps.station_id = pp.station_id
            LEFT JOIN officers o ON o.officer_id = pp.incharge_officer_id
            WHERE pp.is_active = 1
            ORDER BY ps.station_name, pp.post_name`),
      rows(`SELECT rank_id, rank_name, short_code, rank_level, bps_scale, is_gazetted, cadre, equivalent_title, typical_office
            FROM ranks ORDER BY rank_level DESC, rank_id ASC`)
    ]);
    res.json({ province, district, divisions, circles, stations, policePosts, ranks });
  }));

  // ---- System Advisory Flags ----
  router.get('/flags', canAny(['station.read', 'subdivision.read', 'district.read', 'custody.view_board']), h(async (req, res) => {
    const sc = scopeFilter(req.user, 'station_id', 'sub_division_id', 'district_id');
    res.json(await rows(`SELECT flag_type, severity, station_id, station_name, sub_division_id, sub_division_name,
                                record_table, record_id, case_id, action_designation, message, flagged_at
                         FROM v_system_flags WHERE ${sc.sql}
                         ORDER BY CASE severity WHEN 'Critical' THEN 0 WHEN 'High' THEN 1 ELSE 2 END, flagged_at DESC`, sc.params));
  }));

  // ---- Districts, Sub-Divisions, Ranks, Designations, Permissions ----
  router.get('/districts', h(async (req, res) => {
    res.json(await rows(`
      SELECT d.district_id, d.district_name, d.province, d.headquarters_city,
             d.cpo_officer_id, o.full_name AS cpo_name, rk.rank_name AS cpo_rank,
             (SELECT COUNT(*) FROM sub_divisions sd WHERE sd.district_id = d.district_id) AS sub_division_count,
             (SELECT COUNT(*) FROM police_stations ps JOIN sub_divisions sd ON sd.sub_division_id = ps.sub_division_id WHERE sd.district_id = d.district_id) AS station_count
      FROM districts d
      LEFT JOIN officers o ON o.officer_id = d.cpo_officer_id
      LEFT JOIN ranks rk ON rk.rank_id = o.rank_id
      ORDER BY d.district_id`));
  }));

  router.get('/sub-divisions', h(async (req, res) => {
    res.json(await rows(`
      SELECT sd.sub_division_id, sd.district_id, d.district_name, sd.sub_division_name,
             sd.sdpo_officer_id, o.full_name AS sdpo_name, rk.rank_name AS sdpo_rank,
             (SELECT COUNT(*) FROM police_stations ps WHERE ps.sub_division_id = sd.sub_division_id) AS station_count,
             (SELECT STRING_AGG(ps.station_name, ', ') WITHIN GROUP (ORDER BY ps.station_name)
              FROM police_stations ps WHERE ps.sub_division_id = sd.sub_division_id) AS stations
      FROM sub_divisions sd
      JOIN districts d ON d.district_id = sd.district_id
      LEFT JOIN officers o ON o.officer_id = sd.sdpo_officer_id
      LEFT JOIN ranks rk ON rk.rank_id = o.rank_id
      ORDER BY sd.sub_division_id`));
  }));

  router.get('/ranks', h(async (req, res) => {
    res.json(await rows('SELECT rank_id, rank_name, short_code, rank_level, bps_scale, is_gazetted, equivalent_title, typical_office FROM ranks ORDER BY rank_level'));
  }));

  router.get('/designations', h(async (req, res) => {
    res.json(await rows('SELECT designation_id, designation_name, short_code, scope_level, min_rank_level, description FROM designations ORDER BY designation_id'));
  }));

  router.get('/officer-designations', canAny(['admin.designations', 'station.read', 'subdivision.read', 'district.read']), h(async (req, res) => {
    const sc = scopeFilter(req.user, 'o.station_id', 'sd.sub_division_id', 'sd.district_id');
    res.json(await rows(`
      SELECT od.officer_designation_id, od.officer_id, o.full_name, rk.rank_name, rk.short_code AS rank_code,
             d.designation_id, d.designation_name, d.short_code AS designation_code,
             od.station_id, ps.station_name, od.sub_division_id, sd.sub_division_name,
             od.area_id, ar.area_name, od.from_date, od.to_date, od.is_current, od.note
      FROM officer_designations od
      JOIN officers o ON o.officer_id = od.officer_id
      JOIN ranks rk ON rk.rank_id = o.rank_id
      JOIN designations d ON d.designation_id = od.designation_id
      LEFT JOIN police_stations ps ON ps.station_id = COALESCE(od.station_id, o.station_id)
      LEFT JOIN sub_divisions sd ON sd.sub_division_id = COALESCE(od.sub_division_id, ps.sub_division_id)
      LEFT JOIN areas ar ON ar.area_id = od.area_id
      WHERE ${sc.sql}
      ORDER BY od.is_current DESC, od.from_date DESC, od.officer_designation_id DESC`, sc.params));
  }));

  router.post('/officer-designations', can('admin.designations'), h(async (req, res) => {
    const b = req.body || {};
    const out = await exec('sp_assign_officer_designation', [
      ['officer_id', INT, num(b.officer_id)], ['designation_id', INT, num(b.designation_id)],
      ['station_id', INT, num(b.station_id)], ['sub_division_id', INT, num(b.sub_division_id)],
      ['district_id', INT, num(b.district_id) || 1], ['assigned_by', INT, me(req)],
      ['note', VC(300), b.note], ['keep_existing', BIT, b.keep_existing ? 1 : 0],
      ['area_id', INT, num(b.area_id)]
    ], [['officer_designation_id', INT]]);
    res.json({ ok: true, officer_designation_id: out.officer_designation_id });
  }));

  router.post('/officer-designations/:id/end', can('admin.designations'), h(async (req, res) => {
    const b = req.body || {};
    await exec('sp_end_officer_designation', [
      ['officer_designation_id', INT, num(req.params.id)],
      ['ended_by', INT, me(req)],
      ['to_date', DT, date(b.to_date)]
    ]);
    res.json({ ok: true });
  }));

  // ---- Incidents (front desk, duty officer, Moharrir, SHO, SDPO, SP, DPO/CPO, Auditor) ----
  router.get('/incidents', canAny(['incident.view_own', 'incident.view_today', 'incident.view_station', 'station.read', 'subdivision.read', 'district.read']), h(async (req, res) => {
    const perms = req.perms;
    const sc = scopeFilter(req.user, 'i.station_id', 'sd.sub_division_id', 'sd.district_id');
    const conds = [sc.sql];
    const params = { ...sc.params, _me: me(req) };

    const fullRead = perms.has('station.read') || perms.has('subdivision.read') || perms.has('district.read') || perms.has('incident.view_station');
    if (!fullRead) {
      if (perms.has('incident.view_today') && perms.has('incident.view_own')) {
        conds.push(`(i.reported_by = @_me OR CAST(i.reported_at AS DATE) = CAST(SYSDATETIME() AS DATE))`);
      } else if (perms.has('incident.view_today')) {
        conds.push(`CAST(i.reported_at AS DATE) = CAST(SYSDATETIME() AS DATE)`);
      } else {
        conds.push(`i.reported_by = @_me`);
      }
    }

    res.json(await rows(`
      SELECT TOP 400 i.incident_id, i.occurred_at, i.reported_at, i.incident_status_id, ist.status_name, cc.category_name,
             ps.station_name, i.station_id, sd.sub_division_name, l.address, ar.area_name, pc.full_name AS complainant,
             ce.etag_code, f.fir_id, CONCAT(f.fir_no, '/', f.fir_year) AS fir_label, ci.case_id, i.review_reason,
             i.is_cognizable, i.referred_to_magistrate, i.daily_register_no, i.complaint_summary,
             i.is_urgent, i.urgent_note, i.urgent_marked_at, i.reported_by, rep.full_name AS reported_by_name
      FROM incidents i
      JOIN incident_statuses ist ON ist.incident_status_id = i.incident_status_id
      JOIN crime_categories cc ON cc.category_id = i.category_id
      JOIN police_stations ps ON ps.station_id = i.station_id
      LEFT JOIN sub_divisions sd ON sd.sub_division_id = ps.sub_division_id
      JOIN locations l ON l.location_id = i.location_id
      JOIN areas ar ON ar.area_id = l.area_id
      LEFT JOIN persons pc ON pc.person_id = i.complainant_id
      JOIN officers rep ON rep.officer_id = i.reported_by
      LEFT JOIN v_incident_etags ce ON ce.incident_id = i.incident_id
      LEFT JOIN firs f ON f.incident_id = i.incident_id
      LEFT JOIN case_incidents ci ON ci.incident_id = i.incident_id AND ci.link_type = 'Original'
      WHERE ${conds.join(' AND ')}
      ORDER BY i.is_urgent DESC, i.reported_at DESC, i.incident_id DESC`, params));
  }));

  // Front Desk / Duty Officer: report a new citizen complaint (calls sp_report_incident; legacy location_id falls back to sp_record_complaint)
  router.post('/incidents', can('incident.report'), h(async (req, res) => {
    const b = req.body || {};
    if (b.area_id || !b.location_id) {
      const out = await exec('sp_report_incident', [
        ['category_id', INT, num(b.category_id)],
        ['area_id', INT, num(b.area_id)],
        ['address', VC(255), b.address],
        ['occurred_at', DT2, stamp(b.occurred_at) || new Date()],
        ['reported_by', INT, me(req)],
        ['complainant_name', VC(100), b.complainant_name],
        ['national_id', VC(20), b.national_id]
      ], [['incident_id', INT]]);
      const etagRows = await execRows('sp_issue_complaint_etag', [
        ['incident_id', INT, out.incident_id],
        ['issued_by', INT, me(req)]
      ]);
      const etag = etagRows[0] || {};
      return res.json({
        ok: true,
        incident_id: out.incident_id,
        etag_code: etag.etag_code || null,
        etag_pin: etag.pin || null,
        etag_issued_at: etag.issued_at || null
      });
    }
    const ids = Array.isArray(b.section_ids) ? b.section_ids.join(',') : b.section_ids;
    const out = await exec('sp_record_complaint', [
      ['category_id', INT, num(b.category_id)], ['location_id', INT, num(b.location_id)],
      ['station_id', INT, num(b.station_id) || req.user.station_id], ['reported_by', INT, me(req)],
      ['complainant_id', INT, num(b.complainant_id)], ['occurred_at', DT2, stamp(b.occurred_at) || new Date()],
      ['complaint_summary', VC(1000), b.complaint_summary], ['section_ids', VC(200), ids]
    ], [['incident_id', INT], ['is_cognizable', BIT]]);
    const etagRows = await execRows('sp_issue_complaint_etag', [
      ['incident_id', INT, out.incident_id],
      ['issued_by', INT, me(req)]
    ]);
    const etag = etagRows[0] || {};
    res.json({
      ok: true,
      incident_id: out.incident_id,
      is_cognizable: out.is_cognizable,
      etag_code: etag.etag_code || null,
      etag_pin: etag.pin || null,
      etag_issued_at: etag.issued_at || null
    });
  }));

  // Duty Officer: mark incident urgent & notify SHO
  router.post('/incidents/:id/urgent', can('incident.forward_urgent'), h(async (req, res) => {
    const b = req.body || {};
    await exec('sp_forward_urgent_incident', [
      ['incident_id', INT, num(req.params.id)], ['officer_id', INT, me(req)], ['note', VC(300), b.note]
    ]);
    res.json({ ok: true });
  }));

  // SHO: review incident (open case + FIR, duplicate, s.155 non-cognizable, invalid)
  router.post('/incidents/:id/review', can('incident.review'), h(async (req, res) => {
    const b = req.body || {};
    const rawSec = b.section_ids !== undefined && b.section_ids !== null && b.section_ids !== '' ? b.section_ids : b.section_id;
    const ids = Array.isArray(rawSec) ? rawSec.join(',') : (rawSec !== undefined && rawSec !== null && rawSec !== '' ? String(rawSec) : null);
    if (b.outcome === 'Case Opened' && !ids) {
      const pre = await one('SELECT TOP 1 1 AS ok FROM incident_sections WHERE incident_id = @id', { id: num(req.params.id) });
      if (!pre) return res.status(400).json({ error: 'Select at least one cognizable PPC/CrPC legal section before registering an FIR.', code: 50601 });
    }
    const out = await exec('sp_review_incident', [
      ['incident_id', INT, num(req.params.id)], ['outcome', VC(30), b.outcome], ['reviewed_by', INT, me(req)],
      ['reason', VC(500), b.reason], ['duplicate_of_incident_id', INT, num(b.duplicate_of)],
      ['station_id', INT, num(b.station_id)], ['section_ids', VC(200), ids],
      ['fir_narrative', VC(1000), b.narrative], ['delay_reason', VC(500), b.delay_reason]
    ], [['case_id', INT]]);
    res.json({ ok: true, case_id: out.case_id });
  }));

  // ---- Station Clerk / Moharrir: FIR register, Daily Register, Property Register ----
  router.get('/fir', can('fir.view'), h(async (req, res) => {
    const sc = scopeFilter(req.user, 'f.station_id', 'sd.sub_division_id', 'sd.district_id');
    res.json(await rows(`
      SELECT TOP 400 v.fir_id, v.fir_label, v.station_name, sd.sub_division_name, v.category_name, v.sections,
             v.registered_at, v.registered_by_name, v.incident_id, v.case_id, v.case_status, v.delay_reason,
             f.register_book_no, f.register_recorded_at, clk.full_name AS register_recorded_by_name
      FROM v_fir_register v
      JOIN firs f ON f.fir_id = v.fir_id
      JOIN police_stations ps ON ps.station_id = f.station_id
      LEFT JOIN sub_divisions sd ON sd.sub_division_id = ps.sub_division_id
      LEFT JOIN officers clk ON clk.officer_id = f.register_recorded_by
      WHERE ${sc.sql}
      ORDER BY v.registered_at DESC, v.fir_id DESC`, sc.params));
  }));

  router.post('/fir/:id/register-entry', can('fir.record_register'), h(async (req, res) => {
    const b = req.body || {};
    await exec('sp_record_fir_in_register', [
      ['fir_id', INT, num(req.params.id)], ['officer_id', INT, me(req)], ['register_book_no', VC(30), b.register_book_no]
    ]);
    res.json({ ok: true });
  }));

  router.get('/register', canAny(['register.daily', 'fir.view', 'station.read', 'subdivision.read', 'district.read']), h(async (req, res) => {
    const sc = scopeFilter(req.user, 'station_id', 'sub_division_id', 'district_id');
    res.json(await rows(`SELECT entry_no, entry_year, daily_register_no, incident_id, station_name, category_name,
                                reported_at, entered_at, referred_to_magistrate, referred_court_name, reason
                         FROM v_daily_register WHERE ${sc.sql}
                         ORDER BY entry_year DESC, entry_no DESC`, sc.params));
  }));

  router.post('/register', can('register.daily'), h(async (req, res) => {
    const b = req.body || {};
    const out = await exec('sp_record_daily_register_entry', [
      ['category_id', INT, num(b.category_id)], ['area_id', INT, num(b.area_id)], ['address', VC(255), b.address],
      ['occurred_at', DT2, stamp(b.occurred_at) || new Date()], ['officer_id', INT, me(req)], ['reason', VC(500), b.reason]
    ], [['incident_id', INT]]);
    res.json({ ok: true, incident_id: out.incident_id });
  }));

  router.get('/property', canAny(['property.record', 'station.read', 'subdivision.read', 'district.read']), h(async (req, res) => {
    const sc = scopeFilter(req.user, 'pr.station_id', 'sd.sub_division_id', 'sd.district_id');
    res.json(await rows(`SELECT pr.property_id, pr.station_id, ps.station_name, pr.case_id, pr.item_description,
                                pr.quantity, pr.property_type, pr.malkhana_no, pr.status, pr.recorded_at, o.full_name AS recorded_by_name
                         FROM case_property_records pr
                         JOIN police_stations ps ON ps.station_id = pr.station_id
                         LEFT JOIN sub_divisions sd ON sd.sub_division_id = ps.sub_division_id
                         JOIN officers o ON o.officer_id = pr.recorded_by
                         WHERE ${sc.sql} ORDER BY pr.recorded_at DESC`, sc.params));
  }));

  router.post('/property', can('property.record'), h(async (req, res) => {
    const b = req.body || {};
    const out = await exec('sp_record_property', [
      ['station_id', INT, num(b.station_id) || req.user.station_id], ['case_id', INT, num(b.case_id)],
      ['item_description', VC(400), b.item_description], ['quantity', INT, num(b.quantity) || 1],
      ['property_type', VC(30), b.property_type || 'Case Property'], ['malkhana_no', VC(40), b.malkhana_no],
      ['recorded_by', INT, me(req)]
    ], [['property_id', INT]]);
    res.json({ ok: true, property_id: out.property_id });
  }));

  // ---- Duty Officer shift handover notes ----
  router.get('/handovers', canAny(['shift.handover', 'station.read', 'subdivision.read', 'district.read']), h(async (req, res) => {
    const sc = scopeFilter(req.user, 'h.station_id', 'sd.sub_division_id', 'sd.district_id');
    res.json(await rows(`SELECT h.handover_id, h.station_id, ps.station_name, h.shift_name, CAST(h.created_at AS DATE) AS handover_date,
                                h.note, h.created_at, o.full_name AS officer_name
                         FROM duty_handover_notes h
                         JOIN police_stations ps ON ps.station_id = h.station_id
                         LEFT JOIN sub_divisions sd ON sd.sub_division_id = ps.sub_division_id
                         JOIN officers o ON o.officer_id = h.officer_id
                         WHERE ${sc.sql} ORDER BY h.created_at DESC`, sc.params));
  }));

  router.post('/handovers', can('shift.handover'), h(async (req, res) => {
    const b = req.body || {};
    const out = await exec('sp_record_duty_handover', [
      ['station_id', INT, num(b.station_id) || req.user.station_id],
      ['shift_name', VC(20), b.shift_name || 'Morning'],
      ['officer_id', INT, me(req)],
      ['note', VC(1000), b.note]
    ], [['handover_id', INT]]);
    res.json({ ok: true, handover_id: out.handover_id });
  }));

  // ---- Beat Officer patrol field reports ----
  router.get('/beat-reports', canAny(['beat.report', 'station.read', 'subdivision.read', 'district.read']), h(async (req, res) => {
    const perms = req.perms;
    const sc = scopeFilter(req.user, 'br.station_id', 'sd.sub_division_id', 'sd.district_id');
    const beatOnly = perms.has('beat.report') && !perms.has('station.read') && !perms.has('subdivision.read') && !perms.has('district.read');
    const extra = beatOnly ? ` AND ${BEAT_AREA_SQL('br.area_id')}` : '';
    res.json(await rows(`SELECT br.report_id, br.area_id, ar.area_name, ps.station_name, br.report_date,
                                br.patrol_summary, br.risk_level, br.created_at, o.full_name AS officer_name
                         FROM beat_reports br
                         JOIN areas ar ON ar.area_id = br.area_id
                         JOIN police_stations ps ON ps.station_id = br.station_id
                         LEFT JOIN sub_divisions sd ON sd.sub_division_id = ps.sub_division_id
                         JOIN officers o ON o.officer_id = br.officer_id
                         WHERE ${sc.sql}${extra}
                         ORDER BY br.report_date DESC, br.report_id DESC`, { ...sc.params, _beat_oid: me(req) }));
  }));

  router.post('/beat-reports', can('beat.report'), h(async (req, res) => {
    const b = req.body || {};
    const liveBeat = await getLiveBeatArea(me(req));
    const out = await exec('sp_record_beat_report', [
      ['area_id', INT, num(b.area_id) || (liveBeat ? liveBeat.area_id : null)],
      ['officer_id', INT, me(req)],
      ['patrol_summary', VC(1000), b.patrol_summary],
      ['risk_level', VC(15), b.risk_level || 'Low']
    ], [['report_id', INT]]);
    res.json({ ok: true, report_id: out.report_id });
  }));

  // ---- Cases (IO sees assigned cases; Operations command SDPO/SP_OPS/DIG_OPS sees v_case_summary ONLY; Inv/SHO/CPO/IGP/Audit see full scope) ----
  router.get('/cases', canAny(['case.update_diary', 'station.read', 'subdivision.read', 'district.read']), h(async (req, res) => {
    const perms = req.perms;
    if (await isOpsSummaryOnly(req)) {
      const sc = scopeFilter(req.user, 'cs.station_id', 'cs.sub_division_id', 'cs.district_id');
      const list = await rows(`
        SELECT TOP 400 cs.case_id, cs.station_id, cs.station_name, cs.sub_division_id, cs.sub_division_name,
               cs.district_id, cs.status_id, cs.status_name, cs.category_id, cs.category_name, cs.opened_at
        FROM v_case_summary cs
        WHERE ${sc.sql}
        ORDER BY cs.case_id DESC`, sc.params);
      return res.json(list.map(r => ({ ...r, summary_only: true })));
    }
    const sc = scopeFilter(req.user, 'co.station_id', 'co.sub_division_id', 'co.district_id');
    const fullRead = hasFullCaseRead(perms, false);
    const forceMine = req.query.mine === '1' || !fullRead;
    const mine = forceMine
      ? ` AND EXISTS (SELECT 1 FROM case_assignments a WHERE a.case_id = co.case_id AND a.officer_id = @my_off AND (a.end_date IS NULL OR a.end_date >= CAST(SYSDATETIME() AS DATE)))`
      : '';
    res.json(await rows(`
      SELECT TOP 400 co.case_id, co.status_id, co.status_name, co.priority, co.opened_at, co.closed_at, co.closure_outcome,
             co.incident_id, co.category_name, co.is_serious, co.station_name, co.station_id, co.sub_division_name, co.address,
             co.fir_id, co.fir_label, co.sections, co.is_cognizable, co.is_bailable,
             co.sho_officer_id, co.sho_name, co.primary_officer_id, co.primary_officer, co.primary_officer_rank,
             co.latest_bail_decision
      FROM v_case_overview co
      WHERE ${sc.sql}${mine}
      ORDER BY co.case_id DESC`, { ...sc.params, my_off: me(req) }));
  }));

  // Summary-only case endpoint (backed by dbo.v_case_summary; used by SDPO, SP_OPS, DIG_OPS)
  router.get('/cases/:id/summary', canAny(['case.update_diary', 'station.read', 'subdivision.read', 'district.read']), h(async (req, res) => {
    const perms = req.perms;
    const sc = scopeFilter(req.user, 'cs.station_id', 'cs.sub_division_id', 'cs.district_id');
    const opsOnly = await isOpsSummaryOnly(req);
    const fullGeo = opsOnly || hasFullCaseRead(perms, false);
    const mineClause = fullGeo
      ? ''
      : ` AND EXISTS (SELECT 1 FROM case_assignments a WHERE a.case_id = cs.case_id AND a.officer_id = @my_off AND (a.end_date IS NULL OR a.end_date >= CAST(SYSDATETIME() AS DATE)))`;
    const c = await one(`
      SELECT cs.case_id, cs.station_id, cs.station_name, cs.sub_division_id, cs.sub_division_name,
             cs.district_id, cs.status_id, cs.status_name, cs.category_id, cs.category_name, cs.opened_at
      FROM v_case_summary cs
      WHERE cs.case_id = @id AND ${sc.sql}${mineClause}`,
      { id: num(req.params.id), my_off: me(req), ...sc.params });
    if (!c) return res.status(404).json({ error: 'Case not found within your authority scope.' });
    res.json({ summary_only: true, case: c });
  }));

  router.get('/cases/:id', canAny(['case.update_diary', 'station.read', 'subdivision.read', 'district.read']), h(async (req, res) => {
    const perms = req.perms;
    if (await isOpsSummaryOnly(req)) {
      const sc = scopeFilter(req.user, 'cs.station_id', 'cs.sub_division_id', 'cs.district_id');
      const c = await one(`
        SELECT cs.case_id, cs.station_id, cs.station_name, cs.sub_division_id, cs.sub_division_name,
               cs.district_id, cs.status_id, cs.status_name, cs.category_id, cs.category_name, cs.opened_at
        FROM v_case_summary cs
        WHERE cs.case_id = @id AND ${sc.sql}`,
        { id: num(req.params.id), ...sc.params });
      if (!c) return res.status(404).json({ error: 'Case not found within your authority scope.' });
      return res.json({ summary_only: true, case: c });
    }
    const sc = scopeFilter(req.user, 'co.station_id', 'co.sub_division_id', 'co.district_id');
    const fullRead = hasFullCaseRead(perms, false);
    const mineClause = fullRead ? '' : ` AND EXISTS (SELECT 1 FROM case_assignments a WHERE a.case_id = co.case_id AND a.officer_id = @my_off AND (a.end_date IS NULL OR a.end_date >= CAST(SYSDATETIME() AS DATE)))`;
    const p = { id: num(req.params.id), my_off: me(req), ...sc.params };
    const c = await one(`
      SELECT co.*, cs.court_case_no, cs.judicial_court_id, cs.judgment_date, cs.judgment_summary, jct.court_name AS judicial_court_name
      FROM v_case_overview co
      JOIN cases cs ON cs.case_id = co.case_id
      LEFT JOIN courts jct ON jct.court_id = cs.judicial_court_id
      WHERE co.case_id = @id AND ${sc.sql}${mineClause}`, p);
    if (!c) return res.status(404).json({ error: 'Case not found within your authority scope.' });
    const cp = { id: c.case_id };
    const [sections, participants, summons, custody, remands, reports, prosecutionReviews, prosecutionReassignments, judicialDispositions, challanSla, hearings, evidence, updates, assignments, bail, statements, links, teams, attachments] = await Promise.all([
      rows(`SELECT ls.section_id, ls.law, ls.section_no, ls.offence_title, ls.is_cognizable, ls.is_bailable, ls.is_compoundable, ls.schedule_note
            FROM fir_sections fs JOIN legal_sections ls ON ls.section_id = fs.section_id WHERE fs.fir_id = @fid`, { fid: c.fir_id }),
      rows(`SELECT cp.participant_id, cp.person_id, p.full_name, cp.role_in_case,
                   sd.alias, sd.suspect_status, sd.custody_state, sd.bail_state,
                   sd.judicial_outcome, sd.judicial_order_no, sd.judicial_decided_on,
                   ISNULL(sc.times_called, 0) AS times_called, ISNULL(sc.times_appeared, 0) AS times_appeared,
                   ISNULL(sc.times_not_appeared, 0) AS times_not_appeared, ISNULL(sc.waiting, 0) AS waiting, sc.last_summons_on
            FROM case_participants cp JOIN persons p ON p.person_id = cp.person_id
            LEFT JOIN suspect_details sd ON sd.participant_id = cp.participant_id
            LEFT JOIN v_summons_count sc ON sc.participant_id = cp.participant_id
            WHERE cp.case_id = @id ORDER BY cp.participant_id`, cp),
      rows(`SELECT s.summons_id, s.participant_id, p.full_name, cp.role_in_case, s.issued_on, s.appear_by, s.reason,
                   s.status, s.appeared_on, s.note, o.full_name AS issued_by_name
            FROM summons s JOIN case_participants cp ON cp.participant_id = s.participant_id
            JOIN persons p ON p.person_id = cp.person_id JOIN officers o ON o.officer_id = s.issued_by
            WHERE cp.case_id = @id ORDER BY s.summons_id DESC`, cp),
      rows(`SELECT v.custody_id, v.participant_id, p.full_name, v.station_name, v.arrested_at, v.must_release_by, v.remand_days,
                   v.current_deadline, v.status, v.ended_at, v.hours_held, v.hours_left, v.deadline_state,
                   v.had_24h_breach, v.breach_hours, v.breach_flagged_at,
                   cr.grounds, cr.end_note, cr.produced_before_magistrate_at, ct.court_name AS production_court,
                   cr.lockup_register_no, cr.delay_exception_reason, cr.judicial_prison_name, cr.jail_warrant_no, cr.release_type
            FROM v_custody_status v JOIN persons p ON p.person_id = v.person_id
            JOIN custody_records cr ON cr.custody_id = v.custody_id
            LEFT JOIN courts ct ON ct.court_id = cr.production_court_id
            WHERE v.case_id = @id ORDER BY v.custody_id DESC`, cp),
      rows(`SELECT r.remand_id, r.custody_id, r.remand_from, r.days_granted, r.remand_until, r.magistrate,
                   r.court_order_no, r.order_date, r.remand_type, r.order_note, r.court_id, ct.court_name,
                   r.was_overdue_before_order, r.overdue_hours_at_order
            FROM custody_remands r JOIN custody_records c ON c.custody_id = r.custody_id
            JOIN case_participants cp ON cp.participant_id = c.participant_id
            LEFT JOIN courts ct ON ct.court_id = r.court_id
            WHERE cp.case_id = @id ORDER BY r.remand_id`, cp),
      rows(`SELECT fr.report_id, fr.report_type, fr.report_stage, fr.prepared_at, po.full_name AS prepared_by_name,
                   fr.forwarded_at, fo.full_name AS forwarded_by_name,
                   fr.checked_at, co2.full_name AS checked_by_name,
                   fr.approved_at, ao.full_name AS approved_by_name,
                   fr.prosecutor_id, pr.officer_id AS prosecutor_officer_id, pr.full_name AS prosecutor_name, pr.prosecutor_rank,
                   fr.submitted_to_prosecution_at, fr.prosecution_status, fr.prosecution_reviewed_at,
                   fr.court_id, fct.court_name AS filing_court_name, fr.court_submitted_at, fr.court_filing_no, fr.judicial_order_no,
                   fr.magistrate_decision, fr.decided_on, fr.decision_note, fr.is_current, fr.summary, v.report_state
            FROM final_reports fr JOIN v_final_reports v ON v.report_id = fr.report_id
            JOIN officers po ON po.officer_id = fr.prepared_by
            LEFT JOIN officers fo ON fo.officer_id = fr.forwarded_by
            LEFT JOIN officers co2 ON co2.officer_id = fr.checked_by
            LEFT JOIN officers ao ON ao.officer_id = fr.approved_by
            LEFT JOIN prosecutors pr ON pr.prosecutor_id = fr.prosecutor_id
            LEFT JOIN courts fct ON fct.court_id = fr.court_id
            WHERE fr.case_id = @id ORDER BY fr.report_id DESC`, cp),
      rows(`SELECT review_id, report_id, case_id, cycle_no, prosecutor_id, prosecutor_officer_id, prosecutor_division_id,
                   prosecutor_name, prosecutor_rank,
                   submitted_by_name, submitted_at, scrutiny_due_at, hours_to_scrutiny_due, is_scrutiny_overdue,
                   status, reviewed_at, deficiencies_note, correction_note, review_remarks,
                   interim_delay_assessment, interim_delay_reasons, court_trial_request, reassignment_count,
                   court_id, court_name, court_filing_no, filed_in_court_at
            FROM v_prosecution_queue WHERE case_id = @id ORDER BY cycle_no DESC, review_id DESC`, cp),
      rows(`SELECT ra.reassignment_id, ra.review_id, ra.report_id,
                   fp.full_name AS from_prosecutor_name, tp.full_name AS to_prosecutor_name,
                   o.full_name AS reassigned_by_name, ra.reason, ra.reassigned_at
            FROM prosecution_reassignments ra
            JOIN final_reports fr ON fr.report_id = ra.report_id
            JOIN prosecutors fp   ON fp.prosecutor_id = ra.from_prosecutor_id
            JOIN prosecutors tp   ON tp.prosecutor_id = ra.to_prosecutor_id
            JOIN officers o       ON o.officer_id = ra.reassigned_by
            WHERE fr.case_id = @id ORDER BY ra.reassigned_at DESC, ra.reassignment_id DESC`, cp),
      rows(`SELECT jd.disposition_id, jd.case_id, jd.participant_id, p.full_name AS suspect_name,
                   jd.disposition_scope, jd.disposition_status, jd.court_id, ct.court_name,
                   jd.court_case_no, jd.order_date, jd.judgment_summary,
                   o.full_name AS recorded_by_name, jd.recorded_at
            FROM judicial_dispositions jd
            LEFT JOIN case_participants cp ON cp.participant_id = jd.participant_id
            LEFT JOIN persons p            ON p.person_id = cp.person_id
            JOIN courts ct                 ON ct.court_id = jd.court_id
            JOIN officers o                ON o.officer_id = jd.recorded_by
            WHERE jd.case_id = @id ORDER BY jd.recorded_at DESC, jd.disposition_id DESC`, cp),
      one(`SELECT fir_registered_at, challan_due_at, first_filed_report_id, first_filed_stage,
                  first_court_submitted_at, first_filed_days_since_fir, interim_filed_on_time,
                  statutory_deadline_met, is_statutorily_overdue, days_since_fir, elapsed_days_since_fir,
                  sla_band, sla_code
           FROM v_challan_sla_scorecard WHERE case_id = @id`, cp),
      rows(`SELECT h.hearing_id, h.hearing_date, h.purpose, h.status, h.outcome_note, ct.court_name, h.previous_hearing_id
            FROM court_hearings h JOIN courts ct ON ct.court_id = h.court_id
            WHERE h.case_id = @id ORDER BY h.hearing_date DESC, h.hearing_id DESC`, cp),
      rows(`SELECT e.evidence_id, e.description, e.disposition_status, e.collected_at, o.full_name AS holder, e.current_holder_id
            FROM evidence e JOIN officers o ON o.officer_id = e.current_holder_id WHERE e.case_id = @id ORDER BY e.evidence_id`, cp),
      rows(`SELECT u.update_id, u.updated_at, u.update_note, o.full_name AS officer_name
            FROM investigation_updates u JOIN officers o ON o.officer_id = u.officer_id
            WHERE u.case_id = @id ORDER BY u.updated_at DESC, u.update_id DESC`, cp),
      rows(`SELECT a.assignment_type, a.start_date, a.end_date, o.full_name, r.rank_name, r.short_code AS rank_code, o.branch
            FROM case_assignments a JOIN officers o ON o.officer_id = a.officer_id JOIN ranks r ON r.rank_id = o.rank_id
            WHERE a.case_id = @id ORDER BY a.assignment_id DESC`, cp),
      rows(`SELECT bail_id, case_id, participant_id, accused_name, bail_type, court_id, court_name, court_type,
                   application_date, decision, decided_on, conditions_note, court_order_no, surety_amount, judge_name,
                   bail_bond_verified_at, recorded_by_name, recorded_at
            FROM v_bail_register WHERE case_id = @id ORDER BY bail_id DESC`, cp),
      rows(`SELECT statement_id, case_id, participant_id, participant_name, role_in_case, section_ref,
                   statement_type, recorded_by_authority, court_id, court_name, magistrate_name, magistrate_order_ref,
                   recorded_by_name, recorded_by_rank, recorded_at, summary, statement_text
            FROM v_statements_s161 WHERE case_id = @id ORDER BY recorded_at DESC, statement_id DESC`, cp),
      rows(`SELECT cl.link_id, cl.case_id_1, cl.case_id_2,
                   CASE WHEN cl.case_id_1 = @id THEN cl.case_id_2 ELSE cl.case_id_1 END AS related_case_id,
                   cl.link_type, cl.coordination_note, cl.status, cl.linked_at,
                   lo.full_name AS linked_by_name, ao.full_name AS approved_by_name
            FROM case_links cl
            JOIN officers lo ON lo.officer_id = cl.linked_by
            LEFT JOIN officers ao ON ao.officer_id = cl.approved_by
            WHERE cl.case_id_1 = @id OR cl.case_id_2 = @id
            ORDER BY cl.link_id DESC`, cp),
      rows(`SELECT team_member_id, case_id, team_type, team_role, is_current, formed_at, ended_at, note,
                   officer_id, officer_name, rank_name, rank_code, sho_approver_name, sp_approver_name
            FROM v_case_teams WHERE case_id = @id ORDER BY team_member_id`, cp),
      rows(`SELECT attachment_id, case_id, evidence_id, statement_id, target_kind, media_type,
                   original_filename, mime_type, file_size_bytes, duration_seconds, sha256_hash,
                   caption, uploaded_by, uploaded_by_name, uploaded_by_rank, uploaded_at,
                   evidence_description, statement_person_name
            FROM v_media_attachments WHERE case_id = @id ORDER BY uploaded_at DESC, attachment_id DESC`, cp)
    ]);
    res.json({
      case: c, sections, participants, summons, custody, remands, reports, prosecutionReviews,
      prosecutionReassignments, judicialDispositions, challanSla, hearings,
      evidence, updates, assignments, bail, statements, links, teams, attachments
    });
  }));

  // ---- IO Case Diary & Suspect Identification ----
  router.post('/cases/:id/diary', can('case.update_diary'), h(async (req, res) => {
    const b = req.body || {};
    const out = await exec('sp_add_case_diary_update', [
      ['case_id', INT, num(req.params.id)], ['officer_id', INT, me(req)], ['update_note', VC(1000), b.update_note || b.note]
    ], [['update_id', INT]]);
    res.json({ ok: true, update_id: out.update_id });
  }));

  router.post('/cases/:id/suspects', can('suspect.identify'), h(async (req, res) => {
    const b = req.body || {};
    const out = await exec('sp_identify_suspect', [
      ['case_id', INT, num(req.params.id)], ['officer_id', INT, me(req)],
      ['full_name', VC(100), b.full_name], ['national_id', VC(20), b.national_id], ['alias', VC(100), b.alias]
    ], [['participant_id', INT]]);
    res.json({ ok: true, participant_id: out.participant_id });
  }));

  // ---- Bail, Statements, Case Links, Case Teams ----
  router.get('/bail', canAny(['bail.record', 'station.read', 'subdivision.read', 'district.read']), h(async (req, res) => {
    if (await isOpsSummaryOnly(req)) return res.status(403).json({ error: 'Operations command has summary-only case visibility.' });
    const sc = scopeFilter(req.user, 'co.station_id', 'co.sub_division_id', 'co.district_id');
    const extra = hasFullCaseRead(req.perms) ? '' : ` AND ${ASSIGNED_SQL}`;
    res.json(await rows(`
      SELECT b.* FROM v_bail_register b
      JOIN v_case_overview co ON co.case_id = b.case_id
      WHERE ${sc.sql}${extra} ORDER BY b.bail_id DESC`, { ...sc.params, my_off: me(req) }));
  }));

  router.get('/cases/:id/bail', canAny(['bail.record', 'case.update_diary', 'station.read', 'subdivision.read', 'district.read']), h(async (req, res) => {
    if (await isOpsSummaryOnly(req)) return res.status(403).json({ error: 'Operations command has summary-only case visibility; use GET /api/cases/:id/summary.' });
    const cid = num(req.params.id);
    if (!(await canReadCase(req, cid))) return res.status(404).json({ error: 'Case not found within your authority scope.' });
    res.json(await rows('SELECT * FROM v_bail_register WHERE case_id = @id ORDER BY bail_id DESC', { id: cid }));
  }));

  router.post('/cases/:id/bail', canAny(['bail.record', 'finalreport.review']), h(async (req, res) => {
    const b = req.body || {};
    const out = await exec('sp_record_bail_application', [
      ['case_id', INT, num(req.params.id)], ['participant_id', INT, num(b.participant_id)],
      ['bail_type', VC(20), b.bail_type], ['court_id', INT, num(b.court_id)],
      ['application_date', DT, date(b.application_date)], ['recorded_by', INT, me(req)],
      ['conditions_note', VC(500), b.conditions_note]
    ], [['bail_id', INT]]);
    res.json({ ok: true, bail_id: out.bail_id });
  }));

  router.post('/bail/:id/decision', canAny(['bail.record', 'finalreport.review']), h(async (req, res) => {
    const b = req.body || {};
    await exec('sp_record_bail_decision', [
      ['bail_id', INT, num(req.params.id)], ['decision', VC(20), b.decision],
      ['recorded_by', INT, me(req)], ['decided_on', DT, date(b.decided_on)],
      ['conditions_note', VC(500), b.conditions_note],
      ['court_order_no', VC(60), b.court_order_no],
      ['surety_amount', DEC, num(b.surety_amount)],
      ['judge_name', VC(120), b.judge_name]
    ]);
    res.json({ ok: true });
  }));

  router.get('/cases/:id/statements', canAny(['statement.record', 'case.update_diary', 'station.read', 'subdivision.read', 'district.read']), h(async (req, res) => {
    if (await isOpsSummaryOnly(req)) return res.status(403).json({ error: 'Operations command has summary-only case visibility; use GET /api/cases/:id/summary.' });
    const cid = num(req.params.id);
    if (!(await canReadCase(req, cid))) return res.status(404).json({ error: 'Case not found within your authority scope.' });
    res.json(await rows('SELECT * FROM v_statements_s161 WHERE case_id = @id ORDER BY recorded_at DESC', { id: cid }));
  }));

  router.post('/cases/:id/statements', can('statement.record'), h(async (req, res) => {
    const b = req.body || {};
    const own = await one('SELECT 1 AS ok FROM case_participants WHERE participant_id = @p AND case_id = @c', { p: num(b.participant_id), c: num(req.params.id) });
    if (!own) return res.status(400).json({ error: 'That person is not a participant of this case.' });
    const out = await exec('sp_record_statement', [
      ['participant_id', INT, num(b.participant_id)],
      ['officer_id', INT, me(req)],
      ['statement_text', NVC(sql.MAX), b.statement_text],
      ['statement_type', VC(25), b.statement_type || 'Witness-161'],
      ['court_id', INT, num(b.court_id)],
      ['magistrate_name', VC(100), b.magistrate_name],
      ['magistrate_order_ref', VC(80), b.magistrate_order_ref]
    ], [['statement_id', INT]]);
    res.json({ ok: true, statement_id: out.statement_id });
  }));

  router.get('/case-links', canAny(['case.link', 'station.read', 'subdivision.read', 'district.read']), h(async (req, res) => {
    if (await isOpsSummaryOnly(req)) return res.status(403).json({ error: 'Operations command has summary-only case visibility.' });
    const sc = scopeFilter(req.user, 'co.station_id', 'co.sub_division_id', 'co.district_id');
    const extra = hasFullCaseRead(req.perms) ? '' : ` AND ${ASSIGNED_SQL}`;
    res.json(await rows(`
      SELECT DISTINCT cl.link_id, cl.case_id_1, cl.case_id_2, cl.link_type, cl.coordination_note,
             cl.status, cl.linked_at, lo.full_name AS linked_by_name, ao.full_name AS approved_by_name
      FROM case_links cl
      JOIN v_case_overview co ON co.case_id IN (cl.case_id_1, cl.case_id_2)
      JOIN officers lo ON lo.officer_id = cl.linked_by
      LEFT JOIN officers ao ON ao.officer_id = cl.approved_by
      WHERE ${sc.sql}${extra}
      ORDER BY cl.link_id DESC`, { ...sc.params, my_off: me(req) }));
  }));

  router.get('/cases/:id/links', canAny(['case.link', 'station.read', 'subdivision.read', 'district.read']), h(async (req, res) => {
    if (await isOpsSummaryOnly(req)) return res.status(403).json({ error: 'Operations command has summary-only case visibility; use GET /api/cases/:id/summary.' });
    const cid = num(req.params.id);
    if (!(await canReadCase(req, cid))) return res.status(404).json({ error: 'Case not found within your authority scope.' });
    res.json(await rows(`
      SELECT cl.link_id, cl.case_id_1, cl.case_id_2, cl.link_type, cl.coordination_note, cl.status, cl.linked_at,
             lo.full_name AS linked_by_name, ao.full_name AS approved_by_name
      FROM case_links cl
      JOIN officers lo ON lo.officer_id = cl.linked_by
      LEFT JOIN officers ao ON ao.officer_id = cl.approved_by
      WHERE cl.case_id_1 = @id OR cl.case_id_2 = @id
      ORDER BY cl.link_id DESC`, { id: cid }));
  }));

  router.post('/cases/:id/links', canAny(['case.link', 'case.status']), h(async (req, res) => {
    const b = req.body || {};
    const st = b.status || 'Active';
    const out = await exec('sp_link_cases_coordination', [
      ['case_id_1', INT, num(req.params.id)], ['case_id_2', INT, num(b.related_case_id || b.case_id_2)],
      ['link_type', VC(40), b.link_type], ['coordination_note', VC(500), b.coordination_note],
      ['linked_by', INT, me(req)],
      ['approved_by', INT, st === 'Active' ? null : (num(b.approved_by) || me(req))],
      ['status', VC(20), st]
    ], [['link_id', INT]]);
    res.json({ ok: true, link_id: out.link_id });
  }));

  router.get('/case-teams', canAny(['team.create', 'station.read', 'subdivision.read', 'district.read']), h(async (req, res) => {
    if (await isOpsSummaryOnly(req)) return res.status(403).json({ error: 'Operations command has summary-only case visibility.' });
    const sc = scopeFilter(req.user, 'station_id', 'sub_division_id', 'district_id');
    res.json(await rows(`SELECT * FROM v_case_teams WHERE ${sc.sql} ORDER BY team_member_id DESC`, sc.params));
  }));

  router.get('/cases/:id/teams', canAny(['team.create', 'case.update_diary', 'station.read', 'subdivision.read', 'district.read']), h(async (req, res) => {
    if (await isOpsSummaryOnly(req)) return res.status(403).json({ error: 'Operations command has summary-only case visibility; use GET /api/cases/:id/summary.' });
    const cid = num(req.params.id);
    if (!(await canReadCase(req, cid))) return res.status(404).json({ error: 'Case not found within your authority scope.' });
    res.json(await rows('SELECT * FROM v_case_teams WHERE case_id = @id ORDER BY team_member_id', { id: cid }));
  }));

  router.post('/cases/:id/teams', can('team.create'), h(async (req, res) => {
    const b = req.body || {};
    const out = await exec('sp_create_case_team_member', [
      ['case_id', INT, num(req.params.id)], ['officer_id', INT, num(b.officer_id)],
      ['team_role', VC(40), b.team_role], ['team_type', VC(20), b.team_type || 'Specialized Team'],
      ['sho_approved_by', INT, num(b.sho_approved_by)], ['sp_approved_by', INT, num(b.sp_approved_by) || me(req)],
      ['note', VC(300), b.note]
    ], [['team_member_id', INT]]);
    res.json({ ok: true, team_member_id: out.team_member_id });
  }));

  // ---- Summons, Custody, Court, Evidence, Officers, Audit ----
  router.get('/summons', canAny(['summons.issue', 'summons.approve', 'station.read', 'subdivision.read', 'district.read']), h(async (req, res) => {
    if (await isOpsSummaryOnly(req)) return res.status(403).json({ error: 'Operations command has summary-only case visibility.' });
    const perms = req.perms;
    const sc = scopeFilter(req.user, 'co.station_id', 'co.sub_division_id', 'co.district_id');
    const fullRead = perms.has('station.read') || perms.has('subdivision.read') || perms.has('district.read');
    const extra = fullRead ? '' : ` AND EXISTS (SELECT 1 FROM case_assignments a WHERE a.case_id = co.case_id AND a.officer_id = @my_off AND (a.end_date IS NULL OR a.end_date >= CAST(SYSDATETIME() AS DATE)))`;
    res.json(await rows(`
      SELECT s.summons_id, cp.case_id, p.full_name, cp.role_in_case, s.issued_on, s.appear_by, s.reason, s.status,
             s.appeared_on, o.full_name AS issued_by_name, co.station_name,
             (SELECT COUNT(*) FROM summons s2 WHERE s2.participant_id = s.participant_id) AS times_called
      FROM summons s JOIN case_participants cp ON cp.participant_id = s.participant_id
      JOIN persons p ON p.person_id = cp.person_id JOIN officers o ON o.officer_id = s.issued_by
      JOIN v_case_overview co ON co.case_id = cp.case_id
      WHERE ${sc.sql}${extra}
      ORDER BY CASE WHEN s.status = 'Issued' THEN 0 ELSE 1 END, s.appear_by DESC, s.summons_id DESC`, { ...sc.params, my_off: me(req) }));
  }));

  router.get('/custody', canAny(['custody.view_board', 'custody.supervise', 'arrest.record', 'station.read', 'subdivision.read', 'district.read']), h(async (req, res) => {
    const perms = req.perms;
    const stationBoard = hasFullCaseRead(perms) || perms.has('custody.view_board') || perms.has('custody.supervise');
    const sc = scopeFilter(req.user, 'cr.station_id', 'sd.sub_division_id', 'sd.district_id');
    const extra = stationBoard ? '' : ` AND EXISTS (SELECT 1 FROM case_assignments a WHERE a.case_id = v.case_id AND a.officer_id = @my_off AND (a.end_date IS NULL OR a.end_date >= CAST(SYSDATETIME() AS DATE)))`;
    res.json(await rows(`
      SELECT v.custody_id, v.case_id, p.full_name, v.station_name, v.arrested_at, v.must_release_by, v.remand_days,
             v.current_deadline, v.status, v.ended_at, v.hours_held, v.hours_left, v.deadline_state,
             cr.grounds, cr.produced_before_magistrate_at, ct.court_name AS production_court, cr.production_note
      FROM v_custody_status v JOIN persons p ON p.person_id = v.person_id
      JOIN custody_records cr ON cr.custody_id = v.custody_id
      LEFT JOIN courts ct ON ct.court_id = cr.production_court_id
      JOIN police_stations ps ON ps.station_id = cr.station_id
      LEFT JOIN sub_divisions sd ON sd.sub_division_id = ps.sub_division_id
      WHERE ${sc.sql}${extra}
      ORDER BY CASE WHEN v.status = 'In Custody' THEN 0 ELSE 1 END, v.arrested_at DESC`, { ...sc.params, my_off: me(req) }));
  }));

  router.get('/court', canAny(['hearing.record', 'station.read', 'subdivision.read', 'district.read']), h(async (req, res) => {
    if (await isOpsSummaryOnly(req)) return res.status(403).json({ error: 'Operations command has summary-only case visibility.' });
    const sc = scopeFilter(req.user, 'co.station_id', 'co.sub_division_id', 'co.district_id');
    const extra = hasFullCaseRead(req.perms) ? '' : ` AND ${ASSIGNED_SQL}`;
    res.json(await rows(`
      SELECT h.hearing_id, h.case_id, h.court_name, h.court_type, h.hearing_date, h.purpose, h.status, h.days_until, h.outcome_note, co.station_name
      FROM v_court_calendar h
      JOIN v_case_overview co ON co.case_id = h.case_id
      WHERE ${sc.sql}${extra}
      ORDER BY CASE WHEN h.status = 'Scheduled' THEN 0 ELSE 1 END, h.hearing_date`, { ...sc.params, my_off: me(req) }));
  }));

  router.get('/evidence', canAny(['evidence.custody', 'evidence.collect', 'station.read', 'subdivision.read', 'district.read']), h(async (req, res) => {
    if (await isOpsSummaryOnly(req)) return res.status(403).json({ error: 'Operations command has summary-only case visibility.' });
    const perms = req.perms;
    const sc = scopeFilter(req.user, 'co.station_id', 'co.sub_division_id', 'co.district_id');
    const extra = (hasFullCaseRead(perms) || perms.has('evidence.custody')) ? '' : ` AND ${ASSIGNED_SQL}`;
    res.json(await rows(`
      SELECT e.evidence_id, e.case_id, e.description, e.disposition_status, e.collected_at,
             o.full_name AS holder, e.current_holder_id, co.station_name
      FROM evidence e JOIN officers o ON o.officer_id = e.current_holder_id
      JOIN v_case_overview co ON co.case_id = e.case_id
      WHERE ${sc.sql}${extra}
      ORDER BY e.evidence_id DESC`, { ...sc.params, my_off: me(req) }));
  }));

  router.get('/officers', canAny(['workload.view', 'admin.officers', 'station.read', 'subdivision.read', 'district.read']), h(async (req, res) => {
    const sc = scopeFilter(req.user, 'station_id', 'sub_division_id', 'district_id');
    res.json(await rows(`
      SELECT officer_id, full_name, badge_number, rank_name, rank_code, rank_level, is_gazetted,
             designation_name, designation_code, branch, station_id, station_name, sub_division_name,
             district_name, duty_status, reports_to, open_cases
      FROM v_officer_directory
      WHERE ${sc.sql}
      ORDER BY rank_level DESC, station_name, full_name`, sc.params));
  }));

  router.get('/audit', can('audit.view', 'Permission denied: only DPO/CPO, Administrator, or Auditor with audit.view permission can read the audit log.'), h(async (req, res) => {
    res.json(await rows(`
      SELECT TOP 300 log_id, username, action, table_name, record_id,
             post_code, old_value, new_value, logged_at
      FROM v_auditor_activity
      ORDER BY log_id DESC`));
  }));

  router.get('/lookups', h(async (req, res) => {
    const [stations, subDivisions, districts, areas, courts, sections, officers, categories, statuses, ranks, designations, roles, locations, suspects, prosecutors] = await Promise.all([
      rows(`SELECT ps.station_id, ps.station_name, ps.sub_division_id, sd.sub_division_name, ps.sho_officer_id
            FROM police_stations ps LEFT JOIN sub_divisions sd ON sd.sub_division_id = ps.sub_division_id ORDER BY ps.station_name`),
      rows('SELECT sub_division_id, district_id, sub_division_name, sdpo_officer_id FROM sub_divisions ORDER BY sub_division_name'),
      rows('SELECT district_id, district_name, province, headquarters_city FROM districts ORDER BY district_name'),
      rows(`SELECT a.area_id, a.area_name, a.station_id, ps.station_name
            FROM areas a JOIN police_stations ps ON ps.station_id = a.station_id ORDER BY ps.station_name, a.area_name`),
      rows('SELECT court_id, court_name, court_type FROM courts ORDER BY court_name'),
      rows('SELECT section_id, law, section_no, offence_title, is_cognizable, is_bailable, is_compoundable, schedule_note FROM legal_sections ORDER BY law, section_no'),
      rows(`SELECT officer_id, full_name, rank_name, rank_code, rank_level, designation_name, branch, station_id, station_name, duty_status
            FROM v_officer_directory ORDER BY rank_level DESC, full_name`),
      rows('SELECT category_id, category_name, is_serious, min_io_rank_level FROM crime_categories ORDER BY category_name'),
      rows('SELECT status_id, status_name FROM case_statuses ORDER BY status_id'),
      rows('SELECT rank_id, rank_name, short_code, rank_level, bps_scale, is_gazetted, cadre FROM ranks ORDER BY rank_level, rank_id'),
      rows('SELECT designation_id, designation_name, short_code, scope_level, min_rank_level FROM designations ORDER BY designation_id'),
      rows('SELECT role_id, role_name, description FROM roles ORDER BY role_id'),
      rows(`SELECT l.location_id, l.address, a.area_id, a.area_name, a.station_id, ps.station_name
            FROM locations l JOIN areas a ON a.area_id = l.area_id JOIN police_stations ps ON ps.station_id = a.station_id
            ORDER BY ps.station_name, a.area_name, l.address`),
      rows(`SELECT cp.participant_id, cp.case_id, p.full_name, co.station_id, co.station_name
            FROM case_participants cp JOIN persons p ON p.person_id = cp.person_id
            JOIN v_case_overview co ON co.case_id = cp.case_id
            WHERE cp.role_in_case = 'Suspect' AND co.status_name <> 'Closed'
            ORDER BY cp.case_id DESC, cp.participant_id DESC`),
      rows(`SELECT prosecutor_id, officer_id, full_name, prosecutor_rank, office_name, district_id, division_id, court_id
            FROM prosecutors WHERE is_active = 1 ORDER BY prosecutor_id`)
    ]);
    res.json({ stations, subDivisions, districts, areas, courts, sections, officers, categories, statuses, ranks, designations, roles, locations, suspects, prosecutors });
  }));

  // ---- Administrator endpoints ----
  router.get('/admin/users', can('admin.users'), h(async (req, res) => {
    res.json(await execRows('sp_admin_list_users'));
  }));

  router.post('/admin/users', can('admin.users'), h(async (req, res) => {
    const b = req.body || {};
    const pwd = String(b.password || '');
    if (pwd.length < MIN_PASSWORD_LEN) {
      return res.status(400).json({ error: `Password must be at least ${MIN_PASSWORD_LEN} characters.` });
    }
    const hash = await bcrypt.hash(pwd, BCRYPT_ROUNDS);
    const out = await exec('sp_admin_create_user', [
      ['officer_id', INT, num(b.officer_id)], ['role_id', INT, num(b.role_id)],
      ['username', VC(50), b.username], ['password_hash', VC(255), hash],
      ['admin_by', INT, me(req)], ['password_algo', VC(10), 'BCRYPT']
    ], [['user_id', INT]]);
    res.json({ ok: true, user_id: out.user_id });
  }));

  // Self-service password change (authenticated user verifies current password, sets bcrypt >= 8 chars)
  router.post('/me/password', h(async (req, res) => {
    const b = req.body || {};
    const curPwd = String(b.current_password || '');
    const newPwd = String(b.new_password || '');
    if (!curPwd || !newPwd) return res.status(400).json({ error: 'Enter both current_password and new_password.' });
    if (newPwd.length < MIN_PASSWORD_LEN) {
      return res.status(400).json({ error: `New password must be at least ${MIN_PASSWORD_LEN} characters.` });
    }
    const loginRows = await execRows('sp_app_login', [['username', VC(50), req.user.username]]);
    const u = loginRows[0];
    const ok = u ? await verifyStoredPassword(curPwd, u.password_hash, u.password_algo) : false;
    if (!ok) return res.status(401).json({ error: 'Current password is incorrect.' });
    const hash = await bcrypt.hash(newPwd, BCRYPT_ROUNDS);
    await exec('sp_change_user_password', [
      ['target_user_id', INT, req.user.user_id],
      ['password_hash', VC(255), hash],
      ['changed_by_officer_id', INT, me(req)],
      ['password_algo', VC(10), 'BCRYPT']
    ]);
    res.json({ ok: true });
  }));

  // Administrator password reset (sets bcrypt hash >= 8 chars)
  router.post('/admin/users/:id/password', can('admin.users'), h(async (req, res) => {
    const b = req.body || {};
    const newPwd = String(b.password || b.new_password || '');
    if (newPwd.length < MIN_PASSWORD_LEN) {
      return res.status(400).json({ error: `New password must be at least ${MIN_PASSWORD_LEN} characters.` });
    }
    const hash = await bcrypt.hash(newPwd, BCRYPT_ROUNDS);
    await exec('sp_change_user_password', [
      ['target_user_id', INT, num(req.params.id)],
      ['password_hash', VC(255), hash],
      ['changed_by_officer_id', INT, me(req)],
      ['password_algo', VC(10), 'BCRYPT']
    ]);
    res.json({ ok: true });
  }));

  router.patch('/admin/users/:id', can('admin.users'), h(async (req, res) => {
    const b = req.body || {};
    await exec('sp_admin_toggle_user', [
      ['target_user_id', INT, num(req.params.id)], ['is_active', BIT, b.is_active ? 1 : 0],
      ['admin_by', INT, me(req)]
    ]);
    res.json({ ok: true });
  }));

  router.post('/admin/stations', can('admin.stations'), h(async (req, res) => {
    const b = req.body || {};
    const out = await exec('sp_admin_create_station', [
      ['station_name', VC(100), b.station_name], ['sub_division_id', INT, num(b.sub_division_id)],
      ['address', VC(255), b.address], ['phone', VC(20), b.phone],
      ['admin_by', INT, me(req)]
    ], [['station_id', INT]]);
    res.json({ ok: true, station_id: out.station_id });
  }));

  // ---- Operational case & custody actions ----
  router.post('/cases/:id/assign', canAny(['case.assign', 'case.reassign']), h(async (req, res) => {
    const b = req.body || {}, today = new Date().toISOString().slice(0, 10);
    await exec('sp_assign_officer', [
      ['case_id', INT, num(req.params.id)], ['officer_id', INT, num(b.officer_id)], ['assignment_type', VC(20), b.assignment_type],
      ['start_date', DT, date(b.start_date || today)], ['end_date', DT, date(b.end_date)], ['assigned_by', INT, me(req)], ['leave_id', INT, null]
    ]);
    res.json({ ok: true });
  }));

  router.post('/cases/:id/status', canAny(['case.status', 'case.close', 'case.update_diary']), h(async (req, res) => {
    const b = req.body || {};
    if (b.new_status === 'Closed' || b.new_status === 'Reopened') {
      const okClose = await checkOfficerCan(me(req), 'case.close');
      if (!okClose) return res.status(403).json({ error: 'Permission denied (case.close). Only an SHO, In-Charge Investigation, DSP Investigation, SP Investigation, or DIG Investigation can close or reopen a case.' });
    }
    await exec('sp_change_case_status', [
      ['case_id', INT, num(req.params.id)], ['new_status', VC(40), b.new_status], ['changed_by', INT, me(req)],
      ['note', VC(1000), b.note], ['closure_outcome', VC(45), b.closure_outcome]
    ]);
    res.json({ ok: true });
  }));

  router.post('/cases/:id/judicial-disposition', can('case.judicial_dispose'), h(async (req, res) => {
    const b = req.body || {};
    if (!b.court_case_no || String(b.court_case_no).trim().length < 3) {
      return res.status(400).json({ error: 'A certified court case / order reference (at least 3 characters) is required.', code: 50621 });
    }
    if (!num(b.court_id)) {
      return res.status(400).json({ error: 'A competent court must be specified.', code: 50330 });
    }
    const out = await exec('sp_record_judicial_disposition', [
      ['case_id', INT, num(req.params.id)],
      ['disposition_status', VC(40), b.disposition_status],
      ['recorded_by', INT, me(req)],
      ['court_id', INT, num(b.court_id)],
      ['court_case_no', VC(60), b.court_case_no],
      ['judgment_date', DT, date(b.judgment_date)],
      ['judgment_summary', VC(1000), b.judgment_summary],
      ['participant_id', INT, num(b.participant_id)],
      ['suspect_outcome', VC(35), b.suspect_outcome],
      ['close_case', BIT, b.close_case ? 1 : 0]
    ], [['disposition_id', INT]]);
    res.json({ ok: true, disposition_id: out.disposition_id });
  }));

  router.post('/cases/:id/summons', canAny(['summons.issue', 'summons.approve']), h(async (req, res) => {
    const b = req.body || {};
    const own = await one('SELECT 1 AS ok FROM case_participants WHERE participant_id = @p AND case_id = @c', { p: num(b.participant_id), c: num(req.params.id) });
    if (!own) return res.status(400).json({ error: 'That person is not a participant of this case.' });
    const out = await exec('sp_issue_summons', [
      ['participant_id', INT, num(b.participant_id)], ['issued_by', INT, me(req)], ['appear_by', DT, date(b.appear_by)],
      ['reason', VC(300), b.reason], ['issued_on', DT, date(b.issued_on)]
    ], [['summons_id', INT]]);
    res.json({ ok: true, summons_id: out.summons_id });
  }));

  router.post('/summons/:id/outcome', canAny(['summons.issue', 'summons.approve']), h(async (req, res) => {
    const b = req.body || {};
    await exec('sp_record_summons_outcome', [
      ['summons_id', INT, num(req.params.id)], ['outcome', VC(20), b.outcome], ['recorded_by', INT, me(req)],
      ['appeared_on', DT, date(b.appeared_on)], ['note', VC(300), b.note]
    ]);
    res.json({ ok: true });
  }));

  router.post('/custody', canAny(['arrest.record', 'custody.record_entry', 'custody.supervise']), h(async (req, res) => {
    const b = req.body || {};
    const out = await exec('sp_start_custody', [
      ['participant_id', INT, num(b.participant_id)], ['arrested_by', INT, me(req)], ['grounds', VC(300), b.grounds],
      ['station_id', INT, num(b.station_id) || req.user.station_id], ['arrested_at', DT2, stamp(b.arrested_at)],
      ['lockup_register_no', VC(40), b.lockup_register_no], ['delay_exception_reason', VC(400), b.delay_exception_reason]
    ], [['custody_id', INT]]);
    res.json({ ok: true, custody_id: out.custody_id });
  }));

  router.post('/custody/:id/production', canAny(['custody.record_production', 'custody.supervise']), h(async (req, res) => {
    const b = req.body || {};
    await exec('sp_record_custody_production', [
      ['custody_id', INT, num(req.params.id)], ['officer_id', INT, me(req)],
      ['court_id', INT, num(b.court_id) || 1], ['production_note', VC(300), b.production_note || b.note],
      ['produced_at', DT2, stamp(b.produced_at)]
    ]);
    res.json({ ok: true });
  }));

  router.post('/custody/:id/remand', canAny(['remand.apply', 'custody.supervise']), h(async (req, res) => {
    const b = req.body || {};
    const out = await exec('sp_grant_remand', [
      ['custody_id', INT, num(req.params.id)], ['days', INT, num(b.days)], ['recorded_by', INT, me(req)],
      ['magistrate', VC(100), b.magistrate], ['order_note', VC(300), b.order_note], ['court_id', INT, num(b.court_id)],
      ['court_order_no', VC(60), b.court_order_no], ['order_date', DT, date(b.order_date)],
      ['remand_type', VC(25), b.remand_type || 'Physical Remand']
    ], [['remand_id', INT]]);
    res.json({ ok: true, remand_id: out.remand_id });
  }));

  router.post('/custody/:id/end', canAny(['arrest.record', 'custody.record_exit', 'custody.supervise']), h(async (req, res) => {
    const b = req.body || {};
    await exec('sp_end_custody', [
      ['custody_id', INT, num(req.params.id)], ['outcome', VC(30), b.outcome], ['ended_by', INT, me(req)],
      ['ended_at', DT2, stamp(b.ended_at)], ['note', VC(300), b.note],
      ['judicial_prison_name', VC(150), b.judicial_prison_name],
      ['jail_warrant_no', VC(60), b.jail_warrant_no],
      ['release_type', VC(40), b.release_type]
    ]);
    res.json({ ok: true });
  }));

  router.post('/cases/:id/final-reports', can('finalreport.prepare'), h(async (req, res) => {
    const b = req.body || {};
    const out = await exec('sp_prepare_final_report', [
      ['case_id', INT, num(req.params.id)], ['report_type', VC(50), b.report_type],
      ['prepared_by', INT, me(req)], ['summary', VC(1000), b.summary],
      ['report_stage', VC(20), b.report_stage || 'Complete']
    ], [['report_id', INT]]);
    res.json({ ok: true, report_id: out.report_id });
  }));

  router.post('/final-reports/:id/forward', can('finalreport.forward'), h(async (req, res) => {
    await exec('sp_forward_final_report', [['report_id', INT, num(req.params.id)], ['forwarded_by', INT, me(req)]]);
    res.json({ ok: true });
  }));

  router.post('/final-reports/:id/check', can('finalreport.review'), h(async (req, res) => {
    await exec('sp_check_final_report', [['report_id', INT, num(req.params.id)], ['checked_by', INT, me(req)]]);
    res.json({ ok: true });
  }));

  router.post('/final-reports/:id/approve', can('finalreport.approve'), h(async (req, res) => {
    await exec('sp_approve_final_report', [['report_id', INT, num(req.params.id)], ['approved_by', INT, me(req)]]);
    res.json({ ok: true });
  }));

  // ---- Public Prosecutor Scrutiny & Court Filing (PCPSA 2006 s.9 & s.10) ----
  router.get('/prosecutors', h(async (req, res) => {
    res.json(await rows(`
      SELECT p.prosecutor_id, p.officer_id, p.full_name, p.prosecutor_rank, p.office_name,
             p.district_id, p.division_id, dv.division_name, p.court_id, ct.court_name, p.bar_license_no
      FROM prosecutors p
      LEFT JOIN police_divisions dv ON dv.division_id = p.division_id
      LEFT JOIN courts ct ON ct.court_id = p.court_id
      WHERE p.is_active = 1 ORDER BY p.prosecutor_id`));
  }));

  router.get('/prosecution/queue', canAny(['prosecution.review', 'prosecution.file_court', 'prosecution.submit', 'station.read', 'subdivision.read', 'district.read']), h(async (req, res) => {
    if (await isOpsSummaryOnly(req)) return res.status(403).json({ error: 'Operations command has summary-only case visibility.' });
    const sc = scopeFilter(req.user, 'station_id', 'sub_division_id', 'district_id');
    res.json(await rows(`
      SELECT review_id, report_id, case_id, cycle_no, prosecutor_id, prosecutor_officer_id, prosecutor_division_id,
             prosecutor_name, prosecutor_rank, prosecutor_office,
             submitted_by_name, submitted_at, scrutiny_due_at, hours_to_scrutiny_due, is_scrutiny_overdue,
             status, reviewed_at, deficiencies_note, correction_note, review_remarks,
             interim_delay_assessment, interim_delay_reasons, court_trial_request, reassignment_count,
             court_id, court_name, court_filing_no, filed_in_court_at,
             report_type, report_stage, report_summary, magistrate_decision,
             fir_label, category_name, sections, priority, case_status,
             station_id, station_name, sub_division_name, primary_officer
      FROM v_prosecution_queue
      WHERE ${sc.sql}
      ORDER BY CASE status WHEN 'Under Scrutiny' THEN 0 WHEN 'Accepted for Filing' THEN 1 WHEN 'Returned for Correction' THEN 2 ELSE 3 END,
               scrutiny_due_at ASC`, sc.params));
  }));

  router.post('/final-reports/:id/submit-prosecution', can('prosecution.submit'), h(async (req, res) => {
    const b = req.body || {};
    const out = await exec('sp_submit_to_prosecution', [
      ['report_id', INT, num(req.params.id)],
      ['prosecutor_id', INT, num(b.prosecutor_id) || 1],
      ['submitted_by', INT, me(req)]
    ], [['review_id', INT]]);
    res.json({ ok: true, review_id: out.review_id });
  }));

  router.post('/prosecution/:reviewId/review', can('prosecution.review'), h(async (req, res) => {
    const b = req.body || {};
    await exec('sp_prosecutor_review_report', [
      ['review_id', INT, num(req.params.reviewId)],
      ['decision', VC(30), b.decision],
      ['reviewed_by_officer_id', INT, me(req)],
      ['deficiencies_note', VC(1000), b.deficiencies_note],
      ['review_remarks', VC(1000), b.review_remarks],
      ['interim_delay_assessment', VC(45), b.interim_delay_assessment],
      ['interim_delay_reasons', VC(1000), b.interim_delay_reasons],
      ['court_trial_request', VC(300), b.court_trial_request]
    ]);
    res.json({ ok: true });
  }));

  router.post('/prosecution/:reviewId/reassign', can('prosecution.reassign'), h(async (req, res) => {
    const b = req.body || {};
    const out = await exec('sp_reassign_prosecutor', [
      ['review_id', INT, num(req.params.reviewId)],
      ['new_prosecutor_id', INT, num(b.new_prosecutor_id)],
      ['reassigned_by', INT, me(req)],
      ['reason', VC(500), b.reason]
    ], [['reassignment_id', INT]]);
    res.json({ ok: true, reassignment_id: out.reassignment_id });
  }));

  router.post('/final-reports/:id/resubmit-prosecution', canAny(['prosecution.submit', 'finalreport.prepare']), h(async (req, res) => {
    const b = req.body || {};
    const out = await exec('sp_resubmit_to_prosecution', [
      ['report_id', INT, num(req.params.id)],
      ['submitted_by', INT, me(req)],
      ['correction_note', VC(1000), b.correction_note],
      ['prosecutor_id', INT, num(b.prosecutor_id)]
    ], [['review_id', INT]]);
    res.json({ ok: true, review_id: out.review_id });
  }));

  router.post('/final-reports/:id/file-court', can('prosecution.file_court'), h(async (req, res) => {
    const b = req.body || {};
    await exec('sp_file_report_in_court', [
      ['report_id', INT, num(req.params.id)],
      ['filed_by_officer_id', INT, me(req)],
      ['court_id', INT, num(b.court_id) || 1],
      ['court_filing_no', VC(60), b.court_filing_no],
      ['filing_note', VC(500), b.filing_note]
    ]);
    res.json({ ok: true });
  }));

  router.post('/final-reports/:id/decision', canAny(['finalreport.forward', 'finalreport.review', 'finalreport.approve', 'prosecution.file_court']), h(async (req, res) => {
    const b = req.body || {};
    await exec('sp_record_magistrate_decision', [
      ['report_id', INT, num(req.params.id)], ['decision', VC(10), b.decision], ['recorded_by', INT, me(req)],
      ['decided_on', DT, date(b.decided_on)], ['note', VC(300), b.note], ['court_id', INT, num(b.court_id)],
      ['judicial_order_no', VC(80), b.judicial_order_no]
    ]);
    res.json({ ok: true });
  }));

  router.post('/cases/:id/hearings', canAny(['hearing.record', 'case.status']), h(async (req, res) => {
    const b = req.body || {};
    const out = await exec('sp_schedule_hearing', [
      ['case_id', INT, num(req.params.id)], ['court_id', INT, num(b.court_id)], ['hearing_date', DT, date(b.hearing_date)],
      ['purpose', VC(20), b.purpose], ['scheduled_by', INT, me(req)]
    ], [['hearing_id', INT]]);
    res.json({ ok: true, hearing_id: out.hearing_id });
  }));

  router.post('/hearings/:id/outcome', canAny(['hearing.record', 'case.status']), h(async (req, res) => {
    const b = req.body || {};
    const out = await exec('sp_record_hearing_outcome', [
      ['hearing_id', INT, num(req.params.id)], ['outcome', VC(20), b.outcome], ['recorded_by', INT, me(req)],
      ['note', VC(300), b.note], ['next_date', DT, date(b.next_date)]
    ], [['next_hearing_id', INT]]);
    res.json({ ok: true, next_hearing_id: out.next_hearing_id });
  }));

  // Evidence Custodian & IO collection (calls Member C's untouched procedures!)
  router.post('/cases/:id/evidence', can('evidence.collect'), h(async (req, res) => {
    const b = req.body || {};
    const out = await exec('sp_add_evidence', [
      ['case_id', INT, num(req.params.id)], ['collected_by', INT, me(req)],
      ['location_id', INT, num(b.location_id)], ['description', VC(500), b.description]
    ], [['evidence_id', INT]]);
    res.json({ ok: true, evidence_id: out.evidence_id });
  }));

  router.post('/evidence/:id/disposition', canAny(['evidence.custody', 'evidence.collect']), h(async (req, res) => {
    const b = req.body || {};
    await exec('sp_set_evidence_disposition', [
      ['evidence_id', INT, num(req.params.id)], ['new_status', VC(20), b.new_status], ['officer_id', INT, me(req)]
    ]);
    res.json({ ok: true });
  }));

  router.post('/evidence/:id/transfer', canAny(['evidence.custody', 'evidence.collect', 'case.assign']), h(async (req, res) => {
    const b = req.body || {};
    const out = await exec('sp_transfer_evidence', [
      ['evidence_id', INT, num(req.params.id)], ['from_officer_id', INT, num(b.from_officer_id) || me(req)],
      ['to_officer_id', INT, num(b.to_officer_id)], ['authorized_by', INT, num(b.authorized_by)],
      ['reason', VC(255), b.reason]
    ], [['transfer_id', INT]]);
    res.json({ ok: true, transfer_id: out.transfer_id });
  }));

  const canReadMedia = async (req, caseId) => {
    if (await canReadCase(req, caseId)) return true;
    if (req.perms && req.perms.has('evidence.custody')) {
      const sc = scopeFilter(req.user, 'co.station_id', 'co.sub_division_id', 'co.district_id');
      const hit = await one(`SELECT 1 AS ok FROM v_case_overview co WHERE co.case_id = @id AND ${sc.sql}`, { id: caseId, ...sc.params });
      return Boolean(hit);
    }
    return false;
  };

  // ---- Forensic Media Attachments (Photos, PDFs, CCTV & Live Audio for Evidence and s.161 Statements) ----
  router.get('/cases/:id/attachments', canAny(['case.update_diary', 'station.read', 'subdivision.read', 'district.read', 'evidence.custody']), h(async (req, res) => {
    if (await isOpsSummaryOnly(req)) return res.status(403).json({ error: 'Operations command has summary-only case visibility; use GET /api/cases/:id/summary.' });
    const cid = num(req.params.id);
    if (!(await canReadMedia(req, cid))) return res.status(404).json({ error: 'Case not found or outside your visibility scope.' });
    res.json(await rows(`
      SELECT attachment_id, case_id, evidence_id, statement_id, target_kind, media_type,
             original_filename, mime_type, file_size_bytes, duration_seconds, sha256_hash,
             caption, uploaded_by, uploaded_by_name, uploaded_by_rank, uploaded_at,
             evidence_description, statement_person_name
      FROM v_media_attachments WHERE case_id = @id ORDER BY uploaded_at DESC, attachment_id DESC`, { id: cid }));
  }));

  router.post('/cases/:id/attachments', canAny(['evidence.collect', 'evidence.custody', 'statement.record']), h(async (req, res) => {
    const cid = num(req.params.id);
    const b = req.body || {};
    const baseMime = String(b.mime_type || '').split(';')[0].trim().toLowerCase();
    const spec = MIME_ALLOW[baseMime];
    if (!spec) {
      return res.status(400).json({ error: 'Unsupported file type. Allowed: JPG, PNG, WEBP, PDF, WEBM/MP3/WAV/OGG/M4A audio, MP4/WEBM video.' });
    }
    const rawB64 = String(b.data_base64 || '').replace(/^data:[^;]+;base64,/, '').trim();
    if (!rawB64) return res.status(400).json({ error: 'File data is empty.' });
    const buf = Buffer.from(rawB64, 'base64');
    if (!buf.length) return res.status(400).json({ error: 'Decoded file is empty.' });
    if (buf.length > MAX_UPLOAD_BYTES) return res.status(400).json({ error: 'File exceeds the 15 MB limit.' });

    const origName = path.basename(String(b.filename || ('recording' + spec.ext))).replace(/[^\w.\- ()]/g, '_').slice(0, 200) || ('attachment' + spec.ext);
    const storedName = `${Date.now()}_${crypto.randomBytes(12).toString('hex')}${spec.ext}`;
    const sha256 = crypto.createHash('sha256').update(buf).digest('hex');

    fs.mkdirSync(UPLOAD_DIR, { recursive: true });
    const fullPath = path.join(UPLOAD_DIR, storedName);
    fs.writeFileSync(fullPath, buf);
    try {
      const out = await exec('sp_add_media_attachment', [
        ['case_id', INT, cid],
        ['evidence_id', INT, num(b.evidence_id)],
        ['statement_id', INT, num(b.statement_id)],
        ['media_type', VC(20), b.media_type && ['Photo', 'Document', 'Audio', 'Video'].includes(b.media_type) ? b.media_type : spec.type],
        ['original_filename', VC(255), origName],
        ['stored_filename', VC(255), storedName],
        ['mime_type', VC(100), baseMime],
        ['file_size_bytes', BIGINT, buf.length],
        ['duration_seconds', INT, num(b.duration_seconds)],
        ['sha256_hash', VC(64), sha256],
        ['caption', VC(300), b.caption],
        ['uploaded_by', INT, me(req)]
      ], [['attachment_id', INT]]);
      res.json({ ok: true, attachment_id: out.attachment_id, sha256_hash: sha256, file_size_bytes: buf.length });
    } catch (err) {
      try { fs.unlinkSync(fullPath); } catch {}
      throw err;
    }
  }));

  router.get('/attachments/:id/file', canAny(['case.update_diary', 'station.read', 'subdivision.read', 'district.read', 'evidence.custody']), h(async (req, res) => {
    const att = await one('SELECT attachment_id, case_id, original_filename, stored_filename, mime_type, sha256_hash FROM media_attachments WHERE attachment_id = @id', { id: num(req.params.id) });
    if (!att) return res.status(404).json({ error: 'Attachment not found.' });
    if (!(await canReadMedia(req, att.case_id))) return res.status(404).json({ error: 'Attachment not found or outside your visibility scope.' });
    const fullPath = path.resolve(UPLOAD_DIR, path.basename(att.stored_filename));
    if (!fullPath.startsWith(path.resolve(UPLOAD_DIR)) || !fs.existsSync(fullPath)) {
      return res.status(404).json({ error: 'Attachment file is missing on storage.' });
    }
    res.setHeader('Content-Type', att.mime_type);
    res.setHeader('Content-Disposition', `inline; filename="${att.original_filename.replace(/"/g, '')}"`);
    res.setHeader('X-Forensic-SHA256', att.sha256_hash);
    fs.createReadStream(fullPath).pipe(res);
  }));

  // ---- Officer Leave & Temporary Cover (calls Member A's untouched procedures!) ----
  router.get('/leaves', canAny(['case.assign', 'case.reassign', 'station.read', 'subdivision.read', 'district.read']), h(async (req, res) => {
    const sc = scopeFilter(req.user, 'o.station_id', 'sd.sub_division_id', 'sd.district_id');
    res.json(await rows(`
      SELECT l.leave_id, l.officer_id, o.full_name AS officer_name, rk.rank_name, o.duty_status,
             ps.station_name, l.from_date, l.to_date, l.reason, ap.full_name AS approved_by_name
      FROM officer_leaves l
      JOIN officers o ON o.officer_id = l.officer_id
      JOIN ranks rk ON rk.rank_id = o.rank_id
      JOIN police_stations ps ON ps.station_id = o.station_id
      LEFT JOIN sub_divisions sd ON sd.sub_division_id = ps.sub_division_id
      LEFT JOIN officers ap ON ap.officer_id = l.approved_by
      WHERE ${sc.sql}
      ORDER BY l.from_date DESC, l.leave_id DESC`, sc.params));
  }));

  router.post('/officers/:id/leave', canAny(['case.assign', 'case.reassign']), h(async (req, res) => {
    const targetId = num(req.params.id);
    const sc = scopeFilter(req.user, 'o.station_id', 'sd.sub_division_id', 'sd.district_id');
    const inScope = await one(`
      SELECT 1 AS ok FROM officers o
      JOIN police_stations ps ON ps.station_id = o.station_id
      LEFT JOIN sub_divisions sd ON sd.sub_division_id = ps.sub_division_id
      WHERE o.officer_id = @tid AND ${sc.sql}`, { tid: targetId, ...sc.params });
    if (!inScope) return res.status(403).json({ error: 'Scope denied: cannot register leave for an officer outside your station or sub-division.' });
    const b = req.body || {};
    const out = await exec('sp_start_leave_cover', [
      ['officer_id', INT, targetId], ['from_date', DT, date(b.from_date)], ['to_date', DT, date(b.to_date)],
      ['cover_officer_id', INT, num(b.cover_officer_id)], ['approved_by', INT, me(req)],
      ['reason', VC(255), b.reason || 'Leave']
    ], [['covered_count', INT]]);
    res.json({ ok: true, covered_count: out.covered_count });
  }));

  router.post('/officers/:id/leave/end', canAny(['case.assign', 'case.reassign']), h(async (req, res) => {
    const targetId = num(req.params.id);
    const sc = scopeFilter(req.user, 'o.station_id', 'sd.sub_division_id', 'sd.district_id');
    const inScope = await one(`
      SELECT 1 AS ok FROM officers o
      JOIN police_stations ps ON ps.station_id = o.station_id
      LEFT JOIN sub_divisions sd ON sd.sub_division_id = ps.sub_division_id
      WHERE o.officer_id = @tid AND ${sc.sql}`, { tid: targetId, ...sc.params });
    if (!inScope) return res.status(403).json({ error: 'Scope denied: cannot end leave for an officer outside your station or sub-division.' });
    await exec('sp_end_leave', [['officer_id', INT, targetId], ['approved_by', INT, me(req)]]);
    res.json({ ok: true });
  }));

  // ---- Scoped & RBAC-protected reports ----
  const canReports = canAny(['station.read', 'subdivision.read', 'district.read'],
    'Permission denied: reports require station, sub-division, or district read authority.');

  router.get('/reports', canReports, (req, res) =>
    res.json(Object.entries(reports).map(([name, r]) => ({ name, title: r.title }))));

  router.get('/report/:name', canReports, async (req, res) => {
    try {
      await connected;
      const out = await runScopedReport(req, req.params.name, req.query);
      if (!out) return res.status(404).json({ error: 'Unknown report.' });
      res.json({
        title: out.report.title,
        supportsPeriod: Boolean(out.report.supportsPeriod),
        allowAllDates: Boolean(out.report.allowAllDates),
        filters: out.report.filters,
        rows: out.rows
      });
    } catch (e) {
      res.status(e.httpStatus || 500).json({ error: e.message });
    }
  });

  require('./routes_fyp_c')(router, { rows, one, exec, execRows, canAny, h, me, num, date, scopeFilter, canReadCase, canReadMedia, isOpsSummaryOnly, INT, VC, DT });

  app.use('/api', router);
  return { requireAuth, canReports, runScopedReport };
};
