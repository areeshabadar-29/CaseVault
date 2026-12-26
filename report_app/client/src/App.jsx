import { useEffect, useState } from 'react';
import { api, getToken, setToken, setExpiredHandler, setActivePost } from './api';
import Login from './pages/Login';
import CitizenTrack from './pages/CitizenTrack';
import Dashboard from './pages/Dashboard';
import Analytics from './pages/Analytics';
import Hierarchy from './pages/Hierarchy';
import Admin from './pages/Admin';
import Firs from './pages/Firs';
import Incidents from './pages/Incidents';
import Cases from './pages/Cases';
import CaseDetail from './pages/CaseDetail';
import { Register, Summons, Custody, Court, Evidence, Officers, Audit, Bail, Flags } from './pages/Lists';
import Reports from './pages/Reports';
import WarrantsPO from './pages/WarrantsPO';
import { useT, LangToggle } from './i18n';

const Shield = () => (
  <svg viewBox="0 0 34 38" aria-hidden="true"><path d="M17 1 32 6v11c0 10-6.5 17-15 20C8.5 34 2 27 2 17V6z" fill="#C8963E"/><path d="M17 8l8 3v6c0 5.5-3.4 9.4-8 11-4.6-1.6-8-5.5-8-11v-6z" fill="#112B4F"/></svg>
);

const TITLES = {
  dashboard: 'Dashboard', analytics: 'Interactive Lahore Map & Analytics', hierarchy: 'Command Hierarchy & Dual Wings',
  flags: 'System Flags', fir: 'FIR Register (s.154)', incidents: 'Complaints & Incidents', cases: 'Cases',
  summons: 'Summons', custody: 'Custody & Remand', bail: 'Bail Records',
  court: 'Court Calendar', evidence: 'Evidence', register: 'Daily Register (s.155)',
  officers: 'Officers, Ranks & Designations', reports: 'Reports', audit: 'Audit Log',
  admin: 'Administration',
  warrants: 'Warrants & Proclaimed Offenders'
};

const POS_DASH_TITLES = {
  FDO: 'Front Desk Officer Dashboard',
  MOHARRIR: 'Station Clerk / Moharrir Workspace',
  DO: 'Duty Officer Shift Dashboard',
  SHO: 'SHO Operations Station Dashboard',
  IC_INV: 'In-Charge Investigation Wing Dashboard',
  IO: 'Investigation Officer Dashboard',
  CDO: 'Custody Duty Officer Lock-Up Board',
  BEAT: 'Beat Officer Area Dashboard',
  EC: 'Evidence Custodian Dashboard',
  SDPO: 'SDPO Operations Circle Dashboard',
  DSP_INV: 'DSP Investigation Circle Dashboard',
  SP_INV: 'SP Investigation Division Dashboard',
  SP_OPS: 'SP Operations Division Dashboard',
  DIG_OPS: 'DIG Operations Lahore Wing Command',
  DIG_INV: 'DIG Investigation Lahore Wing Command',
  CPO: 'CCPO / DPO District Oversight',
  IGP: 'IGP Punjab Provincial Executive Command',
  PROSECUTOR: 'Public Prosecutor Scrutiny Console (PCPSA 2006)',
  ADMIN: 'Administrator Console',
  AUDIT: 'Auditor Read-Only Dashboard'
};

const route = () => {
  const raw = window.location.hash.replace(/^#\/?/, '') || 'dashboard';
  const [pathPart, qsPart] = raw.split('?');
  const [page = 'dashboard', id] = pathPart.split('/');
  const params = new URLSearchParams(qsPart || '');
  return { page, id, etag: id || params.get('etag') || '' };
};

export default function App() {
  const tr = useT();
  const [menuOpen, setMenuOpen] = useState(false);
  const [user, setUser] = useState(null);
  const [permInfo, setPermInfo] = useState({ permissions: [], positions: [] });
  const [activePosId, setActivePosId] = useState(null);
  const [ready, setReady] = useState(false);
  const [r, setR] = useState(route());

  const loadSession = async () => {
    const [u, pi] = await Promise.all([api('/me'), api('/me/permissions')]);
    setUser(u);
    setPermInfo(pi || { permissions: [], positions: [] });
    if (pi?.positions?.length) setActivePosId(pi.positions[0].officer_designation_id);
  };

  useEffect(() => {
    setExpiredHandler(() => { setUser(null); setPermInfo({ permissions: [], positions: [] }); setActivePosId(null); });
    const on = () => setR(route());
    window.addEventListener('hashchange', on);
    if (getToken()) loadSession().catch(() => setToken(null)).finally(() => setReady(true));
    else setReady(true);
    return () => window.removeEventListener('hashchange', on);
  }, []);

  if (!ready) return null;
  if (r.page === 'track') {
    return <CitizenTrack initialEtag={r.etag} onBackToLogin={() => { window.location.hash = user ? '#/dashboard' : '#/'; }} />;
  }
  if (!user) {
    return <Login onLogin={async u => {
      setUser(u);
      try {
        const pi = await api('/me/permissions');
        setPermInfo(pi || { permissions: [], positions: [] });
        if (pi?.positions?.length) setActivePosId(pi.positions[0].officer_designation_id);
      } catch {}
      window.location.hash = '#/dashboard';
    }} />;
  }

  const logout = () => {
    setToken(null); setUser(null);
    setPermInfo({ permissions: [], positions: [] });
    setActivePosId(null);
  };

  const perms = new Set(permInfo.permissions || []);
  const has = c => perms.has(c);
  const hasAny = (...cs) => cs.some(c => perms.has(c));
  const positions = permInfo.positions || [];
  const activePosition = positions.find(x => x.officer_designation_id === Number(activePosId)) || positions[0] || null;
  const activeCode = activePosition?.short_code || user.designation_code || '';
  setActivePost(activeCode);
  const isOpsSummaryOnly = ['SDPO', 'SP_OPS', 'DIG_OPS'].includes(activeCode);

  // Permission-driven merged sidebar (shows ONLY pages the signed-in officer is authorized to use)
  const opsItems = [
    ['dashboard', 'Dashboard'],
    ...(hasAny('analytics.area', 'analytics.station', 'analytics.subdivision', 'analytics.district', 'hotspots.area', 'hotspots.station', 'hotspots.subdivision', 'hotspots.district')
      ? [['analytics', 'Analytics & Hotspots']] : []),
    ...(hasAny('station.read', 'subdivision.read', 'district.read', 'custody.view_board')
      ? [['flags', 'System Flags']] : []),
    ...(hasAny('incident.report', 'incident.view_own', 'incident.view_today', 'incident.view_station', 'incident.review', 'station.read', 'subdivision.read', 'district.read')
      ? [['incidents', 'Complaints & Incidents']] : []),
    ...(has('fir.view') ? [['fir', 'FIR Register (s.154)']] : []),
    ...(hasAny('register.daily', 'fir.view', 'station.read', 'subdivision.read', 'district.read')
      ? [['register', 'Daily Register (s.155)']] : []),
    ...(hasAny('case.update_diary', 'station.read', 'subdivision.read', 'district.read')
      ? [['cases', isOpsSummaryOnly ? 'Case Summaries' : 'Cases']] : []),
    ...(!isOpsSummaryOnly && hasAny('summons.issue', 'summons.approve', 'station.read', 'subdivision.read', 'district.read')
      ? [['summons', 'Summons']] : []),
    ...(!isOpsSummaryOnly && hasAny('custody.view_board', 'custody.supervise', 'arrest.record', 'station.read', 'subdivision.read', 'district.read')
      ? [['custody', 'Custody & Remand']] : []),
          ...(hasAny('warrant.view', 'watchlist.check')
      ? [['warrants', 'Warrants & POs']] : []),
    ...(!isOpsSummaryOnly && hasAny('bail.record', 'station.read', 'subdivision.read', 'district.read')
      ? [['bail', 'Bail Records']] : []),
    ...(!isOpsSummaryOnly && hasAny('hearing.record', 'station.read', 'subdivision.read', 'district.read')
      ? [['court', 'Court Calendar']] : []),
    ...(!isOpsSummaryOnly && hasAny('evidence.custody', 'evidence.collect', 'station.read', 'subdivision.read', 'district.read')
      ? [['evidence', 'Evidence']] : [])
  ];

  const adminItems = [
    ...(hasAny('district.read', 'subdivision.read', 'station.read', 'admin.stations', 'audit.view')
      ? [['hierarchy', 'Command Hierarchy (6 Divs)']] : []),
    ...(hasAny('workload.view', 'admin.officers', 'station.read', 'subdivision.read', 'district.read')
      ? [['officers', 'Officers & Designations']] : []),
    ...(hasAny('station.read', 'subdivision.read', 'district.read')
      ? [['reports', 'Reports']] : []),
    ...(has('audit.view') ? [['audit', 'Audit Log']] : []),
    ...(hasAny('admin.users', 'admin.designations', 'admin.stations')
      ? [['admin', 'Admin Management']] : [])
  ];

  const navGroups = [
    ['OPERATIONS', opsItems],
    ...(adminItems.length ? [['HIERARCHY & ADMIN', adminItems]] : [])
  ];

  const allowedPages = new Set([...opsItems, ...adminItems].map(x => x[0]));
  const initials = user.full_name.split(' ').map(w => w[0]).slice(0, 2).join('').toUpperCase();
  const p = r.page === 'case' ? 'cases' : r.page;
  const dashTitle = POS_DASH_TITLES[activeCode] || 'Dashboard';
  const title = r.page === 'case' ? 'Case ' + r.id : (p === 'dashboard' ? dashTitle : TITLES[p] || 'CaseVault');
  const isReadOnly = ['AUDIT', 'CPO', 'DIG_OPS', 'SDPO', 'SP_OPS', 'IGP'].includes(activeCode);
  const rankPrefix = user.rank_code || user.rank_name || '';
  const officerLabel = rankPrefix && !user.full_name.startsWith(rankPrefix + ' ') && !user.full_name.startsWith((user.rank_name || '') + ' ')
    ? `${rankPrefix} ${user.full_name}`
    : user.full_name;

  let body;
  if (r.page === 'case' && allowedPages.has('cases')) body = <CaseDetail id={r.id} user={user} perms={perms} activeCode={activeCode} />;
  else if (p === 'dashboard') body = <Dashboard user={user} perms={perms} activePosition={activePosition} positions={positions} />;
  else if (p === 'analytics' && allowedPages.has('analytics')) body = <Analytics user={user} perms={perms} />;
  else if (p === 'hierarchy' && allowedPages.has('hierarchy')) body = <Hierarchy user={user} />;
  else if (p === 'flags' && allowedPages.has('flags')) body = <Flags />;
  else if (p === 'fir' && allowedPages.has('fir')) body = <Firs perms={perms} />;
  else if (p === 'incidents' && allowedPages.has('incidents')) body = <Incidents user={user} perms={perms} />;
  else if (p === 'cases' && allowedPages.has('cases')) body = <Cases user={user} perms={perms} activeCode={activeCode} />;
  else if (p === 'summons' && allowedPages.has('summons')) body = <Summons perms={perms} />;
  else if (p === 'custody' && allowedPages.has('custody')) body = <Custody perms={perms} />;
  else if (p === 'warrants' && allowedPages.has('warrants')) body = <WarrantsPO user={user} perms={perms} />;
  else if (p === 'bail' && allowedPages.has('bail')) body = <Bail />;
  else if (p === 'court' && allowedPages.has('court')) body = <Court />;
  else if (p === 'evidence' && allowedPages.has('evidence')) body = <Evidence user={user} perms={perms} />;
  else if (p === 'register' && allowedPages.has('register')) body = <Register />;
  else if (p === 'officers' && allowedPages.has('officers')) body = <Officers user={user} perms={perms} />;
  else if (p === 'reports' && allowedPages.has('reports')) body = <Reports />;
  else if (p === 'audit' && allowedPages.has('audit')) body = <Audit />;
  else if (p === 'admin' && allowedPages.has('admin')) body = <Admin user={user} perms={perms} />;
  else body = (
    <div className="card">
      <h3>Access Restricted</h3>
      <p className="muted">Your current position ({activePosition?.designation_name || user.designation_name || user.role_name}) does not include permission for this section.</p>
      <a className="btn sm" href="#/dashboard">Return to Dashboard</a>
    </div>
  );

  return (
    <div className="shell">
     {menuOpen && <div className="side-scrim" onClick={() => setMenuOpen(false)} />}
      <aside className={'side' + (menuOpen ? ' open' : '')}>
        <div className="brand"><Shield />CaseVault</div>
        <nav className="nav">
          {navGroups.map(([label, items]) => (
            <div key={label}>
              <div className="nav-label">{tr(label)}</div>
                {items.map(([k, t]) => <a key={k} href={'#/' + k} className={p === k ? 'on' : ''} onClick={() => setMenuOpen(false)}>{tr(t)}</a>)}
            </div>))}
        </nav>
        <div className="side-foot">
          <b>{positions.length > 1 ? positions.map(x => x.designation_name).join(' + ') : (activePosition?.designation_name || user.designation_name || user.role_name)}</b><br />
          <span className="small" style={{ opacity: 0.85 }}>{user.visibility_scope} Scope{isReadOnly ? ' (Read-Only)' : ''}</span><br />
          <button className="link" style={{ color: '#C9D5E8', marginTop: 6 }} onClick={logout}>{tr('Sign out')}</button>
        </div>
      </aside>
      <div className="main">
        <header className="top">
         <button type="button" className="hamburger" aria-label="Menu" aria-expanded={menuOpen} onClick={() => setMenuOpen(o => !o)}>☰</button>
          <h1>{tr(title)}</h1>
          <div className="who">
          <LangToggle />
            {positions.length > 1 ? (
              <label style={{ display: 'flex', alignItems: 'center', gap: 6, fontSize: 13 }}>
                <span className="muted">{tr('Position:')}</span>
                <select
                  aria-label="Active position"
                  style={{ width: 'auto', padding: '5px 10px', fontSize: 13, fontWeight: 600, borderColor: '#C8963E', background: '#FFFDF7' }}
                  value={activePosition?.officer_designation_id || ''}
                  onChange={e => setActivePosId(Number(e.target.value))}>
                  {positions.map(pos => (
                    <option key={pos.officer_designation_id} value={pos.officer_designation_id}>
                      {pos.designation_name}
                    </option>
                  ))}
                </select>
              </label>
            ) : (
              <span className="pill p-amber">{activePosition?.designation_name || user.designation_name || user.role_name}</span>
            )}
            {user.wing && <span className={'pill ' + (user.branch === 'Prosecution' ? 'p-green' : user.wing === 'Investigation' ? 'p-blue' : (user.wing === 'Executive' ? 'p-green' : 'p-grey'))}>{user.branch === 'Prosecution' ? 'Public Prosecution Service' : `${user.wing} Wing`}</span>}
            <span title={user.prosecutor_office || user.office_location || ''}>
              {activeCode === 'PROSECUTOR'
                ? `${user.full_name} · ${user.prosecutor_office || `Public Prosecution Service (${user.district_name || 'Lahore'})`}${user.prosecutor_bar_license ? ` · Bar ${user.prosecutor_bar_license}` : ''}`
                : activeCode === 'IGP'
                  ? `${officerLabel} · CPO Mall Road (${user.province_name || 'Punjab'})`
                  : ['CPO', 'DIG_OPS', 'DIG_INV', 'AUDIT', 'AUDITOR', 'ADMIN'].includes(activeCode)
                    ? `${officerLabel} · ${user.district_name || 'Lahore'} HQ`
                    : ['SP_OPS', 'SP_INV'].includes(activeCode)
                      ? `${officerLabel} · ${user.division_name || ''} (${user.district_name || 'Lahore'})`
                      : ['SDPO', 'DSP_INV'].includes(activeCode)
                        ? `${officerLabel} · ${user.sub_division_name || ''}${user.division_name ? ' · ' + user.division_name : ''}`
                        : `${officerLabel} · ${user.station_name}${user.sub_division_name ? ' · ' + user.sub_division_name : ''}${user.district_name ? ' (' + user.district_name + ')' : ''}`}
            </span>
            <div className="avatar">{initials}</div>
          </div>
        </header>
        <div className="content">{body}</div>
      </div>
    </div>
  );
}
