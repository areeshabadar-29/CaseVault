import { useState } from 'react';
import { api, setToken } from '../api';
import { useT, LangToggle } from '../i18n';

const ABOUT = 'Punjab Police District Case Management (Lahore — Police Rules 1934, ch. 22): front desk intake, Moharrir registers, SHO FIR authorization, IO investigations, lock-up clocks, SDPO/SP review, and crime hotspots.';

export default function Login({ onLogin }) {
  const tr = useT();
  const [username, setUsername] = useState('');
  const [password, setPassword] = useState('');
  const [err, setErr] = useState('');
  const [busy, setBusy] = useState(false);
  async function go(e) {
    e.preventDefault(); setErr(''); setBusy(true);
    try { const r = await api('/login', { method: 'POST', body: { username, password } }); setToken(r.token); onLogin(r.user); }
    catch (ex) { setErr(ex.message); setBusy(false); }
  }
  return (
    <div className="login">
      <LangToggle className="login-lang" />
      <div className="login-art">
        <svg viewBox="0 0 34 38" width="56" aria-hidden="true"><path d="M17 1 32 6v11c0 10-6.5 17-15 20C8.5 34 2 27 2 17V6z" fill="#C8963E"/><path d="M17 8l8 3v6c0 5.5-3.4 9.4-8 11-4.6-1.6-8-5.5-8-11v-6z" fill="#112B4F"/></svg>
        <h1>CaseVault</h1>
        <p>{tr(ABOUT)}</p>
      </div>
      <div className="login-box">
        <form onSubmit={go}>
          <h2>{tr('Sign in')}</h2>
          <p className="muted">{tr('Use your Punjab Police or Public Prosecution Service account.')}</p>
          <label className="f">{tr('Username')}<span className="ctl"><input autoFocus value={username} onChange={e => setUsername(e.target.value)} /></span></label>
          <label className="f">{tr('Password')}<span className="ctl"><input type="password" value={password} onChange={e => setPassword(e.target.value)} /></span></label>
          {err && <div className="err">{err}</div>}
          <button className="btn" style={{ width: '100%' }} disabled={busy}>{busy ? tr('Signing in...') : tr('Sign in')}</button>
          <div style={{ marginTop: 14, paddingTop: 14, borderTop: '1px solid #E3E8F0', textAlign: 'center' }}>
            <div className="small muted" style={{ marginBottom: 8 }}>{tr('Citizen looking up a complaint receipt?')}</div>
            <a href="#/track" className="btn ghost" style={{ display: 'block', width: '100%', textDecoration: 'none', borderColor: '#C8963E', color: '#112B4F' }}>
              {tr('Track Complaint Status via E-Tag')}
            </a>
          </div>
          <div className="demo">
            Synthetic Academic Demo Accounts (Password: <b>Pass@1234</b>):<br />
            <b>fdo.gulberg</b> (Constable Front Desk) · <b>clerk.gulberg</b> (HC Front Desk + Moharrir) · <b>do.gulberg</b> (Duty Officer) · <b>tariq.mahmood</b> (Inspector SHO Gulberg) · <b>ic.inv.gulberg</b> (In-Charge Inv) · <b>ayesha.khan</b> / <b>sana.malik</b> (IO) · <b>custody.gulberg</b> (Custody Officer) · <b>beat.gulberg</b> (Beat Officer) · <b>bilal.ahmed</b> (Evidence Custodian) · <b>sdpo.gulberg</b> (ASP SDPO Gulberg) · <b>dsp.inv.gulberg</b> (DSP Inv Gulberg) · <b>imran.sheikh</b> (SP Inv Model Town Div) · <b>sp.operations</b> (SP Ops) · <b>dig.inv.lahore</b> (DIG Inv) · <b>ccpo.lahore</b> (CCPO Lahore) · <b>igp.punjab</b> (IGP Punjab) · <b>adpp.lahore</b> / <b>adpp.cantt</b> / <b>ddpp.lahore</b> (Public Prosecution Service) · <b>nadia.hussain</b> (Administrator) · <b>zainab.iqbal</b> (Auditor)
          </div>
        </form>
      </div>
    </div>
  );
}