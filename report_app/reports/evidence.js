const sql = require('mssql');

// evidence log and chain of custody.
// One row per handover (an item that was never transferred appears once, with empty transfer columns).
// Every filter value goes in as a SQL parameter; nothing is joined into the query text.

const PERIODS = ['Day', 'Week', 'Bi-weekly', 'Month', 'Annual'];
const DISPOSITIONS = ['In Custody', 'In Lab', 'Sent to Court', 'Returned', 'Destroyed'];

function wholeNumber(value, label) {
  const n = Number(value);
  if (!Number.isInteger(n) || n < 1) throw new Error(label + ' must be a whole number.');
  return n;
}

function isoDate(value, label) {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(value) || new Date(value + 'T00:00:00Z').toISOString().slice(0, 10) !== value) {
    throw new Error(label + ' must be a real date written as YYYY-MM-DD.');
  }
  return value;
}

function fmtUtc(d) {
  return d.toISOString().slice(0, 10);
}

function resolvePeriodDates(period, referenceDate) {
  const refStr = referenceDate ? isoDate(referenceDate, 'Reference date') : new Date().toISOString().slice(0, 10);
  const ref = new Date(refStr + 'T00:00:00Z');
  if (period === 'Day') return [refStr, refStr];
  if (period === 'Week') {
    const dow = (ref.getUTCDay() + 6) % 7; // Monday = 0 .. Sunday = 6
    const from = new Date(ref); from.setUTCDate(ref.getUTCDate() - dow);
    const to = new Date(from);  to.setUTCDate(from.getUTCDate() + 6);
    return [fmtUtc(from), fmtUtc(to)];
  }
  if (period === 'Bi-weekly') {
    const from = new Date(ref); from.setUTCDate(ref.getUTCDate() - 13);
    return [fmtUtc(from), refStr];
  }
  if (period === 'Month') {
    const from = new Date(Date.UTC(ref.getUTCFullYear(), ref.getUTCMonth(), 1));
    const to   = new Date(Date.UTC(ref.getUTCFullYear(), ref.getUTCMonth() + 1, 0));
    return [fmtUtc(from), fmtUtc(to)];
  }
  if (period === 'Annual') {
    const y = ref.getUTCFullYear();
    return [`${y}-01-01`, `${y}-12-31`];
  }
  throw new Error('Unknown period.');
}

module.exports = {
  title: 'Evidence log and chain of custody',
  supportsPeriod: true,
  allowAllDates: true,
  filters: [
    { name: 'period',         label: 'Period (blank = all / custom)', type: 'select', options: PERIODS },
    { name: 'reference_date', label: 'Reference date', type: 'date' },
    { name: 'date_from',      label: 'Collected from', type: 'date' },
    { name: 'date_to',        label: 'Collected to',   type: 'date' },
    { name: 'case_id',        label: 'Case ID',                     type: 'text' },
    { name: 'collected_by',   label: 'Collecting officer ID',       type: 'text' },
    { name: 'disposition',    label: 'Disposition',                 type: 'select', options: DISPOSITIONS }
  ],
  async run(pool, p) {
    const r = pool.request();
    if (p.period && (p.date_from || p.date_to)) {
      throw new Error('Choose a period or custom dates, not both. Switch to Custom Range to enter start and end dates.');
    }
    let from = p.date_from ? isoDate(p.date_from, 'Collected from') : null;
    let to   = p.date_to   ? isoDate(p.date_to,   'Collected to')   : null;
    if (p.period) {
      [from, to] = resolvePeriodDates(p.period, p.reference_date);
    }
    if (from && to && from > to) throw new Error('The start date is after the end date.');

    // Dates are returned as text so the time of day is kept (the page would show only the date).
    let q = `SELECT evidence_id,
                    case_id,
                    evidence_description              AS description,
                    CONVERT(VARCHAR(19), collected_at, 120) AS collected_at,
                    collected_by_name                 AS collected_by,
                    collected_location,
                    disposition_status                AS disposition,
                    current_holder_name               AS current_holder,
                    step_no,
                    CONVERT(VARCHAR(19), transferred_at, 120) AS transferred_at,
                    from_officer_name                 AS from_officer,
                    to_officer_name                   AS to_officer,
                    authorized_by_name                AS authorized_by,
                    reason
             FROM v_evidence_custody_chain
             WHERE 1 = 1`;

    if (from) {
      r.input('date_from', sql.VarChar(10), from);
      q += ' AND collected_at >= CONVERT(DATE, @date_from, 23)';
    }
    if (to) {
      r.input('date_to', sql.VarChar(10), to);
      q += ' AND collected_at < DATEADD(DAY, 1, CONVERT(DATE, @date_to, 23))';
    }
    if (p.case_id) {
      r.input('case_id', sql.Int, wholeNumber(p.case_id, 'Case ID'));
      q += ' AND case_id = @case_id';
    }
    if (p.collected_by) {
      r.input('collected_by', sql.Int, wholeNumber(p.collected_by, 'Collecting officer ID'));
      q += ' AND collected_by_id = @collected_by';
    }
    if (p.disposition) {
      if (!DISPOSITIONS.includes(p.disposition)) throw new Error('Unknown disposition.');
      r.input('disposition', sql.VarChar(20), p.disposition);
      q += ' AND disposition_status = @disposition';
    }

    q += ' ORDER BY evidence_id, step_no';
    return (await r.query(q)).recordset;
  }
};