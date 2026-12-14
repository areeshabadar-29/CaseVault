const sql = require('mssql');

// Report 4: Incidents & FIRs summary by crime category (Member B).
// Counts incidents REPORTED inside a chosen period (Day, Week, Bi-weekly, Month, Annual)
// OR any custom date range (e.g. 16 days from 2026-06-01 to 2026-06-16).
// Calls dbo.sp_report_incidents_summary and dbo.sp_report_incidents_summary_period.

const PERIODS = ['Day', 'Week', 'Bi-weekly', 'Month', 'Annual'];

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
  title: 'Incidents & FIRs by crime category',
  supportsPeriod: true,
  filters: [
    { name: 'period',         label: 'Period (blank = custom range)', type: 'select', options: PERIODS },
    { name: 'reference_date', label: 'Reference date', type: 'date' },
    { name: 'date_from',      label: 'Custom from',    type: 'date' },
    { name: 'date_to',        label: 'Custom to',      type: 'date' },
    { name: 'station_id',     label: 'Station ID',        type: 'text' },
    { name: 'category_id',    label: 'Crime category ID', type: 'text' }
  ],
  async run(pool, p) {
    const r = pool.request();
    r.input('station_id',  sql.Int, p.station_id  ? wholeNumber(p.station_id,  'Station ID')        : null);
    r.input('category_id', sql.Int, p.category_id ? wholeNumber(p.category_id, 'Crime category ID') : null);

    if (p.period && (p.date_from || p.date_to)) {
      throw new Error('Choose a period or custom dates, not both. Switch to Custom Range to enter start and end dates.');
    }
    if (p.period || (!p.date_from && !p.date_to)) {
      const period = p.period || 'Month';
      if (!PERIODS.includes(period)) throw new Error('Unknown period.');
      r.input('period', sql.VarChar(10), period);
      r.input('ref', sql.VarChar(10), p.reference_date ? isoDate(p.reference_date, 'Reference date') : null);
      return (await r.query(
        `DECLARE @r DATE = CONVERT(DATE, @ref, 23);
         EXEC dbo.sp_report_incidents_summary_period @period, @r, @station_id, @category_id;`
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
       EXEC dbo.sp_report_incidents_summary @from, @to, @station_id, @category_id;`
    )).recordset;
  }
};
