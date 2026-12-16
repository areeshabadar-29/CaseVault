import { useState } from 'react';
import { Card, Table, Pill, useData, Loading } from '../ui';
import LahoreMap from '../LahoreMap';

const Bars = ({ items, label, value }) => {
  const max = Math.max(1, ...items.map(i => i[value] || 0));
  return items.length ? items.map(i => (
    <div className="bar-row" key={String(i[label])}>
      <span>{i[label]}</span>
      <span className="bar"><i style={{ width: ((i[value] || 0) / max * 100) + '%' }} /></span>
      <span>{i[value]}</span>
    </div>
  )) : <div className="empty">No data for current filter.</div>;
};

export default function Analytics({ user }) {
  const lk = useData('/lookups');
  const [station, setStation] = useState('');
  const [category, setCategory] = useState('');
  const qs = new URLSearchParams({ ...(station ? { station } : {}), ...(category ? { category } : {}) }).toString();
  const a = useData('/analytics' + (qs ? '?' + qs : ''));
  const h = useData('/hotspots' + (qs ? '?' + qs : ''));

  if (!lk.data || !a.data || !h.data) return <Loading state={a.error ? a : (h.error ? h : lk)} />;

  const k = a.data.kpis;
  const scope = a.data.scope;
  const isBeat = scope.level === 'Beat Area';
  const canPickStation = scope.level === 'Sub-Division' || scope.level === 'District';
  const scopeLabel =
    isBeat ? (scope.area || scope.station) :
    scope.level === 'Station' ? scope.station :
    scope.level === 'Sub-Division' ? scope.sub_division : scope.district;
  const stationOptions = scope.level === 'Sub-Division' && user?.sub_division_id
    ? lk.data.stations.filter(s => s.sub_division_id === user.sub_division_id)
    : lk.data.stations;
  const topCat = a.data.byCategory?.[0];
  const peakHr = [...(a.data.byHour || [])].sort((x, y) => (y.incident_count || 0) - (x.incident_count || 0))[0];

  return (
    <>
      <Card title={`Crime Analytics (${scope.level} Scope: ${scopeLabel})`}
        action={
          <div className="row-actions">
            {canPickStation && (
              <select style={{ width: 210 }} value={station} onChange={e => setStation(e.target.value)}>
                <option value="">All stations in scope</option>
                {stationOptions.map(s => <option key={s.station_id} value={s.station_id}>{s.station_name}</option>)}
              </select>
            )}
            <select style={{ width: 190 }} value={category} onChange={e => setCategory(e.target.value)}>
              <option value="">All categories</option>
              {lk.data.categories.map(c => <option key={c.category_id} value={c.category_id}>{c.category_name}</option>)}
            </select>
          </div>
        }>
        {isBeat ? (
          <div className="grid g5">
            <div className="card kpi" style={{ marginBottom: 0 }}><small>Beat Incidents</small><b>{k.total_incidents}</b></div>
            <div className="card kpi" style={{ marginBottom: 0 }}><small>Top Offence</small><b style={{ fontSize: 18 }}>{topCat ? topCat.category_name : '-'}</b></div>
            <div className="card kpi" style={{ marginBottom: 0 }}><small>Peak Patrol Hour</small><b>{peakHr ? String(peakHr.hour).padStart(2, '0') + ':00' : '-'}</b></div>
            <div className="card kpi" style={{ marginBottom: 0 }}><small>Hotspot Points</small><b>{h.data.points.length}</b></div>
            <div className="card kpi" style={{ marginBottom: 0 }}><small>Daily Reg (s.155)</small><b>{k.daily_register_entries}</b></div>
          </div>
        ) : (
          <div className="grid g5">
            <div className="card kpi" style={{ marginBottom: 0 }}><small>Total Incidents</small><b>{k.total_incidents}</b></div>
            <div className="card kpi" style={{ marginBottom: 0 }}><small>FIRs Registered</small><b>{k.firs_registered}</b></div>
            <div className="card kpi" style={{ marginBottom: 0 }}><small>Open Cases</small><b>{k.open_cases}</b></div>
            <div className="card kpi" style={{ marginBottom: 0 }}><small>Clearance Rate</small><b>{k.clearance_rate}%</b></div>
            <div className="card kpi" style={{ marginBottom: 0 }}><small>Daily Reg (s.155)</small><b>{k.daily_register_entries}</b></div>
          </div>
        )}
      </Card>

      <div className="grid g2">
        <Card title="Monthly Incidents (2026)">
          <Bars items={a.data.byMonth} label="month" value="incidents" />
        </Card>
        <Card title="Crime Categories">
          <Bars items={a.data.byCategory} label="category_name" value="incident_count" />
        </Card>
      </div>

      <div className="grid g2">
        <Card title="Time-of-Day Pattern (Evening-Weighted Hours)">
          <Bars items={a.data.byHour.map(x => ({ label: String(x.hour).padStart(2, '0') + ':00', incident_count: x.incident_count }))}
            label="label" value="incident_count" />
        </Card>
        {isBeat ? (
          <Card title="Patrol Density by Beat Area">
            <Table rows={h.data.byArea || []} empty="No beat area data." cols={[
              { h: 'Beat Area', f: r => <b>{r.area_name}</b> },
              { h: 'Station', k: 'station_name' },
              { h: 'Incidents', f: r => <b>{r.incident_count}</b> },
              { h: 'Center Lat / Lng', f: r => <span className="small muted">{Number(r.latitude).toFixed(4)}, {Number(r.longitude).toFixed(4)}</span> }
            ]} />
          </Card>
        ) : (
          <Card title="Incidents & Cases by Police Station">
            <Table rows={a.data.byStation} empty="No station data." cols={[
              { h: 'Station', f: r => <b>{r.station_name}</b> },
              { h: 'Sub-Division', k: 'sub_division_name' },
              { h: 'Incidents', k: 'incidents' },
              { h: 'Open Cases', k: 'open_cases' },
              { h: 'Closed', k: 'closed_cases' }
            ]} />
          </Card>
        )}
      </div>

      <Card title="Interactive Lahore Crime Map & Hotspots (Real GPS Coordinates)">
        <p className="muted small" style={{ marginTop: 0 }}>
          Interactive Leaflet geospatial map computed from geocoded Lahore incident locations and Police Station coordinates within {scope.level} scope. Click any hotspot bubble or Police Station (PS) pin for details.
        </p>
        <LahoreMap points={h.data.points || []} stations={h.data.stations || []} height={440} isBeat={isBeat} />
        <Table rows={h.data.points} empty="No hotspots found." cols={[
          { h: 'Area', f: r => <b>{r.area_name}</b> },
          { h: 'Location', k: 'address', cls: 'small' },
          { h: 'Station', k: 'station_name' },
          { h: 'Lat / Lng', f: r => <span className="small muted">{r.latitude.toFixed(4)}, {r.longitude.toFixed(4)}</span> },
          { h: 'Incidents', f: r => <b>{r.incident_count}</b> },
          { h: 'Top Offence', k: 'top_category' },
          { h: 'Peak Hour', f: r => String(r.peak_hour).padStart(2, '0') + ':00' },
          { h: 'Intensity', f: r => <Pill kind={r.intensity >= 0.75 ? 'red' : r.intensity >= 0.45 ? 'amber' : 'green'}>{Math.round(r.intensity * 100)}%</Pill> }
        ]} />
      </Card>
    </>
  );
}
