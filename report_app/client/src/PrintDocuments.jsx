import { useEffect, useState } from 'react';
import { createPortal } from 'react-dom';
import QRCode from 'qrcode';
import { api } from './api';
import { fmtDate, fmtDT } from './ui';

const Crest = () => (
  <svg viewBox="0 0 34 38" width="46" height="51" aria-hidden="true">
    <path d="M17 1 32 6v11c0 10-6.5 17-15 20C8.5 34 2 27 2 17V6z" fill="#C8963E" />
    <path d="M17 8l8 3v6c0 5.5-3.4 9.4-8 11-4.6-1.6-8-5.5-8-11v-6z" fill="#112B4F" />
  </svg>
);

function OfficialHeader({ header, etagCode, firLabel, formCode, formTitle, subtitle, qrDataUrl, verifyUrl }) {
  const h = header || {};
  return (
    <div className="cv-doc-header">
      <div className="cv-doc-header-left">
        <Crest />
        <div>
          <div className="cv-doc-dept">GOVERNMENT OF THE PUNJAB · PUNJAB POLICE</div>
          <div className="cv-doc-title serif">{formTitle}</div>
          <div className="cv-doc-sub">{formCode} · {subtitle}</div>
          <div className="cv-doc-jurisdiction">
            <span><b>Police Station:</b> {h.station_name || 'Lahore Police Station'}</span>
            <span><b>Circle (SDPO):</b> {h.sub_division_name || 'Lahore Circle'}</span>
            <span><b>Division:</b> {h.division_name || 'Lahore Division'}</span>
            <span><b>District:</b> {h.district_name || 'Lahore'} ({h.province_name || 'Punjab'})</span>
          </div>
          {h.station_address && (
            <div className="cv-doc-addr">
              {h.station_address}{h.station_phone ? ` · Tel: ${h.station_phone}` : ''}
            </div>
          )}
        </div>
      </div>
      <div className="cv-doc-qr">
        {qrDataUrl
          ? <img src={qrDataUrl} alt={`QR verification for ${etagCode || firLabel || 'CaseVault'}`} width="96" height="96" />
          : <div className="cv-doc-qr-ph">QR</div>}
        <div className="cv-doc-qr-meta">
          <div><b>E-Tag:</b> {etagCode || 'N/A'}</div>
          {firLabel && <div><b>FIR:</b> {firLabel}</div>}
          <div className="cv-doc-qr-url" title={verifyUrl}>Scan to verify status</div>
        </div>
      </div>
    </div>
  );
}

function FirCopyLayout({ data, qrDataUrl, verifyUrl }) {
  const f = data.fir;
  const sections = data.sections || [];
  return (
    <article className="cv-a4-sheet">
      <OfficialHeader
        header={data.header}
        etagCode={data.etag_code}
        firLabel={f.fir_label}
        formCode="Form 24.5(1) · Police Rules 1934"
        formTitle="FIRST INFORMATION REPORT (CrPC Section 154)"
        subtitle="Cognizable Offence Report — Official Station Copy"
        qrDataUrl={qrDataUrl}
        verifyUrl={verifyUrl}
      />

      <div className="cv-doc-grid">
        <div><small>FIR Number / Year</small><b>FIR No. {f.fir_label}</b></div>
        <div><small>Date &amp; Time of Registration</small><b>{fmtDT(f.registered_at)}</b></div>
        <div><small>FIR Register Book No.</small><b>{f.register_book_no || 'Pending Moharrir Entry'}</b></div>
        <div><small>Case Reference / Priority</small><b>Case #{f.case_id || '-'} · {f.priority || 'Normal'}</b></div>
        <div><small>Offence Category</small><b>{f.category_name}{f.is_serious ? ' (Serious Offence)' : ''}</b></div>
        <div><small>Legal Classification</small><b>{f.is_cognizable ? 'Cognizable' : 'Non-Cognizable'} · {f.is_bailable ? 'Bailable' : 'Non-Bailable'}</b></div>
        <div><small>Date &amp; Time of Occurrence</small><b>{fmtDT(f.occurred_at)}</b></div>
        <div><small>Date &amp; Time Reported</small><b>{fmtDT(f.reported_at)}</b></div>
        <div><small>Place of Occurrence</small><b>{f.occurrence_address} ({f.area_name})</b></div>
        <div><small>Complainant Name</small><b>{f.complainant_name || 'Anonymous / State'}</b></div>
        <div><small>Complainant CNIC</small><b>{f.complainant_cnic || 'Not Recorded'}</b></div>
        <div><small>Current Case Status</small><b>{f.case_status || 'FIR Registered'}</b></div>
      </div>

      {f.delay_reason && (
        <div className="cv-doc-box cv-doc-warn">
          <div className="cv-doc-box-lbl">Explanation for Delay in Registration (CrPC s.154)</div>
          <div>{f.delay_reason}</div>
        </div>
      )}

      <div className="cv-doc-section-title">Applicable Sections of Law (PPC / CrPC / Special Acts)</div>
      <table className="cv-doc-table">
        <thead>
          <tr>
            <th>Law</th>
            <th>Section</th>
            <th>Offence Description</th>
            <th>Cognizable</th>
            <th>Bailable</th>
          </tr>
        </thead>
        <tbody>
          {sections.length ? sections.map((s, i) => (
            <tr key={i}>
              <td><b>{s.law}</b></td>
              <td><b>{s.section_no}</b></td>
              <td>{s.offence_title}</td>
              <td>{s.is_cognizable ? 'Cognizable (s.154)' : 'Non-Cognizable (s.155)'}</td>
              <td>{s.is_bailable ? 'Bailable' : 'Non-Bailable'}</td>
            </tr>
          )) : (
            <tr><td colSpan={5}>No sections recorded.</td></tr>
          )}
        </tbody>
      </table>

      <div className="cv-doc-section-title">First Information Narrative / Statement of Facts</div>
      <div className="cv-doc-box" style={{ minHeight: 96 }}>{f.narrative}</div>

      <div className="cv-doc-sign-grid">
        <div className="cv-doc-sign-box">
          <div className="cv-doc-sign-role">SHO Authorization &amp; Registration Block</div>
          <div className="cv-doc-sign-meta">
            <b>Officer:</b> {f.registered_by_rank} {f.registered_by_name} (Badge: {f.registered_by_badge})<br />
            <b>Station SHO:</b> {f.sho_name || data.header?.sho_ops_name || '-'}<br />
            <b>Registered At:</b> {fmtDT(f.registered_at)}
          </div>
          <div className="cv-doc-sign-line">Signature &amp; Official Seal of SHO</div>
        </div>
        <div className="cv-doc-sign-box">
          <div className="cv-doc-sign-role">Station Clerk (Moharrir) &amp; Investigation Handover</div>
          <div className="cv-doc-sign-meta">
            <b>Moharrir Entry:</b> {f.clerk_name || 'Pending'} ({f.register_book_no || 'Unnumbered'})<br />
            <b>Assigned Primary IO:</b> {f.primary_officer || 'Awaiting In-Charge Inv Assignment'}<br />
            <b>Verify Online:</b> {verifyUrl}
          </div>
          <div className="cv-doc-sign-line">Complainant Signature / Thumb Impression</div>
        </div>
      </div>
    </article>
  );
}

function SummonsLayout({ data, qrDataUrl, verifyUrl }) {
  const s = data.summons;
  return (
    <article className="cv-a4-sheet">
      <OfficialHeader
        header={data.header}
        etagCode={data.etag_code}
        firLabel={s.fir_label}
        formCode="CrPC Section 68 & Section 160"
        formTitle="OFFICIAL POLICE SUMMONS NOTICE"
        subtitle="Order Requiring Personal Attendance for Investigation"
        qrDataUrl={qrDataUrl}
        verifyUrl={verifyUrl}
      />

      <div className="cv-doc-grid">
        <div><small>Summons Notice No.</small><b>SMN-{s.summons_id}</b></div>
        <div><small>Date Issued</small><b>{fmtDate(s.issued_on)}</b></div>
        <div><small>Case / FIR Reference</small><b>Case #{s.case_id}{s.fir_label ? ` · FIR ${s.fir_label}` : ''}</b></div>
        <div><small>Offence &amp; Sections</small><b>{s.category_name}{s.sections ? ` (${s.sections})` : ''}</b></div>
        <div><small>Times Previously Summoned</small><b>{s.times_called} time(s)</b></div>
        <div><small>Current Summons Status</small><b>{s.status}{s.appeared_on ? ` (${fmtDate(s.appeared_on)})` : ''}</b></div>
      </div>

      <div className="cv-doc-section-title">Recipient Particulars</div>
      <div className="cv-doc-box">
        <div className="cv-doc-grid" style={{ border: 'none', padding: 0, margin: 0 }}>
          <div><small>To (Full Name)</small><b>{s.recipient_name}</b></div>
          <div><small>Capacity / Role in Case</small><b>{s.role_in_case}</b></div>
          <div><small>CNIC / National ID</small><b>{s.recipient_cnic || 'Not Recorded'}</b></div>
        </div>
      </div>

      <div className="cv-doc-section-title">Mandatory Attendance Order</div>
      <div className="cv-doc-box cv-doc-highlight">
        <p style={{ margin: '0 0 10px' }}>
          Whereas your attendance is necessary to answer questions and assist the lawful police investigation in{' '}
          <b>Case #{s.case_id}</b>{s.fir_label ? <> (<b>FIR {s.fir_label}</b>)</> : ''} registered at{' '}
          <b>{data.header?.station_name}</b>, you are hereby directed under <b>CrPC Section 68 / Section 160</b> to
          appear in person on or before:
        </p>
        <div className="cv-doc-appear-banner">
          <div><small>APPEAR-BY DATE</small><strong>{fmtDate(s.appear_by)}</strong></div>
          <div><small>REPORT AT</small><strong>{data.header?.station_name} (Investigation Wing)</strong></div>
        </div>
        <div style={{ marginTop: 10 }}>
          <b>Purpose / Grounds of Summons:</b> {s.reason}
        </div>
        {s.note && <div style={{ marginTop: 6 }}><b>Outcome / Compliance Note:</b> {s.note}</div>}
      </div>

      <div className="cv-doc-box" style={{ fontSize: 12.5 }}>
        <b>Statutory Notice:</b> Failure to attend without lawful excuse may be recorded in the Case Diary (Zimni) and
        placed before the Area Magistrate for further legal process in accordance with the Code of Criminal Procedure, 1898.
      </div>

      <div className="cv-doc-sign-grid">
        <div className="cv-doc-sign-box">
          <div className="cv-doc-sign-role">Issuing Investigation Officer (IO) Signature</div>
          <div className="cv-doc-sign-meta">
            <b>Issued By:</b> {s.issued_by_rank} {s.issued_by_name} (Badge: {s.issued_by_badge})<br />
            <b>Primary IO:</b> {s.primary_officer || s.issued_by_name}<br />
            <b>Date:</b> {fmtDate(s.issued_on)}
          </div>
          <div className="cv-doc-sign-line">Signature &amp; Stamp of Investigation Officer</div>
        </div>
        <div className="cv-doc-sign-box">
          <div className="cv-doc-sign-role">Recipient Service Acknowledgment</div>
          <div className="cv-doc-sign-meta">
            <b>Served To:</b> {s.recipient_name}<br />
            <b>Received Date &amp; Time:</b> ________________________<br />
            <b>Verify Online:</b> {verifyUrl}
          </div>
          <div className="cv-doc-sign-line">Recipient Signature / Thumb Impression</div>
        </div>
      </div>
    </article>
  );
}

function ChallanLayout({ data, qrDataUrl, verifyUrl }) {
  const r = data.report;
  const participants = data.participants || [];
  return (
    <article className="cv-a4-sheet">
      <OfficialHeader
        header={data.header}
        etagCode={data.etag_code}
        firLabel={r.fir_label}
        formCode="CrPC Section 173 · Form 25.56(1)"
        formTitle={`FINAL REPORT / ${String(r.report_type || 'CHALLAN').toUpperCase()} COVER SHEET`}
        subtitle="Police Report Submitted to Area Magistrate Upon Completion of Investigation"
        qrDataUrl={qrDataUrl}
        verifyUrl={verifyUrl}
      />

      <div className="cv-doc-grid">
        <div><small>Final Report ID / Stage &amp; Type</small><b>Report #{r.report_id} · {r.report_stage || 'Complete'} {r.report_type}</b></div>
        <div><small>Case / FIR Reference</small><b>Case #{r.case_id}{r.fir_label ? ` · FIR ${r.fir_label}` : ''}</b></div>
        <div><small>Offence &amp; Priority</small><b>{r.category_name} ({r.priority})</b></div>
        <div><small>Applied Sections of Law</small><b>{r.sections || 'As per FIR'}</b></div>
        <div><small>Court Filing Ref &amp; Date</small><b>{r.court_filing_no ? `${r.court_filing_no} (${fmtDT(r.court_submitted_at)})` : 'Pending Public Prosecutor Filing'}</b></div>
        <div><small>Target Court &amp; Status</small><b>{r.court_name ? `${r.court_name} (${r.court_type})` : 'Competent Court, Lahore'} · {r.case_status}</b></div>
      </div>

      <div className="cv-doc-section-title">Investigation Findings &amp; Report Summary</div>
      <div className="cv-doc-box" style={{ minHeight: 82 }}>{r.summary}</div>

      <div className="cv-doc-section-title">Case Participants (Complainant, Accused &amp; Witnesses)</div>
      <table className="cv-doc-table">
        <thead>
          <tr><th>Name</th><th>Role in Case</th><th>CNIC / National ID</th></tr>
        </thead>
        <tbody>
          {participants.length ? participants.map((p, i) => (
            <tr key={i}>
              <td><b>{p.full_name}</b></td>
              <td>{p.role_in_case}</td>
              <td>{p.national_id || 'Not Recorded'}</td>
            </tr>
          )) : <tr><td colSpan={3}>No participants recorded.</td></tr>}
        </tbody>
      </table>

      <div className="cv-doc-section-title">Statutory Police &amp; Prosecution Scrutiny Chain (CrPC s.173 &amp; PCPSA 2006 s.9)</div>
      <div className="cv-doc-chain">
        <div className="cv-doc-chain-step">
          <div className="cv-doc-chain-badge">1. Investigation Officer (IO)</div>
          <b>{r.prepared_by_rank} {r.prepared_by_name}</b>
          <div>Badge: {r.prepared_by_badge}</div>
          <div>Prepared: {fmtDT(r.prepared_at)}</div>
        </div>
        <div className="cv-doc-chain-step">
          <div className="cv-doc-chain-badge">2. In-Charge Investigation</div>
          <b>{r.forwarded_by_name ? `${r.forwarded_by_rank || ''} ${r.forwarded_by_name}`.trim() : 'Pending Forwarding'}</b>
          <div>{r.forwarded_at ? `Forwarded: ${fmtDT(r.forwarded_at)}` : 'Awaiting station forwarding'}</div>
        </div>
        <div className="cv-doc-chain-step">
          <div className="cv-doc-chain-badge">3. DSP Investigation Review</div>
          <b>{r.checked_by_name ? `${r.checked_by_rank || ''} ${r.checked_by_name}`.trim() : 'Pending DSP Inv Review'}</b>
          <div>{r.checked_at ? `Reviewed: ${fmtDT(r.checked_at)}` : 'Awaiting DSP scrutiny'}</div>
        </div>
        <div className="cv-doc-chain-step">
          <div className="cv-doc-chain-badge">4. SP / DIG Investigation</div>
          <b>{r.approved_by_name ? `${r.approved_by_rank || ''} ${r.approved_by_name}`.trim() : 'Pending SP/DIG Approval'}</b>
          <div>{r.approved_at ? `Approved: ${fmtDT(r.approved_at)}` : 'Awaiting SP/DIG approval'}</div>
        </div>
      </div>

      <div className="cv-doc-box" style={{ marginTop: 10 }}>
        <b>5. Public Prosecutor Scrutiny &amp; Court Filing (PCPSA 2006 s.9):</b>{' '}
        {r.prosecutor_name ? `${r.prosecutor_rank || ''} ${r.prosecutor_name} (${r.prosecutor_office || 'DPP Office Lahore'})` : 'Pending Submission to Public Prosecutor'}
        {' · '}<b>Status:</b> {r.prosecution_status || 'Not Submitted'}
        {r.court_submitted_at ? ` · Filed in Court: ${fmtDT(r.court_submitted_at)} (Ref: ${r.court_filing_no || '-'})` : ''}
      </div>

      <div className="cv-doc-section-title">Magistrate / Court Judicial Order Box (Courts Decide — Police Only Record)</div>
      <div className="cv-doc-box cv-doc-court-box">
        <div className="cv-doc-grid" style={{ border: 'none', padding: 0, margin: '0 0 10px' }}>
          <div><small>Court</small><b>{r.court_name || 'Judicial Magistrate Court, Lahore'}</b></div>
          <div><small>Judicial Decision</small><b>{r.magistrate_decision}{r.judicial_order_no ? ` (${r.judicial_order_no})` : ''}</b></div>
          <div><small>Order Date</small><b>{r.decided_on ? fmtDate(r.decided_on) : 'Pending Judicial Order'}</b></div>
        </div>
        <div><b>Judicial Order / Remarks:</b> {r.decision_note || '____________________________________________________________'}</div>
        <div className="cv-doc-sign-line" style={{ marginTop: 28, maxWidth: 320, marginLeft: 'auto' }}>
          Signature &amp; Seal of Area Magistrate
        </div>
      </div>
    </article>
  );
}

function CustodySheetLayout({ data, qrDataUrl, verifyUrl }) {
  const c = data.custody;
  const remands = data.remands || [];
  return (
    <article className="cv-a4-sheet">
      <OfficialHeader
        header={data.header}
        etagCode={data.etag_code}
        firLabel={c.fir_label}
        formCode="CrPC Section 61 & Section 167"
        formTitle="24-HOUR MAGISTRATE PRODUCTION & REMAND SHEET"
        subtitle="Constitutional & Statutory Detention Compliance Record (Max 24h Police Custody / 15d Physical Remand)"
        qrDataUrl={qrDataUrl}
        verifyUrl={verifyUrl}
      />

      <div className="cv-doc-grid">
        <div><small>Custody Register ID</small><b>CUS-{c.custody_id}</b></div>
        <div><small>Case / FIR Reference</small><b>Case #{c.case_id}{c.fir_label ? ` · FIR ${c.fir_label}` : ''}</b></div>
        <div><small>Offence &amp; Sections</small><b>{c.category_name}{c.sections ? ` (${c.sections})` : ''}</b></div>
        <div><small>Accused / Detainee Name</small><b>{c.suspect_name}</b></div>
        <div><small>Accused CNIC</small><b>{c.suspect_cnic || 'Not Recorded'}</b></div>
        <div><small>Current Custody Status</small><b>{c.status} ({c.deadline_state})</b></div>
      </div>

      <div className="cv-doc-section-title">Arrest &amp; 24-Hour Statutory Production Clock (CrPC s.61)</div>
      <div className="cv-doc-grid">
        <div><small>Date &amp; Time of Arrest</small><b>{fmtDT(c.arrested_at)}</b></div>
        <div><small>24-Hour Statutory Limit (s.61)</small><b>{fmtDT(c.must_release_by)}</b></div>
        <div><small>Arresting Officer</small><b>{c.arrested_by_rank} {c.arrested_by_name} ({c.arrested_by_badge})</b></div>
        <div><small>Produced Before Magistrate At</small><b>{c.produced_before_magistrate_at ? fmtDT(c.produced_before_magistrate_at) : 'Not Yet Recorded'}</b></div>
        <div><small>Production Court</small><b>{c.production_court || 'Area Magistrate, Lahore'}</b></div>
        <div><small>Current Deadline / Hours Held</small><b>{fmtDT(c.current_deadline)} ({c.hours_held}h held)</b></div>
      </div>

      <div className="cv-doc-box">
        <div><b>Grounds of Arrest:</b> {c.grounds}</div>
        {c.production_note && <div style={{ marginTop: 6 }}><b>Production Note:</b> {c.production_note}</div>}
        {c.ended_at && (
          <div style={{ marginTop: 6 }}>
            <b>Custody Ended:</b> {fmtDT(c.ended_at)} by {c.ended_by_name || '-'} — {c.status}{c.end_note ? ` (${c.end_note})` : ''}
          </div>
        )}
      </div>

      <div className="cv-doc-section-title">
        Magistrate Physical Remand History (CrPC s.167 — Total Granted: {c.remand_days} / 15 Days)
      </div>
      <table className="cv-doc-table">
        <thead>
          <tr>
            <th>#</th>
            <th>From</th>
            <th>Days</th>
            <th>Valid Until</th>
            <th>Magistrate &amp; Court</th>
            <th>Judicial Order Note</th>
          </tr>
        </thead>
        <tbody>
          {remands.length ? remands.map((rm, i) => (
            <tr key={rm.remand_id}>
              <td>{i + 1}</td>
              <td>{fmtDT(rm.remand_from)}</td>
              <td><b>{rm.days_granted}d</b></td>
              <td>{fmtDT(rm.remand_until)}</td>
              <td>{rm.magistrate || '-'}{rm.court_name ? ` (${rm.court_name})` : ''}</td>
              <td>{rm.order_note || '-'}</td>
            </tr>
          )) : (
            <tr><td colSpan={6}>No physical remand order recorded yet. Police detention cannot exceed 24 hours without Magistrate authorization.</td></tr>
          )}
        </tbody>
      </table>

      <div className="cv-doc-sign-grid">
        <div className="cv-doc-sign-box">
          <div className="cv-doc-sign-role">Station Lock-Up &amp; Investigation Wing</div>
          <div className="cv-doc-sign-meta">
            <b>Station SHO:</b> {c.sho_name || data.header?.sho_ops_name || '-'}<br />
            <b>Primary IO:</b> {c.primary_officer || c.arrested_by_name}<br />
            <b>Verify Online:</b> {verifyUrl}
          </div>
          <div className="cv-doc-sign-line">Signature of Custody Officer / IO / SHO</div>
        </div>
        <div className="cv-doc-sign-box">
          <div className="cv-doc-sign-role">Area Magistrate Remand / Custody Order</div>
          <div className="cv-doc-sign-meta">
            [ ] Physical Remand Granted: ____ day(s)<br />
            [ ] Sent to Judicial Lock-Up<br />
            [ ] Discharged / Released on Bail
          </div>
          <div className="cv-doc-sign-line">Signature &amp; Official Seal of Magistrate</div>
        </div>
      </div>
    </article>
  );
}

export default function PrintDocuments({ docType, docId, query = '', onClose }) {
  const [state, setState] = useState({ data: null, error: '', loading: true });
  const [qrUrl, setQrUrl] = useState('');

  useEffect(() => {
    document.body.classList.add('cv-printing-doc');
    return () => document.body.classList.remove('cv-printing-doc');
  }, []);

  useEffect(() => {
    let alive = true;
    setState({ data: null, error: '', loading: true });
    const qs = query ? (query.startsWith('?') ? query : '?' + query) : '';
    api(`/print/${docType}/${docId}${qs}`)
      .then(d => { if (alive) setState({ data: d, error: '', loading: false }); })
      .catch(e => { if (alive) setState({ data: null, error: e.message, loading: false }); });
    return () => { alive = false; };
  }, [docType, docId, query]);

  const d = state.data;
  const firLabel = d?.fir?.fir_label || d?.summons?.fir_label || d?.report?.fir_label || d?.custody?.fir_label || '';
  const origin = typeof window !== 'undefined' ? window.location.origin : '';
  const verifyUrl = d?.etag_code
    ? `${origin}/#/track/${d.etag_code}`
    : `${origin}/#/track`;

  useEffect(() => {
    if (!d) return;
    let alive = true;
    const qrPayload = d.etag_code
      ? `${verifyUrl}${firLabel ? `?fir=${encodeURIComponent(firLabel)}` : ''}`
      : `CaseVault | FIR: ${firLabel || 'N/A'} | ${verifyUrl}`;
    QRCode.toDataURL(qrPayload, {
      width: 192,
      margin: 1,
      color: { dark: '#112B4F', light: '#FFFFFF' }
    })
      .then(url => { if (alive) setQrUrl(url); })
      .catch(() => { if (alive) setQrUrl(''); });
    return () => { alive = false; };
  }, [d, verifyUrl, firLabel]);

  const close = () => {
    if (onClose) onClose();
    else window.history.back();
  };

  return createPortal(
    <div className="cv-print-backdrop" role="dialog" aria-modal="true" aria-label="Official printable police document">
      <div className="cv-print-toolbar no-print">
        <div style={{ color: '#fff', fontWeight: 600 }}>
          CaseVault Official Print Preview · A4 Portrait ({String(docType || '').toUpperCase()})
        </div>
        <div className="row-actions">
          <button type="button" className="btn gold sm" disabled={!d} onClick={() => window.print()}>
            Print / Save PDF
          </button>
          <button type="button" className="btn ghost sm" onClick={close}>
            Close
          </button>
        </div>
      </div>

      <div className="cv-print-canvas">
        {state.loading && <div className="card" style={{ maxWidth: 640, margin: '24px auto' }}>Preparing official A4 document &amp; QR code...</div>}
        {state.error && (
          <div className="card" style={{ maxWidth: 640, margin: '24px auto' }}>
            <div className="err" style={{ marginTop: 0 }}>{state.error}</div>
            <button type="button" className="btn sm" onClick={close}>Return</button>
          </div>
        )}
        {d && docType === 'fir' && <FirCopyLayout data={d} qrDataUrl={qrUrl} verifyUrl={verifyUrl} />}
        {d && docType === 'summons' && <SummonsLayout data={d} qrDataUrl={qrUrl} verifyUrl={verifyUrl} />}
        {d && docType === 'challan' && <ChallanLayout data={d} qrDataUrl={qrUrl} verifyUrl={verifyUrl} />}
        {d && docType === 'custody' && <CustodySheetLayout data={d} qrDataUrl={qrUrl} verifyUrl={verifyUrl} />}
      </div>
    </div>,
    document.body
  );
}
