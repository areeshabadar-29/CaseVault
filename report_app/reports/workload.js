const sql = require('mssql');

module.exports = {
  title: 'Officer workload',
  filters: [
    { name: 'station_id', label: 'Station ID', type: 'text' },
    { name: 'duty_status', label: 'Duty status', type: 'select',
      options: ['Active', 'On Leave', 'Suspended', 'Retired'] }
  ],
  async run(pool, p) {
    const r = pool.request();
    let q = `SELECT officer_id, full_name, station_name, duty_status,
                    open_cases, primary_cases, support_cases, cover_cases
             FROM v_officer_workload WHERE 1 = 1`;
    if (p.station_id) {
      if (!Number.isInteger(Number(p.station_id))) throw new Error('Station ID must be a whole number.');
      r.input('station_id', sql.Int, Number(p.station_id));
      q += ' AND station_id = @station_id';
    }
    if (p.duty_status) {
      r.input('duty_status', sql.VarChar(20), p.duty_status);
      q += ' AND duty_status = @duty_status';
    }
    q += ' ORDER BY open_cases DESC, full_name';
    return (await r.query(q)).recordset;
  }
};