import { Card, Table, Pill, useData, Loading, fmtDate } from '../ui';

const Bars = ({ items, label, value }) => {
  const max = Math.max(1, ...items.map(i => i[value]));
  return items.length ? items.map(i => (
    <div className="bar-row" key={i[label]}><span>{i[label]}</span><span className="bar"><i style={{ width: (i[value] / max * 100) + '%' }} /></span><span>{i[value]}</span></div>
  )) : <div className="empty">No data yet.</div>;
};

export default function Dashboard() {
  const s = useData('/dashboard');
  if (!s.data) return <Loading state={s} />;
  const d = s.data, k = d.kpis;
  const tiles = [['FIRs registered', k.firs], ['Open cases', k.open_cases], ['Summons pending', k.summons_pending], ['In custody now', k.in_custody], ['Unassigned cases', k.unassigned]];
  return (
    <>
      <div className="grid g5" style={{ marginBottom: 18 }}>
        {tiles.map(([t, n]) => <div className="card kpi" key={t} style={{ marginBottom: 0 }}><small>{t}</small><b>{n}</b></div>)}
      </div>
      <div className="grid g2">
        <Card title="Recent FIRs">
          <Table rows={d.recentFirs} cols={[
            { h: 'FIR no', f: r => <b>{r.fir_label}</b> }, { h: 'Offence', k: 'category_name' }, { h: 'Sections', k: 'sections' },
            { h: 'Registered', f: r => fmtDate(r.registered_at) },
            { h: 'Case', f: r => r.case_id ? <a className="link" href={'#/case/' + r.case_id}>Case {r.case_id}</a> : '' },
            { h: 'Status', f: r => <Pill>{r.case_status}</Pill> }]} />
        </Card>
        <Card title="Incidents by crime category"><Bars items={d.byCategory} label="category_name" value="incident_count" /></Card>
      </div>
      <div className="grid g3">
        <Card title="Summons due">
          <Table rows={d.summonsDue} empty="No summons waiting." cols={[
            { h: 'Person', f: r => <span>{r.full_name} <span className="muted small">({r.role_in_case})</span></span> },
            { h: 'Appear by', f: r => <Pill kind={r.days_left < 0 ? 'red' : 'amber'}>{r.days_left < 0 ? 'Overdue' : fmtDate(r.appear_by)}</Pill> },
            { h: 'Called', f: r => r.times_called + '×' }]} />
        </Card>
        <Card title="Officer workload"><Bars items={d.workload} label="full_name" value="open_cases" /></Card>
        <Card title="Custody and court">
          {d.custodyAlerts.map(c => (
            <p key={c.custody_id} style={{ margin: '0 0 8px' }}><b>{c.full_name}</b> <span className="muted small">case {c.case_id}</span> <Pill>{c.deadline_state}</Pill></p>))}
          {d.hearings.map(h => (
            <p key={h.hearing_id} style={{ margin: '0 0 8px' }}><b>{fmtDate(h.hearing_date)}</b> {h.purpose} <span className="muted small">case {h.case_id}, {h.court_name}</span></p>))}
          {!d.custodyAlerts.length && !d.hearings.length && <div className="empty">Nothing due.</div>}
        </Card>
      </div>
    </>
  );
}
