import { useState } from 'react';
import { api, setToken } from '../api';

export default function Login({ onLogin }) {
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
      <div className="login-art">
        <svg viewBox="0 0 34 38" width="56" aria-hidden="true"><path d="M17 1 32 6v11c0 10-6.5 17-15 20C8.5 34 2 27 2 17V6z" fill="#C8963E"/><path d="M17 8l8 3v6c0 5.5-3.4 9.4-8 11-4.6-1.6-8-5.5-8-11v-6z" fill="#112B4F"/></svg>
        <h1>CaseVault</h1>
        <p>Police case management: incidents, FIRs, investigation, custody and court, in one place.</p>
      </div>
      <div className="login-box">
        <form onSubmit={go}>
          <h2>Sign in</h2>
          <p className="muted">Use your officer account.</p>
          <label className="f">Username<span className="ctl"><input autoFocus value={username} onChange={e => setUsername(e.target.value)} /></span></label>
          <label className="f">Password<span className="ctl"><input type="password" value={password} onChange={e => setPassword(e.target.value)} /></span></label>
          {err && <div className="err">{err}</div>}
          <button className="btn" style={{ width: '100%' }} disabled={busy}>{busy ? 'Signing in...' : 'Sign in'}</button>
          <div className="demo">Demo accounts: tariq.mahmood (Station Commander), ayesha.khan (Investigating Officer), bilal.ahmed (Evidence Custodian), zainab.iqbal (Auditor). Password: Pass@1234</div>
        </form>
      </div>
    </div>
  );
}
