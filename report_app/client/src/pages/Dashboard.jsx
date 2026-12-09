import { Card, Table, Pill, useData, Loading, fmtDate } from '../ui';

const Bars = ({ items, label, value }) => {
  const max = Math.max(1, ...items.map(i => i[value] || 0));
  return items.length ? items.map(i => (
    <div className="bar-row" key={i[label]}><span>{i[label]}</span><span className="bar"><i style={{ width: (i[value] / max * 100) + '%' }} /></span><span>{i[value]}</span></div>
  )) : <div className="empty">No data yet.</div>;
};

export default function Dashboard({ user }) {
  const s = useData('/dashboard');
  if (!s.data) return <Loading state={s} />;
  const d = s.data, k = d.kpis;
  const rid = user.role_id;

  const tiles = [
    ['FIRs registered', k.firs],
    ['Open cases', k.open_cases],
    ['Unassigned cases', k.unassigned],
    ['In custody now', k.in_custody],
    ['System flags', k.active_flags]
  ];

  const roleBanner =
    rid === 1 ? 'Administrator view: manage user accounts, police stations, ranks, and officer designations under Admin Management.' :
    rid === 2 ? `SHO Command (${user.station_name}): authorize FIR registration (s.154), assign IOs, forward final reports to SDPO, and resolve station flags.` :
    rid === 3 ? `Investigating Officer (${user.station_name}): record s.161 statements, collect evidence, issue summons, manage arrests, and prepare s.173 final reports.` :
    rid === 4 ? `Evidence Custodian (${user.station_name}): maintain unbroken chain of custody and record evidence dispositions.` :
    rid === 5 ? `Auditor (${user.district_name} District): read-only access across district cases, FIRs, flags, and immutable audit logs.` :
    rid === 6 ? `Reporting Officer / Muharrir (${user.station_name}): record citizen complaints, attach applicable legal sections, and maintain the s.155 Daily Register.` :
    rid === 7 ? `SDPO (${user.sub_division_name}): oversee sub-division stations, review SHO-forwarded s.173 final reports (DSP+), and monitor circle flags.` :
    rid === 8 ? `SP (${user.district_name} District): district-wide visibility across all 10 Lahore stations, JIT approvals, final report reviews, and hotspots.` :
                `DPO / CCPO (${user.district_name} District): full district command overview across 4 sub-divisions and 10 police stations.`;

  return (
    <>
      <Card>
        <div className="case-head">
          <div>
            <b>{user.designation_name || user.role_name}</b> · {user.rank_name} ({user.rank_code}) · {user.branch} Branch
            <div className="muted small">{roleBanner}</div>
          </div>
          <div className="row-actions">
            {rid === 1 && <a className="btn sm" href="#/admin">Open Admin Management</a>}
            {rid === 6 && <a className="btn sm" href="#/incidents">Record New Complaint</a>}
            {rid === 2 && <a className="btn sm" href="#/incidents">Review Complaints / FIRs</a>}
            {rid === 3 && <a className="btn sm" href="#/cases">Open My Cases</a>}
            {[7, 8, 9].includes(rid) && <a className="btn sm" href="#/analytics">Analytics & Hotspots</a>}
          </div>
        </div>
      </Card>

      <div className="grid g5" style={{ marginBottom: 18 }}>
        {tiles.map(([t, n]) => <div className="card kpi" key={t} style={{ marginBottom: 0 }}><small>{t}</small><b>{n}</b></div>)}
      </div>

      {d.flags && d.flags.length > 0 && (
        <Card title="Advisory System Flags (Action Required by Named Designation)" action={<a className="link small" href="#/flags">View all flags</a>}>
          <Table rows={d.flags.slice(0, 6)} cols={[
            { h: 'Severity', f: r => <Pill kind={r.severity === 'Critical' ? 'red' : r.severity === 'High' ? 'amber' : 'green'}>{r.severity}</Pill> },
            { h: 'Flag', k: 'flag_type' },
            { h: 'Action By', f: r => <b>{r.action_designation}</b> },
            { h: 'Station', k: 'station_name' },
            { h: 'Case', f: r => r.case_id ? <a className="link" href={'#/case/' + r.case_id}>Case {r.case_id}</a> : '-' },
            { h: 'Details', k: 'message', cls: 'small' }
          ]} />
        </Card>
      )}

      <div className="grid g2">
        <Card title="Recent FIRs">
          <Table rows={d.recentFirs} cols={[
            { h: 'FIR no', f: r => <b>{r.fir_label}</b> }, { h: 'Station', k: 'station_name' }, { h: 'Offence', k: 'category_name' },
            { h: 'Sections', k: 'sections' },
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
        <Card title="Officer caseload"><Bars items={d.workload} label="full_name" value="open_cases" /></Card>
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
