import { useEffect, useState } from 'react';
import { api, getToken } from '../api';
import { Card, Table, useData, Loading } from '../ui';

export default function Reports() {
  const list = useData('/reports');
  const [name, setName] = useState('');
  const [filters, setFilters] = useState({});
  const [out, setOut] = useState(null);
  const [err, setErr] = useState('');
  const [exporting, setExporting] = useState(false);

  const qs = new URLSearchParams(Object.entries(filters).filter(([, v]) => v)).toString();

  useEffect(() => { if (list.data && list.data.length && !name) setName(list.data[0].name); }, [list.data, name]);
  useEffect(() => {
    if (!name) return;
    api('/report/' + name + (qs ? '?' + qs : '')).then(r => { setOut(r); setErr(''); }).catch(e => { setErr(e.message); setOut(null); });
  }, [name, qs]);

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
      a.download = name + '.csv';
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
  return (
    <Card title="Reports" action={
      <select style={{ width: 240 }} value={name} onChange={e => { setName(e.target.value); setFilters({}); }}>
        {list.data.map(r => <option key={r.name} value={r.name}>{r.title}</option>)}
      </select>}>
      {out && out.filters.length > 0 && (
        <div className="toolbar">
          {out.filters.map(f => f.type === 'select'
            ? <select key={f.name} value={filters[f.name] || ''} onChange={e => setFilters({ ...filters, [f.name]: e.target.value })}><option value="">{f.label}: all</option>{f.options.map(o => <option key={o}>{o}</option>)}</select>
            : <input key={f.name} placeholder={f.label} value={filters[f.name] || ''} onChange={e => setFilters({ ...filters, [f.name]: e.target.value })} />)}
        </div>)}
      {err && <div className="err">{err}</div>}
      {out && <Table rows={rows} cols={cols} empty="No rows for these filters." />}
      {out && (
        <p className="muted small" style={{ display: 'flex', alignItems: 'center', gap: 12 }}>
          <span>{rows.length} row(s).</span>
          <button type="button" className="btn sm ghost" disabled={exporting} onClick={downloadCsv}>
            {exporting ? 'Exporting...' : 'Export CSV'}
          </button>
        </p>
      )}
    </Card>
  );
}
