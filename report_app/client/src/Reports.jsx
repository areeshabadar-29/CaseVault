import { useEffect, useState } from 'react';

export default function Reports() {
  const [list, setList] = useState([]);
  const [name, setName] = useState('');
  const [meta, setMeta] = useState(null);
  const [params, setParams] = useState({});
  const [rows, setRows] = useState([]);
  const [error, setError] = useState('');

  useEffect(() => {
    fetch('/api/reports').then(r => r.json()).then(l => { setList(l); if (l[0]) setName(l[0].name); });
  }, []);

  const qs = p => new URLSearchParams(Object.entries(p).filter(([, v]) => v !== '')).toString();

  async function run(p) {
    setError('');
    const res = await fetch(`/api/report/${name}?${qs(p)}`);
    const json = await res.json();
    if (!res.ok) { setError(json.error); setRows([]); return; }
    setMeta({ title: json.title, filters: json.filters });
    setRows(json.rows);
  }

  useEffect(() => { if (name) { setParams({}); run({}); } }, [name]);

  const cols = rows.length ? Object.keys(rows[0]) : [];
  const show = v => (v == null ? '' : String(v).replace(/T00:00:00\.000Z$/, ''));

  return (
    <div>
      <div className="toolbar">
        <label>Report{' '}
          <select value={name} onChange={e => setName(e.target.value)}>
            {list.map(r => <option key={r.name} value={r.name}>{r.title}</option>)}
          </select>
        </label>
      </div>

      {meta && (
        <form className="filters" onSubmit={e => { e.preventDefault(); run(params); }}>
          {meta.filters.map(f => (
            <label key={f.name}>{f.label}{' '}
              {f.type === 'select' ? (
                <select value={params[f.name] ?? ''} onChange={e => setParams({ ...params, [f.name]: e.target.value })}>
                  <option value="">All</option>
                  {f.options.map(o => <option key={o} value={o}>{o}</option>)}
                </select>
              ) : (
                <input type={f.type === 'date' ? 'date' : 'text'} value={params[f.name] ?? ''}
                       onChange={e => setParams({ ...params, [f.name]: e.target.value })} />
              )}
            </label>
          ))}
          <button type="submit">Run</button>
          <a className="csv" href={`/report/${name}/csv?${qs(params)}`}>Export CSV</a>
        </form>
      )}

      {error && <p className="error">{error}</p>}
      {!error && !rows.length && <p>No rows.</p>}
      {rows.length > 0 && (
        <div className="table-wrap">
          <table>
            <thead><tr>{cols.map(c => <th key={c}>{c}</th>)}</tr></thead>
            <tbody>{rows.map((r, i) => <tr key={i}>{cols.map(c => <td key={c}>{show(r[c])}</td>)}</tr>)}</tbody>
          </table>
          <p>{rows.length} row(s)</p>
        </div>
      )}
    </div>
  );
}