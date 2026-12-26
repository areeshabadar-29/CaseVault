import { useState, useRef, useEffect } from 'react';
import { api } from '../api';
import { Card, Table, Pill, FormModal, Confirm, useData, Loading, fmtDate, fmtDT, today } from '../ui';
import { useT } from '../i18n';
import { MediaAttachModal, AttachmentViewer } from '../MediaTools';
import PfsaPanel from './PfsaPanel';
import PrintDocuments from '../PrintDocuments';
import CaseLinkGraph from '../CaseLinkGraph';
import { CasePoBanner } from './WarrantsPO';

const opts = (list, v, l) => list.map(x => ({ value: x[v], label: typeof l === 'function' ? l(x) : x[l] }));
const TERMINAL_SUSPECT_OUTCOMES = new Set(['Acquitted', 'Convicted', 'Discharged', 'Compounded', 'Proceedings Dropped']);
const TERMINAL_CASE_STATUSES = new Set(['Closed', 'Cancelled by Magistrate', 'Acquitted', 'Convicted', 'Disposed by Court']);

export default function CaseDetail({ id, user, perms, activeCode }) {
  const tr = useT();
  const isOpsCmd = ['SDPO', 'SP_OPS', 'DIG_OPS'].includes(activeCode);
  const s = useData(isOpsCmd ? ('/cases/' + id + '/summary') : ('/cases/' + id));
  const xfer = useData(isOpsCmd ? null : ('/cases/' + id + '/transfers'));
  const lk = useData(isOpsCmd ? null : '/lookups');

  const [tab, setTab] = useState('overview');
  const [invSub, setInvSub] = useState('diary');
  const [modal, setModal] = useState(null);
  const [printDoc, setPrintDoc] = useState(null);
  const [menuOpen, setMenuOpen] = useState(false);
  const [msg, setMsg] = useState('');
  const menuRef = useRef(null);

  useEffect(() => {
    const onDocClick = e => { if (menuRef.current && !menuRef.current.contains(e.target)) setMenuOpen(false); };
    const onKey = e => { if (e.key === 'Escape') setMenuOpen(false); };
    document.addEventListener('mousedown', onDocClick);
    document.addEventListener('keydown', onKey);
    return () => { document.removeEventListener('mousedown', onDocClick); document.removeEventListener('keydown', onKey); };
  }, []);

  if (isOpsCmd || s.data?.summary_only) {
    if (!s.data) return <Loading state={s} />;
    const c = s.data.case;
    return (
      <div className="cv-dossier-wrap">
        <div className="cv-case-hdr">
          <div className="cv-case-hdr-main">
            <nav className="cv-crumb" aria-label="Breadcrumb">
              <a href="#/cases">{tr('Cases')}</a>
              <span aria-hidden="true">/</span>
              <span>Case {c.case_id}</span>
            </nav>
            <div className="cv-case-title-row">
              <h2 className="serif">Case {c.case_id} · {c.category_name}</h2>
              <Pill>{c.status_name}</Pill>
            </div>
            <div className="muted small">{c.station_name}{c.sub_division_name ? ` · ${c.sub_division_name}` : ''} · Opened {fmtDT(c.opened_at)}</div>
          </div>
          <div className="cv-case-hdr-actions">
            <a className="btn sm ghost" href="#/cases">{tr('Back to Case Summaries')}</a>
          </div>
        </div>
        <Card title="Operations Command — Summary Visibility Only (Police Order 2002 Art. 18)">
          <p className="note" style={{ marginTop: 0 }}>
            Operations Command ({user?.designation_name || activeCode}) holds read-only summary visibility under Police Order 2002 dual-wing separation. Case diaries, s.161 statements, participant identities, physical evidence, forensic reports, and s.173 challans remain restricted to the Investigation Wing and Public Prosecution Service.
          </p>
          <div className="kv" style={{ marginTop: 12 }}>
            <div><small>Case ID</small><b>Case {c.case_id}</b></div>
            <div><small>Police Station</small><b>{c.station_name}</b></div>
            <div><small>Circle / Sub-Division</small><b>{c.sub_division_name || '-'}</b></div>
            <div><small>Offence Category</small><b>{c.category_name}</b></div>
            <div><small>Current Status</small><Pill>{c.status_name}</Pill></div>
            <div><small>Opened Date</small><b>{fmtDT(c.opened_at)}</b></div>
          </div>
        </Card>
      </div>
    );
  }

  if (!s.data || !lk.data) return <Loading state={s.error ? s : lk} />;

  const d = s.data, c = d.case, L = lk.data;
  const has = code => Boolean(perms && perms.has(code));
  const hasAny = (...codes) => codes.some(code => has(code));

  const canAssign    = hasAny('case.assign', 'case.reassign');
  const canClose     = has('case.close');
  const canStatus    = hasAny('case.status', 'case.close', 'case.update_diary');
  const canDiary     = has('case.update_diary');
  const canSuspect   = has('suspect.identify');
  const canSummons   = hasAny('summons.issue', 'summons.approve');
  const canStmt      = has('statement.record');
  const canArrest    = hasAny('arrest.record', 'custody.record_entry', 'custody.supervise');
  const canProd      = hasAny('custody.record_production', 'custody.supervise');
  const canRemand    = hasAny('remand.apply', 'custody.supervise');
  const canEndCust   = hasAny('arrest.record', 'custody.record_exit', 'custody.supervise');
  const canBail      = hasAny('bail.record', 'finalreport.review');
  const canPrepFR    = has('finalreport.prepare');
  const canFwdFR     = has('finalreport.forward');
  const canRevFR     = has('finalreport.review');
  const canAppFR     = has('finalreport.approve');
  const canSubPros   = has('prosecution.submit');
  const canProsRev   = has('prosecution.review');
  const canProsFile  = has('prosecution.file_court');
  const canProsReas  = has('prosecution.reassign') && ['DDPP', 'DPP', 'Additional Prosecutor General', 'Prosecutor General'].includes(user?.prosecutor_rank);
  const canJudDisp   = has('case.judicial_dispose');
  const canMagDec    = hasAny('finalreport.forward', 'finalreport.review', 'finalreport.approve', 'prosecution.file_court');
  const canHearing   = hasAny('hearing.record', 'case.status');
  const canLink      = hasAny('case.link', 'case.status');
  const canTeam      = has('team.create');
  const canConfirmLk = hasAny('case.status', 'case.reassign');
  const canCollect   = has('evidence.collect');
  const canEvidAct   = hasAny('evidence.custody', 'evidence.collect');
  const canEvidXfer  = hasAny('evidence.custody', 'evidence.collect', 'case.assign');
  const canReqXfer   = hasAny('case.assign', 'case.reassign', 'case.status', 'case.update_diary', 'finalreport.forward', 'finalreport.review', 'finalreport.approve');
  const canPrintFir  = hasAny('fir.view', 'case.update_diary', 'station.read', 'subdivision.read', 'district.read');
  const canPrintSmn  = hasAny('summons.issue', 'summons.approve', 'station.read', 'subdivision.read', 'district.read');
  const canPrintChl  = hasAny('case.update_diary', 'finalreport.prepare', 'finalreport.forward', 'finalreport.review', 'finalreport.approve', 'station.read', 'subdivision.read', 'district.read');
  const canPrintCus  = hasAny('custody.view_board', 'custody.supervise', 'arrest.record', 'station.read', 'subdivision.read', 'district.read');

  const post = (path, body) => api(path, { method: 'POST', body });
  const open = (k, row = null) => { setMenuOpen(false); setModal({ k, row }); };
  const close = ok => { setModal(null); if (ok) { setMsg('Saved.'); s.reload(); xfer.reload(); } };

  const caseId = c.case_id;
  const xferData = xfer.data || { transfers: [], approved_count: 0, decided_tiers: 0, has_pending: false, next_transfer_number: 1, next_board_level: 'District Standing Board (DIG Inv)' };
  const xferList = xferData.transfers || [];
  const prosReviews = d.prosecutionReviews || [];
  const prosReassignments = d.prosecutionReassignments || [];
  const judDisps = d.judicialDispositions || [];
  const sla = d.challanSla || null;
  const suspects = d.participants.filter(p => p.role_in_case === 'Suspect');
  const disposedSuspects = suspects.filter(p => TERMINAL_SUSPECT_OUTCOMES.has(p.judicial_outcome));
  const pendingSuspects = suspects.filter(p => !TERMINAL_SUSPECT_OUTCOMES.has(p.judicial_outcome));
  const activeCustody = d.custody.filter(x => x.status === 'In Custody');
  const inCustody = activeCustody.length > 0;
  const hasCustodyBreach = d.custody.some(x => x.had_24h_breach);
  const currentReport = (d.reports || []).find(r => r.is_current) || (d.reports || [])[0] || null;
  const activeProsReview = prosReviews.find(r => r.status === 'Under Scrutiny') || null;
  const isTerminalCase = TERMINAL_CASE_STATUSES.has(c.status_name);

  const shosAndAbove = L.officers.filter(o => o.duty_status === 'Active' && o.rank_level >= 4);
  const spOfficers   = L.officers.filter(o => o.duty_status === 'Active' && o.rank_level >= 7);
  const invOfficers  = L.officers.filter(o => o.duty_status === 'Active' && o.rank_level >= 3 && o.branch === 'Investigation');

  // Police status choices strictly exclude per-suspect bail and court/prosecution-controlled statuses
  const statusChoices = canClose
    ? ['Investigation In Progress', 'Suspect Identified', 'Arrested', 'Awaiting Court Proceedings',
       'Challan Submitted', 'Untraced', 'Cancellation Recommended', 'On Hold', 'Under Investigation', 'Closed', 'Reopened']
    : ['Investigation In Progress', 'Suspect Identified', 'Arrested', 'Awaiting Court Proceedings',
       'Challan Submitted', 'Untraced', 'Cancellation Recommended', 'On Hold', 'Under Investigation'];

  // Context-aware primary action computed strictly from live case state AND current user's permissions
  const computeNextAction = () => {
    if (isTerminalCase) return null;
    if (!c.primary_officer && canAssign) {
      return { label: 'Assign Primary IO', desc: 'Case is unassigned. Assign an active Investigation Wing officer meeting statutory rank rules.', kind: 'primary', onClick: () => open('assign') };
    }
    if (currentReport) {
      if (!currentReport.forwarded_at && canFwdFR) {
        return { label: 'Forward s.173 Report', desc: `Report #${currentReport.report_id} (${currentReport.report_stage} ${currentReport.report_type}) is ready for In-Charge Investigation forwarding to DSP Investigation.`, kind: 'gold', onClick: () => open('forward', currentReport) };
      }
      if (currentReport.forwarded_at && !currentReport.checked_at && canRevFR) {
        return { label: 'Review Final Report', desc: `Report #${currentReport.report_id} has been forwarded and awaits DSP/SP Investigation review.`, kind: 'gold', onClick: () => open('check', currentReport) };
      }
      if (currentReport.checked_at && !currentReport.approved_at && canAppFR) {
        return { label: 'Approve Final Report', desc: `Report #${currentReport.report_id} has passed DSP review and awaits SP/DIG Investigation approval.`, kind: 'gold', onClick: () => open('approve', currentReport) };
      }
      if (currentReport.approved_at && currentReport.prosecution_status === 'Not Submitted' && canSubPros) {
        return { label: 'Submit to Prosecutor', desc: `Approved report #${currentReport.report_id} must undergo 3-day Public Prosecutor scrutiny under PCPSA 2006 s.9.`, kind: 'gold', onClick: () => open('submitPros', currentReport) };
      }
      if (currentReport.prosecution_status === 'Under Scrutiny' && activeProsReview && canProsRev && activeProsReview.prosecutor_officer_id === user?.officer_id) {
        return { label: 'Scrutinize Report (PCPSA s.9)', desc: `Cycle #${activeProsReview.cycle_no} (${currentReport.report_stage} ${currentReport.report_type}) is assigned to you for scrutiny.`, kind: 'gold', onClick: () => open('prosReview', { ...activeProsReview, report_stage: currentReport.report_stage }) };
      }
      if (currentReport.prosecution_status === 'Returned for Correction' && (canSubPros || canPrepFR)) {
        return { label: 'Resubmit After Corrections', desc: `Report #${currentReport.report_id} was returned by the Public Prosecutor with defects to rectify.`, kind: 'gold', onClick: () => open('resubmitPros', currentReport) };
      }
      if (currentReport.prosecution_status === 'Accepted for Filing' && canProsFile && (!currentReport.prosecutor_officer_id || currentReport.prosecutor_officer_id === user?.officer_id)) {
        return { label: 'File Report in Court', desc: `Report #${currentReport.report_id} is accepted for filing. Record court institution details to lock CrPC s.173 SLA.`, kind: 'gold', onClick: () => open('fileCourt', currentReport) };
      }
      if (currentReport.prosecution_status === 'Filed in Court' && currentReport.magistrate_decision === 'Pending' && canMagDec) {
        return { label: 'Record Magistrate Order', desc: `Report #${currentReport.report_id} is filed (${currentReport.court_filing_no}). Record the Magistrate's certified acceptance or rejection order.`, kind: 'primary', onClick: () => open('decision', currentReport) };
      }
      if (currentReport.magistrate_decision === 'Accepted' && canJudDisp) {
        if (suspects.length > 1 && pendingSuspects.length > 0) {
          return { label: 'Record Suspect Verdict', desc: `${pendingSuspects.length} of ${suspects.length} suspects have pending trial outcomes. Record individual suspect judicial orders independently.`, kind: 'primary', onClick: () => open('suspectVerdict') };
        }
        return { label: 'Record Case Disposition', desc: 'Record certified trial progress or whole-case judicial disposition with court order reference.', kind: 'primary', onClick: () => open('caseDisposition') };
      }
    }
    if (canDiary) {
      return { label: '+ Add Case Diary Entry', desc: 'Record an investigation diary (Zimni) progress note on this assigned case.', kind: 'gold', onClick: () => open('diary') };
    }
    return null;
  };
  const nextAction = computeNextAction();

  // Secondary menu items filtered strictly by user's permissions
  const secondaryActions = [
    ...(c.fir_label && canPrintFir ? [{ label: 'Print FIR (s.154)', onClick: () => { setMenuOpen(false); setPrintDoc({ type: 'fir', id: caseId }); } }] : []),
    ...(currentReport && canPrintChl ? [{ label: 'Print Challan (s.173)', onClick: () => { setMenuOpen(false); setPrintDoc({ type: 'challan', id: currentReport.report_id }); } }] : []),
    ...(canAssign ? [{ label: 'Assign / Reassign IO', onClick: () => open('assign') }] : []),
    ...(canDiary ? [{ label: 'Add Case Diary (Zimni)', onClick: () => open('diary') }] : []),
    ...(canSuspect ? [{ label: 'Identify Suspect', onClick: () => open('suspect') }] : []),
    ...(canCollect ? [{ label: 'Collect Evidence', onClick: () => open('collectEvid') }] : []),
    ...(canPrepFR ? [{ label: 'Prepare s.173 Report', onClick: () => open('report') }] : []),
    ...(canStatus && !isTerminalCase ? [{ label: 'Change Case Status', onClick: () => open('status') }] : []),
    ...(canJudDisp && currentReport?.court_submitted_at ? [{ label: 'Record Suspect Verdict', onClick: () => open('suspectVerdict') }] : []),
    ...(canJudDisp && currentReport?.court_submitted_at ? [{ label: 'Record Case-Level Order', onClick: () => open('caseDisposition') }] : [])
  ];

  // Accurate 5-stage criminal justice lifecycle: FIR -> Investigation -> Prosecution -> Court -> Disposition
  // (Arrest/Custody/Bail/Evidence are associated workflows, NOT mandatory linear steps for every case)
  const hasFir       = Boolean(c.fir_label);
  const hasInvWork   = Boolean(c.primary_officer) && ((d.statements?.length || 0) + (d.evidence?.length || 0) + (d.updates?.length || 0) > 0);
  const prosStarted  = Boolean(currentReport?.submitted_to_prosecution_at) || prosReviews.length > 0;
  const prosAccepted = currentReport && ['Accepted for Filing', 'Filed in Court'].includes(currentReport.prosecution_status);
  const prosReturned = currentReport && currentReport.prosecution_status === 'Returned for Correction';
  const isFiledCourt = Boolean(sla?.first_court_submitted_at || currentReport?.court_submitted_at);
  const magAccepted  = currentReport?.magistrate_decision === 'Accepted';

  const lifecycle = [
    {
      key: 'fir', title: 'FIR',
      sub: c.fir_label ? `FIR ${c.fir_label}` : 'Pending s.154',
      state: hasFir ? 'done' : 'current',
      go: () => { setTab('investigation'); setInvSub('fir'); }
    },
    {
      key: 'inv', title: 'Investigation',
      sub: c.primary_officer ? c.primary_officer : 'Unassigned',
      state: (prosStarted || isFiledCourt || isTerminalCase) ? 'done' : (hasFir ? 'current' : 'pending'),
      go: () => { setTab('investigation'); setInvSub('diary'); }
    },
    {
      key: 'pros', title: 'Prosecution',
      sub: prosReturned ? 'Returned for defects' : prosAccepted ? 'Scrutiny passed' : prosStarted ? 'Under 3-day scrutiny' : currentReport ? 'In police review' : 'Awaiting s.173',
      state: (isFiledCourt || isTerminalCase) ? 'done' : prosReturned ? 'warn' : (prosStarted || currentReport) ? 'current' : 'pending',
      go: () => setTab('prosecution')
    },
    {
      key: 'court', title: 'Court',
      sub: isFiledCourt ? (magAccepted ? `${d.hearings?.length || 0} hearing(s) · Accepted` : 'Filed · Awaiting order') : 'Not yet filed',
      state: isTerminalCase ? 'done' : isFiledCourt ? 'current' : 'pending',
      go: () => setTab('court')
    },
    {
      key: 'disp', title: 'Disposition',
      sub: isTerminalCase ? (c.closure_outcome || c.status_name) : (disposedSuspects.length > 0 ? `${disposedSuspects.length}/${suspects.length} suspects decided` : 'Pending outcome'),
      state: isTerminalCase ? 'done' : (disposedSuspects.length > 0 ? 'current' : 'pending'),
      go: () => setTab('court')
    }
  ];

  const mainTabs = [
    { id: 'overview',      label: 'Overview' },
    { id: 'investigation', label: 'Investigation',  cnt: (d.updates?.length || 0) + (d.statements?.length || 0) },
    { id: 'evidence',      label: 'Evidence',       cnt: d.evidence?.length || 0 },
    { id: 'custody',       label: 'Custody & Bail', cnt: (d.custody?.length || 0) + (d.bail?.length || 0), alert: inCustody || hasCustodyBreach },
    { id: 'prosecution',   label: 'Prosecution',    cnt: (d.reports?.length || 0) + prosReviews.length, alert: prosReturned || Boolean(sla?.is_statutorily_overdue) },
    { id: 'court',         label: 'Court',          cnt: (d.hearings?.length || 0) + judDisps.length }
  ];

  // Modals (preserving 100% of existing workflows + adding PCPSA s.9(6), Reassign Prosecutor, and Separate Suspect vs Case Verdicts)
  const forms = {
    assign: <FormModal title="Assign / Reassign Investigation Officer" sub={'Case ' + caseId + ' (ASI+ normal, SI+ serious, Inspector+/JIT for Murder)'} submit="Assign" onClose={close}
      fields={[
        { name: 'officer_id', label: 'Officer (ASI or above)', type: 'select', required: true, options: opts(L.officers.filter(o => o.duty_status === 'Active' && o.rank_level >= 3), 'officer_id', o => `${o.full_name} (${o.rank_code} · ${o.branch} · ${o.station_name})`) },
        { name: 'assignment_type', label: 'Role on case', type: 'select', required: true, options: [{ value: 'Primary', label: 'Primary Investigation Officer (IO)' }, { value: 'Support', label: 'Support Officer' }] },
        { name: 'start_date', label: 'Start date', type: 'date' }
      ]}
      initial={{ start_date: today() }} onSubmit={v => post('/cases/' + caseId + '/assign', v)} />,

    status: <FormModal title="Change Police Case Status" sub={'Case ' + caseId + ' (currently ' + c.status_name + '). Prosecution, court filing, bail, and judicial verdicts use their dedicated statutory workflows.'} submit="Save status" onClose={close}
      fields={[
        { name: 'new_status', label: 'New status', type: 'select', required: true, options: statusChoices.map(x => ({ value: x, label: x })) },
        ...(canClose ? [{ name: 'closure_outcome', label: 'Closure outcome (only when closing)', type: 'select', options: ['Solved', 'Unsolved', 'Withdrawn', 'Insufficient Evidence'].map(x => ({ value: x, label: x })) }] : []),
        { name: 'note', label: 'Note', type: 'textarea', required: true }
      ]}
      onSubmit={v => post('/cases/' + caseId + '/status', v)} />,

    diary: <FormModal title="Add Case Diary Update (Zimni)" sub={'Case ' + caseId + ' — assigned Investigation Officer diary entry'} submit="Save diary entry" onClose={close}
      fields={[{ name: 'update_note', label: 'Investigation Diary Note', type: 'textarea', required: true }]}
      onSubmit={v => post('/cases/' + caseId + '/diary', v)} />,

    suspect: <FormModal title="Identify Suspect" sub={'Case ' + caseId + ' — link or register suspect on this assigned case'} submit="Record suspect" onClose={close}
      fields={[
        { name: 'full_name', label: 'Suspect Full Name', required: true },
        { name: 'national_id', label: 'CNIC / National ID (optional)' },
        { name: 'alias', label: 'Alias / Known As (optional)' }
      ]}
      onSubmit={v => post('/cases/' + caseId + '/suspects', v)} />,

    summons: <FormModal title="Issue Summons (CrPC s.68 / s.160)" sub="Calls a participant to appear. Requires assigned IO or in-scope SHO." submit="Issue summons" onClose={close}
      fields={[
        { name: 'participant_id', label: 'Person', type: 'select', required: true, options: opts(d.participants, 'participant_id', p => p.full_name + ' (' + p.role_in_case + ')') },
        { name: 'appear_by', label: 'Appear by', type: 'date', required: true },
        { name: 'reason', label: 'Reason', type: 'textarea', required: true }
      ]}
      onSubmit={v => post('/cases/' + caseId + '/summons', v)} />,

    outcome: m => <FormModal title="Record Summons Result" sub={m.full_name + ', summons #' + m.summons_id} submit="Save result" onClose={close}
      fields={[
        { name: 'outcome', label: 'Result', type: 'select', required: true, options: ['Appeared', 'Did Not Appear', 'Cancelled'].map(x => ({ value: x, label: x })) },
        { name: 'appeared_on', label: 'Date appeared (if appeared)', type: 'date' },
        { name: 'note', label: 'Note', type: 'textarea' }
      ]}
      onSubmit={v => post('/summons/' + m.summons_id + '/outcome', v)} />,

    statement: <FormModal title="Record s.161 Statement / Log Certified s.164 Confession" sub="CrPC s.161 statements are recorded by the assigned IO. CrPC s.164 confessions are recorded solely by a Judicial Magistrate — police only log the certified judicial copy." submit="Save statement" onClose={close}
      initial={{ statement_type: 'Witness-161' }}
      fields={[
        { name: 'participant_id', label: 'Participant', type: 'select', required: true, options: opts(d.participants, 'participant_id', p => p.full_name + ' (' + p.role_in_case + ')') },
        { name: 'statement_type', label: 'Statement Type', type: 'select', required: true, options: [
          { value: 'Witness-161', label: 'Witness-161 (Police IO under CrPC s.161)' },
          { value: 'Suspect-161', label: 'Suspect-161 (Police IO under CrPC s.161)' },
          { value: 'Complainant-161', label: 'Complainant-161 (Police IO under CrPC s.161)' },
          { value: 'Confession-164', label: 'Confession-164 (Judicial Magistrate — Certified Copy)' }
        ] },
        { name: 'court_id', label: 'Court (required for Confession-164 unless Magistrate named)', type: 'select', options: opts(L.courts, 'court_id', x => `${x.court_name} (${x.court_type})`) },
        { name: 'magistrate_name', label: 'Judicial Magistrate Name (for s.164)', placeholder: 'e.g. Judicial Magistrate Section 30, Lahore' },
        { name: 'magistrate_order_ref', label: 'Certified Magistrate Order / Exhibit Ref (for s.164)', placeholder: 'e.g. S164-JM-2026-041' },
        { name: 'statement_text', label: 'Statement text / certified summary', type: 'textarea', required: true, voice: true }
      ]}
      onSubmit={v => post('/cases/' + caseId + '/statements', v)} />,

    custody: <FormModal title="Start Custody (Arrest / Lock-Up Entry)" sub="Police custody is limited to 24 hours (CrPC s.61) before production before a Magistrate." submit="Record arrest" onClose={close}
      fields={[
        { name: 'participant_id', label: 'Suspect', type: 'select', required: true, options: opts(suspects, 'participant_id', p => p.full_name) },
        { name: 'grounds', label: 'Grounds of arrest', type: 'textarea', required: true },
        { name: 'lockup_register_no', label: 'Lock-Up Register No (auto-generated if blank)', placeholder: 'e.g. LKUP-1-2026-0014' },
        { name: 'arrested_at', label: 'Arrest time (leave empty for now)', type: 'datetime' },
        { name: 'delay_exception_reason', label: 'CrPC s.61 Journey / Exception Note (optional)' }
      ]}
      onSubmit={v => post('/custody', v)} />,

    production: m => <FormModal title="Record Magistrate Production (CrPC s.61)" sub={m.full_name + ' — log production before Area Magistrate within 24 hours. Late production is audited permanently.'} submit="Save production" onClose={close}
      fields={[
        { name: 'court_id', label: 'Magistrate Court', type: 'select', required: true, options: opts(L.courts, 'court_id', 'court_name') },
        { name: 'production_note', label: 'Production Note', type: 'textarea' }
      ]}
      onSubmit={v => post('/custody/' + m.custody_id + '/production', v)} />,

    remand: m => <FormModal title="Record Magistrate Physical Remand Order (CrPC s.167)" sub={m.full_name + '. Police cannot grant remand: Magistrate/Court AND Court Order No are mandatory (max 15 days cumulative physical remand). To send to jail, use End Custody -> Sent to Judicial Custody.'} submit="Record remand order" onClose={close}
      initial={{ order_date: today(), remand_type: 'Physical Remand', court_id: (L.courts && L.courts[0]?.court_id) || 1 }}
      fields={[
        { name: 'days', label: 'Days granted (1 to 15)', type: 'number', required: true },
        { name: 'court_id', label: 'Authorizing Magistrate Court', type: 'select', required: true, options: opts(L.courts, 'court_id', 'court_name') },
        { name: 'magistrate', label: 'Magistrate Name', required: true, placeholder: 'e.g. Judicial Magistrate Section 30 Lahore' },
        { name: 'court_order_no', label: 'Court Order Reference No', required: true, placeholder: 'e.g. REM-JM-2026-0118' },
        { name: 'order_date', label: 'Order Authorization Date', type: 'date', required: true },
        { name: 'order_note', label: 'Magistrate Order Terms', type: 'textarea' }
      ]}
      onSubmit={v => post('/custody/' + m.custody_id + '/remand', { ...v, remand_type: 'Physical Remand' })} />,

    endCustody: m => <FormModal title="End Police Custody" sub={m.full_name + ' — Judicial custody transfers require both receiving prison and jail warrant number.'} submit="End custody" onClose={close}
      initial={{ outcome: 'Sent to Judicial Custody', release_type: 'Judicial Custody Transfer' }}
      fields={[
        { name: 'outcome', label: 'Outcome', type: 'select', required: true, options: [{ value: 'Released', label: 'Released' }, { value: 'Sent to Judicial Custody', label: 'Sent to Judicial Custody (Prison)' }] },
        { name: 'release_type', label: 'Legal Basis / Release Type', type: 'select', options: ['Judicial Custody Transfer', 'Court Bail', 'Personal Bond s.169', 'Discharge by Magistrate', 'Other Lawful Release'].map(x => ({ value: x, label: x })) },
        { name: 'judicial_prison_name', label: 'Receiving Prison / Jail (mandatory for Judicial Custody)', placeholder: 'e.g. District Jail (Camp Jail), Lahore' },
        { name: 'jail_warrant_no', label: 'Judicial Custody Warrant No (mandatory for Judicial Custody)', placeholder: 'e.g. JW-LHR-2026-091' },
        { name: 'note', label: 'Order / Release Note', type: 'textarea' }
      ]}
      onSubmit={v => post('/custody/' + m.custody_id + '/end', v)} />,

    bailApp: <FormModal title="Record Bail Application" sub="Records a court bail petition for one specific suspect (never modifies whole-case status)." submit="Record application" onClose={close}
      fields={[
        { name: 'participant_id', label: 'Accused (Suspect)', type: 'select', required: true, options: opts(suspects, 'participant_id', p => p.full_name) },
        { name: 'bail_type', label: 'Bail Type', type: 'select', required: true, options: [{ value: 'Pre-arrest', label: 'Pre-arrest' }, { value: 'Post-arrest', label: 'Post-arrest' }] },
        { name: 'court_id', label: 'Court', type: 'select', required: true, options: opts(L.courts, 'court_id', x => `${x.court_name} (${x.court_type})`) },
        { name: 'application_date', label: 'Application Date', type: 'date' },
        { name: 'conditions_note', label: 'Notes', type: 'textarea' }
      ]}
      initial={{ application_date: today() }} onSubmit={v => post('/cases/' + caseId + '/bail', v)} />,

    bailDec: m => <FormModal title="Record Court Bail Decision" sub={`${m.accused_name} · ${m.bail_type} bail at ${m.court_name} (updates only this suspect's bail state)`} submit="Save court order" onClose={close}
      fields={[
        { name: 'decision', label: 'Court Decision', type: 'select', required: true, options: [{ value: 'Granted', label: 'Granted (by Court)' }, { value: 'Rejected', label: 'Rejected (by Court)' }] },
        { name: 'decided_on', label: 'Decided On', type: 'date', required: true },
        { name: 'court_order_no', label: 'Court Bail Order Reference No', required: true, placeholder: 'e.g. BAIL-ASJ-2026-304' },
        { name: 'judge_name', label: 'Presiding Judge / Magistrate', placeholder: 'e.g. Additional Sessions Judge Lahore' },
        { name: 'surety_amount', label: 'Surety Bond Amount PKR (if Granted)', type: 'number', placeholder: '100000' },
        { name: 'conditions_note', label: 'Court Conditions / Surety Note', type: 'textarea' }
      ]}
      initial={{ decided_on: today() }} onSubmit={v => post('/bail/' + m.bail_id + '/decision', v)} />,

    report: <FormModal title="Prepare Final Report (CrPC s.173)" sub="7-stage statutory pipeline: IO prepares -> In-Charge Inv forwards -> DSP Inv reviews -> SP/DIG approves -> Public Prosecutor scrutinizes (PCPSA 2006 s.9) -> Filed in Court -> Magistrate decides." submit="Prepare report" onClose={close}
      initial={{ report_stage: 'Complete', report_type: 'Challan' }}
      fields={[
        { name: 'report_stage', label: 'Report Stage (CrPC s.173)', type: 'select', required: true,
          options: [{ value: 'Complete', label: 'Complete Report (due within 14 days)' }, { value: 'Interim', label: 'Interim Report (days 15-17 window; PCPSA s.9(6))' }, { value: 'Supplementary', label: 'Supplementary Challan' }] },
        { name: 'report_type', label: 'Outcome Type', type: 'select', required: true,
          options: ['Challan', 'Untraced', 'Cancellation Recommended', 'Insufficient Evidence Against a Suspect'].map(x => ({ value: x, label: x })) },
        { name: 'summary', label: 'Findings summary', type: 'textarea', required: true }
      ]}
      onSubmit={v => post('/cases/' + caseId + '/final-reports', v)} />,

    forward: m => <Confirm title="Forward Final Report to DSP Investigation" text={`Confirm In-Charge Investigation forwarding of ${m.report_type} report #${m.report_id} to DSP Investigation for review.`} onClose={close} onYes={() => post('/final-reports/' + m.report_id + '/forward', {})} />,
    check:   m => <Confirm title="DSP Investigation Review of Final Report" text={`Confirm DSP Investigation / SP Investigation review of forwarded ${m.report_type} report #${m.report_id}.`} onClose={close} onYes={() => post('/final-reports/' + m.report_id + '/check', {})} />,
    approve: m => <Confirm title="SP / DIG Investigation Final Approval" text={`Confirm SP Investigation / DIG Investigation approval of reviewed ${m.report_type} report #${m.report_id} prior to Public Prosecutor scrutiny.`} onClose={close} onYes={() => post('/final-reports/' + m.report_id + '/approve', {})} />,

    submitPros: m => <FormModal title={`Submit Report #${m.report_id} to Public Prosecutor`} sub="Mandatory 3-day statutory scrutiny under Punjab Criminal Prosecution Service Act, 2006 s.9. Prosecutor must cover this case's district/division." submit="Submit for Scrutiny" onClose={close}
      initial={{ prosecutor_id: (L.prosecutors && L.prosecutors[0]?.prosecutor_id) || 1 }}
      fields={[
        { name: 'prosecutor_id', label: 'Public Prosecutor (ADPP / DDPP)', type: 'select', required: true,
          options: opts(L.prosecutors || [], 'prosecutor_id', p => `${p.full_name} (${p.prosecutor_rank} · ${p.office_name})`) }
      ]}
      onSubmit={v => post('/final-reports/' + m.report_id + '/submit-prosecution', v)} />,

    resubmitPros: m => <FormModal title={`Resubmit Report #${m.report_id} After Corrections`} sub="Appends a new scrutiny cycle preserving full return/correction audit history." submit="Resubmit to Prosecutor" onClose={close}
      initial={{ prosecutor_id: m.prosecutor_id || (L.prosecutors && L.prosecutors[0]?.prosecutor_id) || 1 }}
      fields={[
        { name: 'prosecutor_id', label: 'Public Prosecutor', type: 'select', required: true,
          options: opts(L.prosecutors || [], 'prosecutor_id', p => `${p.full_name} (${p.prosecutor_rank})`) },
        { name: 'correction_note', label: 'Written Summary of Deficiencies Rectified', type: 'textarea', required: true }
      ]}
      onSubmit={v => post('/final-reports/' + m.report_id + '/resubmit-prosecution', v)} />,

    prosReview: m => <FormModal title={`Public Prosecutor Scrutiny — Report #${m.report_id}`} sub={`Cycle #${m.cycle_no || 1} (${m.report_stage || 'Complete'}) under PCPSA 2006 s.9(5)-(6). Only the assigned prosecutor may scrutinize.`} submit="Record Scrutiny Decision" onClose={close}
      initial={{ decision: 'Accepted for Filing' }}
      fields={[
        { name: 'decision', label: 'Prosecutor Decision', type: 'select', required: true, options: [{ value: 'Accepted for Filing', label: 'Accepted for Filing in Court' }, { value: 'Returned for Correction', label: 'Returned for Correction (Defects Found)' }] },
        { name: 'deficiencies_note', label: 'Deficiencies (mandatory if Returned for Correction)', type: 'textarea' },
        ...(m.report_stage === 'Interim' ? [
          { name: 'interim_delay_assessment', label: 'PCPSA s.9(6) Interim Delay Assessment (mandatory if Accepted)', type: 'select', options: [
            { value: 'Compelling - Postpone Trial', label: 'Compelling Reasons — Request Court to Postpone Trial' },
            { value: 'Not Compelling - Commence Trial', label: 'Not Compelling — Request Court to Commence Trial' }
          ] },
          { name: 'interim_delay_reasons', label: 'PCPSA s.9(6) Evaluation of Delay Reasons (mandatory if Accepted)', type: 'textarea' }
        ] : []),
        { name: 'review_remarks', label: 'Scrutiny Remarks', type: 'textarea' }
      ]}
      onSubmit={v => post('/prosecution/' + m.review_id + '/review', v)} />,

    prosReassign: m => <FormModal title={`Reassign Scrutiny File — Review #${m.review_id}`} sub="Authorized Senior Prosecutor (DDPP / DPP) reassignment. Permanently recorded in prosecution_reassignments." submit="Reassign Prosecutor" onClose={close}
      fields={[
        { name: 'new_prosecutor_id', label: 'New Assigned Public Prosecutor', type: 'select', required: true,
          options: opts((L.prosecutors || []).filter(p => p.prosecutor_id !== m.prosecutor_id), 'prosecutor_id', p => `${p.full_name} (${p.prosecutor_rank} · ${p.office_name})`) },
        { name: 'reason', label: 'Written Reason for Reassignment', type: 'textarea', required: true }
      ]}
      onSubmit={v => post('/prosecution/' + m.review_id + '/reassign', v)} />,

    fileCourt: m => <FormModal title={`File Report #${m.report_id} in Competent Court`} sub="Records official court institution timestamp used for statutory CrPC s.173 SLA compliance." submit="File in Court" onClose={close}
      initial={{ court_id: (L.courts && L.courts[0]?.court_id) || 1, court_filing_no: `DPP-LHR-${new Date().getFullYear()}-${String(m.report_id).padStart(4, '0')}` }}
      fields={[
        { name: 'court_id', label: 'Competent Court', type: 'select', required: true, options: opts(L.courts, 'court_id', ct => `${ct.court_name} (${ct.court_type})`) },
        { name: 'court_filing_no', label: 'Court Filing / Institution No', required: true },
        { name: 'filing_note', label: 'Filing Note (optional)', type: 'textarea' }
      ]}
      onSubmit={v => post('/final-reports/' + m.report_id + '/file-court', v)} />,

    decision: m => <FormModal title="Record Magistrate Decision on Filed Report" sub={`Report #${m.report_id} (Court Ref: ${m.court_filing_no || 'Filed'}). Police/Prosecutor only record the Magistrate's certified order.`} submit="Save Magistrate Order" onClose={close}
      initial={{ court_id: m.court_id || (L.courts && L.courts[0]?.court_id) || 1, decided_on: today() }}
      fields={[
        { name: 'decision', label: 'Magistrate Decision', type: 'select', required: true, options: [{ value: 'Accepted', label: 'Accepted' }, { value: 'Rejected', label: 'Rejected (Further Investigation Ordered)' }] },
        { name: 'court_id', label: 'Competent Court', type: 'select', required: true, options: opts(L.courts, 'court_id', 'court_name') },
        { name: 'judicial_order_no', label: 'Certified Magistrate Order Ref No', required: true, placeholder: 'e.g. JM-LHR-2026-0215' },
        { name: 'decided_on', label: 'Order Date', type: 'date', required: true },
        { name: 'note', label: 'Magistrate Order Summary', type: 'textarea' }
      ]}
      onSubmit={v => post('/final-reports/' + m.report_id + '/decision', v)} />,

    suspectVerdict: m => <FormModal title="Record Individual Suspect Judicial Outcome" sub="Applies ONLY to the selected suspect. Never closes the whole case or ends IO assignments while other suspects remain pending trial." submit="Save Suspect Verdict" onClose={close}
      initial={{ participant_id: m?.participant_id || '', suspect_outcome: 'Acquitted', court_id: currentReport?.court_id || (L.courts && L.courts[0]?.court_id) || 1, judgment_date: today() }}
      fields={[
        { name: 'participant_id', label: 'Accused (Suspect)', type: 'select', required: true, options: opts(suspects, 'participant_id', p => `${p.full_name} (Current: ${p.judicial_outcome || 'Pending Trial'})`) },
        { name: 'suspect_outcome', label: 'Individual Suspect Judicial Outcome', type: 'select', required: true, options: ['Pending Trial', 'Discharged', 'Acquitted', 'Convicted', 'Compounded', 'Proceedings Dropped'].map(x => ({ value: x, label: x })) },
        { name: 'court_id', label: 'Competent Court', type: 'select', required: true, options: opts(L.courts, 'court_id', ct => `${ct.court_name} (${ct.court_type})`) },
        { name: 'court_case_no', label: 'Certified Court Order / Judgment Ref No', required: true, placeholder: 'e.g. JM-ORD-2026-412' },
        { name: 'judgment_date', label: 'Order / Judgment Date', type: 'date', required: true },
        { name: 'judgment_summary', label: 'Certified Judicial Order Summary', type: 'textarea', required: true }
      ]}
      onSubmit={v => {
        const dispStatus = v.suspect_outcome === 'Pending Trial' ? 'Under Trial'
          : v.suspect_outcome === 'Acquitted' ? 'Acquitted'
          : v.suspect_outcome === 'Convicted' ? 'Convicted' : 'Disposed by Court';
        return post('/cases/' + caseId + '/judicial-disposition', { ...v, disposition_status: dispStatus, close_case: false });
      }} />,

    caseDisposition: <FormModal title="Record Whole-Case Judicial Status / Disposal" sub="For multi-suspect cases, all suspects must have individual verdicts recorded before whole-case terminal disposal (use Disposed by Court for mixed verdicts)." submit="Save Case Disposition" onClose={close}
      initial={{ disposition_status: 'Under Trial', court_id: currentReport?.court_id || (L.courts && L.courts[0]?.court_id) || 1, judgment_date: today() }}
      fields={[
        { name: 'disposition_status', label: 'Case-Level Judicial Status / Disposal', type: 'select', required: true,
          options: ['Under Trial', 'Cancelled by Magistrate', 'Acquitted', 'Convicted', 'Disposed by Court'].map(x => ({ value: x, label: x })) },
        { name: 'court_id', label: 'Competent Court', type: 'select', required: true, options: opts(L.courts, 'court_id', ct => `${ct.court_name} (${ct.court_type})`) },
        { name: 'court_case_no', label: 'Certified Court Case / Judgment Ref No', required: true, placeholder: 'e.g. SC-LHR-2026-884' },
        { name: 'judgment_date', label: 'Order / Judgment Date', type: 'date', required: true },
        { name: 'judgment_summary', label: 'Certified Court Order / Judgment Summary', type: 'textarea', required: true }
      ]}
      onSubmit={v => post('/cases/' + caseId + '/judicial-disposition', { ...v, participant_id: null })} />,

    hearing: <FormModal title="Schedule Court Hearing" sub={'Case ' + caseId} submit="Schedule" onClose={close}
      fields={[
        { name: 'court_id', label: 'Court', type: 'select', required: true, options: opts(L.courts, 'court_id', x => x.court_name + ' (' + x.court_type + ')') },
        { name: 'hearing_date', label: 'Date', type: 'date', required: true },
        { name: 'purpose', label: 'Purpose', type: 'select', required: true, options: ['Remand', 'Bail', 'Final Report', 'Trial', 'Judgment', 'Other'].map(x => ({ value: x, label: x })) }
      ]}
      onSubmit={v => post('/cases/' + caseId + '/hearings', v)} />,

    hearingOutcome: m => <FormModal title="Record Hearing Outcome" sub={m.court_name + ', ' + fmtDate(m.hearing_date) + ', ' + m.purpose} submit="Save outcome" onClose={close}
      fields={[
        { name: 'outcome', label: 'Outcome', type: 'select', required: true, options: ['Held', 'Adjourned', 'Cancelled'].map(x => ({ value: x, label: x })) },
        { name: 'next_date', label: 'Next hearing date (only if adjourned)', type: 'date' },
        { name: 'note', label: 'What happened', type: 'textarea', required: true }
      ]}
      onSubmit={v => post('/hearings/' + m.hearing_id + '/outcome', v)} />,

    link: <FormModal title="Link Related Case (IO Coordination)" sub="Separate FIRs are never merged. Link related cases for gang/pattern tracking and IO coordination." submit="Link cases" onClose={close}
      fields={[
        { name: 'related_case_id', label: 'Related Case ID', type: 'number', required: true },
        { name: 'link_type', label: 'Link Type', type: 'select', required: true, options: ['Same Gang', 'Same Pattern', 'Same Suspect', 'Same Weapon', 'IO Coordination', 'Related Offence'].map(x => ({ value: x, label: x })) },
        { name: 'status', label: 'Link Status', type: 'select', required: true, options: (canConfirmLk ? ['Active', 'Confirmed'] : ['Active']).map(x => ({ value: x, label: x })) },
        { name: 'coordination_note', label: 'IO Coordination Note', type: 'textarea', required: true }
      ]}
      onSubmit={v => post('/cases/' + caseId + '/links', v)} />,

    team: <FormModal title="Add Specialized Team / JIT Member" sub="Allowed for High or Critical priority cases only. Requires SHO and SP (team.create) approval." submit="Add member" onClose={close}
      fields={[
        { name: 'team_type', label: 'Team Type', type: 'select', required: true, options: [{ value: 'JIT', label: 'JIT (Joint Investigation Team)' }, { value: 'Specialized Team', label: 'Specialized Team' }] },
        { name: 'officer_id', label: 'Officer', type: 'select', required: true, options: opts(L.officers.filter(o => o.duty_status === 'Active'), 'officer_id', o => `${o.full_name} (${o.rank_code} · ${o.station_name})`) },
        { name: 'team_role', label: 'Role in Team', required: true, placeholder: 'e.g. JIT Lead, Co-Investigator, Forensics Liaison' },
        { name: 'sho_approved_by', label: 'SHO Approval', type: 'select', required: true, options: opts(shosAndAbove, 'officer_id', o => `${o.full_name} (${o.designation_name || o.rank_name})`) },
        { name: 'sp_approved_by', label: 'SP-Level Approval (SP+)', type: 'select', required: true, options: opts(spOfficers, 'officer_id', o => `${o.full_name} (${o.rank_name})`) },
        { name: 'note', label: 'Order Note', type: 'textarea' }
      ]}
      initial={{ sp_approved_by: user.officer_id }}
      onSubmit={v => post('/cases/' + caseId + '/teams', v)} />,

    collectEvid: <FormModal title="Collect Physical Evidence" sub={'Case ' + caseId + ' — assigned IO becomes initial holder in chain of custody.'} submit="Collect evidence" onClose={close}
      fields={[
        { name: 'description', label: 'Evidence Description', type: 'textarea', required: true, placeholder: 'e.g. Sealed CCTV hard drive recovered from Liberty Market shop #14' },
        { name: 'location_id', label: 'Collection Location (optional)', type: 'select', options: opts(L.locations.filter(l => l.station_id === c.station_id), 'location_id', l => `${l.area_name} — ${l.address}`) }
      ]}
      onSubmit={v => post('/cases/' + caseId + '/evidence', v)} />,

    transferEvid: m => <FormModal title={`Transfer Evidence #${m.evidence_id}`} sub={`${m.description} (Current holder: ${m.holder}). Chain of custody is immutable.`} submit="Record handover" onClose={close}
      fields={[
        { name: 'to_officer_id', label: 'Receiving Active Officer', type: 'select', required: true, options: opts(L.officers.filter(o => o.duty_status === 'Active' && o.officer_id !== m.current_holder_id), 'officer_id', o => `${o.full_name} (${o.rank_code} · ${o.designation_name || o.branch} · ${o.station_name})`) },
        { name: 'authorized_by', label: 'SHO Authorization (required if holder is On Leave)', type: 'select', options: opts(shosAndAbove, 'officer_id', o => `${o.full_name} (${o.designation_name || o.rank_name})`) },
        { name: 'reason', label: 'Reason for Handover', type: 'textarea', required: true }
      ]}
      initial={{ authorized_by: m.current_holder_id !== user.officer_id && canAssign ? user.officer_id : '' }}
      onSubmit={v => post('/evidence/' + m.evidence_id + '/transfer', { ...v, from_officer_id: m.current_holder_id })} />,

    dispEvid: m => <FormModal title={`Update Evidence #${m.evidence_id} Disposition`} sub={m.description} submit="Save disposition" onClose={close}
      fields={[{ name: 'new_status', label: 'New Disposition Status', type: 'select', required: true, options: ['In Lab', 'Sent to Court', 'Returned', 'Destroyed'].map(x => ({ value: x, label: x })) }]}
      onSubmit={v => post('/evidence/' + m.evidence_id + '/disposition', v)} />,

    attachEvid: m => <MediaAttachModal caseId={caseId} targetKind="evidence" targetId={m.evidence_id}
      targetLabel={`Evidence #${m.evidence_id}: ${m.description}`} defaultMode="upload" onClose={close} />,

    attachStmt: m => <MediaAttachModal caseId={caseId} targetKind="statement" targetId={m.statement_id}
      targetLabel={`Statement #${m.statement_id} (${m.participant_name})`} defaultMode="record" onClose={close} />,

    requestTransfer: <FormModal
      title="Request Change of Investigation (Art. 18A)"
      sub={`Case ${caseId} · Tier #${xferData.next_transfer_number || '-'} routed to ${xferData.next_board_level || 'Standing Board'}. Tiers 1 & 2 use 7 working days; incoming IO must be Investigation Wing with rank >= outgoing IO.`}
      submit="Submit Art. 18A Application"
      onClose={close}
      fields={[
        { name: 'requested_by_party', label: 'Requested By Party', type: 'select', required: true, options: ['Complainant', 'Accused', 'Officer'].map(x => ({ value: x, label: x })) },
        { name: 'to_officer_id', label: 'Proposed Incoming Investigation Wing IO (optional)', type: 'select',
          options: opts(invOfficers.filter(o => o.officer_id !== c.primary_officer_id), 'officer_id', o => `${o.full_name} (${o.rank_code} · ${o.station_name})`) },
        { name: 'reason', label: 'Written Grounds for Transfer Application', type: 'textarea', required: true }
      ]}
      onSubmit={v => post('/cases/' + caseId + '/transfers', v)} />,

    recommendTransfer: m => <FormModal
      title={`Art. 18A Standing Board Recommendation — Tier #${m.transfer_number}`}
      sub={`${m.board_name || m.board_level} (Chair: ${m.chairperson_name || '-'}). Required prior to ${m.competent_authority_title || m.competent_authority_role} speaking order.`}
      submit="Record Recommendation"
      onClose={close}
      initial={{ recommendation: 'Recommend Approve' }}
      fields={[
        { name: 'recommendation', label: 'Standing Board Recommendation', type: 'select', required: true,
          options: [{ value: 'Recommend Approve', label: 'Recommend Approve — Transfer Investigation' }, { value: 'Recommend Reject', label: 'Recommend Reject — Retain Current IO' }] },
        { name: 'recommendation_note', label: 'Written Board Deliberation Findings', type: 'textarea', required: true }
      ]}
      onSubmit={v => post('/transfers/' + m.transfer_id + '/recommend', v)} />,

    decideTransfer: m => <FormModal
      title={`Art. 18A Competent Authority Speaking Order — Tier #${m.transfer_number}`}
      sub={`Authority: ${m.competent_authority_title || m.competent_authority_role} · Board Recommendation: ${m.board_recommendation}.`}
      submit="Issue Speaking Order"
      onClose={close}
      initial={{ decision: 'Approved', to_officer_id: m.to_officer_id || '' }}
      fields={[
        { name: 'decision', label: 'Final Speaking Order', type: 'select', required: true,
          options: [{ value: 'Approved', label: 'Approved — Atomically Transfer Primary IO' }, { value: 'Rejected', label: 'Rejected — Retain Current IO' }] },
        { name: 'to_officer_id', label: 'Incoming Investigation Wing Primary IO (required if Approved)', type: 'select',
          options: opts(invOfficers.filter(o => o.officer_id !== m.from_officer_id), 'officer_id', o => `${o.full_name} (${o.rank_code} · ${o.station_name})`) },
        { name: 'decision_note', label: 'Official Speaking Order & Reasons', type: 'textarea', required: true }
      ]}
      onSubmit={v => post('/transfers/' + m.transfer_id + '/decide', v)} />
  };

  const form = modal && (typeof forms[modal.k] === 'function' ? forms[modal.k](modal.row) : forms[modal.k]);
  const btn = (allowed, label, k, row, cls = 'btn sm') => allowed && <button type="button" className={cls} onClick={() => open(k, row)}>{tr(label)}</button>;

  return (
    <div className="cv-dossier-wrap">
      {/* A. COMPACT EXECUTIVE CASE HEADER */}
      <section className="cv-case-hdr" aria-label="Case header">
        <div className="cv-case-hdr-top">
          <div className="cv-case-hdr-main">
            <nav className="cv-crumb" aria-label="Breadcrumb">
              <a href="#/cases">{tr('Cases')}</a>
              <span aria-hidden="true">/</span>
              <span>Case {caseId}</span>
              {c.fir_label && <><span aria-hidden="true">·</span><span>FIR {c.fir_label} (s.154)</span></>}
            </nav>
            <div className="cv-case-title-row">
              <h2 className="serif">Case {caseId} · {c.category_name}</h2>
              <div className="cv-case-pills">
                <Pill>{c.status_name}</Pill>
                <Pill kind={c.priority === 'Critical' ? 'red' : c.priority === 'High' ? 'amber' : 'green'}>{c.priority} Priority</Pill>
                <Pill kind={c.is_cognizable ? 'green' : 'amber'}>{c.is_cognizable ? 'Cognizable' : 'Non-cognizable'}</Pill>
                <Pill kind={c.is_bailable ? 'green' : 'red'}>{c.is_bailable ? 'Bailable' : 'Non-bailable'}</Pill>
              </div>
            </div>
            <div className="cv-case-meta">
              <span><b>{tr('Sections')}:</b> {c.sections || 'None attached'}</span>
              <span aria-hidden="true">·</span>
              <span>{c.station_name}{c.sub_division_name ? ` (${c.sub_division_name})` : ''}</span>
              {c.address && <><span aria-hidden="true">·</span><span>{c.address}</span></>}
            </div>
          </div>

          <div className="cv-case-hdr-actions">
            {nextAction && (
              <button type="button" className={'btn sm' + (nextAction.kind === 'gold' ? ' gold' : '')} onClick={nextAction.onClick}>
                {tr(nextAction.label)}
              </button>
            )}
            {secondaryActions.length > 0 && (
              <div className="cv-more-wrap" ref={menuRef}>
                <button
                  type="button"
                  className="btn sm ghost"
                  aria-haspopup="menu"
                  aria-expanded={menuOpen}
                  onClick={() => setMenuOpen(o => !o)}
                >
                  {tr('Actions')} ▾
                </button>
                {menuOpen && (
                  <div className="cv-more-menu" role="menu">
                    {secondaryActions.map(a => (
                      <button key={a.label} type="button" role="menuitem" onClick={a.onClick}>{tr(a.label)}</button>
                    ))}
                  </div>
                )}
              </div>
            )}
          </div>
        </div>

        {/* B. ACCURATE 5-STAGE LEGAL LIFECYCLE BAR (FIR -> Investigation -> Prosecution -> Court -> Disposition) */}
        <div className="cv-lifecycle" aria-label="Case lifecycle">
          {lifecycle.map((st, idx) => (
            <button
              key={st.key}
              type="button"
              className={`cv-lc-step is-${st.state}`}
              onClick={st.go}
              title={`Open ${st.title}`}
            >
              <span className="cv-lc-dot">{st.state === 'done' ? '✓' : idx + 1}</span>
              <span className="cv-lc-txt">
                <span className="cv-lc-title">{tr(st.title)}</span>
                <span className="cv-lc-sub">{st.sub}</span>
              </span>
            </button>
          ))}
        </div>

        {/* Associated parallel workflows strip (Custody, Bail, Evidence — independent of linear case stages) */}
        <div className="cv-assoc-strip" aria-label="Associated workflows">
          <span className="cv-assoc-lbl">{tr('Associated Workflows')}:</span>
          <button type="button" className="cv-assoc-chip" onClick={() => setTab('custody')}>
            {tr('Custody & Bail')}: <b>{inCustody ? `${activeCustody.length} in lock-up` : `${d.custody?.length || 0} custody`}</b> · <b>{d.bail?.length || 0} bail</b>
            {hasCustodyBreach && <span className="cv-dot-alert" title="24h breach flagged" />}
          </button>
          <button type="button" className="cv-assoc-chip" onClick={() => setTab('evidence')}>
            {tr('Evidence')}: <b>{d.evidence?.length || 0} exhibits</b> · <b>{d.attachments?.length || 0} files</b>
          </button>
          {xferList.length > 0 && (
            <button type="button" className="cv-assoc-chip" onClick={() => { setTab('investigation'); setInvSub('transfer'); }}>
              Art. 18A: <b>{xferList.length} app(s)</b>{xferData.has_pending ? ' (Pending)' : ''}
            </button>
          )}
        </div>
      </section>

      {msg && <div className="ok">{msg}</div>}
      {hasAny('warrant.view', 'watchlist.check') && <CasePoBanner caseId={caseId} />}

      {/* C. COMPACT HORIZONTAL DOSSIER TABS (6 GROUPED TABS — NO SECOND SIDEBAR) */}
      <div className="cv-dossier-tabs" role="tablist" aria-label="Case dossier sections">
        {mainTabs.map(t => (
          <button
            key={t.id}
            type="button"
            role="tab"
            aria-selected={tab === t.id}
            className={'cv-dtab' + (tab === t.id ? ' on' : '')}
            onClick={() => { setTab(t.id); setModal(null); }}
          >
            <span>{tr(t.label)}</span>
            {t.cnt > 0 && <span className={'cv-dtab-cnt' + (t.alert ? ' alert' : '')}>{t.cnt}</span>}
          </button>
        ))}
      </div>

      {/* ================================================================= */}
      {/* TAB 1: OVERVIEW (CLEAN TWO-COLUMN EXECUTIVE WORKSPACE)            */}
      {/* ================================================================= */}
      {tab === 'overview' && (
        <div className="cv-ov-grid">
          <div className="cv-ov-col">
            <Card className="cv-compact-card" title="Case Summary & Command">
              <div className="kv">
                <div><small>Responsible SHO</small><b>{c.sho_name || '-'}</b></div>
                <div><small>Assigned Primary IO</small><b>{c.primary_officer || 'Unassigned'}</b></div>
                <div><small>Station &amp; Circle</small><span>{c.station_name}<div className="muted small">{c.sub_division_name || 'Lahore'}</div></span></div>
                <div><small>Opened</small><span>{fmtDT(c.opened_at)}</span></div>
                <div><small>Case Disposal / Closure</small><span>{c.closed_at ? `${fmtDT(c.closed_at)} (${c.closure_outcome})` : 'Active / Pending'}</span></div>
                <div><small>Court Case Ref</small><span>{c.court_case_no ? `${c.court_case_no} (${c.judicial_court_name || 'Court'})` : 'Not in trial yet'}</span></div>
              </div>
              {c.narrative && (
                <div className="cv-narrative-box">
                  <small>FIR Narrative (CrPC s.154)</small>
                  <p>{c.narrative}</p>
                </div>
              )}
              {d.sections?.length > 0 && (
                <div style={{ marginTop: 12 }}>
                  <div className="small muted" style={{ marginBottom: 6, fontWeight: 600, textTransform: 'uppercase', letterSpacing: '.06em' }}>Applicable Legal Sections (CrPC Second Schedule)</div>
                  <div className="cv-sec-chips">
                    {d.sections.map(sec => (
                      <span key={sec.section_id} className="cv-sec-chip" title={sec.schedule_note || sec.offence_title}>
                        <b>{sec.law} {sec.section_no}</b> — {sec.offence_title}
                        <Pill kind={sec.is_bailable ? 'green' : 'red'}>{sec.is_bailable ? 'Bailable' : 'Non-bailable'}</Pill>
                      </span>
                    ))}
                  </div>
                </div>
              )}
            </Card>

            <Card className="cv-compact-card" title={`Suspect Status Snapshot (${suspects.length})`} action={btn(canSuspect, '+ Identify Suspect', 'suspect', null, 'btn sm ghost')}>
              {suspects.length === 0 ? (
                <div className="cv-empty-inline">No suspects identified yet on this case.</div>
              ) : (
                <Table rows={suspects} cols={[
                  { h: 'Suspect', f: r => <b>{r.full_name}</b> },
                  { h: 'Custody', f: r => <Pill kind={r.custody_state === 'Police Custody' ? 'red' : r.custody_state === 'Judicial Custody' ? 'blue' : 'grey'}>{r.custody_state || 'Not Arrested'}</Pill> },
                  { h: 'Bail', f: r => <Pill kind={String(r.bail_state || '').includes('Granted') ? 'green' : r.bail_state === 'Rejected' ? 'red' : 'grey'}>{r.bail_state || 'None'}</Pill> },
                  { h: 'Judicial Verdict', f: r => r.judicial_outcome ? <Pill kind={r.judicial_outcome === 'Convicted' ? 'red' : r.judicial_outcome === 'Acquitted' ? 'green' : 'blue'}>{r.judicial_outcome}</Pill> : <span className="muted small">Pending</span> }
                ]} />
              )}
            </Card>

            <Card className="cv-compact-card" title="Officer Assignment History" action={btn(canAssign, 'Assign / Reassign IO', 'assign', null, 'btn sm ghost')}>
              <Table rows={d.assignments} empty="No officer assigned yet." cols={[
                { h: 'Officer', f: r => <b>{r.full_name}</b> },
                { h: 'Rank', k: 'rank_code' },
                { h: 'Role', k: 'assignment_type' },
                { h: 'From', f: r => fmtDate(r.start_date) },
                { h: 'To', f: r => r.end_date ? fmtDate(r.end_date) : <Pill kind="green">Current</Pill> }
              ]} />
            </Card>
          </div>

          <div className="cv-ov-col">
            {nextAction && (
              <section className="cv-next-card" aria-label="Next authorized action">
                <div className="cv-next-eyebrow">{tr('Next Authorized Step')}</div>
                <p className="cv-next-desc">{nextAction.desc}</p>
                <button type="button" className={'btn sm' + (nextAction.kind === 'gold' ? ' gold' : '')} onClick={nextAction.onClick}>
                  {tr(nextAction.label)}
                </button>
              </section>
            )}

            <Card className="cv-compact-card" title="Statutory Deadlines & Compliance">
              <div className="cv-dl-list">
                <div className="cv-dl-row">
                  <span>CrPC s.173 Challan SLA</span>
                  {sla ? (
                    <Pill kind={sla.statutory_deadline_met ? 'green' : sla.is_statutorily_overdue ? 'red' : 'amber'}>
                      {sla.sla_band}
                    </Pill>
                  ) : <span className="muted small">No FIR linked</span>}
                </div>
                {sla?.first_court_submitted_at && (
                  <div className="cv-dl-row">
                    <span>First Court Filing ({sla.first_filed_stage})</span>
                    <b>{fmtDate(sla.first_court_submitted_at)} (Day {sla.first_filed_days_since_fir})</b>
                  </div>
                )}
                <div className="cv-dl-row">
                  <span>Active Lock-Up Custody (s.61 / s.167)</span>
                  {inCustody
                    ? <Pill kind="red">{activeCustody.length} In Custody</Pill>
                    : hasCustodyBreach
                      ? <Pill kind="red">Historical 24h Breach Audited</Pill>
                      : <span className="muted small">None active</span>}
                </div>
                {activeProsReview && (
                  <div className="cv-dl-row">
                    <span>Prosecutor 3-Day Scrutiny (PCPSA s.9)</span>
                    <Pill kind={activeProsReview.is_scrutiny_overdue ? 'red' : 'blue'}>
                      {activeProsReview.is_scrutiny_overdue ? 'OVERDUE (>72h)' : `${activeProsReview.hours_to_scrutiny_due}h left`} · {activeProsReview.prosecutor_name}
                    </Pill>
                  </div>
                )}
                {xferData.has_pending && (
                  <div className="cv-dl-row">
                    <span>Art. 18A Transfer Board</span>
                    <Pill kind="amber">Pending Tier #{xferList.find(x => x.status === 'Pending')?.transfer_number}</Pill>
                  </div>
                )}
              </div>
            </Card>

            <Card className="cv-compact-card" title="Recent Activity" action={<button type="button" className="link small" onClick={() => { setTab('investigation'); setInvSub('diary'); }}>Full Diary ({d.updates?.length || 0})</button>}>
              {(d.updates || []).length === 0 ? (
                <div className="cv-empty-inline">No case diary entries recorded yet.</div>
              ) : (
                <ul className="cv-feed">
                  {(d.updates || []).slice(0, 8).map(u => (
                    <li key={u.update_id}>
                      <div className="cv-feed-meta"><b>{u.officer_name}</b><span>{fmtDT(u.updated_at)}</span></div>
                      <div className="cv-feed-note">{u.update_note}</div>
                    </li>
                  ))}
                </ul>
              )}
            </Card>
          </div>
        </div>
      )}

      {/* ================================================================= */}
      {/* TAB 2: INVESTIGATION (DIARY, FIR, PARTICIPANTS, STATEMENTS, JIT,  */}
      {/*        RELATED CASES & GRAPH, ART. 18A TRANSFER BOARDS)           */}
      {/* ================================================================= */}
      {tab === 'investigation' && (
        <>
          <div className="cv-subtabs" role="tablist" aria-label="Investigation sections">
            {[
              ['diary',        'Case Diary',           d.updates?.length || 0],
              ['fir',          'FIR (s.154)',          d.sections?.length || 0],
              ['participants', 'Participants & Summons', (d.participants?.length || 0) + (d.summons?.length || 0)],
              ['statements',   'Statements (s.161/164)', d.statements?.length || 0],
              ['jit',          'JIT / Team',           d.teams?.length || 0],
              ['links',        'Related Cases',        d.links?.length || 0],
              ['transfer',     'Art. 18A Transfer',    xferList.length]
            ].map(([k, lbl, cnt]) => (
              <button key={k} type="button" role="tab" aria-selected={invSub === k} className={'cv-subtab' + (invSub === k ? ' on' : '')} onClick={() => setInvSub(k)}>
                {tr(lbl)}{cnt > 0 ? ` (${cnt})` : ''}
              </button>
            ))}
          </div>

          {invSub === 'diary' && (
            <Card className="cv-compact-card" title="Investigation Case Diary (Zimni)" action={btn(canDiary, '+ Add Diary Note', 'diary', null, 'btn sm gold')}>
              <Table rows={d.updates} empty="No case diary entries recorded yet." cols={[
                { h: 'When', f: r => fmtDT(r.updated_at) },
                { h: 'Officer', f: r => <b>{r.officer_name}</b> },
                { h: 'Diary Entry', k: 'update_note' }
              ]} />
            </Card>
          )}

          {invSub === 'fir' && (
            <Card className="cv-compact-card" title={c.fir_label ? `First Information Report ${c.fir_label} (CrPC s.154)` : 'First Information Report'}
              action={c.fir_label && canPrintFir && <button type="button" className="btn sm gold" onClick={() => setPrintDoc({ type: 'fir', id: caseId })}>Print FIR</button>}>
              {c.fir_label ? (
                <>
                  <p style={{ marginTop: 0 }}>{c.narrative}</p>
                  <Table rows={d.sections} empty="No legal sections recorded." cols={[
                    { h: 'Law', k: 'law' },
                    { h: 'Section', f: r => <b>{r.section_no}</b> },
                    { h: 'Offence', k: 'offence_title' },
                    { h: 'Cognizable', f: r => <Pill kind={r.is_cognizable ? 'green' : 'amber'}>{r.is_cognizable ? 'Yes' : 'No'}</Pill> },
                    { h: 'Bailable', f: r => <Pill kind={r.is_bailable ? 'green' : 'red'}>{r.is_bailable ? 'Yes' : 'No'}</Pill> },
                    { h: 'CrPC Schedule Note', k: 'schedule_note', cls: 'small muted' }
                  ]} />
                </>
              ) : <div className="cv-empty-inline">No FIR is linked to this case.</div>}
            </Card>
          )}

          {invSub === 'participants' && (
            <>
              <Card className="cv-compact-card" title="Case Participants" action={btn(canSuspect, '+ Identify Suspect', 'suspect', null, 'btn sm gold')}>
                <Table rows={d.participants} empty="No participants recorded." cols={[
                  { h: 'Name', f: r => <b>{r.full_name}</b> },
                  { h: 'Role', f: r => <Pill kind={r.role_in_case === 'Suspect' ? 'red' : 'blue'}>{r.role_in_case}</Pill> },
                  { h: 'Alias', k: 'alias' },
                  { h: 'Custody / Bail', f: r => r.role_in_case === 'Suspect' ? <span>{r.custody_state || 'Not Arrested'} · {r.bail_state || 'None'}</span> : '-' },
                  { h: 'Judicial Outcome', f: r => r.judicial_outcome ? <Pill>{r.judicial_outcome}</Pill> : '-' },
                  { h: 'Summons (Called / Appeared)', f: r => `${r.times_called} / ${r.times_appeared}` }
                ]} />
              </Card>
              <Card className="cv-compact-card" title="Summons Register (CrPC s.68 / s.160)" action={btn(canSummons, '+ Issue Summons', 'summons')}>
                <Table rows={d.summons} empty="No summons issued." cols={[
                  { h: '#', k: 'summons_id' },
                  { h: 'Person', f: r => <span><b>{r.full_name}</b> <span className="muted small">({r.role_in_case})</span></span> },
                  { h: 'Issued', f: r => fmtDate(r.issued_on) },
                  { h: 'Appear By', f: r => fmtDate(r.appear_by) },
                  { h: 'Reason', k: 'reason', cls: 'small' },
                  { h: 'Status', f: r => <Pill>{r.status}</Pill> },
                  { h: '', f: r => (
                    <div className="row-actions">
                      {canPrintSmn && <button type="button" className="btn sm ghost" onClick={() => setPrintDoc({ type: 'summons', id: r.summons_id })}>Print</button>}
                      {r.status === 'Issued' && btn(canSummons, 'Result', 'outcome', r)}
                    </div>
                  ) }
                ]} />
              </Card>
            </>
          )}

          {invSub === 'statements' && (
            <Card className="cv-compact-card" title="Witness & Accused Statements (CrPC s.161 vs Judicial s.164)" action={btn(canStmt, '+ Record Statement', 'statement', null, 'btn sm gold')}>
              <p className="note" style={{ marginTop: 0 }}>
                Police s.161 statements are recorded by the assigned IO. CrPC s.164 confessions are recorded solely by a Judicial Magistrate — police only log/attach the certified judicial copy with order reference.
              </p>
              <Table rows={d.statements} empty="No statements recorded yet." cols={[
                { h: '#', k: 'statement_id' },
                { h: 'Type & Authority', f: r => (
                  <div>
                    <Pill kind={r.statement_type === 'Confession-164' ? 'amber' : 'blue'}>{r.statement_type || 's.161'}</Pill>
                    <div className="muted small">{r.recorded_by_authority || 'Police IO (CrPC s.161)'}</div>
                    {r.magistrate_order_ref && <div className="small">Ref: <b>{r.magistrate_order_ref}</b></div>}
                  </div>
                ) },
                { h: 'Person', f: r => <span><b>{r.participant_name}</b><div className="muted small">{r.role_in_case}</div></span> },
                { h: 'Logged By / Date', f: r => <span>{r.recorded_by_name}<div className="muted small">{fmtDT(r.recorded_at)}</div></span> },
                { h: 'Statement & Audio Files', f: r => {
                  const atts = (d.attachments || []).filter(a => a.statement_id === r.statement_id);
                  return (
                    <div>
                      <div className="small">{r.statement_text}</div>
                      {atts.map(a => <AttachmentViewer key={a.attachment_id} item={a} />)}
                    </div>
                  );
                } },
                { h: '', f: r => btn(canStmt, '+ Audio / File', 'attachStmt', r, 'btn sm ghost') }
              ]} />
            </Card>
          )}

          {invSub === 'jit' && (
            <Card className="cv-compact-card" title="Specialized Team / JIT (High & Critical Priority Only)" action={btn(canTeam && ['High', 'Critical'].includes(c.priority), '+ Add Team / JIT Member', 'team')}>
              <p className="note" style={{ marginTop: 0 }}>Constituting a Specialized Team or JIT requires a High or Critical priority case and separate SHO and SP-level approvals.</p>
              <Table rows={d.teams} empty="No specialized team or JIT constituted for this case." cols={[
                { h: 'Type', f: r => <Pill kind="amber">{r.team_type}</Pill> },
                { h: 'Officer', f: r => <b>{r.officer_name}</b> },
                { h: 'Rank', k: 'rank_name' },
                { h: 'Team Role', k: 'team_role' },
                { h: 'SHO / SP Approvals', f: r => <span className="small">{r.sho_approver_name} / {r.sp_approver_name}</span> },
                { h: 'Formed', f: r => fmtDate(r.formed_at) }
              ]} />
            </Card>
          )}

          {invSub === 'links' && (
            <>
              <Card className="cv-compact-card" title="Linked Related Cases (Separate FIRs Never Merged)" action={btn(canLink, '+ Link Related Case', 'link')}>
                <Table rows={d.links} empty="No related cases linked." cols={[
                  { h: 'Related Case', f: r => <a className="link" href={'#/case/' + r.related_case_id}>Case {r.related_case_id}</a> },
                  { h: 'Link Type', k: 'link_type' },
                  { h: 'Status', f: r => <Pill>{r.status}</Pill> },
                  { h: 'Linked By', k: 'linked_by_name' },
                  { h: 'Coordination Note', k: 'coordination_note', cls: 'small' }
                ]} />
              </Card>
              <CaseLinkGraph caseId={caseId} />
            </>
          )}

          {invSub === 'transfer' && (
            <Card className="cv-compact-card" title="Change of Investigation Standing Boards (Police Order 2002 Art. 18A)"
              action={
                <div className="row-actions">
                  <Pill kind={(xferData.decided_tiers || 0) >= 3 ? 'red' : 'blue'}>Tiers Used: {xferData.decided_tiers || 0} / 3</Pill>
                  {!isTerminalCase && !xferData.has_pending && (xferData.decided_tiers || 0) < 3 && btn(canReqXfer, '+ Request Art. 18A Transfer', 'requestTransfer', null, 'btn sm gold')}
                </div>
              }>
              <p className="note" style={{ marginTop: 0 }}>
                <b>Tier 1</b> District Standing Board (SP Chair + 2 DSPs) &rarr; <b>DIG Investigation</b> (7 working days);
                <b> Tier 2</b> Regional/Capital Board (SP Chair + 2 SPs) &rarr; <b>CCPO Lahore</b> (7 working days);
                <b> Tier 3</b> Provincial Standing Review Board (DIG Chair + 2 SP+) &rarr; <b>IGP Punjab</b> (30 calendar days). Incoming IO must be Investigation Wing with rank &ge; outgoing IO.
              </p>
              <Table rows={xferList} empty="No Change of Investigation applications filed for this case." cols={[
                { h: 'Tier', f: r => <b>Tier #{r.transfer_number}</b> },
                { h: '3-Member Standing Board & Due Date', f: r => (
                  <div>
                    <Pill kind={r.transfer_number === 3 ? 'red' : r.transfer_number === 2 ? 'amber' : 'blue'}>{r.board_name || r.board_level}</Pill>
                    {r.chairperson_name && <div className="muted small">Chair: {r.chairperson_name}</div>}
                    {r.due_by_date && <div className="small">Due: <b>{fmtDate(r.due_by_date)}</b> ({r.statutory_days || 7} {r.deadline_unit || 'Working Days'}) {r.is_overdue ? <Pill kind="red">Overdue</Pill> : ''}</div>}
                  </div>
                ) },
                { h: 'Board Recommendation', f: r => r.board_recommendation
                  ? <div><Pill kind={r.board_recommendation === 'Recommend Approve' ? 'green' : 'red'}>{r.board_recommendation}</Pill><div className="muted small">{r.board_recommended_by_name}: {r.board_recommendation_note}</div></div>
                  : <Pill kind="amber">Awaiting Board</Pill> },
                { h: 'IO Change', f: r => <span className="small">{r.from_officer_name || 'Unassigned'} &rarr; <b>{r.to_officer_name || 'Pending'}</b></span> },
                { h: 'Status', f: r => <Pill kind={r.status === 'Approved' ? 'green' : r.status === 'Rejected' ? 'red' : 'amber'}>{r.status}</Pill> },
                { h: 'Competent Authority Order', f: r => r.decided_by_name
                  ? <span className="small"><b>{r.decided_by_name}</b> ({r.decided_by_rank})<div className="muted">{fmtDate(r.decided_at)}{r.decision_note ? ' · ' + r.decision_note : ''}</div></span>
                  : <span className="muted small">Awaiting {r.competent_authority_title || r.competent_authority_role}</span> },
                { h: '', f: r => (
                  <div className="row-actions">
                    {r.can_recommend && btn(true, 'Board Recommendation', 'recommendTransfer', r, 'btn sm')}
                    {r.can_decide && btn(true, `Final Order (${r.competent_authority_role})`, 'decideTransfer', r, 'btn sm gold')}
                  </div>
                ) }
              ]} />
            </Card>
          )}
        </>
      )}

      {/* ================================================================= */}
      {/* TAB 3: EVIDENCE & PFSA FORENSICS                                  */}
      {/* ================================================================= */}
      {tab === 'evidence' && (
        <>
          <Card className="cv-compact-card" title="Physical Evidence & Chain of Custody (Malkhana)" action={btn(canCollect, '+ Collect Evidence', 'collectEvid', null, 'btn sm gold')}>
            <p className="note" style={{ marginTop: 0 }}>Physical exhibits, handovers, and attached digital files (photos, PDFs, CCTV clips, audio notes) are immutable and SHA-256 hashed.</p>
            <Table rows={d.evidence} empty="No evidence collected on this case." cols={[
              { h: '#', k: 'evidence_id' },
              { h: 'Item & Digital Attachments', f: r => {
                const atts = (d.attachments || []).filter(a => a.evidence_id === r.evidence_id);
                return (
                  <div>
                    <div>{r.description}</div>
                    {atts.map(a => <AttachmentViewer key={a.attachment_id} item={a} />)}
                  </div>
                );
              } },
              { h: 'Collected', f: r => fmtDT(r.collected_at) },
              { h: 'Current Holder', k: 'holder' },
              { h: 'Status', f: r => <Pill>{r.disposition_status}</Pill> },
              { h: '', f: r => (
                <div className="row-actions">
                  {btn(canEvidAct, '+ Upload / Audio', 'attachEvid', r, 'btn sm gold')}
                  {['In Custody', 'In Lab'].includes(r.disposition_status) && btn(canEvidXfer, 'Transfer', 'transferEvid', r, 'btn sm')}
                  {['In Custody', 'In Lab'].includes(r.disposition_status) && btn(canEvidAct, 'Disposition', 'dispEvid', r, 'btn sm ghost')}
                </div>
              ) }
            ]} />
          </Card>
          <PfsaPanel caseId={caseId} evidence={d.evidence} perms={perms} />
        </>
      )}

      {/* ================================================================= */}
      {/* TAB 4: CUSTODY & BAIL (PER-SUSPECT SEPARATION, s.61 & s.167)      */}
      {/* ================================================================= */}
      {tab === 'custody' && (
        <>
          <Card className="cv-compact-card" title="Individual Suspect Custody, Bail & Trial Status (Multi-Suspect Separation)">
            <Table rows={suspects} empty="No suspects identified on this case." cols={[
              { h: 'Suspect', f: r => <b>{r.full_name}</b> },
              { h: 'Custody State', f: r => <Pill kind={r.custody_state === 'Police Custody' ? 'red' : r.custody_state === 'Judicial Custody' ? 'blue' : 'grey'}>{r.custody_state || 'Not Arrested'}</Pill> },
              { h: 'Bail State', f: r => <Pill kind={String(r.bail_state || '').includes('Granted') ? 'green' : r.bail_state === 'Rejected' ? 'red' : 'grey'}>{r.bail_state || 'None'}</Pill> },
              { h: 'Judicial Outcome', f: r => r.judicial_outcome ? <span><Pill>{r.judicial_outcome}</Pill> <span className="muted small">{r.judicial_order_no || ''}</span></span> : <span className="muted small">Pending</span> }
            ]} />
          </Card>

          <Card className="cv-compact-card" title="Arrest & Police Lock-Up Register (CrPC s.61 24h / s.167 15d)" action={btn(canArrest && suspects.length > 0, '+ Start Custody (Arrest)', 'custody', null, 'btn sm gold')}>
            <Table rows={d.custody} empty="No arrest or custody records on this case." cols={[
              { h: 'Suspect & Lock-Up', f: r => <div><b>{r.full_name}</b><div className="muted small">{r.lockup_register_no || `Custody #${r.custody_id}`} · {r.station_name}</div></div> },
              { h: 'Arrested', f: r => fmtDT(r.arrested_at) },
              { h: 'Remand / Deadline', f: r => (
                <div>
                  <div>{r.remand_days}d physical · Due {fmtDT(r.current_deadline)}</div>
                  <Pill kind={String(r.deadline_state).startsWith('OVERDUE') || r.had_24h_breach ? 'red' : r.status === 'In Custody' ? 'amber' : 'green'}>{r.deadline_state}</Pill>
                  {Boolean(r.had_24h_breach) && <div className="small" style={{ color: '#A52A2A', fontWeight: 600 }}>Audited 24h breach (+{r.breach_hours}h)</div>}
                </div>
              ) },
              { h: 'Status / Judicial Transfer', f: r => (
                <div>
                  <Pill>{r.status}</Pill>
                  {r.judicial_prison_name && <div className="muted small">{r.judicial_prison_name} ({r.jail_warrant_no})</div>}
                  {r.release_type && !r.judicial_prison_name && <div className="muted small">{r.release_type}</div>}
                </div>
              ) },
              { h: '', f: r => (
                <div className="row-actions">
                  {canPrintCus && <button type="button" className="btn sm ghost" onClick={() => setPrintDoc({ type: 'custody', id: r.custody_id })}>Print</button>}
                  {r.status === 'In Custody' && btn(canProd, 'Production', 'production', r, 'btn sm ghost')}
                  {r.status === 'In Custody' && btn(canRemand, 'Remand', 'remand', r, 'btn sm')}
                  {r.status === 'In Custody' && btn(canEndCust, 'End Custody', 'endCustody', r, 'btn sm gold')}
                </div>
              ) }
            ]} />
            {d.remands?.length > 0 && (
              <div style={{ marginTop: 14 }}>
                <div className="small muted" style={{ fontWeight: 700, textTransform: 'uppercase', marginBottom: 6 }}>Magistrate Remand Orders (Immutable)</div>
                <Table rows={d.remands} cols={[
                  { h: 'Order Ref', f: r => <b>{r.court_order_no || '-'}</b> },
                  { h: 'Magistrate / Court', f: r => <span>{r.magistrate || '-'}<div className="muted small">{r.court_name || ''}</div></span> },
                  { h: 'Order Date', f: r => fmtDate(r.order_date) },
                  { h: 'Period', f: r => `${r.days_granted}d (${fmtDate(r.remand_from)} - ${fmtDate(r.remand_until)})` },
                  { h: 'Late Flag', f: r => r.was_overdue_before_order ? <Pill kind="red">Late (+{r.overdue_hours_at_order}h)</Pill> : <Pill kind="green">In Time</Pill> }
                ]} />
              </div>
            )}
          </Card>

          <Card className="cv-compact-card" title="Bail Applications & Court Orders (CrPC s.496-498)" action={btn(canBail && suspects.length > 0, '+ Record Bail Application', 'bailApp')}>
            <Table rows={d.bail} empty="No bail petitions recorded." cols={[
              { h: 'Accused', f: r => <b>{r.accused_name}</b> },
              { h: 'Type', k: 'bail_type' },
              { h: 'Court', f: r => <span>{r.court_name}<div className="muted small">{r.court_type}</div></span> },
              { h: 'Applied', f: r => fmtDate(r.application_date) },
              { h: 'Court Decision & Order', f: r => (
                <div>
                  <Pill kind={r.decision === 'Granted' ? 'green' : r.decision === 'Rejected' ? 'red' : 'amber'}>{r.decision}</Pill>
                  {r.court_order_no && <div className="small">Ref: <b>{r.court_order_no}</b>{r.surety_amount ? ` · PKR ${Number(r.surety_amount).toLocaleString()}` : ''}</div>}
                </div>
              ) },
              { h: '', f: r => r.decision === 'Pending' && btn(canBail, 'Record Court Order', 'bailDec', r, 'btn sm gold') }
            ]} />
          </Card>
        </>
      )}

      {/* ================================================================= */}
      {/* TAB 5: PROSECUTION (s.173 REPORTS, PCPSA 2006 s.9 SCRUTINY & SLA) */}
      {/* ================================================================= */}
      {tab === 'prosecution' && (
        <>
          {sla && (
            <section className="cv-sla-banner" aria-label="Challan SLA summary">
              <div><small>FIR Registration Baseline</small><b>{fmtDate(sla.fir_registered_at)}</b></div>
              <div><small>First Court Filing</small><b>{sla.first_court_submitted_at ? `${fmtDate(sla.first_court_submitted_at)} (${sla.first_filed_stage} · Day ${sla.first_filed_days_since_fir})` : 'Not filed yet'}</b></div>
              <div><small>Statutory Status (CrPC s.173)</small><Pill kind={sla.statutory_deadline_met ? 'green' : sla.is_statutorily_overdue ? 'red' : 'amber'}>{sla.sla_band}</Pill></div>
              <div><small>Historical Interim Compliance</small><Pill kind={sla.interim_filed_on_time ? 'green' : 'grey'}>{sla.interim_filed_on_time ? 'On-Time Interim Preserved' : 'No Prior Interim'}</Pill></div>
            </section>
          )}

          <Card className="cv-compact-card" title="CrPC s.173 Final Reports (Complete / Interim / Supplementary)" action={btn(canPrepFR, '+ Prepare s.173 Report', 'report', null, 'btn sm gold')}>
            <Table rows={d.reports} empty="No final report prepared yet." cols={[
              { h: 'Report', f: r => <div><b>#{r.report_id} · {r.report_stage} {r.report_type}</b>{!r.is_current && <div><Pill kind="grey">Historical</Pill></div>}</div> },
              { h: '4-Stage Police Chain', f: r => (
                <div className="small">
                  <div>1. IO: <b>{r.prepared_by_name}</b> ({fmtDate(r.prepared_at)})</div>
                  <div>2. Forwarded: {r.forwarded_by_name ? `${r.forwarded_by_name} (${fmtDate(r.forwarded_at)})` : <span className="muted">Pending</span>}</div>
                  <div>3. Reviewed: {r.checked_by_name ? `${r.checked_by_name} (${fmtDate(r.checked_at)})` : <span className="muted">Pending</span>}</div>
                  <div>4. Approved: {r.approved_by_name ? `${r.approved_by_name} (${fmtDate(r.approved_at)})` : <span className="muted">Pending</span>}</div>
                </div>
              ) },
              { h: 'Prosecution & Court Filing', f: r => (
                <div className="small">
                  <Pill kind={r.prosecution_status === 'Filed in Court' ? 'green' : r.prosecution_status === 'Returned for Correction' ? 'red' : r.prosecution_status === 'Accepted for Filing' ? 'blue' : 'amber'}>{r.prosecution_status}</Pill>
                  {r.prosecutor_name && <div className="muted">{r.prosecutor_name}</div>}
                  {r.court_submitted_at && <div>Filed {fmtDate(r.court_submitted_at)} · <b>{r.court_filing_no}</b></div>}
                </div>
              ) },
              { h: 'Magistrate Order', f: r => (
                <div className="small">
                  <Pill kind={r.magistrate_decision === 'Accepted' ? 'green' : r.magistrate_decision === 'Rejected' ? 'red' : 'grey'}>{r.magistrate_decision}</Pill>
                  {r.judicial_order_no && <div>Order: <b>{r.judicial_order_no}</b></div>}
                </div>
              ) },
              { h: '', f: r => (
                <div className="row-actions">
                  {canPrintChl && <button type="button" className="btn sm ghost" onClick={() => setPrintDoc({ type: 'challan', id: r.report_id })}>Print</button>}
                  {r.is_current && !r.forwarded_at && btn(canFwdFR, 'Forward', 'forward', r)}
                  {r.is_current && r.forwarded_at && !r.checked_at && btn(canRevFR, 'Review', 'check', r)}
                  {r.is_current && r.checked_at && !r.approved_at && btn(canAppFR, 'Approve', 'approve', r, 'btn sm gold')}
                  {r.is_current && r.approved_at && r.prosecution_status === 'Not Submitted' && btn(canSubPros, 'Submit to Prosecutor', 'submitPros', r, 'btn sm gold')}
                  {r.is_current && r.prosecution_status === 'Returned for Correction' && btn(canSubPros || canPrepFR, 'Resubmit', 'resubmitPros', r, 'btn sm gold')}
                  {r.is_current && r.prosecution_status === 'Accepted for Filing' && (!r.prosecutor_officer_id || r.prosecutor_officer_id === user?.officer_id) && btn(canProsFile, 'File in Court', 'fileCourt', r, 'btn sm gold')}
                  {r.is_current && r.prosecution_status === 'Filed in Court' && r.magistrate_decision === 'Pending' && btn(canMagDec, 'Magistrate Order', 'decision', r, 'btn sm')}
                </div>
              ) }
            ]} />
          </Card>

          <Card className="cv-compact-card" title="Public Prosecutor Scrutiny Cycles (PCPSA 2006 s.9)">
            <Table rows={prosReviews} empty="Report has not yet been submitted to the Punjab Criminal Prosecution Service." cols={[
              { h: 'Cycle', f: r => <b>Cycle #{r.cycle_no}</b> },
              { h: 'Assigned Prosecutor', f: r => <span><b>{r.prosecutor_name}</b><div className="muted small">{r.prosecutor_rank}</div></span> },
              { h: 'Submitted / 3-Day Clock', f: r => (
                <div className="small">
                  <div>{fmtDT(r.submitted_at)}</div>
                  {r.status === 'Under Scrutiny'
                    ? <Pill kind={r.is_scrutiny_overdue ? 'red' : 'blue'}>{r.is_scrutiny_overdue ? 'OVERDUE (>3d)' : `${r.hours_to_scrutiny_due}h left`}</Pill>
                    : <span className="muted">Decided {fmtDate(r.reviewed_at || r.filed_in_court_at)}</span>}
                </div>
              ) },
              { h: 'Outcome & PCPSA s.9(6)', f: r => (
                <div className="small">
                  <Pill kind={r.status === 'Filed in Court' ? 'green' : r.status === 'Returned for Correction' ? 'red' : r.status === 'Accepted for Filing' ? 'blue' : 'amber'}>{r.status}</Pill>
                  {r.interim_delay_assessment && <div><b>s.9(6):</b> {r.interim_delay_assessment}</div>}
                  {r.deficiencies_note && <div style={{ color: '#A52A2A' }}>Defects: {r.deficiencies_note}</div>}
                  {r.correction_note && <div>Correction: {r.correction_note}</div>}
                  {r.review_remarks && <div className="muted">{r.review_remarks}</div>}
                </div>
              ) },
              { h: '', f: r => (
                <div className="row-actions">
                  {r.status === 'Under Scrutiny' && canProsRev && r.prosecutor_officer_id === user?.officer_id && btn(true, 'Scrutinize', 'prosReview', { ...r, report_stage: currentReport?.report_stage || 'Complete' }, 'btn sm gold')}
                  {['Under Scrutiny', 'Accepted for Filing'].includes(r.status) && canProsReas && btn(true, 'Reassign', 'prosReassign', r, 'btn sm ghost')}
                </div>
              ) }
            ]} />
            {prosReassignments.length > 0 && (
              <div style={{ marginTop: 14 }}>
                <div className="small muted" style={{ fontWeight: 700, textTransform: 'uppercase', marginBottom: 6 }}>Prosecutor Reassignment Audit Trail</div>
                <Table rows={prosReassignments} cols={[
                  { h: 'When', f: r => fmtDT(r.reassigned_at) },
                  { h: 'From -> To', f: r => <span>{r.from_prosecutor_name} &rarr; <b>{r.to_prosecutor_name}</b></span> },
                  { h: 'Authorized By', k: 'reassigned_by_name' },
                  { h: 'Written Reason', k: 'reason', cls: 'small' }
                ]} />
              </div>
            )}
          </Card>
        </>
      )}

      {/* ================================================================= */}
      {/* TAB 6: COURT & JUDICIAL DISPOSITIONS (CASE VS SUSPECT SEPARATED)  */}
      {/* ================================================================= */}
      {tab === 'court' && (
        <>
          <div className="cv-ov-grid">
            <Card className="cv-compact-card" title="Whole-Case Judicial Disposition"
              action={btn(canJudDisp && Boolean(currentReport?.court_submitted_at), 'Record Case-Level Order', 'caseDisposition', null, 'btn sm gold')}>
              <div className="kv" style={{ gridTemplateColumns: 'repeat(2, 1fr)' }}>
                <div><small>Case Status</small><Pill>{c.status_name}</Pill></div>
                <div><small>Competent Court</small><b>{c.judicial_court_name || currentReport?.filing_court_name || '-'}</b></div>
                <div><small>Certified Court Case No</small><b>{c.court_case_no || '-'}</b></div>
                <div><small>Judgment / Order Date</small><span>{c.judgment_date ? fmtDate(c.judgment_date) : '-'}</span></div>
              </div>
              {c.judgment_summary && <p className="note" style={{ marginTop: 12, marginBottom: 0 }}>{c.judgment_summary}</p>}
              {!currentReport?.court_submitted_at && (
                <div className="cv-empty-inline" style={{ marginTop: 10 }}>Whole-case and suspect judicial dispositions unlock after the Public Prosecutor formally files the s.173 report in court.</div>
              )}
            </Card>

            <Card className="cv-compact-card" title={`Individual Suspect Verdicts (${disposedSuspects.length}/${suspects.length} Decided)`}
              action={btn(canJudDisp && Boolean(currentReport?.court_submitted_at) && suspects.length > 0, 'Record Suspect Verdict', 'suspectVerdict', null, 'btn sm')}>
              <Table rows={suspects} empty="No suspects on this case." cols={[
                { h: 'Suspect', f: r => <b>{r.full_name}</b> },
                { h: 'Verdict', f: r => r.judicial_outcome ? <Pill kind={r.judicial_outcome === 'Convicted' ? 'red' : r.judicial_outcome === 'Acquitted' ? 'green' : 'blue'}>{r.judicial_outcome}</Pill> : <Pill kind="amber">Pending Trial</Pill> },
                { h: 'Order Ref', f: r => <span className="small">{r.judicial_order_no || '-'}</span> },
                { h: '', f: r => !TERMINAL_SUSPECT_OUTCOMES.has(r.judicial_outcome) && Boolean(currentReport?.court_submitted_at) && btn(canJudDisp, 'Verdict', 'suspectVerdict', r, 'btn sm ghost') }
              ]} />
            </Card>
          </div>

          <Card className="cv-compact-card" title="Certified Judicial Orders History (Immutable)">
            <Table rows={judDisps} empty="No certified judicial disposition orders recorded yet." cols={[
              { h: 'Scope', f: r => <Pill kind={r.disposition_scope === 'Case' ? 'blue' : 'amber'}>{r.disposition_scope}</Pill> },
              { h: 'Suspect / Target', f: r => r.suspect_name ? <b>{r.suspect_name}</b> : <span className="muted">Whole Case</span> },
              { h: 'Judicial Outcome', f: r => <Pill>{r.disposition_status}</Pill> },
              { h: 'Court & Order Ref', f: r => <span><b>{r.court_case_no}</b><div className="muted small">{r.court_name}</div></span> },
              { h: 'Order Date', f: r => fmtDate(r.order_date) },
              { h: 'Summary', k: 'judgment_summary', cls: 'small' },
              { h: 'Logged By', k: 'recorded_by_name', cls: 'small' }
            ]} />
          </Card>

          <Card className="cv-compact-card" title="Court Calendar & Hearings" action={btn(canHearing, '+ Schedule Hearing', 'hearing')}>
            <Table rows={d.hearings} empty="No court hearings scheduled yet." cols={[
              { h: 'Date', f: r => <b>{fmtDate(r.hearing_date)}</b> },
              { h: 'Court', k: 'court_name' },
              { h: 'Purpose', k: 'purpose' },
              { h: 'Status', f: r => <Pill>{r.status}</Pill> },
              { h: 'Outcome Note', k: 'outcome_note', cls: 'small' },
              { h: '', f: r => r.status === 'Scheduled' && btn(canHearing, 'Record Outcome', 'hearingOutcome', r) }
            ]} />
          </Card>
        </>
      )}

      {form}
      {printDoc && <PrintDocuments docType={printDoc.type} docId={printDoc.id} query={printDoc.query || ''} onClose={() => setPrintDoc(null)} />}
    </div>
  );
}
