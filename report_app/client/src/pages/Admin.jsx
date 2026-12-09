import { useState } from 'react';
import { api } from '../api';
import { Card, Table, Pill, FormModal, useData, Loading, fmtDate } from '../ui';

const opts = (list, v, l) => list.map(x => ({ value: x[v], label: typeof l === 'function' ? l(x) : x[l] }));

export default function Admin() {
  const users = useData('/admin/users');
  const desigs = useData('/officer-designations');
  const lk = useData('/lookups');
  const [modal, setModal] = useState(null);
  const [msg, setMsg] = useState('');

  if (!users.data || !desigs.data || !lk.data) return <Loading state={users.error ? users : (desigs.error ? desigs : lk)} />;
  const L = lk.data;

  const reloadAll = () => { users.reload(); desigs.reload(); lk.reload(); };
  const close = ok => { setModal(null); if (ok) { setMsg('Saved.'); reloadAll(); } };

  const toggleUser = async u => {
    await api('/admin/users/' + u.user_id, { method: 'PATCH', body: { is_active: !u.is_active } });
    setMsg(`Updated account ${u.username}.`);
    users.reload();
  };

  return (
    <>
      {msg && <div className="ok">{msg}</div>}
      <Card title="User Accounts" action={<button className="btn sm" onClick={() => setModal('user')}>Create Account</button>}>
        <Table rows={users.data} cols={[
          { h: 'Username', f: r => <b>{r.username}</b> },
          { h: 'Officer', k: 'full_name' },
          { h: 'Rank', k: 'rank_name' },
          { h: 'Designation', k: 'designation_name' },
          { h: 'App Role', f: r => <Pill>{r.role_name}</Pill> },
          { h: 'Station', k: 'station_name' },
          { h: 'Status', f: r => <Pill kind={r.is_active ? 'green' : 'red'}>{r.is_active ? 'Active' : 'Disabled'}</Pill> },
          { h: '', f: r => <button className="btn sm ghost" onClick={() => toggleUser(r)}>{r.is_active ? 'Disable' : 'Enable'}</button> }
        ]} />
      </Card>

      <Card title="Police Stations & Sub-Divisions" action={<button className="btn sm" onClick={() => setModal('station')}>Add Station</button>}>
        <Table rows={L.stations} cols={[
          { h: '#', k: 'station_id' },
          { h: 'Station', f: r => <b>{r.station_name}</b> },
          { h: 'Sub-Division (Circle)', k: 'sub_division_name' }
        ]} />
      </Card>

      <Card title="Officer Designation History (is_current preserved, never deleted)"
        action={<button className="btn sm" onClick={() => setModal('designation')}>Assign Designation</button>}>
        <Table rows={desigs.data} cols={[
          { h: 'Officer', f: r => <b>{r.full_name}</b> },
          { h: 'Rank', k: 'rank_name' },
          { h: 'Designation', k: 'designation_name' },
          { h: 'Station / Circle', f: r => r.station_name || r.sub_division_name || 'District HQ' },
          { h: 'From', f: r => fmtDate(r.from_date) },
          { h: 'To', f: r => r.to_date ? fmtDate(r.to_date) : 'Current' },
          { h: 'Current', f: r => <Pill kind={r.is_current ? 'green' : 'amber'}>{r.is_current ? 'Yes' : 'History'}</Pill> }
        ]} />
      </Card>

      <Card title="Punjab Police Ranks">
        <Table rows={L.ranks} cols={[
          { h: 'Level', k: 'rank_level' },
          { h: 'Code', f: r => <b>{r.short_code}</b> },
          { h: 'Rank', k: 'rank_name' },
          { h: 'BPS', k: 'bps_scale' },
          { h: 'Gazetted', f: r => <Pill kind={r.is_gazetted ? 'amber' : 'green'}>{r.is_gazetted ? 'Gazetted (DSP+)' : 'Non-Gazetted'}</Pill> }
        ]} />
      </Card>

      {modal === 'user' && (
        <FormModal title="Create User Account" sub="Assign a CaseVault login to an officer." submit="Create" onClose={close}
          fields={[
            { name: 'officer_id', label: 'Officer', type: 'select', required: true, options: opts(L.officers, 'officer_id', o => `${o.full_name} (${o.rank_code} - ${o.station_name})`) },
            { name: 'role_id', label: 'Role', type: 'select', required: true, options: opts(L.roles, 'role_id', 'role_name') },
            { name: 'username', label: 'Username', required: true },
            { name: 'password', label: 'Password (min 6 chars)', required: true }
          ]}
          onSubmit={v => api('/admin/users', { method: 'POST', body: v })} />
      )}
      {modal === 'station' && (
        <FormModal title="Add Police Station" sub="Create a new police station under a Lahore sub-division." submit="Create" onClose={close}
          fields={[
            { name: 'station_name', label: 'Station Name', required: true },
            { name: 'sub_division_id', label: 'Sub-Division (Circle)', type: 'select', required: true, options: opts(L.subDivisions, 'sub_division_id', 'sub_division_name') },
            { name: 'address', label: 'Address' },
            { name: 'phone', label: 'Phone' }
          ]}
          onSubmit={v => api('/admin/stations', { method: 'POST', body: v })} />
      )}
      {modal === 'designation' && (
        <FormModal title="Assign Officer Designation" sub="Previous designation is archived (is_current = 0); history is never deleted." submit="Assign" onClose={close}
          fields={[
            { name: 'officer_id', label: 'Officer', type: 'select', required: true, options: opts(L.officers, 'officer_id', o => `${o.full_name} (${o.rank_name})`) },
            { name: 'designation_id', label: 'Designation', type: 'select', required: true, options: opts(L.designations, 'designation_id', d => `${d.designation_name} (${d.scope_level})`) },
            { name: 'station_id', label: 'Station (if Station-level)', type: 'select', options: opts(L.stations, 'station_id', 'station_name') },
            { name: 'sub_division_id', label: 'Sub-Division (if SDPO)', type: 'select', options: opts(L.subDivisions, 'sub_division_id', 'sub_division_name') },
            { name: 'note', label: 'Posting Order Note', type: 'textarea' }
          ]}
          onSubmit={v => api('/officer-designations', { method: 'POST', body: v })} />
      )}
    </>
  );
}
