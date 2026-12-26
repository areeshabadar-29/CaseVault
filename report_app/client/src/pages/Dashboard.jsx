import { T } from '../i18n';
import { useState } from 'react';
import { api } from '../api';
import { Card, Table, Pill, FormModal, Confirm, useData, Loading, fmtDate, fmtDT } from '../ui';
import { ReportIncidentModal } from './Incidents';
import { CnicCheck } from './WarrantsPO';
import { PfsaQueue } from './PfsaPanel';
import PrintDocuments from '../PrintDocuments';

const Bars = ({ items, label, value }) => {
  const max = Math.max(1, ...items.map(i => i[value] || 0));
  return items.length ? items.map(i => (
    <div className="bar-row" key={i[label]}>
      <span>{i[label]}</span>
      <span className="bar"><i style={{ width: (i[value] / max * 100) + '%' }} /></span>
      <span>{i[value]}</span>
    </div>
  )) : <div className="empty">No data yet.</div>;
};

const opts = (list, v, l) => (list || []).map(x => ({ value: x[v], label: typeof l === 'function' ? l(x) : x[l] }));

function PendingTransfersCard({ officers, boardLabel, onDecided }) {
  const q = useData('/transfers/pending');
  const [active, setActive] = useState(null);
  const [recActive, setRecActive] = useState(null);
  const rows = q.data || [];
  const actionable = rows.filter(r => r.can_recommend || r.can_decide);

  return (
    <>
      <Card
        title={`Article 18A Standing Board & Transfer Queue (${actionable.length} actionable / ${rows.length} pending)`}
        action={<Pill kind={actionable.length > 0 ? 'amber' : 'green'}>{boardLabel}</Pill>}
      >
        {q.loading && !q.data ? <div className="empty">Loading Art. 18A queue...</div> : (
          <Table
            rows={rows}
            empty="No pending Article 18A Change of Investigation petitions."
            cols={[
              { h: 'Case / FIR', f: r => <span><a className="link" href={'#/case/' + r.case_id}><b>Case {r.case_id}</b></a><div className="muted small">{r.fir_label ? `FIR ${r.fir_label}` : r.category_name}</div></span> },
              { h: 'Station', k: 'station_name' },
              { h: 'Tier & Standing Board', f: r => (
                <span>
                  <b>Tier #{r.transfer_number}</b> <Pill kind={r.transfer_number === 3 ? 'red' : r.transfer_number === 2 ? 'amber' : 'blue'}>{r.board_name || r.board_level}</Pill>
                  {r.chairperson_name && <div className="muted small">Chair: {r.chairperson_name} · Members: {r.member_1_name}, {r.member_2_name}</div>}
                  {r.due_by_date && <div className="small">{r.is_overdue ? <Pill kind="red">OVERDUE ({fmtDate(r.due_by_date)})</Pill> : `Due ${fmtDate(r.due_by_date)} (${r.statutory_days || 7}d)`}</div>}
                </span>
              ) },
              { h: 'Board Recommendation', f: r => r.board_recommendation
                ? <span><Pill kind={r.board_recommendation === 'Recommend Approve' ? 'green' : 'red'}>{r.board_recommendation}</Pill><div className="muted small">{r.board_recommended_by_name}</div></span>
                : <Pill kind="amber">Awaiting Board Deliberation</Pill> },
              { h: 'Outgoing → Proposed IO', f: r => <span>{r.from_officer_name || 'Unassigned'} ({r.from_officer_rank || '-'}) → <b>{r.to_officer_name || 'Select on approval'}</b></span> },
              { h: '', f: r => (
                <div className="row-actions">
                  {r.can_recommend && <button className="btn sm" onClick={() => setRecActive(r)}>Record Recommendation</button>}
                  {r.can_decide && <button className="btn sm gold" onClick={() => setActive(r)}>Final Order ({r.competent_authority_role})</button>}
                  {!r.can_recommend && !r.can_decide && <span className="muted small">{r.board_recommendation ? `Awaiting ${r.competent_authority_title || r.competent_authority_role}` : `Awaiting ${r.board_name || r.board_level}`}</span>}
                </div>
              ) }
            ]}
          />
        )}
      </Card>
      {recActive && (
        <FormModal
          title={`Standing Board Recommendation — Case ${recActive.case_id} (Tier #${recActive.transfer_number})`}
          sub={`${recActive.board_name || recActive.board_level} · Chair: ${recActive.chairperson_name}. Written board recommendation is required before ${recActive.competent_authority_title || recActive.competent_authority_role} issues the final speaking order.`}
          submit="Record Recommendation"
          initial={{ recommendation: 'Recommend Approve' }}
          fields={[
            { name: 'recommendation', label: 'Standing Board Recommendation', type: 'select', required: true,
              options: [{ value: 'Recommend Approve', label: 'Recommend Approve — Transfer Investigation' }, { value: 'Recommend Reject', label: 'Recommend Reject — Retain Current IO' }] },
            { name: 'recommendation_note', label: 'Written Standing Board Findings *', type: 'textarea', required: true }
          ]}
          onSubmit={v => api('/transfers/' + recActive.transfer_id + '/recommend', { method: 'POST', body: v })}
          onClose={ok => { setRecActive(null); if (ok) { q.reload(); onDecided && onDecided(); } }}
        />
      )}
      {active && (
        <FormModal
          title={`Competent Authority Speaking Order — Case ${active.case_id} (Tier #${active.transfer_number})`}
          sub={`Authority: ${active.competent_authority_title || active.competent_authority_role} · Board recommended: ${active.board_recommendation}. Incoming IO rank must be >= outgoing IO rank.`}
          submit="Issue Final Order"
          initial={{ decision: 'Approved', to_officer_id: active.to_officer_id || '' }}
          fields={[
            { name: 'decision', label: 'Final Speaking Order', type: 'select', required: true,
              options: [{ value: 'Approved', label: 'Approved — Atomically Transfer Primary IO' }, { value: 'Rejected', label: 'Rejected — Retain Current IO' }] },
            { name: 'to_officer_id', label: 'Incoming Primary IO (required if Approved; rank >= outgoing IO)', type: 'select',
              options: opts((officers || []).filter(o => o.duty_status === 'Active' && o.rank_level >= 3 && o.officer_id !== active.from_officer_id), 'officer_id', o => `${o.full_name} (${o.rank_code} · ${o.branch} · ${o.station_name})`) },
            { name: 'decision_note', label: 'Official Speaking Order & Written Reasons *', type: 'textarea', required: true }
          ]}
          onSubmit={v => api('/transfers/' + active.transfer_id + '/decide', { method: 'POST', body: v })}
          onClose={ok => { setActive(null); if (ok) { q.reload(); onDecided && onDecided(); } }}
        />
      )}
    </>
  );
}

function ChallanSlaWidget() {
  const s = useData('/analytics/challan-sla');
  const [view, setView] = useState('delayed');
  if (!s.data) return s.error ? null : <Card title="14-Day Challan SLA Compliance Scorecard (CrPC s.173)"><div className="empty">Loading SLA scorecard...</div></Card>;

  const d = s.data;
  const sm = d.summary || {};
  const pct = sm.submitted_on_time_pct != null ? sm.submitted_on_time_pct : (sm.compliance_pct || 0);
  const pctTone = pct >= 70 ? 'green' : pct >= 40 ? 'amber' : 'red';
  const bandTone = code => (
    code === 'SUBMITTED_ON_TIME' ? 'green'
    : code === 'OPEN_ON_TRACK' ? 'blue'
    : code === 'OVERDUE' ? 'red'
    : 'amber'
  );
  const showDivs = d.scope === 'District' || d.scope === 'Province';
  const unitRows = showDivs ? (d.by_division || []) : (d.by_station || []);

  return (
    <Card
      title={`14-Day Challan SLA Compliance Scorecard (CrPC s.173 · ${d.scope} Scope)`}
      action={
        <div className="row-actions">
          <Pill kind={pctTone}>
            {sm.submitted_on_time_pct != null ? `Submitted On-Time: ${sm.submitted_on_time_pct}%` : `SLA Compliance: ${sm.compliance_pct}%`}
          </Pill>
          <button type="button" className={'btn sm ' + (view === 'delayed' ? '' : 'ghost')} onClick={() => setView('delayed')}>
            Delayed ({(d.top_delayed_cases || []).length})
          </button>
          <button type="button" className={'btn sm ' + (view === 'units' ? '' : 'ghost')} onClick={() => setView('units')}>
            {showDivs ? 'By Division' : 'By Station'} ({unitRows.length})
          </button>
          <button type="button" className={'btn sm ' + (view === 'ios' ? '' : 'ghost')} onClick={() => setView('ios')}>
            Per-IO Rates ({(d.io_rates || []).length})
          </button>
        </div>
      }
    >
      <div className="cv-sla-grid">
        <div className="cv-sla-box sla-green">
          <small>Filed in Court On Time (≤14d)</small>
          <b>{sm.submitted_on_time || 0}</b>
        </div>
        <div className="cv-sla-box sla-blue">
          <small>Prosecutor Scrutiny / Open ≤14d</small>
          <b>{(sm.under_prosecution || 0) + (sm.open_on_track || 0)}</b>
        </div>
        <div className="cv-sla-box sla-amber">
          <small>Interim (15–17d) / Returned</small>
          <b>{(sm.interim_window || 0) + (sm.returned_prosecutor || 0)}</b>
        </div>
        <div className="cv-sla-box sla-orange">
          <small>Filed in Court Late (&gt;14d)</small>
          <b>{sm.submitted_late || 0}</b>
        </div>
        <div className="cv-sla-box sla-red">
          <small>Overdue (&gt;17d Unfiled)</small>
          <b>{sm.overdue || 0}</b>
        </div>
      </div>

      <div className="cv-sla-bar-wrap">
        <div className="small muted" style={{ display: 'flex', justifyContent: 'space-between', marginBottom: 4 }}>
          <span>Total FIR Cases Tracked: <b>{sm.total_cases || 0}</b> · Actually Filed in Court: <b>{sm.submitted_total || 0}</b> · Under Prosecutor Scrutiny: <b>{sm.under_prosecution || 0}</b></span>
          <span>Overall On-Track + On-Time: <b>{sm.compliance_pct || 0}%</b></span>
        </div>
        <div className="cv-sla-bar">
          <i className={`sla-fill-${pctTone}`} style={{ width: `${Math.min(100, Math.max(0, pct))}%` }} />
        </div>
      </div>

      {view === 'delayed' && (
        <Table
          rows={d.top_delayed_cases || []}
          empty="Zero overdue or delayed FIR cases in this scope."
          cols={[
            { h: 'Case / FIR', f: r => <span><a className="link" href={'#/case/' + r.case_id}><b>Case {r.case_id}</b></a><div className="muted small">FIR {r.fir_label}</div></span> },
            { h: 'Station', f: r => <span>{r.station_name}<div className="muted small">{r.division_name}</div></span> },
            { h: 'Offence', k: 'category_name' },
            { h: 'Primary IO', k: 'primary_officer' },
            { h: 'Days Since FIR', f: r => <Pill kind={r.days_since_fir > 17 ? 'red' : 'amber'}>{r.days_since_fir}d</Pill> },
            { h: 'SLA Band', f: r => <Pill kind={bandTone(r.sla_code)}>{r.sla_band}</Pill> }
          ]}
        />
      )}

      {view === 'units' && (
        <Table
          rows={unitRows}
          empty="No division or station SLA data yet."
          cols={[
            { h: showDivs ? 'Division' : 'Police Station', f: r => <b>{showDivs ? r.division_name : r.station_name}</b> },
            { h: 'FIR Cases', k: 'total_cases' },
            { h: 'On Time (≤14d)', f: r => <Pill kind="green">{r.submitted_on_time}</Pill> },
            { h: 'Submitted Late', f: r => <Pill kind="amber">{r.submitted_late}</Pill> },
            { h: 'Interim (15–17d)', k: 'interim_window' },
            { h: 'Overdue (>17d)', f: r => <Pill kind={r.overdue > 0 ? 'red' : 'green'}>{r.overdue}</Pill> },
            { h: 'Submitted On-Time %', f: r => {
              const v = r.submitted_on_time_pct != null ? r.submitted_on_time_pct : r.compliance_pct;
              return <Pill kind={v >= 70 ? 'green' : v >= 40 ? 'amber' : 'red'}>{v}%</Pill>;
            } }
          ]}
        />
      )}

      {view === 'ios' && (
        <Table
          rows={d.io_rates || []}
          empty="No Investigation Officer SLA records in scope."
          cols={[
            { h: 'Investigation Officer', f: r => <span><b>{r.officer_name}</b> <span className="muted small">({r.rank_code})</span></span> },
            { h: 'Station', k: 'station_name' },
            { h: 'FIR Cases', k: 'total_cases' },
            { h: 'On Time (≤14d)', f: r => <Pill kind="green">{r.submitted_on_time}</Pill> },
            { h: 'Late (>14d)', k: 'submitted_late' },
            { h: 'Overdue Open', f: r => <Pill kind={r.overdue > 0 ? 'red' : 'green'}>{r.overdue}</Pill> },
            { h: 'On-Time Rate', f: r => <Pill kind={r.on_time_rate_pct >= 70 ? 'green' : r.on_time_rate_pct >= 40 ? 'amber' : 'red'}>{r.on_time_rate_pct}%</Pill> }
          ]}
        />
      )}
    </Card>
  );
}

export default function Dashboard({ user, perms, activePosition, positions }) {
  const s = useData('/dashboard');
  const lk = useData('/lookups');
  const [modal, setModal] = useState(null);
  const [printCustodyId, setPrintCustodyId] = useState(null);
  const [msg, setMsg] = useState('');

  if (!s.data || !lk.data) return <Loading state={s.error ? s : lk} />;
  const d = s.data, k = d.kpis, L = lk.data;
  const code = activePosition?.short_code || user.designation_code || '';
  const has = c => Boolean(perms && perms.has(c));

  const done = (ok, text) => {
    setModal(null);
    if (ok) { setMsg(text || 'Saved.'); s.reload(); }
  };

  const stationAreas = (L.areas || []).filter(a => a.station_id === user.station_id);
  const stationSuspects = (L.suspects || []).filter(x => x.station_id === user.station_id);

  const HeaderCard = ({ subtitle, actions }) => (
    <Card>
      <div className="case-head">
        <div>
          <b>{activePosition?.designation_name || user.designation_name || user.role_name}</b> · {user.rank_name} ({user.rank_code}) · {user.branch} Branch
          <div className="muted small">{subtitle}</div>
          {positions?.length > 1 && (
            <div className="small" style={{ marginTop: 4, color: '#8A5A00' }}>
              Dual posting active ({positions.map(x => x.designation_name).join(' + ')}). Use the Position switcher in the top bar to toggle workspaces.
            </div>
          )}
        </div>
        {actions && <div className="row-actions">{actions}</div>}
      </div>
    </Card>
  );

  // ---- 1. FRONT DESK OFFICER (Constable / HC) ----
  if (code === 'FDO') {
    const mine = d.myReportedIncidents || [];
    return (
      <>
        {msg && <div className="ok">{msg}</div>}
        <HeaderCard
          subtitle={`Front Desk (${user.station_name}): receive citizen complaints and track their review status. No case files or custody access.`}
          actions={has('incident.report') && <button className="btn gold" style={{ padding: '12px 22px', fontSize: 16 }} onClick={() => setModal({ k: 'report' })}>+ Report Incident</button>}
        />
        <div className="grid g2">
          <Card title={`My Reported Complaints (${mine.length})`} action={<a className="link small" href="#/incidents">Open Complaints list</a>}>
            <Table rows={mine} empty="No complaints reported yet. Click '+ Report Incident' to log one." cols={[
              { h: '#', f: r => <b>#{r.incident_id}</b> },
              { h: 'Offence', k: 'category_name' },
              { h: 'Area & Address', f: r => <span>{r.address}<div className="muted small">{r.area_name}</div></span> },
              { h: 'Complainant', f: r => r.complainant || <span className="muted">Anonymous</span> },
              { h: 'Reported', f: r => fmtDT(r.reported_at) },
              { h: 'Live Status', f: r => <span><Pill>{r.status_name}</Pill>{r.fir_label && r.fir_label !== '/' ? <div className="small">FIR {r.fir_label}</div> : ''}</span> }
            ]} />
          </Card>
          <Card title="Complainant Intake Checklist (Punjab Police Front Desk)">
            <ul style={{ margin: 0, paddingLeft: 18, lineHeight: 1.8 }}>
              <li><b>Identity & CNIC:</b> Record complainant name and 13-digit CNIC (existing CNIC automatically links prior record). Anonymous complaints are permitted.</li>
              <li><b>Exact Time & Place:</b> Confirm occurrence date/time (cannot be in the future) and nearest landmark within {user.station_name} jurisdiction.</li>
              <li><b>Crime Type:</b> Select accurate offence category; never promise FIR registration — SHO authorizes FIRs under CrPC s.154.</li>
              <li><b>Urgent Life / Safety Risk:</b> Immediately alert the shift Duty Officer or SHO if suspects are fleeing or injury requires MLC.</li>
              <li><b>Receipt:</b> Give the citizen the incident number so they can track status.</li>
            </ul>
          </Card>
        </div>
        {modal?.k === 'report' && <ReportIncidentModal user={user} lookups={L} onClose={(ok, id) => done(ok, `Incident #${id} reported to ${user.station_name} front desk.`)} />}
      </>
    );
  }

  // ---- 2. STATION CLERK / MOHARRIR (Head Constable+) ----
  if (code === 'MOHARRIR') {
    const firs = d.firsAwaitingRegister || [];
    const pendingFirs = firs.filter(x => !x.register_recorded_at);
    const props = d.propertyRecords || [];
    return (
      <>
        {msg && <div className="ok">{msg}</div>}
        <HeaderCard
          subtitle={`Station Clerk / Moharrir (${user.station_name}): maintain the Daily Diary (Roznamcha s.155), FIR Register Book (post-SHO approval), and Register No. XIX Property Store.`}
          actions={<>
            {has('register.daily') && <button className="btn sm" onClick={() => setModal({ k: 'daily' })}>+ Daily Register (s.155)</button>}
            {has('property.record') && <button className="btn sm gold" onClick={() => setModal({ k: 'property' })}>+ Record Property</button>}
            {has('incident.report') && <button className="btn sm ghost" onClick={() => setModal({ k: 'report' })}>+ Report Incident</button>}
          </>}
        />
        <div className="grid g3" style={{ marginBottom: 18 }}>
          <div className="card kpi" style={{ marginBottom: 0 }}><small><T>FIRs awaiting register book</T></small><b>{pendingFirs.length}</b></div>
          <div className="card kpi" style={{ marginBottom: 0 }}><small><T>Total station FIRs</T></small><b>{firs.length}</b></div>
          <div className="card kpi" style={{ marginBottom: 0 }}><small><T>Property items recorded</T></small><b>{props.length}</b></div>
        </div>
        <Card title="FIR Register Book Queue (Approved by SHO — Awaiting Moharrir Entry)" action={<a className="link small" href="#/fir">Full FIR Register</a>}>
          <Table rows={firs} empty="No station FIRs yet." cols={[
            { h: 'FIR', f: r => <b>{r.fir_label}</b> },
            { h: 'Offence', k: 'category_name' },
            { h: 'Registered', f: r => fmtDT(r.registered_at) },
            { h: 'Register Book No', f: r => r.register_book_no ? <Pill kind="green">{r.register_book_no}</Pill> : <Pill kind="amber">Pending Entry</Pill> },
            { h: '', f: r => (!r.register_recorded_at && has('fir.record_register')) ? <button className="btn sm" onClick={() => setModal({ k: 'firBook', row: r })}>Enter in Book</button> : '' }
          ]} />
        </Card>
        <Card title="Police & Case Property Register (Register No. XIX)">
          <Table rows={props} empty="No property items recorded." cols={[
            { h: 'Malkhana No', f: r => <b>{r.malkhana_no}</b> },
            { h: 'Type', f: r => <Pill>{r.property_type}</Pill> },
            { h: 'Description', k: 'item_description' },
            { h: 'Qty', k: 'quantity' },
            { h: 'Case', f: r => r.case_id ? `Case ${r.case_id}` : '-' },
            { h: 'Status', f: r => <Pill kind="green">{r.status}</Pill> },
            { h: 'Recorded', f: r => fmtDT(r.recorded_at) }
          ]} />
        </Card>
        {modal?.k === 'firBook' && (
          <FormModal title={`Enter FIR ${modal.row.fir_label} in Register Book`} sub="Records physical register book entry after SHO authorization." submit="Save Register Entry"
            initial={{ register_book_no: `FIR-REG-${new Date().getFullYear()}-${String(modal.row.fir_id).padStart(3, '0')}` }}
            fields={[{ name: 'register_book_no', label: 'FIR Register Book Entry No *', required: true }]}
            onSubmit={v => api('/fir/' + modal.row.fir_id + '/register-entry', { method: 'POST', body: v })}
            onClose={ok => done(ok, `FIR ${modal.row.fir_label} entered in Register Book.`)} />
        )}
        {modal?.k === 'daily' && (
          <FormModal title="Record Daily Register / s.155 Entry (Roznamcha)" sub={`Non-cognizable report or daily station diary entry for ${user.station_name}.`} submit="Save Entry"
            initial={{ occurred_at: new Date(Date.now() - 1800000).toISOString().slice(0, 16) }}
            fields={[
              { name: 'category_id', label: 'Category', type: 'select', required: true, options: opts(L.categories, 'category_id', 'category_name') },
              { name: 'area_id', label: 'Area', type: 'select', required: true, options: opts(stationAreas.length ? stationAreas : L.areas, 'area_id', 'area_name') },
              { name: 'address', label: 'Address / Location', required: true },
              { name: 'occurred_at', label: 'Time Occurred', type: 'datetime', required: true },
              { name: 'reason', label: 'Diary Summary / s.155 Magistrate Referral Note *', type: 'textarea', required: true }
            ]}
            onSubmit={v => api('/register', { method: 'POST', body: v })}
            onClose={ok => done(ok, 'Daily register (s.155) entry saved.')} />
        )}
        {modal?.k === 'property' && (
          <FormModal title="Record Police / Case Property (Register No. XIX)" sub={`Station: ${user.station_name}`} submit="Record Property"
            initial={{ quantity: 1, property_type: 'Case Property' }}
            fields={[
              { name: 'malkhana_no', label: 'Malkhana Register No *', required: true, placeholder: 'e.g. MK-GB-2026-010' },
              { name: 'property_type', label: 'Property Type', type: 'select', required: true, options: ['Case Property', 'Police Store', 'Unclaimed', 'Stolen Recovered'].map(x => ({ value: x, label: x })) },
              { name: 'item_description', label: 'Item Description *', type: 'textarea', required: true },
              { name: 'quantity', label: 'Quantity', type: 'number', required: true },
              { name: 'case_id', label: 'Linked Case ID (optional)', type: 'number' }
            ]}
            onSubmit={v => api('/property', { method: 'POST', body: v })}
            onClose={ok => done(ok, 'Property record added to Register No. XIX.')} />
        )}
        {modal?.k === 'report' && <ReportIncidentModal user={user} lookups={L} onClose={(ok, id) => done(ok, `Incident #${id} reported.`)} />}
      </>
    );
  }

  // ---- 3. DUTY OFFICER (Constable+ per shift; CANNOT register FIR) ----
  if (code === 'DO') {
    const todayInc = d.todayIncidents || [];
    const hourCounts = Object.values(todayInc.reduce((acc, x) => {
      const h = `${String(x.report_hour).padStart(2, '0')}:00`;
      acc[h] = acc[h] || { hour: h, count: 0 };
      acc[h].count += 1;
      return acc;
    }, {})).sort((a, b) => a.hour.localeCompare(b.hour));
    const urgentList = todayInc.filter(x => x.is_urgent);

    return (
      <>
        {msg && <div className="ok">{msg}</div>}
        <HeaderCard
          subtitle={`Shift Duty Officer (${user.station_name}): monitor today's incidents by hour, flag urgent matters to the SHO, and maintain shift handover notes. Cannot register FIRs.`}
          actions={<>
            {has('incident.report') && <button className="btn gold sm" onClick={() => setModal({ k: 'report' })}>+ Report Incident</button>}
            {has('shift.handover') && <button className="btn sm" onClick={() => setModal({ k: 'handover' })}>+ Shift Handover Note</button>}
          </>}
        />
        <div className="grid g3" style={{ marginBottom: 18 }}>
          <div className="card kpi" style={{ marginBottom: 0 }}><small><T>Today's incidents</T></small><b>{todayInc.length}</b></div>
          <div className="card kpi" style={{ marginBottom: 0 }}><small><T>Urgent flagged to SHO</T></small><b>{urgentList.length}</b></div>
          <div className="card kpi" style={{ marginBottom: 0 }}><small><T>Recent handover notes</T></small><b>{(d.handoverNotes || []).length}</b></div>
        </div>
        <div className="grid g2">
          <Card title="Today's Station Incidents">
            <Table rows={todayInc} empty="No incidents reported today yet." cols={[
              { h: '#', f: r => <span><b>#{r.incident_id}</b> {r.is_urgent ? <Pill kind="red">URGENT</Pill> : ''}</span> },
              { h: 'Time', f: r => fmtDT(r.reported_at) },
              { h: 'Offence', k: 'category_name' },
              { h: 'Location', k: 'address' },
              { h: 'Status', f: r => <Pill>{r.status_name}</Pill> },
              { h: '', f: r => (!r.is_urgent && has('incident.forward_urgent')) ? <button className="btn sm gold" onClick={() => setModal({ k: 'urgent', row: r })}>Forward to SHO</button> : (r.urgent_note || '') }
            ]} />
          </Card>
          <Card title="Today's Incidents by Hour">
            <Bars items={hourCounts} label="hour" value="count" />
          </Card>
        </div>
        <Card title="Shift Handover Notes">
          <Table rows={d.handoverNotes || []} empty="No shift handover notes yet." cols={[
            { h: 'Shift', f: r => <Pill>{r.shift_name}</Pill> },
            { h: 'Date', f: r => fmtDate(r.handover_date) },
            { h: 'Officer', k: 'officer_name' },
            { h: 'Note', k: 'note' }
          ]} />
        </Card>
        {modal?.k === 'report' && <ReportIncidentModal user={user} lookups={L} onClose={(ok, id) => done(ok, `Incident #${id} reported on shift.`)} />}
        {modal?.k === 'urgent' && (
          <FormModal title={`Forward Urgent to SHO — Incident #${modal.row.incident_id}`} sub={`${modal.row.category_name} at ${modal.row.address}`} submit="Flag Urgent"
            fields={[{ name: 'note', label: 'Urgency Note for SHO *', type: 'textarea', required: true }]}
            onSubmit={v => api('/incidents/' + modal.row.incident_id + '/urgent', { method: 'POST', body: v })}
            onClose={ok => done(ok, `Incident #${modal.row.incident_id} flagged urgent to SHO.`)} />
        )}
        {modal?.k === 'handover' && (
          <FormModal title="Record Shift Handover Note" sub={`Station: ${user.station_name}`} submit="Save Handover"
            initial={{ shift_name: 'Morning' }}
            fields={[
              { name: 'shift_name', label: 'Shift', type: 'select', required: true, options: ['Morning', 'Evening', 'Night'].map(x => ({ value: x, label: x })) },
              { name: 'note', label: 'Handover Brief (pending lock-up, urgent incidents, equipment) *', type: 'textarea', required: true }
            ]}
            onSubmit={v => api('/handovers', { method: 'POST', body: v })}
            onClose={ok => done(ok, 'Shift handover note recorded.')} />
        )}
      </>
    );
  }

  // ---- 4. CUSTODY DUTY OFFICER (Head Constable+ — Lock-Up Board ONLY) ----
  if (code === 'CDO') {
    const board = d.custodyAlerts || [];
    const expiring = board.filter(c => c.hours_left !== null && c.hours_left <= 6);
    const over15 = board.filter(c => c.remand_days >= 12);
    return (
      <>
        {msg && <div className="ok">{msg}</div>}
        <HeaderCard
          subtitle={`Custody (Lock-Up) Duty Officer (${user.station_name}): manage lock-up entry, 24-hour Magistrate production (CrPC s.61), 15-day remand clocks (s.167), and release/judicial transfer. No case or FIR actions.`}
          actions={has('custody.record_entry') && <button className="btn gold sm" onClick={() => setModal({ k: 'entry' })}>+ Record Lock-Up Entry</button>}
        />
        <div className="grid g3" style={{ marginBottom: 18 }}>
          <div className="card kpi" style={{ marginBottom: 0 }}><small><T>Suspects in lock-up</T></small><b>{board.length}</b></div>
          <div className="card kpi" style={{ marginBottom: 0 }}><small><T>Deadlines &lt;= 6h / Overdue</T></small><b>{expiring.length}</b></div>
          <div className="card kpi" style={{ marginBottom: 0 }}><small><T>Remands nearing 15d limit</T></small><b>{over15.length}</b></div>
        </div>
        <Card title="Station Lock-Up Board (24-Hour & 15-Day Clocks)">
          <Table rows={board} empty="No suspects currently in station lock-up." cols={[
            { h: 'Suspect', f: r => <b>{r.full_name}</b> },
            { h: 'Case', f: r => `Case ${r.case_id}` },
            { h: 'Arrested', f: r => fmtDT(r.arrested_at) },
            { h: 'Hours Left (24h / Remand)', f: r => <Pill kind={r.hours_left < 0 ? 'red' : r.hours_left <= 6 ? 'amber' : 'green'}>{r.hours_left < 0 ? `OVERDUE ${Math.abs(r.hours_left)}h` : `${r.hours_left}h left`}</Pill> },
            { h: 'Remand Used', f: r => `${r.remand_days} / 15 days` },
            { h: 'Magistrate Production', f: r => r.produced_before_magistrate_at ? <span>{fmtDT(r.produced_before_magistrate_at)}<div className="muted small">{r.production_court}</div></span> : <Pill kind="amber">Not produced</Pill> },
            { h: '', f: r => (
              <div className="row-actions">
                <button className="btn sm ghost" onClick={() => setPrintCustodyId(r.custody_id)}>Print Custody Sheet</button>
                {has('custody.record_production') && <button className="btn sm gold" onClick={() => setModal({ k: 'prod', row: r })}>Record Production</button>}
                {has('custody.record_exit') && <button className="btn sm ghost" onClick={() => setModal({ k: 'exit', row: r })}>Record Exit</button>}
              </div>
            ) }
          ]} />
        </Card>
        {printCustodyId && <PrintDocuments docType="custody" docId={printCustodyId} onClose={() => setPrintCustodyId(null)} />}
        {modal?.k === 'entry' && (
          <FormModal title="Record Lock-Up Entry" sub={`Station: ${user.station_name}. Starts the 24-hour CrPC s.61 clock.`} submit="Record Entry"
            fields={[
              { name: 'participant_id', label: 'Suspect (Station Open Case)', type: 'select', required: true, options: opts(stationSuspects.length ? stationSuspects : L.suspects, 'participant_id', s2 => `${s2.full_name} (Case ${s2.case_id})`) },
              { name: 'grounds', label: 'Grounds / Lock-Up Register Note *', type: 'textarea', required: true },
              { name: 'arrested_at', label: 'Entry Time (leave blank for now)', type: 'datetime' }
            ]}
            onSubmit={v => api('/custody', { method: 'POST', body: v })}
            onClose={ok => done(ok, 'Lock-up entry recorded.')} />
        )}
        {modal?.k === 'prod' && (
          <FormModal title={`Record Magistrate Production — ${modal.row.full_name}`} sub="Logs production before Area Magistrate under CrPC s.61." submit="Save Production"
            fields={[
              { name: 'court_id', label: 'Magistrate Court', type: 'select', required: true, options: opts(L.courts, 'court_id', 'court_name') },
              { name: 'production_note', label: 'Escort / Production Note', type: 'textarea' }
            ]}
            onSubmit={v => api('/custody/' + modal.row.custody_id + '/production', { method: 'POST', body: v })}
            onClose={ok => done(ok, 'Magistrate production logged.')} />
        )}
        {modal?.k === 'exit' && (
          <FormModal title={`Record Lock-Up Exit — ${modal.row.full_name}`} sub="Release on bail/bond or transfer to judicial custody." submit="Record Exit"
            fields={[
              { name: 'outcome', label: 'Exit Outcome', type: 'select', required: true, options: [{ value: 'Released', label: 'Released' }, { value: 'Sent to Judicial Custody', label: 'Sent to Judicial Custody (Jail)' }] },
              { name: 'note', label: 'Exit Note / Order Reference', type: 'textarea' }
            ]}
            onSubmit={v => api('/custody/' + modal.row.custody_id + '/end', { method: 'POST', body: v })}
            onClose={ok => done(ok, 'Custody exit recorded.')} />
        )}
      </>
    );
  }

  // ---- 5. BEAT OFFICER (Constable+ — Own Beat Area ONLY, cannot touch cases) ----
  if (code === 'BEAT') {
    return (
      <>
        {msg && <div className="ok">{msg}</div>}
        <HeaderCard
          subtitle={`Beat Officer (${user.beat_area_name || 'Assigned Beat'}, ${user.station_name}): patrol your beat area, submit field notes, and monitor local crime hotspots. Cannot access or edit cases.`}
          actions={<>
            {has('beat.report') && <button className="btn gold sm" onClick={() => setModal({ k: 'beat' })}>+ Submit Field Note</button>}
            <a className="btn sm" href="#/analytics">My Beat Hotspot Map</a>
          </>}
        />
        {has('watchlist.check') && <CnicCheck />}
        <div className="grid g2">
          <Card title={`Recent Incidents in ${user.beat_area_name || 'My Beat Area'}`}>
            <Table rows={d.beatAreaIncidents || []} empty="No recent incidents in your beat area." cols={[
              { h: '#', f: r => <b>#{r.incident_id}</b> },
              { h: 'When', f: r => fmtDT(r.occurred_at) },
              { h: 'Offence', k: 'category_name' },
              { h: 'Address', k: 'address' },
              { h: 'Status', f: r => <Pill>{r.status_name}</Pill> }
            ]} />
          </Card>
          <Card title="My Beat Field Notes">
            <Table rows={d.beatReports || []} empty="No field notes submitted yet." cols={[
              { h: 'Date', f: r => fmtDate(r.report_date) },
              { h: 'Risk', f: r => <Pill kind={r.risk_level === 'High' ? 'red' : r.risk_level === 'Medium' ? 'amber' : 'green'}>{r.risk_level}</Pill> },
              { h: 'Patrol Summary', k: 'patrol_summary', cls: 'small' }
            ]} />
          </Card>
        </div>
        {modal?.k === 'beat' && (
          <FormModal title="Submit Beat Patrol Field Note" sub={`Beat Area: ${user.beat_area_name || 'Assigned Area'} (${user.station_name})`} submit="Submit Field Note"
            initial={{ risk_level: 'Medium' }}
            fields={[
              { name: 'risk_level', label: 'Observed Area Risk', type: 'select', required: true, options: ['Low', 'Medium', 'High'].map(x => ({ value: x, label: x })) },
              { name: 'gps', label: 'GPS Location', type: 'gps' },
              { name: 'latitude', label: 'Latitude', placeholder: '31.520400', hint: 'Filled by the GPS button, or type it by hand.' },
              { name: 'longitude', label: 'Longitude', placeholder: '74.358700' },
              { name: 'patrol_summary', label: 'Patrol Observations & Community Notes *', type: 'textarea', required: true, voice: true }
            ]}
            onSubmit={v => {
              const hasLat = String(v.latitude).trim() !== '', hasLng = String(v.longitude).trim() !== '';
              if (hasLat !== hasLng || (hasLat && (!Number.isFinite(Number(v.latitude)) || !Number.isFinite(Number(v.longitude))))) {
                throw new Error('Latitude and longitude must both be numbers.');
              }
              const gps = hasLat ? ` [GPS ${Number(v.latitude).toFixed(6)}, ${Number(v.longitude).toFixed(6)}]` : '';
              const text = v.patrol_summary.trim().slice(0, 1000 - gps.length) + gps;
              return api('/beat-reports', { method: 'POST', body: { risk_level: v.risk_level, patrol_summary: text } });
            }}
            onClose={ok => done(ok, 'Beat patrol field note submitted.')} />
        )}
      </>
    );
  }

  // ---- 6. EVIDENCE CUSTODIAN (Member C's existing procedures only) ----
  if (code === 'EC') {
    const items = d.evidenceQueue || [];
    return (
      <>
        {msg && <div className="ok">{msg}</div>}
        <HeaderCard
          subtitle={`Evidence Custodian (${user.station_name}): manage Malkhana exhibits, chain-of-custody transfers, and final dispositions.`}
          actions={<a className="btn sm" href="#/evidence">Open Full Evidence Register</a>}
        />
        <Card title={`Station Evidence Items (${items.length})`}>
          <Table rows={items} empty="No evidence items at this station." cols={[
            { h: '#', k: 'evidence_id' },
            { h: 'Case', f: r => `Case ${r.case_id}` },
            { h: 'Description', k: 'description' },
            { h: 'Holder', k: 'holder' },
            { h: 'Disposition', f: r => <Pill>{r.disposition_status}</Pill> },
            { h: '', f: r => (['In Custody', 'In Lab'].includes(r.disposition_status)) ? (
              <div className="row-actions">
                <button className="btn sm gold" onClick={() => setModal({ k: 'xfer', row: r })}>Transfer</button>
                <button className="btn sm" onClick={() => setModal({ k: 'disp', row: r })}>Update Disposition</button>
              </div>
            ) : '' }
          ]} />
        </Card>
        <PfsaQueue />
        {modal?.k === 'xfer' && (
          <FormModal title={`Transfer Evidence #${modal.row.evidence_id}`} sub={`${modal.row.description} (Current holder: ${modal.row.holder})`} submit="Record Handover"
            fields={[
              { name: 'to_officer_id', label: 'Receiving Active Officer *', type: 'select', required: true, options: opts((L.officers || []).filter(o => o.duty_status === 'Active' && o.officer_id !== modal.row.current_holder_id), 'officer_id', o => `${o.full_name} (${o.rank_code} · ${o.station_name})`) },
              { name: 'authorized_by', label: 'SHO Authorization (required if holder is On Leave)', type: 'select', options: opts((L.officers || []).filter(o => o.duty_status === 'Active' && o.rank_level >= 4), 'officer_id', o => `${o.full_name} (${o.designation_name || o.rank_name})`) },
              { name: 'reason', label: 'Reason for Handover *', type: 'textarea', required: true }
            ]}
            onSubmit={v => api('/evidence/' + modal.row.evidence_id + '/transfer', { method: 'POST', body: { ...v, from_officer_id: modal.row.current_holder_id } })}
            onClose={ok => done(ok, 'Evidence handover recorded in chain of custody.')} />
        )}
        {modal?.k === 'disp' && (
          <FormModal title={`Update Evidence #${modal.row.evidence_id} Disposition`} sub={modal.row.description} submit="Save Disposition"
            fields={[{ name: 'new_status', label: 'New Disposition Status', type: 'select', required: true, options: ['In Lab', 'Sent to Court', 'Returned', 'Destroyed'].map(x => ({ value: x, label: x })) }]}
            onSubmit={v => api('/evidence/' + modal.row.evidence_id + '/disposition', { method: 'POST', body: v })}
            onClose={ok => done(ok, 'Evidence disposition updated.')} />
        )}
      </>
    );
  }

  // ---- 7. SHO (Operations) & In-Charge Investigation (IC_INV) ----
  if (code === 'SHO' || code === 'IC_INV') {
    const isICInv = code === 'IC_INV';
    const pendingRev = d.pendingReviewIncidents || [];
    const unassigned = d.unassignedCaseList || [];
    const toForward = (d.reportsQueue || []).filter(r => !r.forwarded_at && !r.checked_at);
    return (
      <>
        {msg && <div className="ok">{msg}</div>}
        <HeaderCard
          subtitle={isICInv
            ? `In-Charge Investigation Wing (${user.station_name} · ${user.division_name || 'Lahore'}): assign Investigation Officers to newly registered FIRs, supervise case diaries & evidence, and forward s.173 challans to DSP Investigation.`
            : `SHO Operations Command (${user.station_name} · ${user.division_name || 'Lahore'}): review incoming complaints, authorize s.154 FIRs, oversee station lock-up clocks, and coordinate with the Investigation Wing.`}
          actions={<>
            {!isICInv && <a className="btn gold sm" href="#/incidents">Review Complaints ({pendingRev.length})</a>}
            {isICInv && <a className="btn gold sm" href="#/cases">Open Investigation Cases</a>}
            <a className="btn sm" href="#/analytics">Interactive Lahore Map</a>
            <a className="btn sm ghost" href="#/hierarchy">Command Hierarchy</a>
          </>}
        />
        <div className="grid g5" style={{ marginBottom: 18 }}>
          <div className="card kpi" style={{ marginBottom: 0 }}><small><T>Pending Review</T></small><b>{pendingRev.length}</b></div>
          <div className="card kpi" style={{ marginBottom: 0 }}><small><T>Unassigned Cases</T></small><b>{k.unassigned}</b></div>
          <div className="card kpi" style={{ marginBottom: 0 }}><small>{has('finalreport.forward') ? 'Reports to Forward' : 'Open Cases'}</small><b>{has('finalreport.forward') ? toForward.length : k.open_cases}</b></div>
          <div className="card kpi" style={{ marginBottom: 0 }}><small><T>In Custody Now</T></small><b>{k.in_custody}</b></div>
          <div className="card kpi" style={{ marginBottom: 0 }}><small><T>Station Flags</T></small><b>{k.active_flags}</b></div>
        </div>
        <ChallanSlaWidget />
        {isICInv && (
          <Card title={`Overdue Challan Deadlines (OVERDUE_CHALLAN — ${(d.overdueChallanFlags || []).length})`} action={<a className="link small" href="#/flags">All flags</a>}>
            <Table rows={d.overdueChallanFlags || []} empty="No open cases past the Challan submission deadline." cols={[
              { h: 'Case', f: r => <a className="link" href={'#/case/' + r.case_id}><b>Case {r.case_id}</b></a> },
              { h: 'Station', k: 'station_name' },
              { h: 'Due Date', f: r => <Pill kind="red">{fmtDate(r.flagged_at)}</Pill> },
              { h: 'Action Role', f: r => <Pill kind="amber">{r.action_designation}</Pill> },
              { h: 'Advisory', k: 'message', cls: 'small' }
            ]} />
          </Card>
        )}
        <div className="grid g2">
          <Card title="Complaints Waiting for SHO Review (Oldest & Urgent First)" action={<a className="link small" href="#/incidents">Open all</a>}>
            <Table rows={pendingRev.slice(0, 8)} empty="All complaints reviewed." cols={[
              { h: '#', f: r => <span><b>#{r.incident_id}</b> {r.is_urgent ? <Pill kind="red">URGENT</Pill> : ''}</span> },
              { h: 'Offence', k: 'category_name' },
              { h: 'Address', k: 'address' },
              { h: 'Reported', f: r => fmtDT(r.reported_at) },
              { h: 'Note', f: r => r.urgent_note || r.complaint_summary || '-' }
            ]} />
          </Card>
          <Card title="IO Caseload Bars">
            <Bars items={d.workload || []} label="full_name" value="open_cases" />
          </Card>
        </div>
        <div className="grid g2">
          {has('finalreport.forward') ? (
            <Card title="Final Reports Waiting to be Forwarded to DSP Investigation">
              <Table rows={toForward} empty="No reports awaiting In-Charge Investigation forwarding." cols={[
                { h: 'Case', f: r => <a className="link" href={'#/case/' + r.case_id}><b>Case {r.case_id}</b></a> },
                { h: 'Type', k: 'report_type' },
                { h: 'Prepared By IO', k: 'prepared_by_name' },
                { h: 'Prepared', f: r => fmtDate(r.prepared_at) },
                { h: '', f: r => <button className="btn sm" onClick={() => setModal({ k: 'fwd', row: r })}>Forward to DSP Inv</button> }
              ]} />
            </Card>
          ) : (
            <Card title="Recent Station FIRs (s.154)">
              <Table rows={(d.recentFirs || []).slice(0, 6)} empty="No recent FIRs." cols={[
                { h: 'FIR', k: 'fir_label' },
                { h: 'Offence', k: 'category_name' },
                { h: 'Case', f: r => <a className="link" href={'#/case/' + r.case_id}><b>Case {r.case_id}</b></a> },
                { h: 'Status', f: r => <Pill>{r.case_status}</Pill> }
              ]} />
            </Card>
          )}
          <Card title="Unassigned Station Cases">
            <Table rows={unassigned} empty="Every open case has an assigned IO." cols={[
              { h: 'Case', f: r => <a className="link" href={'#/case/' + r.case_id}><b>Case {r.case_id}</b></a> },
              { h: 'FIR', k: 'fir_label' },
              { h: 'Offence', k: 'category_name' },
              { h: 'Priority', f: r => <Pill kind={r.priority === 'Critical' ? 'red' : r.priority === 'High' ? 'amber' : 'green'}>{r.priority}</Pill> }
            ]} />
          </Card>
        </div>
        <div className="grid g2">
          <Card title="Custody Clocks (24h s.61 & 15d s.167)">
            <Table rows={d.custodyAlerts || []} empty="No suspects currently in custody." cols={[
              { h: 'Suspect', f: r => <b>{r.full_name}</b> },
              { h: 'Case', f: r => <a className="link" href={'#/case/' + r.case_id}>Case {r.case_id}</a> },
              { h: 'Hours Left', f: r => <Pill kind={r.hours_left < 0 ? 'red' : r.hours_left <= 6 ? 'amber' : 'green'}>{r.hours_left}h</Pill> },
              { h: 'Remand', f: r => `${r.remand_days}/15d` }
            ]} />
          </Card>
          <Card title="Overdue & Upcoming Summons">
            <Table rows={d.summonsDue || []} empty="No pending summons." cols={[
              { h: 'Person', k: 'full_name' },
              { h: 'Case', f: r => <a className="link" href={'#/case/' + r.case_id}>Case {r.case_id}</a> },
              { h: 'Appear By', f: r => <Pill kind={r.days_left < 0 ? 'red' : 'amber'}>{r.days_left < 0 ? 'Overdue' : fmtDate(r.appear_by)}</Pill> }
            ]} />
          </Card>
        </div>
        {modal?.k === 'fwd' && (
          <Confirm title={`Forward Report #${modal.row.report_id} to DSP Investigation`}
            text={`Forward Case ${modal.row.case_id} (${modal.row.report_type}) prepared by ${modal.row.prepared_by_name} to DSP Investigation for review?`}
            onYes={() => api('/final-reports/' + modal.row.report_id + '/forward', { method: 'POST', body: {} })}
            onClose={ok => done(ok, 'Final report forwarded to DSP Investigation.')} />
        )}
      </>
    );
  }

  // ---- 8. INVESTIGATION OFFICER (ASI+ / SI+ serious / Inspector+ Murder — Assigned Cases ONLY) ----
  if (code === 'IO') {
    const myCases = d.myCases || [];
    const needReport = myCases.filter(c => !c.final_report_state);
    const needStmt = myCases.filter(c => c.statement_count === 0);
    return (
      <>
        <HeaderCard
          subtitle={`Investigation Officer (${user.station_name}): work exclusively on your assigned cases — diary updates, s.161 statements, evidence, summons, arrests, remands, and s.173 final reports.`}
          actions={<a className="btn sm" href="#/cases">Open My Cases ({myCases.length})</a>}
        />
        <div className="grid g5" style={{ marginBottom: 18 }}>
          <div className="card kpi" style={{ marginBottom: 0 }}><small><T>My Open Cases</T></small><b>{myCases.length}</b></div>
          <div className="card kpi" style={{ marginBottom: 0 }}><small><T>My Summons Due</T></small><b>{(d.summonsDue || []).length}</b></div>
          <div className="card kpi" style={{ marginBottom: 0 }}><small><T>Custody / Remands</T></small><b>{(d.custodyAlerts || []).length}</b></div>
          <div className="card kpi" style={{ marginBottom: 0 }}><small><T>Need s.161 Statement</T></small><b>{needStmt.length}</b></div>
          <div className="card kpi" style={{ marginBottom: 0 }}><small><T>Reports to Prepare</T></small><b>{needReport.length}</b></div>
        </div>
        <Card title="My Assigned Cases (Priority & Next Deadline)">
          <Table rows={myCases} empty="You have no active case assignments." cols={[
            { h: 'Case', f: r => <a className="link" href={'#/case/' + r.case_id}><b>Case {r.case_id}</b></a> },
            { h: 'FIR', k: 'fir_label' },
            { h: 'Offence', k: 'category_name' },
            { h: 'Priority', f: r => <Pill kind={r.priority === 'Critical' ? 'red' : r.priority === 'High' ? 'amber' : 'green'}>{r.priority}</Pill> },
            { h: 'Status', f: r => <Pill>{r.status_name}</Pill> },
            { h: 'To-Do (Stmt / Evid)', f: r => `${r.statement_count} stmt · ${r.evidence_count} evid` },
            { h: 'Next Hearing', f: r => r.next_hearing_date ? fmtDate(r.next_hearing_date) : '-' },
            { h: 'Final Report', f: r => r.final_report_state ? <Pill kind="green">{r.final_report_state}</Pill> : <Pill kind="amber">To Prepare</Pill> }
          ]} />
        </Card>
        <div className="grid g2">
          <Card title="My Summons Due">
            <Table rows={d.summonsDue || []} empty="No summons waiting." cols={[
              { h: 'Person', f: r => <span><b>{r.full_name}</b> ({r.role_in_case})</span> },
              { h: 'Case', f: r => <a className="link" href={'#/case/' + r.case_id}>Case {r.case_id}</a> },
              { h: 'Appear By', f: r => <Pill kind={r.days_left < 0 ? 'red' : 'amber'}>{r.days_left < 0 ? 'Overdue' : fmtDate(r.appear_by)}</Pill> }
            ]} />
          </Card>
          <Card title="Custody & Upcoming Hearings">
            {(d.custodyAlerts || []).map(c => (
              <p key={c.custody_id} style={{ margin: '0 0 8px' }}><b>{c.full_name}</b> <a className="link small" href={'#/case/' + c.case_id}>Case {c.case_id}</a> <Pill kind={c.hours_left < 0 ? 'red' : 'amber'}>{c.deadline_state}</Pill></p>
            ))}
            {(d.hearings || []).map(h => (
              <p key={h.hearing_id} style={{ margin: '0 0 8px' }}><b>{fmtDate(h.hearing_date)}</b> {h.purpose} <a className="link small" href={'#/case/' + h.case_id}>Case {h.case_id}</a> ({h.court_name})</p>
            ))}
            {!(d.custodyAlerts || []).length && !(d.hearings || []).length && <div className="empty">No active custody or scheduled hearings.</div>}
          </Card>
        </div>
      </>
    );
  }

  // ---- 9. SDPO / SP Operations (Summary-Only Command) & DSP / SP / DIG Investigation ----
  if (['SDPO', 'DSP_INV', 'SP_INV', 'SP_OPS', 'DIG_INV'].includes(code)) {
    const isOpsCmd = code === 'SDPO' || code === 'SP_OPS';
    const isInvSP = code === 'SP_INV' || code === 'DIG_INV';
    const canActFR = has('finalreport.review') || has('finalreport.approve');
    const awaitingDSP = (d.reportsQueue || []).filter(r => !r.checked_at);
    const awaitingSP  = (d.reportsQueue || []).filter(r => r.checked_at && !r.approved_at);
    const subtitle = code === 'DIG_INV'
      ? `DIG Investigation Wing (${user.district_name} District · ${user.office_location || 'Investigation HQ'}): city-wide Investigation Wing command across all 6 Lahore Divisions, final challan approvals, and High/Critical JITs.`
      : code === 'SP_INV'
        ? `SP Investigation Command (${user.division_name || user.district_name} · Investigation Wing): oversight across Lahore Divisions, SP Investigation final report approvals, cross-station IO reassignment, and High/Critical JIT constitution.`
        : code === 'DSP_INV'
          ? `DSP Investigation Circle Command (${user.sub_division_name} · ${user.office_location || 'Circle Investigation Office'}): oversee circle investigation teams, perform DSP Investigation review of s.173 challans, and rebalance IOs.`
          : code === 'SP_OPS'
            ? `SP Operations Command (${user.division_name || user.district_name} · Operations Wing): Operations division oversight, crime hotspots, station workload, and read-only case summaries.`
            : `SDPO Operations Circle Command (${user.sub_division_name} · ${user.sdpo_office_address || 'SDPO Circle Office'}): Operations circle oversight, station patrolling, crime analytics, and read-only case summaries.`;
    return (
      <>
        {msg && <div className="ok">{msg}</div>}
        <HeaderCard
          subtitle={subtitle}
          actions={<>
            <a className="btn gold sm" href="#/analytics">Interactive Lahore Map</a>
            <a className="btn sm" href="#/hierarchy">6-Division Hierarchy</a>
            <a className="btn sm ghost" href="#/cases">{isOpsCmd ? 'Case Summaries' : 'Browse Cases'}</a>
          </>}
        />
        <div className="grid g5" style={{ marginBottom: 18 }}>
          <div className="card kpi" style={{ marginBottom: 0 }}><small><T>FIRs Registered</T></small><b>{k.firs}</b></div>
          <div className="card kpi" style={{ marginBottom: 0 }}><small><T>Open Cases</T></small><b>{k.open_cases}</b></div>
          <div className="card kpi" style={{ marginBottom: 0 }}>
            <small>{isOpsCmd ? 'Closed Cases' : (isInvSP ? 'Awaiting SP/DIG Inv Approval' : 'Awaiting DSP Inv Review')}</small>
            <b>{isOpsCmd ? k.closed_cases : (isInvSP ? awaitingSP.length : awaitingDSP.length)}</b>
          </div>
          <div className="card kpi" style={{ marginBottom: 0 }}><small><T>High / Critical Open</T></small><b>{(d.highPriorityCases || []).length}</b></div>
          <div className="card kpi" style={{ marginBottom: 0 }}><small><T>Active Flags</T></small><b>{k.active_flags}</b></div>
        </div>
        {['DSP_INV', 'SP_INV', 'DIG_INV'].includes(code) && (
          <PendingTransfersCard
            officers={L.officers}
            boardLabel={code === 'DIG_INV' ? 'Tier-1 Competent Authority (DIG Inv)' : code === 'SP_INV' ? 'Standing Board Member / Chair (SP Inv)' : 'Standing Board Member (DSP Inv)'}
            onDecided={() => { setMsg('Article 18A Standing Board action recorded.'); s.reload(); }}
          />
        )}
        <ChallanSlaWidget />
        {code === 'DSP_INV' && (
          <Card title={`Circle Overdue Challan Deadlines (OVERDUE_CHALLAN — ${(d.overdueChallanFlags || []).length})`} action={<a className="link small" href="#/flags">All flags</a>}>
            <Table rows={d.overdueChallanFlags || []} empty="No open circle cases past the Challan submission deadline." cols={[
              { h: 'Case', f: r => <a className="link" href={'#/case/' + r.case_id}><b>Case {r.case_id}</b></a> },
              { h: 'Station', k: 'station_name' },
              { h: 'Due Date', f: r => <Pill kind="red">{fmtDate(r.flagged_at)}</Pill> },
              { h: 'Action Role', f: r => <Pill kind="amber">{r.action_designation}</Pill> },
              { h: 'Advisory', k: 'message', cls: 'small' }
            ]} />
          </Card>
        )}
        {!isOpsCmd && canActFR && (
          <Card title={isInvSP ? 'Final Reports Awaiting SP/DIG Approval, DSP Review, or Prosecutor Submission' : 'Final Reports Waiting for DSP Investigation Review'}>
            <Table rows={isInvSP ? (d.reportsQueue || []).filter(r => r.forwarded_at && r.prosecution_status === 'Not Submitted') : awaitingDSP.filter(r => r.forwarded_at)} empty="No final reports pending action." cols={[
              { h: 'Case', f: r => <a className="link" href={'#/case/' + r.case_id}><b>Case {r.case_id}</b></a> },
              { h: 'Station', k: 'station_name' },
              { h: 'Stage & Type', f: r => <span>{r.report_stage || 'Complete'} {r.report_type}</span> },
              { h: 'Prepared (IO)', k: 'prepared_by_name' },
              { h: 'Forwarded (IC Inv)', f: r => r.forwarded_by_name || <Pill kind="red">Not Forwarded</Pill> },
              { h: 'State', f: r => <Pill kind="amber">{r.report_state}</Pill> },
              { h: '', f: r => (
                <div className="row-actions">
                  {r.forwarded_at && !r.checked_at && has('finalreport.review') && <button className="btn sm" onClick={() => setModal({ k: 'chk', row: r })}>Review (DSP Inv)</button>}
                  {r.checked_at && !r.approved_at && has('finalreport.approve') && <button className="btn sm gold" onClick={() => setModal({ k: 'app', row: r })}>Approve (SP/DIG Inv)</button>}
                  {r.approved_at && r.prosecution_status === 'Not Submitted' && has('prosecution.submit') && <button className="btn sm" onClick={() => setModal({ k: 'subPros', row: r })}>Send to Prosecutor</button>}
                </div>
              ) }
            ]} />
          </Card>
        )}
        <div className="grid g2">
          <Card title="Station Comparison">
            <Table rows={d.stationComparison || []} cols={[
              { h: 'Station', f: r => <b>{r.station_name}</b> },
              { h: 'SHO', k: 'sho_name' },
              { h: 'Incidents', k: 'incidents' },
              { h: 'Open', k: 'open_cases' },
              { h: 'Closed', k: 'closed_cases' }
            ]} />
          </Card>
          <Card title="Officer Workload Across Stations">
            <Bars items={d.workload || []} label="full_name" value="open_cases" />
          </Card>
        </div>
        <Card title={isOpsCmd ? 'High & Critical Priority Case Summaries' : 'High & Critical Priority Cases'}>
          <Table rows={d.highPriorityCases || []} empty="No open High/Critical cases." cols={isOpsCmd ? [
            { h: 'Case', f: r => <a className="link" href={'#/case/' + r.case_id}><b>Case {r.case_id}</b></a> },
            { h: 'Station', k: 'station_name' },
            { h: 'Offence', k: 'category_name' },
            { h: 'Opened', f: r => fmtDate(r.opened_at) },
            { h: 'Status', f: r => <Pill>{r.status_name}</Pill> }
          ] : [
            { h: 'Case', f: r => <a className="link" href={'#/case/' + r.case_id}><b>Case {r.case_id}</b></a> },
            { h: 'FIR', k: 'fir_label' },
            { h: 'Station', k: 'station_name' },
            { h: 'Offence', k: 'category_name' },
            { h: 'Priority', f: r => <Pill kind={r.priority === 'Critical' ? 'red' : 'amber'}>{r.priority}</Pill> },
            { h: 'Primary IO', f: r => r.primary_officer || <Pill kind="red">Unassigned</Pill> },
            { h: 'Status', f: r => <Pill>{r.status_name}</Pill> }
          ]} />
        </Card>
        {modal?.k === 'chk' && (
          <Confirm title={`DSP Investigation Review — Report #${modal.row.report_id}`}
            text={`Confirm DSP Investigation review of Case ${modal.row.case_id} (${modal.row.report_type})?`}
            onYes={() => api('/final-reports/' + modal.row.report_id + '/check', { method: 'POST', body: {} })}
            onClose={ok => done(ok, 'Final report reviewed by DSP Investigation.')} />
        )}
        {modal?.k === 'app' && (
          <Confirm title={`SP / DIG Investigation Approval — Report #${modal.row.report_id}`}
            text={`Confirm SP / DIG Investigation approval of Case ${modal.row.case_id} (${modal.row.report_type})?`}
            onYes={() => api('/final-reports/' + modal.row.report_id + '/approve', { method: 'POST', body: {} })}
            onClose={ok => done(ok, 'Final report approved by SP / DIG Investigation.')} />
        )}
        {modal?.k === 'subPros' && (
          <FormModal title={`Submit Report #${modal.row.report_id} to Public Prosecutor`}
            sub={`Case ${modal.row.case_id} (${modal.row.report_type}) — statutory scrutiny under Punjab Criminal Prosecution Service Act, 2006 s.9 (3-day window).`}
            submit="Submit to Prosecutor"
            initial={{ prosecutor_id: (L.prosecutors && L.prosecutors[0]?.prosecutor_id) || 1 }}
            fields={[
              { name: 'prosecutor_id', label: 'Assigned Public Prosecutor (ADPP / DDPP)', type: 'select', required: true,
                options: opts(L.prosecutors || [], 'prosecutor_id', p => `${p.full_name} (${p.prosecutor_rank} · ${p.office_name})`) }
            ]}
            onSubmit={v => api('/final-reports/' + modal.row.report_id + '/submit-prosecution', { method: 'POST', body: v })}
            onClose={ok => done(ok, 'Approved final report submitted to Public Prosecutor for scrutiny.')} />
        )}
      </>
    );
  }

  // ---- 10. IGP Punjab / CCPO Lahore / DIG Operations (Executive Read-Only Oversight) ----
  if (['CPO', 'DIG_OPS', 'IGP'].includes(code)) {
    const clearance = k.total_cases > 0 ? Math.round((k.closed_cases / k.total_cases) * 100) : 0;
    const execSubtitle = code === 'IGP'
      ? `IGP Punjab — Provincial Police Officer (${user.office_location || 'Central Police Office, Mall Road, Lahore'}): provincial executive oversight across Punjab, 6 Lahore Divisions, Operations vs. Investigation wings, and audit compliance.`
      : (code === 'DIG_OPS'
        ? `DIG Operations Wing (${user.district_name} · ${user.office_location || 'CCPO HQ'}): city-wide Operations Wing command across all 6 Lahore Divisions, crime density per km², station patrolling, and audit oversight.`
        : `CCPO / DPO (${user.district_name} District · 1,772 km²): executive district-wide analytics, 6-Division comparison, hotspot map, clearance rate, and audit highlights.`);
    return (
      <>
        {msg && <div className="ok">{msg}</div>}
        <HeaderCard
          subtitle={execSubtitle}
          actions={<>
            <a className="btn gold sm" href="#/hierarchy">6-Division Command Hierarchy</a>
            <a className="btn sm" href="#/analytics">Interactive Lahore Map</a>
            <a className="btn sm ghost" href="#/audit">Audit Log</a>
          </>}
        />
        <div className="grid g5" style={{ marginBottom: 18 }}>
          <div className="card kpi" style={{ marginBottom: 0 }}><small><T>District FIRs</T></small><b>{k.firs}</b></div>
          <div className="card kpi" style={{ marginBottom: 0 }}><small><T>Open Cases</T></small><b>{k.open_cases}</b></div>
          <div className="card kpi" style={{ marginBottom: 0 }}><small><T>Clearance Rate</T></small><b>{clearance}%</b></div>
          <div className="card kpi" style={{ marginBottom: 0 }}><small><T>In Custody</T></small><b>{k.in_custody}</b></div>
          <div className="card kpi" style={{ marginBottom: 0 }}><small><T>District Flags</T></small><b>{k.active_flags}</b></div>
        </div>
        {['CPO', 'DIG_OPS', 'IGP'].includes(code) && (
          <PendingTransfersCard
            officers={L.officers}
            boardLabel={code === 'IGP' ? 'Tier-3 Competent Authority (IGP Punjab)' : code === 'CPO' ? 'Tier-2 Competent Authority (CCPO Lahore / RPO Powers)' : 'Tier-3 Standing Review Board Chair (DIG Ops)'}
            onDecided={() => { setMsg('Article 18A Standing Board action recorded.'); s.reload(); }}
          />
        )}
        <ChallanSlaWidget />
        <div className="grid g2">
          <Card title="Station Performance & Clearance">
            <Table rows={d.stationComparison || []} cols={[
              { h: 'Station', f: r => <b>{r.station_name}</b> },
              { h: 'Circle', k: 'sub_division_name' },
              { h: 'SHO', k: 'sho_name' },
              { h: 'Incidents', k: 'incidents' },
              { h: 'Open', k: 'open_cases' },
              { h: 'Closed', k: 'closed_cases' }
            ]} />
          </Card>
          <Card title="Crime Categories Across District"><Bars items={d.byCategory || []} label="category_name" value="incident_count" /></Card>
        </div>
        <Card title="Audit Log Highlights (Read-Only)" action={<a className="link small" href="#/audit">View full audit log</a>}>
          <Table rows={(d.auditRecent || []).slice(0, 10)} cols={[
            { h: '#', k: 'log_id' }, { h: 'User', k: 'username' }, { h: 'Action', k: 'action' },
            { h: 'Table', k: 'table_name' }, { h: 'Record', k: 'record_id' }, { h: 'When', f: r => fmtDT(r.logged_at) }
          ]} />
        </Card>
      </>
    );
  }

  // ---- 10b. PUBLIC PROSECUTOR (ADPP / DDPP / DPP — PCPSA 2006 s.9 & s.10) ----
  if (code === 'PROSECUTOR') {
    const pq = d.prosecutionQueue || [];
    const underScrutiny = pq.filter(x => x.status === 'Under Scrutiny');
    const overdue = underScrutiny.filter(x => x.is_scrutiny_overdue);
    const accepted = pq.filter(x => x.status === 'Accepted for Filing');
    const returned = pq.filter(x => x.status === 'Returned for Correction');
    const filed = pq.filter(x => x.status === 'Filed in Court');
    return (
      <>
        {msg && <div className="ok">{msg}</div>}
        <HeaderCard
          subtitle="Punjab Criminal Prosecution Service (PCPSA 2006 s.9 & s.10): independently scrutinize approved s.173 police reports within 3 days, return defective challans for correction, formally file accepted reports in competent courts, and record court outcomes."
          actions={<a className="btn sm" href="#/cases">Browse Case Files</a>}
        />
        <div className="grid g5" style={{ marginBottom: 18 }}>
          <div className="card kpi" style={{ marginBottom: 0 }}><small>Pending 3-Day Scrutiny</small><b>{underScrutiny.length}</b></div>
          <div className="card kpi" style={{ marginBottom: 0 }}><small>Overdue (&gt;72h PCPSA)</small><b>{overdue.length}</b></div>
          <div className="card kpi" style={{ marginBottom: 0 }}><small>Accepted — To File</small><b>{accepted.length}</b></div>
          <div className="card kpi" style={{ marginBottom: 0 }}><small>Returned for Correction</small><b>{returned.length}</b></div>
          <div className="card kpi" style={{ marginBottom: 0 }}><small>Filed in Court</small><b>{filed.length}</b></div>
        </div>
        <Card title="Public Prosecutor Scrutiny & Court Filing Queue (PCPSA 2006)">
          <Table rows={pq} empty="No police reports currently in the prosecution scrutiny queue." cols={[
            { h: 'Case / FIR', f: r => <span><a className="link" href={'#/case/' + r.case_id}><b>Case {r.case_id}</b></a><div className="muted small">FIR {r.fir_label || '-'} · {r.station_name}</div></span> },
            { h: 'Report & Cycle', f: r => <span><b>{r.report_stage || 'Complete'} {r.report_type}</b><div className="muted small">Report #{r.report_id} · Cycle #{r.cycle_no}</div></span> },
            { h: 'Sections & Offence', f: r => <span>{r.category_name}<div className="muted small">{r.sections || '-'}</div></span> },
            { h: '3-Day Statutory Clock', f: r => r.status === 'Under Scrutiny'
              ? <Pill kind={r.is_scrutiny_overdue ? 'red' : r.hours_to_scrutiny_due <= 24 ? 'amber' : 'blue'}>{r.is_scrutiny_overdue ? 'OVERDUE (>3d)' : `${r.hours_to_scrutiny_due}h left`}</Pill>
              : <span className="muted small">{fmtDate(r.reviewed_at || r.filed_in_court_at)}</span> },
            { h: 'Scrutiny Status', f: r => (
              <div>
                <Pill kind={r.status === 'Filed in Court' ? 'green' : r.status === 'Returned for Correction' ? 'red' : r.status === 'Accepted for Filing' ? 'blue' : 'amber'}>{r.status}</Pill>
                <div className="muted small">Assigned: <b>{r.prosecutor_name}</b></div>
                {r.interim_delay_assessment && <div className="small">s.9(6): <b>{r.interim_delay_assessment}</b></div>}
                {r.court_filing_no && <div className="small">Ref: <b>{r.court_filing_no}</b></div>}
                {r.deficiencies_note && <div className="muted small">Defects: {r.deficiencies_note}</div>}
              </div>
            ) },
            { h: '', f: r => {
              const isMine = !r.prosecutor_officer_id || r.prosecutor_officer_id === user?.officer_id;
              const isSeniorPros = ['DDPP', 'DPP', 'Additional Prosecutor General', 'Prosecutor General'].includes(user?.prosecutor_rank);
              return (
                <div className="row-actions">
                  {r.status === 'Under Scrutiny' && has('prosecution.review') && isMine && (
                    <>
                      <button className="btn sm gold" onClick={() => setModal({ k: 'prosAccept', row: r })}>Accept</button>
                      <button className="btn sm ghost" onClick={() => setModal({ k: 'prosReturn', row: r })}>Return</button>
                    </>
                  )}
                  {r.status === 'Accepted for Filing' && has('prosecution.file_court') && isMine && (
                    <button className="btn sm" onClick={() => setModal({ k: 'prosFile', row: r })}>File in Court</button>
                  )}
                  {['Under Scrutiny', 'Accepted for Filing'].includes(r.status) && isSeniorPros && has('prosecution.reassign') && (
                    <button className="btn sm ghost" onClick={() => setModal({ k: 'prosReassign', row: r })}>Reassign</button>
                  )}
                </div>
              );
            } }
          ]} />
        </Card>
        {modal?.k === 'prosAccept' && (
          <FormModal title={`Accept Report #${modal.row.report_id} for Court Filing`}
            sub={`Case ${modal.row.case_id} (${modal.row.report_stage || 'Complete'} ${modal.row.report_type}, Cycle #${modal.row.cycle_no}) — confirms legal scrutiny completed under PCPSA 2006 s.9.`}
            submit="Accept for Filing"
            fields={[
              ...(modal.row.report_stage === 'Interim' ? [
                { name: 'interim_delay_assessment', label: 'PCPSA s.9(6) Interim Delay Assessment *', type: 'select', required: true, options: [
                  { value: 'Compelling - Postpone Trial', label: 'Compelling — Request Court to Postpone Trial' },
                  { value: 'Not Compelling - Commence Trial', label: 'Not Compelling — Request Court to Commence Trial' }
                ] },
                { name: 'interim_delay_reasons', label: 'PCPSA s.9(6) Assessment of Investigation Delay Reasons *', type: 'textarea', required: true }
              ] : []),
              { name: 'review_remarks', label: 'Prosecutor Scrutiny Remarks (optional)', type: 'textarea' }
            ]}
            onSubmit={v => api('/prosecution/' + modal.row.review_id + '/review', { method: 'POST', body: { decision: 'Accepted for Filing', ...v } })}
            onClose={ok => done(ok, 'Report accepted for formal filing in court.')} />
        )}
        {modal?.k === 'prosReassign' && (
          <FormModal title={`Reassign Scrutiny File — Review #${modal.row.review_id}`}
            sub="Authorized Senior Prosecutor (DDPP / DPP) reassignment. Permanently recorded in prosecution_reassignments."
            submit="Reassign Prosecutor"
            fields={[
              { name: 'new_prosecutor_id', label: 'New Public Prosecutor *', type: 'select', required: true,
                options: opts((L.prosecutors || []).filter(p => p.prosecutor_id !== modal.row.prosecutor_id), 'prosecutor_id', p => `${p.full_name} (${p.prosecutor_rank} · ${p.office_name})`) },
              { name: 'reason', label: 'Written Reason for Reassignment *', type: 'textarea', required: true }
            ]}
            onSubmit={v => api('/prosecution/' + modal.row.review_id + '/reassign', { method: 'POST', body: v })}
            onClose={ok => done(ok, 'Prosecution scrutiny file reassigned.')} />
        )}
        {modal?.k === 'prosReturn' && (
          <FormModal title={`Return Report #${modal.row.report_id} for Correction (PCPSA s.9(5))`}
            sub={`Case ${modal.row.case_id} (${modal.row.report_type}, Cycle #${modal.row.cycle_no}) — specify statutory defects for Investigation Officer to rectify.`}
            submit="Return for Correction"
            fields={[
              { name: 'deficiencies_note', label: 'Specific Legal / Evidentiary Deficiencies *', type: 'textarea', required: true },
              { name: 'review_remarks', label: 'Additional Directions (optional)', type: 'textarea' }
            ]}
            onSubmit={v => api('/prosecution/' + modal.row.review_id + '/review', { method: 'POST', body: { decision: 'Returned for Correction', ...v } })}
            onClose={ok => done(ok, 'Report returned to Investigation Wing for correction.')} />
        )}
        {modal?.k === 'prosFile' && (
          <FormModal title={`File Report #${modal.row.report_id} in Competent Court`}
            sub={`Case ${modal.row.case_id} (${modal.row.report_stage || 'Complete'} ${modal.row.report_type}) — records official court institution timestamp and filing number.`}
            submit="File in Court"
            initial={{ court_id: (L.courts && L.courts[0]?.court_id) || 1, court_filing_no: `DPP-LHR-${new Date().getFullYear()}-${String(modal.row.report_id).padStart(4, '0')}` }}
            fields={[
              { name: 'court_id', label: 'Competent Court', type: 'select', required: true, options: opts(L.courts || [], 'court_id', ct => `${ct.court_name} (${ct.court_type})`) },
              { name: 'court_filing_no', label: 'Court Filing / Institution Number *', required: true },
              { name: 'filing_note', label: 'Filing Note (optional)', type: 'textarea' }
            ]}
            onSubmit={v => api('/final-reports/' + modal.row.report_id + '/file-court', { method: 'POST', body: v })}
            onClose={ok => done(ok, 'Final report formally filed in competent court.')} />
        )}
      </>
    );
  }

  // ---- 11. ADMINISTRATOR (System Administration ONLY — No Case Actions) ----
  if (code === 'ADMIN') {
    const a = d.adminSummary || {};
    return (
      <>
        <HeaderCard
          subtitle="System Administrator: manage user accounts, officers, ranks, stations, sub-divisions, and position postings (with full history). No operational case actions."
          actions={<>
            <a className="btn gold sm" href="#/admin">Open Admin Management</a>
            <a className="btn sm" href="#/officers">Officer Directory</a>
            <a className="btn sm ghost" href="#/audit">Audit Log</a>
          </>}
        />
        <div className="grid g5" style={{ marginBottom: 18 }}>
          <div className="card kpi" style={{ marginBottom: 0 }}><small><T>Total Officers</T></small><b>{a.total_officers || 0}</b></div>
          <div className="card kpi" style={{ marginBottom: 0 }}><small><T>Active Officers</T></small><b>{a.active_officers || 0}</b></div>
          <div className="card kpi" style={{ marginBottom: 0 }}><small><T>Police Stations</T></small><b>{a.total_stations || 0}</b></div>
          <div className="card kpi" style={{ marginBottom: 0 }}><small><T>Sub-Divisions</T></small><b>{a.total_sub_divisions || 0}</b></div>
          <div className="card kpi" style={{ marginBottom: 0 }}><small><T>Active Postings</T></small><b>{a.active_postings || 0}</b></div>
        </div>
        <Card title="Recent System Audit Activity" action={<a className="link small" href="#/audit">Open Audit Log</a>}>
          <Table rows={(d.auditRecent || []).slice(0, 15)} cols={[
            { h: '#', k: 'log_id' }, { h: 'User', k: 'username' }, { h: 'Action', k: 'action' },
            { h: 'Table', k: 'table_name' }, { h: 'Record', k: 'record_id' }, { h: 'When', f: r => fmtDT(r.logged_at) }
          ]} />
        </Card>
      </>
    );
  }

  // ---- 12. AUDITOR (Read-Only Everywhere + Audit Log) ----
  return (
    <>
      <HeaderCard
        subtitle={`Auditor (${user.district_name} District): read-only access across all stations, cases, FIRs, flags, and the immutable audit log.`}
        actions={<>
          <a className="btn sm" href="#/audit">Full Audit Log</a>
          <a className="btn sm ghost" href="#/analytics">District Analytics</a>
        </>}
      />
      <div className="grid g5" style={{ marginBottom: 18 }}>
        <div className="card kpi" style={{ marginBottom: 0 }}><small><T>FIRs Registered</T></small><b>{k.firs}</b></div>
        <div className="card kpi" style={{ marginBottom: 0 }}><small><T>Open Cases</T></small><b>{k.open_cases}</b></div>
        <div className="card kpi" style={{ marginBottom: 0 }}><small><T>Closed Cases</T></small><b>{k.closed_cases}</b></div>
        <div className="card kpi" style={{ marginBottom: 0 }}><small><T>In Custody</T></small><b>{k.in_custody}</b></div>
        <div className="card kpi" style={{ marginBottom: 0 }}><small><T>System Flags</T></small><b>{k.active_flags}</b></div>
      </div>
      <Card title="Immutable Audit Log (Latest 25)" action={<a className="link small" href="#/audit">View latest 300</a>}>
        <Table rows={d.auditRecent || []} cols={[
          { h: '#', k: 'log_id' }, { h: 'User', f: r => r.username || 'system' }, { h: 'Action', k: 'action' },
          { h: 'Table', k: 'table_name' }, { h: 'Record', k: 'record_id' }, { h: 'When', f: r => fmtDT(r.logged_at) }
        ]} />
      </Card>
    </>
  );
}
