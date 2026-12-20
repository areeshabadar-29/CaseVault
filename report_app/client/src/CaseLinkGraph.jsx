import { useMemo, useState } from 'react';
import { Card, Pill, useData, Loading } from './ui';

const W = 860;
const H = 440;

function layoutNodes(nodes, edges, filters) {
  const visibleNodes = (nodes || []).filter(n => {
    if (n.kind === 'station' && !filters.stations) return false;
    if (n.kind === 'suspect' && !filters.suspects) return false;
    return true;
  });

  const visibleIds = new Set(visibleNodes.map(n => n.id));
  const visibleEdges = (edges || []).filter(e => {
    if (e.kind === 'case_link' && !filters.links) return false;
    if (e.kind === 'station' && !filters.stations) return false;
    if (e.kind === 'shared_suspect' && !filters.suspects) return false;
    return visibleIds.has(e.source) && visibleIds.has(e.target);
  });

  const focal = visibleNodes.find(n => n.kind === 'case' && n.is_focal);
  const otherCases = visibleNodes.filter(n => n.kind === 'case' && !n.is_focal);
  const suspects = visibleNodes.filter(n => n.kind === 'suspect');
  const stations = visibleNodes.filter(n => n.kind === 'station');

  const pos = {};
  const cx = W / 2;
  const cy = H / 2;

  if (focal) pos[focal.id] = { x: cx, y: cy };

  // Place linked/related cases in an arc/ring around the focal case
  const caseRadiusX = 225;
  const caseRadiusY = 140;
  otherCases.forEach((n, idx) => {
    const angle = (-Math.PI / 2) + ((idx + 0.5) * (2 * Math.PI) / Math.max(1, otherCases.length));
    pos[n.id] = {
      x: Math.round(cx + Math.cos(angle) * caseRadiusX),
      y: Math.round(cy + Math.sin(angle) * caseRadiusY)
    };
  });

  // Place shared suspects cleanly along the left column
  suspects.forEach((n, idx) => {
    const step = H / (suspects.length + 1);
    pos[n.id] = {
      x: 92,
      y: Math.round(step * (idx + 1))
    };
  });

  // Place involved police stations cleanly along the right column
  stations.forEach((n, idx) => {
    const step = H / (stations.length + 1);
    pos[n.id] = {
      x: W - 96,
      y: Math.round(step * (idx + 1))
    };
  });

  return { visibleNodes, visibleEdges, pos };
}

export default function CaseLinkGraph({ caseId }) {
  const s = useData(`/cases/${caseId}/graph`, [caseId]);
  const [selectedId, setSelectedId] = useState(null);
  const [filters, setFilters] = useState({ links: true, suspects: true, stations: true });

  const graph = useMemo(() => {
    if (!s.data) return { visibleNodes: [], visibleEdges: [], pos: {} };
    return layoutNodes(s.data.nodes, s.data.edges, filters);
  }, [s.data, filters]);

  if (!s.data) return <Card title="Gang & Case-Link Intelligence Graph"><Loading state={s} /></Card>;

  const d = s.data;
  const { visibleNodes, visibleEdges, pos } = graph;
  const selected = visibleNodes.find(n => n.id === selectedId) || visibleNodes.find(n => n.is_focal) || visibleNodes[0] || null;
  const connectedEdges = selected
    ? visibleEdges.filter(e => e.source === selected.id || e.target === selected.id)
    : [];

  const toggle = k => setFilters(f => ({ ...f, [k]: !f[k] }));

  return (
    <Card
      title="Gang & Cross-Station Case-Link Graph (Interactive SVG)"
      action={
        <div className="row-actions">
          <Pill kind="blue">{d.stats.case_count} Case(s)</Pill>
          <Pill kind="red">{d.stats.suspect_count} Suspect(s)</Pill>
          <Pill kind="amber">{d.stats.station_count} Station(s)</Pill>
          <button type="button" className={'btn sm ' + (filters.links ? '' : 'ghost')} onClick={() => toggle('links')}>
            Case Links
          </button>
          <button type="button" className={'btn sm ' + (filters.suspects ? '' : 'ghost')} onClick={() => toggle('suspects')}>
            Suspects
          </button>
          <button type="button" className={'btn sm ' + (filters.stations ? '' : 'ghost')} onClick={() => toggle('stations')}>
            Stations
          </button>
        </div>
      }
    >
      <p className="note" style={{ marginTop: 0 }}>
        Visualizes explicit <b>case_links</b> (Same Gang / Same Pattern / IO Coordination), <b>shared suspects</b>{' '}
        matched by <code>person_id</code> / CNIC across cases, and involved <b>Lahore Police Stations</b>. Separate FIRs
        are never merged. Click any node to inspect details.
      </p>

      <div className="cv-graph-wrap">
        <svg viewBox={`0 0 ${W} ${H}`} className="cv-graph-svg" role="img" aria-label={`Case ${caseId} link graph`}>
          <defs>
            <filter id="cvShadow" x="-15%" y="-15%" width="130%" height="130%">
              <feDropShadow dx="0" dy="2" stdDeviation="2.5" floodColor="#112B4F" floodOpacity="0.16" />
            </filter>
          </defs>

          {/* Subtle column guide labels */}
          {filters.suspects && (
            <text x="92" y="22" textAnchor="middle" className="cv-graph-col-lbl">SUSPECTS (CNIC)</text>
          )}
          <text x={W / 2} y="22" textAnchor="middle" className="cv-graph-col-lbl">CASES &amp; GANG LINKS</text>
          {filters.stations && (
            <text x={W - 96} y="22" textAnchor="middle" className="cv-graph-col-lbl">POLICE STATIONS</text>
          )}

          {/* Edges */}
          {visibleEdges.map(e => {
            const p1 = pos[e.source];
            const p2 = pos[e.target];
            if (!p1 || !p2) return null;
            const isSel = selected && (e.source === selected.id || e.target === selected.id);
            const mx = (p1.x + p2.x) / 2;
            const my = (p1.y + p2.y) / 2;
            const stroke = e.kind === 'case_link'
              ? '#C8963E'
              : e.kind === 'shared_suspect'
                ? '#B91C1C'
                : '#94A3B8';
            const dash = e.kind === 'station' ? '5 4' : e.kind === 'shared_suspect' ? '3 2' : undefined;
            return (
              <g key={e.id} opacity={selected ? (isSel ? 1 : 0.28) : 0.85}>
                <line
                  x1={p1.x} y1={p1.y} x2={p2.x} y2={p2.y}
                  stroke={stroke}
                  strokeWidth={isSel ? 2.8 : (e.kind === 'case_link' ? 2.4 : 1.6)}
                  strokeDasharray={dash}
                />
                {e.kind !== 'station' && (
                  <g transform={`translate(${mx},${my})`}>
                    <rect x="-44" y="-9" width="88" height="17" rx="8" fill="#FFFFFF" stroke={stroke} strokeWidth="1" />
                    <text y="3" textAnchor="middle" fontSize="9.5" fontWeight="700" fill={e.kind === 'shared_suspect' ? '#991B1B' : '#7A5200'}>
                      {e.label}
                    </text>
                  </g>
                )}
              </g>
            );
          })}

          {/* Nodes */}
          {visibleNodes.map(n => {
            const pt = pos[n.id];
            if (!pt) return null;
            const isSel = selected && selected.id === n.id;

            if (n.kind === 'case') {
              const fill = n.is_focal ? '#112B4F' : '#FFFFFF';
              const stroke = n.is_focal ? '#C8963E' : (isSel ? '#112B4F' : '#1F4E8C');
              const txtFill = n.is_focal ? '#FFFFFF' : '#112B4F';
              const subFill = n.is_focal ? '#F3D28B' : '#5E6B80';
              return (
                <g
                  key={n.id}
                  transform={`translate(${pt.x},${pt.y})`}
                  className="cv-graph-node"
                  filter="url(#cvShadow)"
                  onClick={() => setSelectedId(n.id)}
                >
                  <rect
                    x="-68" y="-27" width="136" height="54" rx="12"
                    fill={fill} stroke={stroke} strokeWidth={isSel || n.is_focal ? 3 : 1.8}
                  />
                  <text y="-4" textAnchor="middle" fontSize="12.5" fontWeight="700" fill={txtFill}>
                    {n.label}{n.is_focal ? ' ★' : ''}
                  </text>
                  <text y="13" textAnchor="middle" fontSize="10" fill={subFill}>
                    {(n.sublabel || '').slice(0, 22)}
                  </text>
                </g>
              );
            }

            if (n.kind === 'suspect') {
              const shared = (n.shared_across_cases || 0) > 1;
              return (
                <g
                  key={n.id}
                  transform={`translate(${pt.x},${pt.y})`}
                  className="cv-graph-node"
                  filter="url(#cvShadow)"
                  onClick={() => setSelectedId(n.id)}
                >
                  <rect
                    x="-74" y="-24" width="148" height="48" rx="24"
                    fill={shared ? '#FEE2E2' : '#FFF5F5'}
                    stroke={shared ? '#B91C1C' : '#DC2626'}
                    strokeWidth={isSel ? 3 : 1.8}
                  />
                  <text y="-4" textAnchor="middle" fontSize="11.5" fontWeight="700" fill="#7F1D1D">
                    {n.label.slice(0, 20)}
                  </text>
                  <text y="12" textAnchor="middle" fontSize="9.5" fill="#991B1B">
                    {n.cnic || 'Suspect'}{shared ? ` (${n.shared_across_cases} cases)` : ''}
                  </text>
                </g>
              );
            }

            // Police Station node
            return (
              <g
                key={n.id}
                transform={`translate(${pt.x},${pt.y})`}
                className="cv-graph-node"
                filter="url(#cvShadow)"
                onClick={() => setSelectedId(n.id)}
              >
                <rect
                  x="-76" y="-22" width="152" height="44" rx="8"
                  fill="#EDF3FB" stroke={isSel ? '#112B4F' : '#64748B'} strokeWidth={isSel ? 2.8 : 1.5}
                />
                <text y="-3" textAnchor="middle" fontSize="11" fontWeight="700" fill="#112B4F">
                  {n.label.slice(0, 22)}
                </text>
                <text y="12" textAnchor="middle" fontSize="9.5" fill="#475569">
                  {(n.sublabel || 'Lahore').slice(0, 22)}
                </text>
              </g>
            );
          })}
        </svg>
      </div>

      <div className="cv-graph-legend">
        <span><i style={{ background: '#112B4F', borderColor: '#C8963E' }} /> Focal Case</span>
        <span><i style={{ background: '#FFFFFF', borderColor: '#1F4E8C' }} /> Linked / Related Case</span>
        <span><i style={{ background: '#FEE2E2', borderColor: '#B91C1C' }} /> Suspect / Shared CNIC</span>
        <span><i style={{ background: '#EDF3FB', borderColor: '#64748B' }} /> Police Station</span>
      </div>

      {selected && (
        <div className="cv-graph-inspector">
          <div>
            <small className="muted" style={{ textTransform: 'uppercase', letterSpacing: '.08em', fontWeight: 700 }}>
              Selected {selected.kind === 'case' ? (selected.is_focal ? 'Focal Case' : 'Related Case') : selected.kind === 'suspect' ? 'Suspect Node' : 'Police Station'}
            </small>
            <div style={{ fontWeight: 700, fontSize: 15, color: '#112B4F', marginTop: 2 }}>
              {selected.label}
              {selected.kind === 'case' && selected.fir_label && ` · FIR ${selected.fir_label}`}
              {selected.kind === 'suspect' && selected.cnic && ` · CNIC ${selected.cnic}`}
            </div>
            <div className="small muted" style={{ marginTop: 2 }}>
              {selected.kind === 'case' && `${selected.category_name} · ${selected.station_name} · Status: ${selected.status_name} · Priority: ${selected.priority}`}
              {selected.kind === 'suspect' && `Appears as Suspect across ${selected.shared_across_cases} case(s) in this network.`}
              {selected.kind === 'station' && `${selected.station_name} (${selected.division_name || 'Lahore District'}) · ${connectedEdges.length} connected case(s).`}
            </div>
          </div>
          {selected.kind === 'case' && !selected.is_focal && (
            <a className="btn sm gold" href={`#/case/${selected.case_id}`}>Open Case {selected.case_id}</a>
          )}
        </div>
      )}
    </Card>
  );
}
