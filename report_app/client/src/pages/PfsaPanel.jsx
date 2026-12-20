import { useState } from 'react';
import { api } from '../api';
import { Card, Table, Pill, FormModal, useData, Loading, fmtDT } from '../ui';

const DIVISIONS = ['DNA', 'Firearms & Toolmarks', 'Narcotics', 'Digital Forensics', 'Latent Fingerprints', 'Toxicology'];
const NEXT = { 'Dispatched': 'Received at PFSA', 'Received at PFSA': 'Under Analysis' };
const post = (path, body) => api(path, { method: 'POST', body });
const kindOf = s => (s === 'Report Received' ? 'green' : s === 'Dispatched' ? 'amber' : 'blue');

// Shown inside the Evidence tab of a case
export default function PfsaPanel({ caseId, evidence = [], perms }) {
  const s = useData('/cases/' + caseId + '/pfsa');
  const [modal, setModal] = useState(null);
  const [err, setErr] = useState('');
  const canAct = Boolean(perms && (perms.has('evidence.custody') || perms.has('evidence.collect')));
  const sendable = evidence.filter(e => e.disposition_status === 'In Custody');
  const close = ok => { setModal(null); if (ok) s.reload(); };
  const advance = r => { setErr(''); post('/pfsa/' + r.pfsa_request_id + '/status', { new_status: NEXT[r.status] }).then(s.reload).catch(e => setErr(e.message)); };

  const form = !modal ? null : modal.k === 'new' ? (
    <FormModal title="Send exhibit to PFSA" sub="Punjab Forensic Science Agency, Thokar Niaz Baig, Lahore. The parcel seal number must be unique." submit="Dispatch parcel" onClose={close}
      fields={[
        { name: 'evidence_id', label: 'Exhibit (In Custody only)', type: 'select', required: true, options: sendable.map(e => ({ value: e.evidence_id, label: '#' + e.evidence_id + ' ' + e.description })) },
        { name: 'lab_division', label: 'Lab Division', type: 'select', required: true, options: DIVISIONS.map(x => ({ value: x, label: x })) },
        { name: 'parcel_seal_no', label: 'Parcel Seal Number', required: true, placeholder: 'e.g. LHR-PFSA-2026-0101' }
      ]}
      onSubmit={v => post('/cases/' + caseId + '/pfsa', v)} />
  ) : (
    <FormModal title={'Record PFSA report for request #' + modal.row.pfsa_request_id} sub="A recorded report is final and cannot be overwritten." submit="Record report" onClose={close}
      fields={[
        { name: 'pfsa_report_no', label: 'PFSA Report Number', required: true },
        { name: 'result_summary', label: 'Result Summary', type: 'textarea', required: true }
      ]}
      onSubmit={v => post('/pfsa/' + modal.row.pfsa_request_id + '/report', v)} />
  );

  return (
    <>
      <Card title="PFSA Forensics (Punjab Forensic Science Agency)"
        action={canAct && <button className="btn sm gold" disabled={!sendable.length} onClick={() => setModal({ k: 'new' })}>+ Send exhibit to PFSA</button>}>
        <p className="note" style={{ marginTop: 0 }}>Sealed parcels sent to the lab. Statuses only move forward, and a recorded report is final.</p>
        {err && <div className="err">{err}</div>}
        <Loading state={s} />
        {s.data && <Table rows={s.data} empty="No exhibits sent to PFSA for this case." cols={[
          { h: '#', k: 'pfsa_request_id' },
          { h: 'Exhibit', f: r => '#' + r.evidence_id + ' ' + r.evidence_description },
          { h: 'Lab', k: 'lab_division' },
          { h: 'Seal No.', k: 'parcel_seal_no' },
          { h: 'Dispatched', f: r => fmtDT(r.dispatched_at) + ' by ' + r.dispatched_by_name },
          { h: 'Status', f: r => <Pill kind={kindOf(r.status)}>{r.status}</Pill> },
          { h: 'Report', f: r => r.pfsa_report_no ? <div><b>{r.pfsa_report_no}</b><div className="small">{r.result_summary}</div></div> : r.days_at_lab + ' days at lab' },
          { h: '', f: r => canAct && r.status !== 'Report Received' && (
            <div className="row-actions">
              {NEXT[r.status] && <button className="btn sm" onClick={() => advance(r)}>{NEXT[r.status]}</button>}
              <button className="btn sm gold" onClick={() => setModal({ k: 'report', row: r })}>Record report</button>
            </div>) }
        ]} />}
      </Card>
      {form}
    </>
  );
}

// Compact list for the Evidence Custodian dashboard
export function PfsaQueue() {
  const s = useData('/pfsa');
  return (
    <Card title={'PFSA Forensic Parcels (' + ((s.data || []).length) + ')'}>
      <Loading state={s} />
      {s.data && <Table rows={s.data} empty="No PFSA requests." cols={[
        { h: '#', k: 'pfsa_request_id' }, { h: 'Case', f: r => 'Case ' + r.case_id },
        { h: 'Exhibit', f: r => '#' + r.evidence_id + ' ' + r.evidence_description },
        { h: 'Lab', k: 'lab_division' }, { h: 'Seal No.', k: 'parcel_seal_no' },
        { h: 'Status', f: r => <Pill kind={r.status === 'Report Received' ? 'green' : r.status === 'Dispatched' ? 'amber' : 'blue'}>{r.status}</Pill> },
        { h: 'Days at lab', k: 'days_at_lab' }
      ]} />}
    </Card>
  );
}