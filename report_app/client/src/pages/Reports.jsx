import { useEffect, useState } from 'react';
import { api, getToken } from '../api';
import { Card, Table, useData, Loading } from '../ui';

const PRESETS = ['Day', 'Week', 'Bi-weekly', 'Month', 'Annual'];
const PERIOD_FILTER_KEYS = new Set(['period', 'reference_date', 'date_from', 'date_to']);

function todayIso() {
  const d = new Date();
  const y = d.getFullYear();
  const m = String(d.getMonth() + 1).padStart(2, '0');
  const day = String(d.getDate()).padStart(2, '0');
  return `${y}-${m}-${day}`;
}

function addDaysIso(iso, delta) {
  const d = new Date(iso + 'T00:00:00Z');
  d.setUTCDate(d.getUTCDate() + delta);
  return d.toISOString().slice(0, 10);
}

function inclusiveDays(from, to) {
  if (!from || !to) return null;
  const a = new Date(from + 'T00:00:00Z');
  const b = new Date(to + 'T00:00:00Z');
  if (Number.isNaN(a.getTime()) || Number.isNaN(b.getTime())) return null;
  return Math.round((b - a) / 86400000) + 1;
}

function describePeriod(mode, filters) {
  if (mode === 'All') return 'All recorded dates';
  if (mode === 'Custom') {
    const f = filters.date_from, t = filters.date_to;
    if (!f || !t) return 'Custom range: pick both From and To dates';
    const n = inclusiveDays(f, t);
    if (n !== null && n < 1) return `Invalid range (${f} is after ${t})`;
    return `Custom Range (${n} day${n === 1 ? '' : 's'}): ${f} to ${t}`;
  }
  const ref = filters.reference_date || todayIso();
  const d = new Date(ref + 'T00:00:00Z');
  if (mode === 'Day') return `Daily Report (1 day): ${ref}`;
  if (mode === 'Week') {
    const dow = (d.getUTCDay() + 6) % 7;
    const from = addDaysIso(ref, -dow);
    const to = addDaysIso(from, 6);
    return `Weekly Report (7 days, Mon–Sun): ${from} to ${to}`;
  }
  if (mode === 'Bi-weekly') {
    const from = addDaysIso(ref, -13);
    return `Bi-weekly Report (14 days): ${from} to ${ref}`;
  }
  if (mode === 'Month') {
    const from = `${ref.slice(0, 7)}-01`;
    const last = new Date(Date.UTC(d.getUTCFullYear(), d.getUTCMonth() + 1, 0)).toISOString().slice(0, 10);
    const n = inclusiveDays(from, last);
    return `Monthly Report (${n} days): ${from} to ${last}`;
  }
  if (mode === 'Annual') {
    const y = ref.slice(0, 4);
    const n = inclusiveDays(`${y}-01-01`, `${y}-12-31`);
    return `Annual Report (${n} days): ${y}-01-01 to ${y}-12-31`;
  }
  return '';
}

export default function Reports() {
  const list = useData('/reports');
  const [name, setName] = useState('');
  const [mode, setMode] = useState('Month');
  const [filters, setFilters] = useState({ period: 'Month' });
  const [out, setOut] = useState(null);
  const [err, setErr] = useState('');
  const [exporting, setExporting] = useState(false);

  const qs = new URLSearchParams(Object.entries(filters).filter(([, v]) => v)).toString();

  useEffect(() => {
    if (list.data && list.data.length && !name) {
      const first = list.data[0].name;
      setName(first);
      if (first === 'evidence') { setMode('All'); setFilters({}); }
      else if (first === 'workload') { setMode('All'); setFilters({}); }
      else { setMode('Month'); setFilters({ period: 'Month' }); }
    }
  }, [list.data, name]);

  useEffect(() => {
    if (!name) return;
    if (mode === 'Custom' && (!filters.date_from || !filters.date_to)) return;
    api('/report/' + name + (qs ? '?' + qs : ''))
      .then(r => { setOut(r); setErr(''); })
      .catch(e => { setErr(e.message); setOut(null); });
  }, [name, qs, mode, filters.date_from, filters.date_to]);

  function onSelectReport(nextName) {
    setName(nextName);
    setErr('');
    if (nextName === 'evidence' || nextName === 'workload') {
      setMode('All');
      setFilters({});
    } else {
      setMode('Month');
      setFilters({ period: 'Month' });
    }
  }

  function selectMode(nextMode) {
    setMode(nextMode);
    setErr('');
    const kept = Object.fromEntries(Object.entries(filters).filter(([k]) => !PERIOD_FILTER_KEYS.has(k)));
    if (nextMode === 'All') {
      setFilters(kept);
    } else if (nextMode === 'Custom') {
      const to = filters.date_to || todayIso();
      const from = filters.date_from || addDaysIso(to, -15); // default 16-day custom span
      setFilters({ ...kept, date_from: from, date_to: to });
    } else {
      const ref = filters.reference_date || todayIso();
      setFilters({ ...kept, period: nextMode, reference_date: ref });
    }
  }

  async function downloadCsv() {
    setExporting(true);
    setErr('');
    try {
      const r = await fetch('/report/' + name + '/csv' + (qs ? '?' + qs : ''), {
        headers: { Authorization: 'Bearer ' + getToken() }
      });
      if (!r.ok) {
        const txt = await r.text();
        let msg = txt || ('HTTP ' + r.status);
        try { msg = JSON.parse(txt).error || msg; } catch {}
        throw new Error(msg);
      }
      const blob = await r.blob();
      const url = URL.createObjectURL(blob);
      const a = document.createElement('a');
      a.href = url;
      a.download = `${name}_${mode.toLowerCase()}.csv`;
      document.body.appendChild(a);
      a.click();
      a.remove();
      URL.revokeObjectURL(url);
    } catch (e) {
      setErr('CSV export failed: ' + e.message);
    } finally {
      setExporting(false);
    }
  }

  if (!list.data) return <Loading state={list} />;
  const rows = out ? out.rows.map(r => Object.fromEntries(Object.entries(r).map(([k, v]) => [k, typeof v === 'string' && /^\d{4}-\d\d-\d\dT/.test(v) ? v.slice(0, 10) : v]))) : [];
  const cols = rows.length ? Object.keys(rows[0]).map(k => ({ h: k.replace(/_/g, ' '), k })) : [];
  const supportsPeriod = Boolean(out?.supportsPeriod);
  const allowAllDates = Boolean(out?.allowAllDates);
  const extraFilters = out ? out.filters.filter(f => !supportsPeriod || !PERIOD_FILTER_KEYS.has(f.name)) : [];
  const periodModes = [...(allowAllDates ? ['All'] : []), ...PRESETS, 'Custom'];

  return (
    <Card title="Reports" action={
      <select style={{ width: 280 }} value={name} onChange={e => onSelectReport(e.target.value)}>
        {list.data.map(r => <option key={r.name} value={r.name}>{r.title}</option>)}
      </select>}>

      {supportsPeriod && (
        <div style={{ marginBottom: 12, padding: '12px 14px', background: '#F4F7FB', border: '1px solid #D8E2F0', borderRadius: 8 }}>
          <div style={{ display: 'flex', flexWrap: 'wrap', gap: 6, alignItems: 'center', marginBottom: 10 }}>
            <span className="small muted" style={{ fontWeight: 600, marginRight: 4 }}>Report Period:</span>
            {periodModes.map(m => (
              <button
                key={m}
                type="button"
                className={'btn sm ' + (mode === m ? '' : 'ghost')}
                onClick={() => selectMode(m)}>
                {m === 'All' ? 'All Dates' : m === 'Custom' ? 'Custom Range' : m}
              </button>
            ))}
          </div>

          {mode !== 'All' && mode !== 'Custom' && (
            <div className="toolbar" style={{ marginBottom: 6 }}>
              <label style={{ display: 'flex', alignItems: 'center', gap: 6, fontSize: 13 }}>
                <span className="muted">Reference date:</span>
                <input
                  type="date"
                  style={{ width: 'auto' }}
                  value={filters.reference_date || todayIso()}
                  onChange={e => setFilters({ ...filters, period: mode, reference_date: e.target.value })}
                />
              </label>
            </div>
          )}

          {mode === 'Custom' && (
            <div className="toolbar" style={{ marginBottom: 6 }}>
              <label style={{ display: 'flex', alignItems: 'center', gap: 6, fontSize: 13 }}>
                <span className="muted">From:</span>
                <input
                  type="date"
                  style={{ width: 'auto' }}
                  value={filters.date_from || ''}
                  onChange={e => setFilters({ ...filters, date_from: e.target.value })}
                />
              </label>
              <label style={{ display: 'flex', alignItems: 'center', gap: 6, fontSize: 13 }}>
                <span className="muted">To:</span>
                <input
                  type="date"
                  style={{ width: 'auto' }}
                  value={filters.date_to || ''}
                  onChange={e => setFilters({ ...filters, date_to: e.target.value })}
                />
              </label>
            </div>
          )}

          <div className="small" style={{ color: '#112B4F', fontWeight: 600 }}>
            {describePeriod(mode, filters)}
          </div>
        </div>
      )}

      {extraFilters.length > 0 && (
        <div className="toolbar">
          {extraFilters.map(f => f.type === 'select'
            ? <select key={f.name} value={filters[f.name] || ''} onChange={e => setFilters({ ...filters, [f.name]: e.target.value })}><option value="">{f.label}: all</option>{f.options.map(o => <option key={o}>{o}</option>)}</select>
            : <input key={f.name} type={f.type === 'date' ? 'date' : 'text'} placeholder={f.label} value={filters[f.name] || ''} onChange={e => setFilters({ ...filters, [f.name]: e.target.value })} />)}
        </div>
      )}

      {err && <div className="err">{err}</div>}
      {out && <Table rows={rows} cols={cols} empty="No rows for these filters." />}
      {out && (
        <p className="muted small" style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
          <span>{rows.length} row(s).</span>
          <button type="button" className="btn sm ghost" disabled={exporting} onClick={downloadCsv}>
            {exporting ? 'Exporting...' : 'Export CSV'}
          </button>
          <button type="button" className="btn sm ghost" onClick={() => window.print()}>
            Print / Save PDF
          </button>
        </p>
      )}
    </Card>
  );
}
