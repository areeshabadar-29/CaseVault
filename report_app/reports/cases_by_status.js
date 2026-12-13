const sql = require('mssql');

// Report 1: cases by status (Member B).
// Counts the cases OPENED in a period, one row per status. Optional filters: station, crime category, status.
// Choose a period (Day, Week, Month, Bi-weekly, Annual around a reference date) OR type a custom date range, not both.
// Every filter value goes in as a SQL parameter; nothing is joined into the query text.
// The database procedures do the work: sp_report_cases_by_status and sp_report_cases_by_status_period.

const PERIODS = ['Day', 'Week', 'Month', 'Bi-weekly', 'Annual'];
const STATUS_IDS = {                       // lookup rows from dbo.case_statuses (legacy 1..6 + Pakistani lifecycle 7..19)
  'Open Unassigned': 1, 'Open Assigned': 2, 'Under Investigation': 3,
  'On Hold': 4, 'Closed': 5, 'Reopened': 6,
  'Complaint Submitted': 7, 'Under Initial Review': 8, 'FIR Registered': 9,
  'Investigation Assigned': 10, 'Investigation In Progress': 11, 'Suspect Identified': 12,
  'Arrested': 13, 'Awaiting Court Proceedings': 14, 'Bail Granted': 15,
  'Bail Rejected': 16, 'Challan Submitted': 17, 'Untraced': 18,
  'Cancellation Recommended': 19
};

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

module.exports = {
  title: 'Cases by status',
  filters: [
    { name: 'period',         label: 'Period (blank = custom dates)', type: 'select', options: PERIODS },
    { name: 'reference_date', label: 'Reference date (YYYY-MM-DD, default today)', type: 'text' },
    { name: 'date_from',      label: 'Custom from (YYYY-MM-DD)', type: 'text' },
    { name: 'date_to',        label: 'Custom to (YYYY-MM-DD)',   type: 'text' },
    { name: 'station_id',     label: 'Station ID',  type: 'text' },
    { name: 'category_id',    label: 'Crime category ID', type: 'text' },
    { name: 'status',         label: 'Status', type: 'select', options: Object.keys(STATUS_IDS) }
  ],
  async run(pool, p) {
    const r = pool.request();

    r.input('station_id',  sql.Int, p.station_id  ? wholeNumber(p.station_id,  'Station ID')        : null);
    r.input('category_id', sql.Int, p.category_id ? wholeNumber(p.category_id, 'Crime category ID') : null);
    if (p.status && !(p.status in STATUS_IDS)) throw new Error('Unknown status.');
    r.input('status_id',   sql.Int, p.status ? STATUS_IDS[p.status] : null);

    // A period and custom dates together are contradictory, so refuse instead of silently ignoring one.
    // Nothing chosen = this month.
    if (p.period && (p.date_from || p.date_to)) {
      throw new Error('Choose a period or custom dates, not both. Set Period to All to use custom dates.');
    }
    if (p.period || (!p.date_from && !p.date_to)) {
      const period = p.period || 'Month';
      if (!PERIODS.includes(period)) throw new Error('Unknown period.');
      r.input('period', sql.VarChar(10), period);
      r.input('ref', sql.VarChar(10), p.reference_date ? isoDate(p.reference_date, 'Reference date') : null);
      return (await r.query(
        `DECLARE @r DATE = CONVERT(DATE, @ref, 23);
         EXEC dbo.sp_report_cases_by_status_period @period, @r, @station_id, @category_id, @status_id;`
      )).recordset;
    }

    if (!p.date_from || !p.date_to) throw new Error('Enter both a custom start date and end date, or choose a period.');
    const from = isoDate(p.date_from, 'Custom from');
    const to   = isoDate(p.date_to,   'Custom to');
    if (from > to) throw new Error('The start date is after the end date.');
    r.input('f', sql.VarChar(10), from);
    r.input('t', sql.VarChar(10), to);
    return (await r.query(
      `DECLARE @from DATE = CONVERT(DATE, @f, 23), @to DATE = CONVERT(DATE, @t, 23);
       EXEC dbo.sp_report_cases_by_status @from, @to, @station_id, @category_id, @status_id;`
    )).recordset;
  }
};
