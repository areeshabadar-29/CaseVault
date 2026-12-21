import { useT } from './i18n';
import { useEffect, useState, useCallback } from 'react';
import { api } from './api';
import VoiceInput from './VoiceInput';
import GpsButton from './GpsButton';

// Stored times are wall-clock values, so they are shown as stored (UTC getters, no time-zone shift).
export const fmtDate = s => s ? new Date(s).toLocaleDateString('en-GB', { day: '2-digit', month: 'short', year: 'numeric', timeZone: 'UTC' }) : '';
export const fmtDT = s => s ? new Date(s).toLocaleString('en-GB', { day: '2-digit', month: 'short', year: 'numeric', hour: '2-digit', minute: '2-digit', hour12: false, timeZone: 'UTC' }) : '';
export const today = () => new Date().toISOString().slice(0, 10);

const TONE = {
  green: ['closed', 'appeared', 'accepted', 'released', 'held', 'ended in time', 'ok', 'solved', 'yes', 'active', 'checked', 'in time'],
  red: ['did not appear', 'overdue', 'rejected', 'ended after the deadline', 'cancelled', 'invalid', 'no', 'on leave'],
  amber: ['issued', 'pending', 'unassigned', 'open unassigned', 'scheduled', 'reported', 'under review', 'adjourned', 'waiting', 'in custody', 'reopened', 'draft', 'prepared', 'within 24 hours'],
  blue: ['under investigation', 'open assigned', 'case opened', 'under remand', 'sent to judicial custody', 'duplicate'],
  grey: ['on hold', 'no investigation required', 'untraced']
};
export function tone(text) {
  const t = String(text || '').toLowerCase();
  for (const [k, list] of Object.entries(TONE)) if (list.some(x => t === x || t.startsWith(x))) return k;
  return 'grey';
}
export const Pill = ({ children, kind }) => {
  const tr = useT();
  return children ? <span className={'pill p-' + (kind || tone(children))}>{typeof children === 'string' ? tr(children) : children}</span> : null;
};

export const Card = ({ title, action, children, className = '' }) => {
  const tr = useT();
  return (
    <section className={'card ' + className}>
      {(title || action) && <div className="card-head">{title && <h3>{tr(title)}</h3>}{action}</div>}
      {children}
    </section>
  );
};

export function Table({ cols, rows, empty = 'Nothing to show yet.', onRow }) {
  const tr = useT();
  if (!rows || !rows.length) return <div className="empty">{tr(empty)}</div>;
  return (
    <div className="table-wrap"><table>
      <thead><tr>{cols.map(c => <th key={c.h}>{tr(c.h)}</th>)}</tr></thead>
      <tbody>{rows.map((r, i) => (
        <tr key={i} className={onRow ? 'click' : ''} onClick={onRow ? () => onRow(r) : undefined}>
          {cols.map(c => <td key={c.h} className={c.cls}>{c.f ? c.f(r) : r[c.k]}</td>)}
        </tr>))}
      </tbody>
    </table></div>
  );
}
// Loads data from the API and re-loads on demand. Pass null/falsy path to skip fetching.
export function useData(path, deps = []) {
  const [state, set] = useState({ data: null, error: '', loading: Boolean(path) });
  const load = useCallback(() => {
    if (!path) { set({ data: null, error: '', loading: false }); return; }
    set(s => ({ ...s, loading: true }));
    api(path).then(d => set({ data: d, error: '', loading: false })).catch(e => set({ data: null, error: e.message, loading: false }));
  }, [path]);
  useEffect(load, [load, ...deps]); // eslint-disable-line react-hooks/exhaustive-deps
  return { ...state, reload: load };
}
export const Loading = ({ state }) => state.loading && !state.data
  ? (
    <div className="card cv-skel-card" aria-busy="true" aria-label="Loading">
      <div className="cv-skel line short" /><div className="cv-skel line" /><div className="cv-skel line" /><div className="cv-skel block" />
    </div>)
  : state.error ? <div className="err">{state.error}</div> : null;
// Generic form dialog. fields: [{name,label,type,options,required,placeholder,hint,voice}]
// type: text | textarea | date | datetime | number | select | checks | gps
export function FormModal({ title, sub, fields, initial = {}, submit = 'Save', onSubmit, onClose }) {
  const tr = useT();
  const [v, setV] = useState(() => { const o = {}; fields.forEach(f => { o[f.name] = initial[f.name] ?? (f.type === 'checks' ? [] : ''); }); return o; });
  const [err, setErr] = useState('');
  const [busy, setBusy] = useState(false);
  const set = (n, val) => setV(x => ({ ...x, [n]: val }));
  const append = (n, t) => setV(x => ({ ...x, [n]: x[n] ? x[n] + ' ' + t : t }));
  async function go(e) {
    e.preventDefault(); setErr(''); setBusy(true);
    try { await onSubmit(v); onClose(true); } catch (ex) { setErr(ex.message); setBusy(false); }
  }
  return (
    <div className="scrim" onMouseDown={e => e.target === e.currentTarget && onClose(false)}>
      <form className="modal" onSubmit={go}>
        <h3>{tr(title)}</h3>{sub && <div className="sub">{tr(sub)}</div>}
        {fields.map(f => (
          <label className="f" key={f.name}>{tr(f.label)}{f.required && ' *'}
            <span className="ctl">
              {f.type === 'textarea' ? (
                <>
                  <textarea value={v[f.name]} placeholder={f.placeholder} required={f.required} onChange={e => set(f.name, e.target.value)} />
                  {f.voice && <VoiceInput onText={t => append(f.name, t)} />}
                </>)
              : f.type === 'gps' ? <GpsButton onFix={g => setV(x => ({ ...x, latitude: g.lat, longitude: g.lng }))} />
              : f.type === 'select' ? (
                <select value={v[f.name]} required={f.required} onChange={e => set(f.name, e.target.value)}>
                  <option value="">{tr(f.placeholder || 'Choose...')}</option>
                  {f.options.map(o => <option key={o.value} value={o.value}>{o.label}</option>)}
                </select>)
              : f.type === 'checks' ? (
                <span>{f.options.map(o => (
                  <span className="check" key={o.value}>
                    <input type="checkbox" checked={v[f.name].includes(o.value)}
                      onChange={e => set(f.name, e.target.checked ? [...v[f.name], o.value] : v[f.name].filter(x => x !== o.value))} />
                    <span>{o.label}</span>
                  </span>))}</span>)
              : <input type={f.type === 'datetime' ? 'datetime-local' : f.type || 'text'} value={v[f.name]} placeholder={f.placeholder}
                  required={f.required} onChange={e => set(f.name, e.target.value)} />}
            </span>
            {f.hint && <span className="small muted" style={{ textTransform: 'none', letterSpacing: 0, fontWeight: 400 }}>{f.hint}</span>}
          </label>))}
        {err && <div className="err">{err}</div>}
        <div className="foot">
          <button type="button" className="btn ghost" onClick={() => onClose(false)}>{tr('Cancel')}</button>
          <button className="btn" disabled={busy}>{busy ? tr('Saving...') : tr(submit)}</button>
        </div>
      </form>
    </div>
  );
}

export function Confirm({ title, text, onYes, onClose }) {
  return <FormModal title={title} sub={text} fields={[]} submit="Confirm" onSubmit={onYes} onClose={onClose} />;
}