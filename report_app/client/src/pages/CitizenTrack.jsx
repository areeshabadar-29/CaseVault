import { useEffect, useState } from 'react';
import { Pill, fmtDT, fmtDate } from '../ui';

const Shield = ({ size = 40 }) => (
  <svg viewBox="0 0 34 38" width={size} height={Math.round(size * 38 / 34)} aria-hidden="true">
    <path d="M17 1 32 6v11c0 10-6.5 17-15 20C8.5 34 2 27 2 17V6z" fill="#C8963E" />
    <path d="M17 8l8 3v6c0 5.5-3.4 9.4-8 11-4.6-1.6-8-5.5-8-11v-6z" fill="#112B4F" />
  </svg>
);

const NON_FIR_STATUSES = new Set([
  'Duplicate',
  'No Investigation Required',
  'Non-Cognizable (s.155)',
  'Invalid'
]);

const COURT_STAGE_STATUSES = new Set([
  'Challan Submitted',
  'Awaiting Court Proceedings',
  'Untraced',
  'Cancellation Recommended',
  'Closed'
]);

function computeTimeline(rec) {
  const incSt = rec.incident_status || '';
  const caseSt = rec.case_status || '';
  const hasFir = Boolean(rec.fir_no);
  const nonFirOutcome = !hasFir && NON_FIR_STATUSES.has(incSt);
  const inCourtStage = COURT_STAGE_STATUSES.has(caseSt);
  const isClosed = caseSt === 'Closed';
  const hasIo = Boolean(rec.assigned_io_name);

  // Stage 1: Complaint Filed
  const s1 = {
    key: 'filed',
    num: 1,
    title: 'Complaint Filed',
    sub: fmtDT(rec.filing_date) || 'Recorded at Front Desk',
    state: 'done'
  };

  // Stage 2: SHO Review
  let s2State = 'active';
  let s2Sub = incSt || 'Pending SHO review';
  if (hasFir || incSt === 'Case Opened') {
    s2State = 'done';
    s2Sub = 'Cognizable — FIR authorized';
  } else if (nonFirOutcome) {
    s2State = 'done';
    s2Sub = incSt;
  }
  const s2 = { key: 'review', num: 2, title: 'SHO Review', sub: s2Sub, state: s2State };

  // Stage 3: FIR Registered
  let s3State = 'pending';
  let s3Sub = 'Awaiting SHO decision';
  if (nonFirOutcome) {
    s3State = 'na';
    s3Sub = 'No FIR (non-FIR outcome)';
  } else if (hasFir) {
    s3State = caseSt === 'FIR Registered' && !hasIo ? 'active' : 'done';
    s3Sub = `FIR ${rec.fir_no}`;
  }
  const s3 = { key: 'fir', num: 3, title: 'FIR Registered', sub: s3Sub, state: s3State };

  // Stage 4: Investigation
  let s4State = 'pending';
  let s4Sub = 'Not started yet';
  if (nonFirOutcome) {
    s4State = 'na';
    s4Sub = 'Not applicable';
  } else if (inCourtStage) {
    s4State = 'done';
    s4Sub = hasIo ? `${rec.assigned_io_rank || ''} ${rec.assigned_io_name}`.trim() : 'Completed';
  } else if (hasFir && (hasIo || (caseSt && caseSt !== 'FIR Registered'))) {
    s4State = 'active';
    s4Sub = hasIo
      ? `${rec.assigned_io_rank ? rec.assigned_io_rank + ' ' : ''}${rec.assigned_io_name}`
      : (caseSt || 'In progress');
  } else if (hasFir) {
    s4State = 'pending';
    s4Sub = 'Awaiting IO assignment';
  }
  const s4 = { key: 'investigation', num: 4, title: 'Investigation', sub: s4Sub, state: s4State };

  // Stage 5: Challan / Court
  let s5State = 'pending';
  let s5Sub = rec.next_court_hearing_date
    ? `Hearing: ${fmtDate(rec.next_court_hearing_date)}`
    : 'Awaiting Challan / Court';
  if (nonFirOutcome) {
    s5State = 'na';
    s5Sub = incSt === 'No Investigation Required' || incSt === 'Non-Cognizable (s.155)'
      ? 'Daily Register (s.155)'
      : 'Closed at review';
  } else if (isClosed) {
    s5State = 'done';
    s5Sub = 'Case Closed';
  } else if (inCourtStage) {
    s5State = 'active';
    s5Sub = rec.next_court_hearing_date
      ? `${caseSt} · Hearing ${fmtDate(rec.next_court_hearing_date)}`
      : caseSt;
  }
  const s5 = { key: 'court', num: 5, title: 'Challan / Court', sub: s5Sub, state: s5State };

  return [s1, s2, s3, s4, s5];
}

export default function CitizenTrack({ initialEtag = '', onBackToLogin }) {
  const [etag, setEtag] = useState(initialEtag || '');
  const [cred, setCred] = useState('');
  const [busy, setBusy] = useState(false);
  const [err, setErr] = useState('');
  const [result, setResult] = useState(null);

  useEffect(() => {
    if (initialEtag) setEtag(initialEtag);
  }, [initialEtag]);

  async function onSubmit(e) {
    e.preventDefault();
    setErr('');
    setResult(null);
    setBusy(true);
    try {
      const res = await fetch('/api/public/track', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          etag_code: etag.trim().toUpperCase(),
          cnic_last4_or_pin: cred.trim()
        })
      });
      let data = null;
      try { data = await res.json(); } catch { /* ignore */ }
      if (!res.ok) {
        setErr((data && data.error) || `Unable to look up complaint (${res.status}).`);
      } else {
        setResult(data);
      }
    } catch {
      setErr('Network error while contacting CaseVault. Please try again.');
    } finally {
      setBusy(false);
    }
  }

  const steps = result ? computeTimeline(result) : [];

  return (
    <div className="cv-citizen-shell">
      <header className="cv-citizen-header">
        <div className="cv-citizen-brand">
          <Shield size={38} />
          <div>
            <div className="cv-citizen-title serif">CaseVault · Citizen E-Tag Status Tracker</div>
            <div className="cv-citizen-sub">Punjab Police (Lahore District) · Read-Only Public Portal</div>
          </div>
        </div>
        <button
          type="button"
          className="btn ghost sm"
          onClick={() => {
            if (onBackToLogin) onBackToLogin();
            else window.location.hash = '#/';
          }}
        >
          Officer Sign In
        </button>
      </header>

      <main className="cv-citizen-main">
        <section className="cv-citizen-hero">
          <span className="cv-citizen-badge">READ-ONLY TRANSPARENCY PORTAL</span>
          <h1 className="serif">Track Your Police Complaint or FIR Progress</h1>
          <p>
            Enter the <b>Complaint E-Tag</b> printed on your Front Desk receipt together with the{' '}
            <b>last 4 digits of your CNIC</b> (or your <b>6-digit receipt PIN</b>) to view live progress.
          </p>
        </section>

        <section className="card cv-citizen-form-card">
          <form onSubmit={onSubmit}>
            <div className="cv-citizen-inputs">
              <label className="f" style={{ marginBottom: 0 }}>
                Complaint E-Tag *
                <span className="ctl">
                  <input
                    autoFocus
                    required
                    placeholder="e.g. LHR-GLB-2026-000001"
                    value={etag}
                    onChange={e => setEtag(e.target.value)}
                  />
                </span>
              </label>
              <label className="f" style={{ marginBottom: 0 }}>
                CNIC Last 4 Digits or 6-Digit Receipt PIN *
                <span className="ctl">
                  <input
                    required
                    type="password"
                    placeholder="e.g. 0011 or 100001"
                    value={cred}
                    onChange={e => setCred(e.target.value)}
                  />
                </span>
              </label>
              <div className="cv-citizen-submit-wrap">
                <button className="btn gold" style={{ width: '100%', padding: '10px 18px' }} disabled={busy}>
                  {busy ? 'Checking...' : 'Track Status'}
                </button>
              </div>
            </div>
            {err && <div className="err" style={{ marginTop: 14, marginBottom: 0 }}>{err}</div>}
          </form>

          <div className="note" style={{ marginTop: 16 }}>
            <b>How to file a new complaint:</b> To protect citizens from fake-complaint spam, this portal is strictly
            read-only. New complaints are recorded only in person by the Front Desk Officer / Duty Officer at your
            nearest Lahore Police Station, who issues a printed E-Tag receipt.
          </div>
        </section>

        {result && (
          <section className="card cv-citizen-result">
            <div className="card-head" style={{ borderBottom: '1px solid #E3E8F0', paddingBottom: 14, marginBottom: 18 }}>
              <div>
                <div className="small muted" style={{ letterSpacing: '.08em', textTransform: 'uppercase' }}>
                  Verified Complaint E-Tag
                </div>
                <h2 className="serif" style={{ color: '#112B4F', fontSize: 24, marginTop: 2 }}>
                  {result.etag_code}
                </h2>
              </div>
              <div className="row-actions">
                <Pill>{result.incident_status}</Pill>
                {result.case_status && <Pill>{result.case_status}</Pill>}
              </div>
            </div>

            <div className="small muted" style={{ letterSpacing: '.08em', textTransform: 'uppercase', fontWeight: 700, marginBottom: 10 }}>
              Complaint-to-Court Progress Timeline
            </div>
            <div className="cv-timeline" role="list" aria-label="Complaint lifecycle progress">
              {steps.map(st => (
                <div key={st.key} className={`cv-tl-step ${st.state}`} role="listitem">
                  <div className="cv-tl-dot" aria-hidden="true">
                    {st.state === 'done' ? '✓' : st.state === 'na' ? '—' : st.num}
                  </div>
                  <div className="cv-tl-body">
                    <div className="cv-tl-title">{st.title}</div>
                    <div className="cv-tl-sub">{st.sub}</div>
                  </div>
                </div>
              ))}
            </div>

            <div className="cv-citizen-kv">
              <div>
                <small>Police Station (Thana)</small>
                <strong>{result.station_name}</strong>
              </div>
              <div>
                <small>Filing Date &amp; Time</small>
                <strong>{fmtDT(result.filing_date)}</strong>
              </div>
              <div>
                <small>Incident Status</small>
                <strong>{result.incident_status}</strong>
              </div>
              <div>
                <small>FIR Number (CrPC s.154)</small>
                <strong>{result.fir_no ? `FIR ${result.fir_no}` : 'Not Registered'}</strong>
              </div>
              <div>
                <small>Current Case Status</small>
                <strong>{result.case_status || 'Pending SHO Review / No Case'}</strong>
              </div>
              <div>
                <small>Assigned Investigation Officer</small>
                <strong>
                  {result.assigned_io_name
                    ? `${result.assigned_io_rank ? result.assigned_io_rank + ' ' : ''}${result.assigned_io_name}`
                    : 'Not Yet Assigned'}
                </strong>
              </div>
              <div>
                <small>Next Court Hearing Date</small>
                <strong>{result.next_court_hearing_date ? fmtDate(result.next_court_hearing_date) : 'None Scheduled'}</strong>
              </div>
            </div>

            <div className="cv-privacy-shield">
              <b>Privacy Shield Active:</b> Suspect identities, witness CrPC s.161 statements, confidential IO case
              diary notes, and internal flags are strictly hidden from public lookup.
            </div>
          </section>
        )}

        <div className="cv-citizen-demo">
          <b>Sample Lahore Demo E-Tags:</b>{' '}
          <code>LHR-GLB-2026-000001</code> (CNIC last 4: <b>0011</b> or PIN: <b>100001</b> — Gulberg FIR 1/2026) ·{' '}
          <code>LHR-MDT-2026-000009</code> (PIN: <b>100009</b> — Under SHO Review) ·{' '}
          <code>LHR-GLB-2026-000013</code> (PIN: <b>100013</b> — Anonymous, Daily Register s.155)
        </div>
      </main>
    </div>
  );
}
