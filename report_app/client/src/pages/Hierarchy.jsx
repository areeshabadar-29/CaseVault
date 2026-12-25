import { useState } from 'react';
import { Card, Table, Pill, useData, Loading } from '../ui';
import LahoreMap from '../LahoreMap';

export default function Hierarchy() {
  const h = useData('/hierarchy');
  const [selectedDiv, setSelectedDiv] = useState(null);
  const [tab, setTab] = useState('divisions'); // 'divisions' | 'wings' | 'ranks'

  if (!h.data) return <Loading state={h} />;
  const { province, district, divisions, circles, stations, policePosts = [], ranks } = h.data;

  const activeDiv = selectedDiv ? divisions.find(d => d.division_id === selectedDiv) : null;
  const shownCircles = selectedDiv ? circles.filter(c => c.division_id === selectedDiv) : circles;
  const shownStations = selectedDiv ? stations.filter(s => s.division_id === selectedDiv) : stations;
  const shownStationIds = new Set(shownStations.map(s => s.station_id));
  const shownPosts = selectedDiv ? policePosts.filter(pp => shownStationIds.has(pp.station_id)) : policePosts;

  const totalOps = divisions.reduce((a, d) => a + (d.ops_officers || 0), 0);
  const totalInv = divisions.reduce((a, d) => a + (d.inv_officers || 0), 0);
  const totalInc = divisions.reduce((a, d) => a + (d.total_incidents || 0), 0);
  const totalFirs = divisions.reduce((a, d) => a + (d.firs_registered || 0), 0);
  const totalArea = divisions.reduce((a, d) => a + (d.area_sq_km || 0), 0);

  return (
    <div className="cv-page-enter">
      {/* Executive Command Pyramid Banner */}
      <Card style={{ background: 'linear-gradient(135deg, #0E2240 0%, #173763 100%)', color: '#FFFFFF', border: '1px solid #C8963E' }}>
        <div style={{ display: 'flex', justifyContent: 'space-between', flexWrap: 'wrap', gap: 12, alignItems: 'center' }}>
          <div>
            <div style={{ fontSize: 11, letterSpacing: 1.2, textTransform: 'uppercase', color: '#E8C479', fontWeight: 700 }}>
              Punjab Police · Police Order 2002 (Article 18 Dual-Wing Command)
            </div>
            <h2 className="serif" style={{ margin: '4px 0', color: '#FFFFFF' }}>
              {province?.province_name || 'Punjab'} Provincial &amp; {district?.district_name || 'Lahore'} Capital City Hierarchy
            </h2>
            <div style={{ fontSize: 13, opacity: 0.9 }}>
              <b>IGP Punjab (PPO):</b> {province?.igp_name || '-'} ({province?.cpo_address}) · <b>Regional / Capital Command:</b> {district?.regional_office_name || `CCPO Lahore: ${district?.cpo_name || '-'}`} ({totalArea.toFixed(0)} km&sup2;)
            </div>
            <div style={{ fontSize: 12, opacity: 0.82, marginTop: 4 }}>
              Representative Academic Dataset: modeling <b>{stations.length} of {district?.total_stations_in_district || 84}</b> official Lahore police stations across all 6 Divisions, {circles.length} verified Lahore Directory Circles, and {policePosts.length} Police Posts (Chaukis).
            </div>
          </div>
          <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap' }}>
            <span className="pill" style={{ background: '#C8963E', color: '#0E2240', fontWeight: 700 }}>6 Divisions</span>
            <span className="pill" style={{ background: 'rgba(255,255,255,0.16)', color: '#FFF' }}>{circles.length} Circles</span>
            <span className="pill" style={{ background: 'rgba(255,255,255,0.16)', color: '#FFF' }}>{stations.length} / {district?.total_stations_in_district || 84} Stations</span>
            <span className="pill" style={{ background: 'rgba(255,255,255,0.16)', color: '#FFF' }}>{policePosts.length} Chaukis</span>
          </div>
        </div>

        {/* Dual-Wing Split */}
        <div className="grid g2" style={{ marginTop: 14, marginBottom: 0 }}>
          <div style={{ background: 'rgba(255,255,255,0.09)', borderLeft: '4px solid #C8963E', borderRadius: 8, padding: '10px 14px' }}>
            <div style={{ fontSize: 11, textTransform: 'uppercase', color: '#E8C479', fontWeight: 700 }}>Operations Wing (Watch &amp; Ward · Prevention)</div>
            <div style={{ fontSize: 15, fontWeight: 700, margin: '3px 0' }}>DIG Operations: {district?.dig_ops_name || '-'}</div>
            <div style={{ fontSize: 12, opacity: 0.9 }}>
              Chain: Beat / Front Desk / Duty Officer / Moharrir / Lock-Up &rarr; <b>SHO (Operations)</b> &rarr; <b>SDPO (DSP Ops)</b> &rarr; <b>SP Operations</b> &rarr; <b>DIG Operations</b>
            </div>
            <div style={{ fontSize: 12, marginTop: 5, color: '#E8C479' }}>
              {totalOps} Operations Officers · {totalInc} Incidents · {totalFirs} s.154 FIRs
            </div>
          </div>
          <div style={{ background: 'rgba(255,255,255,0.09)', borderLeft: '4px solid #60A5FA', borderRadius: 8, padding: '10px 14px' }}>
            <div style={{ fontSize: 11, textTransform: 'uppercase', color: '#93C5FD', fontWeight: 700 }}>Investigation Wing (Detection · Evidence · Challan)</div>
            <div style={{ fontSize: 15, fontWeight: 700, margin: '3px 0' }}>DIG Investigation: {district?.dig_inv_name || '-'}</div>
            <div style={{ fontSize: 12, opacity: 0.9 }}>
              Chain: Assigned <b>IO</b> &rarr; <b>In-Charge Investigation</b> &rarr; <b>DSP Investigation</b> &rarr; <b>SP Investigation</b> &rarr; <b>DIG Investigation</b> &rarr; <b>Public Prosecutor (PCPSA 2006)</b> &rarr; Court
            </div>
            <div style={{ fontSize: 12, marginTop: 5, color: '#93C5FD' }}>
              {totalInv} Investigation Officers · Independent Case Diaries, s.161, Forensics &amp; s.173 Challans
            </div>
          </div>
        </div>
      </Card>

      {/* Section Switch Tabs */}
      <div className="tabs">
        <button className={'tab' + (tab === 'divisions' ? ' on' : '')} onClick={() => setTab('divisions')}>6 Lahore Divisions &amp; Drill-Down</button>
        <button className={'tab' + (tab === 'wings' ? ' on' : '')} onClick={() => setTab('wings')}>Operations vs. Investigation Scorecard</button>
        <button className={'tab' + (tab === 'ranks' ? ' on' : '')} onClick={() => setTab('ranks')}>Complete Rank Ladder (IG &rarr; Constable)</button>
      </div>

      {tab === 'divisions' && (
        <>
          <Card
            title={activeDiv ? `Selected: ${activeDiv.division_name} (${activeDiv.area_sq_km} km²)` : 'Lahore District — 6 Police Divisions (Click a Division to Drill Down)'}
            action={activeDiv && <button className="btn sm ghost" onClick={() => setSelectedDiv(null)}>Show All 6 Divisions</button>}>
            <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(260px, 1fr))', gap: 12 }}>
              {divisions.map(d => {
                const on = selectedDiv === d.division_id;
                return (
                  <div
                    key={d.division_id}
                    onClick={() => setSelectedDiv(on ? null : d.division_id)}
                    className={'cv-div-card' + (on ? ' active' : '')}
                    style={{
                      cursor: 'pointer', padding: '12px 14px', borderRadius: 10,
                      border: on ? '2px solid #C8963E' : '1px solid #D5DFEE',
                      background: on ? '#FFFBF2' : '#FFFFFF',
                      transition: 'transform 0.16s ease, box-shadow 0.16s ease'
                    }}>
                    <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: 4 }}>
                      <b style={{ color: '#112B4F', fontSize: 15 }}>{d.division_name}</b>
                      <Pill kind={d.crimes_per_sq_km >= 0.4 ? 'red' : d.crimes_per_sq_km >= 0.2 ? 'amber' : 'green'}>
                        {d.area_sq_km} km&sup2;
                      </Pill>
                    </div>
                    <div className="small muted" style={{ marginBottom: 6 }}>{d.division_hq_address}</div>
                    <div className="small"><b>SP Ops:</b> {d.sp_ops_name || '-'} · <b>SP Inv:</b> {d.sp_inv_name || '-'}</div>
                    <div className="small" style={{ marginTop: 6, display: 'flex', gap: 10, flexWrap: 'wrap' }}>
                      <span><b>{d.total_incidents}</b> incidents</span>
                      <span><b>{d.open_cases}</b> open</span>
                      <span><b>{d.crimes_per_sq_km}</b>/km&sup2;</span>
                      <span>Clearance <b>{d.clearance_rate}%</b></span>
                    </div>
                  </div>
                );
              })}
            </div>
          </Card>

          <Card title={`SDPO Circle Offices (${shownCircles.length}) — Official Lahore Police Directory Circles`}>
            <Table rows={shownCircles} empty="No circles found." cols={[
              { h: 'Division', k: 'division_name' },
              { h: 'Sub-Division / Circle', f: r => <b>{r.sub_division_name}</b> },
              { h: 'SDPO Circle Office Address (DSP/ASP Workplace)', k: 'sdpo_office_address', cls: 'small' },
              { h: 'SDPO (Operations)', f: r => <span>{r.sdpo_ops_name || '-'} <span className="muted small">({r.sdpo_ops_rank || 'DSP'})</span></span> },
              { h: 'DSP Investigation', f: r => <span>{r.dsp_inv_name || '-'} <span className="muted small">({r.dsp_inv_rank || 'DSP'})</span></span> },
              { h: 'Area (km²)', k: 'area_sq_km' },
              { h: 'Stations', k: 'station_count' }
            ]} />
          </Card>

          <Card title={`Representative Lahore Police Stations (${shownStations.length} of ${district?.total_stations_in_district || 84}) — Dual-Wing Station Command & Live Map`}>
            <LahoreMap points={[]} stations={shownStations} height={340} />
            <Table rows={shownStations} empty="No stations found." cols={[
              { h: 'Police Station', f: r => <b>{r.station_name}</b> },
              { h: 'Division', k: 'division_name' },
              { h: 'Circle (SDPO)', k: 'sub_division_name' },
              { h: 'SHO (Operations)', k: 'sho_ops_name' },
              { h: 'In-Charge Investigation', k: 'ic_inv_name' },
              { h: 'Ops / Inv Staff', f: r => <span><Pill kind="amber">{r.ops_officers} Ops</Pill> <Pill kind="blue">{r.inv_officers} Inv</Pill></span> },
              { h: 'Posts', k: 'police_post_count' },
              { h: 'Area (km²)', k: 'area_sq_km' },
              { h: 'Incidents', k: 'incident_count' },
              { h: 'Open / Closed', f: r => `${r.open_cases} / ${r.closed_cases}` }
            ]} />
          </Card>

          <Card title={`Police Posts / Chaukis (${shownPosts.length}) — Sub-Station Operational Outposts`}>
            <Table rows={shownPosts} empty="No police posts seeded for this division." cols={[
              { h: 'Police Post (Chauki)', f: r => <b>{r.post_name}</b> },
              { h: 'Parent Police Station', k: 'station_name' },
              { h: 'In-Charge Officer', f: r => r.incharge_name || '-' },
              { h: 'Address', k: 'address', cls: 'small' }
            ]} />
          </Card>
        </>
      )}

      {tab === 'wings' && (
        <Card title="Operations Wing vs. Investigation Wing — Division Performance Scorecard">
          <p className="note" style={{ marginTop: 0 }}>
            Under Police Order 2002 (Article 18), Operations handles crime prevention, patrolling, Roznamcha (s.155) and FIR registration (s.154), while the independent Investigation Wing handles case diaries, evidence, arrests and CrPC s.173 Challans.
          </p>
          <Table rows={divisions} empty="No division metrics." cols={[
            { h: 'Division', f: r => <b>{r.division_name}</b> },
            { h: 'Area (km²)', k: 'area_sq_km' },
            { h: 'Ops Staff', f: r => <Pill kind="amber">{r.ops_officers}</Pill> },
            { h: 'Inv Staff', f: r => <Pill kind="blue">{r.inv_officers}</Pill> },
            { h: 'Incidents (Ops)', k: 'total_incidents' },
            { h: 's.155 Daily Reg', k: 'daily_register_entries' },
            { h: 's.154 FIRs', k: 'firs_registered' },
            { h: 'Open Cases (Inv)', k: 'open_cases' },
            { h: 'Challans Filed', k: 'challans_filed' },
            { h: 'Clearance %', f: r => <Pill kind={r.clearance_rate >= 10 ? 'green' : 'amber'}>{r.clearance_rate}%</Pill> },
            { h: 'Crimes / km²', f: r => <b>{r.crimes_per_sq_km}</b> }
          ]} />
        </Card>
      )}

      {tab === 'ranks' && (
        <Card title="Punjab Police Complete Rank Ladder (IGP BPS-22 → Constable BPS-7, Distinct ASP & DSP)">
          <p className="note" style={{ marginTop: 0 }}>
            Rank (pay grade) is distinct from Position/Designation (posted job). Punjab Police BPS scales: Constable BPS-7, Head Constable BPS-9, ASI BPS-11, SI BPS-14, Inspector BPS-16, ASP (CSS/PSP) &amp; DSP (Provincial) BPS-17 through IGP BPS-22.
          </p>
          <Table rows={ranks} empty="No ranks found." cols={[
            { h: 'Level', f: r => <b>{r.rank_level}</b> },
            { h: 'Rank', f: r => <b>{r.rank_name}</b> },
            { h: 'Code', f: r => <code>{r.short_code}</code> },
            { h: 'BPS', f: r => `BPS-${r.bps_scale}` },
            { h: 'Cadre', f: r => <span className="small">{r.cadre || '-'}</span> },
            { h: 'Category', f: r => <Pill kind={r.is_gazetted ? 'amber' : 'grey'}>{r.is_gazetted ? 'Gazetted' : 'Non-Gazetted'}</Pill> },
            { h: 'Role / Equivalent Title', k: 'equivalent_title' },
            { h: 'Where They Sit (Physical Office)', k: 'typical_office', cls: 'small' }
          ]} />
        </Card>
      )}
    </div>
  );
}
