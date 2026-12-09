import { useEffect, useState } from 'react';
import { api, getToken, setToken, setExpiredHandler } from './api';
import Login from './pages/Login';
import Dashboard from './pages/Dashboard';
import Analytics from './pages/Analytics';
import Admin from './pages/Admin';
import Firs from './pages/Firs';
import Incidents from './pages/Incidents';
import Cases from './pages/Cases';
import CaseDetail from './pages/CaseDetail';
import { Register, Summons, Custody, Court, Evidence, Officers, Audit, Bail, Flags } from './pages/Lists';
import Reports from './pages/Reports';

const Shield = () => (
  <svg viewBox="0 0 34 38" aria-hidden="true"><path d="M17 1 32 6v11c0 10-6.5 17-15 20C8.5 34 2 27 2 17V6z" fill="#C8963E"/><path d="M17 8l8 3v6c0 5.5-3.4 9.4-8 11-4.6-1.6-8-5.500-8-11v-6z" fill="#112B4F"/></svg>
);

const TITLES = {
  dashboard: 'Dashboard', analytics: 'Analytics & Lahore Hotspots', flags: 'System Flags',
  fir: 'FIR Register (s.154)', incidents: 'Complaints & Incidents', cases: 'Cases',
  summons: 'Summons', custody: 'Custody & Remand', bail: 'Bail Records',
  court: 'Court Calendar', evidence: 'Evidence', register: 'Daily Register (s.155)',
  officers: 'Officers, Ranks & Designations', reports: 'Reports', audit: 'Audit Log',
  admin: 'Administration'
};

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
  const rid = user.role_id;
  const isAdmin = rid === 1;
  const isAudit = rid === 5;
  const canAudit = [1, 2, 5, 7, 8, 9].includes(rid);

  const navGroups = [
    ['OPERATIONS', [
      ['dashboard', 'Dashboard'],
      ['analytics', 'Analytics & Hotspots'],
      ['flags', 'System Flags'],
      ['incidents', 'Complaints & Incidents'],
      ['fir', 'FIR Register (s.154)'],
      ['register', 'Daily Register (s.155)'],
      ['cases', 'Cases'],
      ['summons', 'Summons'],
      ['custody', 'Custody & Remand'],
      ['bail', 'Bail Records'],
      ['court', 'Court Calendar'],
      ['evidence', 'Evidence']
    ]],
    ['HIERARCHY & ADMIN', [
      ['officers', 'Officers & Designations'],
      ['reports', 'Reports'],
      ...(canAudit ? [['audit', 'Audit Log']] : []),
      ...(isAdmin ? [['admin', 'Admin Management']] : [])
    ]]
  ];

  const initials = user.full_name.split(' ').map(w => w[0]).slice(0, 2).join('').toUpperCase();
  const p = r.page === 'case' ? 'cases' : r.page;
  const dashTitle =
    rid === 1 ? 'Administrator Dashboard' :
    rid === 2 ? 'SHO Station Dashboard' :
    rid === 3 ? 'Investigating Officer Dashboard' :
    rid === 4 ? 'Evidence Custodian Dashboard' :
    rid === 5 ? 'Auditor District Dashboard' :
    rid === 6 ? 'Reporting Officer Dashboard' :
    rid === 7 ? 'SDPO Sub-Division Dashboard' :
    rid === 8 ? 'SP District Dashboard' :
    rid === 9 ? 'DPO/CPO District Dashboard' : 'Dashboard';
  const title = r.page === 'case' ? 'Case ' + r.id : (p === 'dashboard' ? dashTitle : TITLES[p] || 'CaseVault');

  let body;
  if (r.page === 'case') body = <CaseDetail id={r.id} user={user} />;
  else if (p === 'dashboard') body = <Dashboard user={user} />;
  else if (p === 'analytics') body = <Analytics user={user} />;
  else if (p === 'flags') body = <Flags />;
  else if (p === 'fir') body = <Firs />;
  else if (p === 'incidents') body = <Incidents user={user} />;
  else if (p === 'cases') body = <Cases user={user} />;
  else if (p === 'summons') body = <Summons />;
  else if (p === 'custody') body = <Custody />;
  else if (p === 'bail') body = <Bail />;
  else if (p === 'court') body = <Court />;
  else if (p === 'evidence') body = <Evidence />;
  else if (p === 'register') body = <Register />;
  else if (p === 'officers') body = <Officers />;
  else if (p === 'reports') body = <Reports />;
  else if (p === 'audit') body = <Audit />;
  else if (p === 'admin' && isAdmin) body = <Admin user={user} />;
  else body = <div className="card">Page not found or not available for your role.</div>;

  return (
    <div className="shell">
      <aside className="side">
        <div className="brand"><Shield />CaseVault</div>
        <nav className="nav">
          {navGroups.map(([label, items]) => (
            <div key={label}>
              <div className="nav-label">{label}</div>
              {items.map(([k, t]) => <a key={k} href={'#/' + k} className={p === k ? 'on' : ''}>{t}</a>)}
            </div>))}
        </nav>
        <div className="side-foot">
          <b>{user.designation_name || user.role_name}</b><br />
          <span className="small" style={{ opacity: 0.85 }}>{user.visibility_scope} Scope{isAudit ? ' (Read-Only)' : ''}</span><br />
          <button className="link" style={{ color: '#C9D5E8', marginTop: 6 }} onClick={logout}>Sign out</button>
        </div>
      </aside>
      <div className="main">
        <header className="top">
          <h1>{title}</h1>
          <div className="who">
            <span className="pill p-amber">{user.designation_name || user.role_name}</span>
            <span>{user.rank_code || user.rank_name} {user.full_name} · {user.station_name}{user.sub_division_name ? ' · ' + user.sub_division_name : ''}{user.district_name ? ' (' + user.district_name + ')' : ''}</span>
            <div className="avatar">{initials}</div>
          </div>
        </header>
        <div className="content">{body}</div>
      </div>
    </div>
  );
}
