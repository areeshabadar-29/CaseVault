import { useEffect, useState } from 'react';
import { api, getToken, setToken, setExpiredHandler } from './api';
import Login from './pages/Login';
import Dashboard from './pages/Dashboard';
import Firs from './pages/Firs';
import Incidents from './pages/Incidents';
import Cases from './pages/Cases';
import CaseDetail from './pages/CaseDetail';
import { Register, Summons, Custody, Court, Evidence, Officers, Audit } from './pages/Lists';
import Reports from './pages/Reports';

const Shield = () => (
  <svg viewBox="0 0 34 38" aria-hidden="true"><path d="M17 1 32 6v11c0 10-6.5 17-15 20C8.5 34 2 27 2 17V6z" fill="#C8963E"/><path d="M17 8l8 3v6c0 5.5-3.4 9.4-8 11-4.6-1.6-8-5.500-8-11v-6z" fill="#112B4F"/></svg>
);

const NAV = [
  ['WORK', [['dashboard', 'Dashboard'], ['fir', 'FIR Register'], ['incidents', 'Incidents'], ['cases', 'Cases'], ['summons', 'Summons'], ['custody', 'Custody'], ['court', 'Court Calendar'], ['evidence', 'Evidence'], ['register', 'Daily Register']]],
  ['ADMIN', [['officers', 'Officers & Ranks'], ['reports', 'Reports'], ['audit', 'Audit Log']]]
];
const TITLES = { dashboard: 'Station Dashboard', fir: 'FIR Register', incidents: 'Incidents', cases: 'Cases', summons: 'Summons', custody: 'Custody', court: 'Court Calendar', evidence: 'Evidence', register: 'Daily Register', officers: 'Officers & Ranks', reports: 'Reports', audit: 'Audit Log' };

const route = () => {
  const [page = 'dashboard', id] = (window.location.hash.replace(/^#\/?/, '') || 'dashboard').split('/');
  return { page, id };
};

export default function App() {
  const [user, setUser] = useState(null);
  const [ready, setReady] = useState(false);
  const [r, setR] = useState(route());

  useEffect(() => {
    setExpiredHandler(() => setUser(null));
    const on = () => setR(route());
    window.addEventListener('hashchange', on);
    if (getToken()) api('/me').then(setUser).catch(() => setToken(null)).finally(() => setReady(true));
    else setReady(true);
    return () => window.removeEventListener('hashchange', on);
  }, []);

  if (!ready) return null;
  if (!user) return <Login onLogin={u => { setUser(u); window.location.hash = '#/dashboard'; }} />;

  const logout = () => { setToken(null); setUser(null); };
  const writer = [2, 3].includes(user.role_id);
  const initials = user.full_name.split(' ').map(w => w[0]).slice(0, 2).join('').toUpperCase();
  const p = r.page === 'case' ? 'cases' : r.page;
  const title = r.page === 'case' ? 'Case ' + r.id : TITLES[p] || 'CaseVault';

  let body;
  if (r.page === 'case') body = <CaseDetail id={r.id} user={user} writer={writer} />;
  else if (p === 'dashboard') body = <Dashboard user={user} />;
  else if (p === 'fir') body = <Firs />;
  else if (p === 'incidents') body = <Incidents writer={writer} />;
  else if (p === 'cases') body = <Cases />;
  else if (p === 'summons') body = <Summons />;
  else if (p === 'custody') body = <Custody />;
  else if (p === 'court') body = <Court />;
  else if (p === 'evidence') body = <Evidence />;
  else if (p === 'register') body = <Register />;
  else if (p === 'officers') body = <Officers />;
  else if (p === 'reports') body = <Reports />;
  else if (p === 'audit') body = <Audit />;
  else body = <div className="card">Page not found.</div>;

  return (
    <div className="shell">
      <aside className="side">
        <div className="brand"><Shield />CaseVault</div>
        <nav className="nav">
          {NAV.map(([label, items]) => (
            <div key={label}>
              <div className="nav-label">{label}</div>
              {items.map(([k, t]) => <a key={k} href={'#/' + k} className={p === k ? 'on' : ''}>{t}</a>)}
            </div>))}
        </nav>
        <div className="side-foot">
          {user.role_name}{writer ? '' : ' (read only)'}<br />
          <button className="link" style={{ color: '#C9D5E8' }} onClick={logout}>Sign out</button>
        </div>
      </aside>
      <div className="main">
        <header className="top">
          <h1>{title}</h1>
          <div className="who"><span className="pill p-amber">{user.role_name}</span>
            <span>{user.rank_name} {user.full_name} · {user.station_name}</span>
            <div className="avatar">{initials}</div></div>
        </header>
        <div className="content">{body}</div>
      </div>
    </div>
  );
}
