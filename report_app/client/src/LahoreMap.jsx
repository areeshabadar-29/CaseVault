import { useEffect, useRef, useState } from 'react';
import L from 'leaflet';
import 'leaflet/dist/leaflet.css';

const LAHORE_CENTER = [31.5204, 74.3587];

function esc(s) {
  return String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
}

function intensityColor(v) {
  if (v >= 0.75) return '#D92D20';
  if (v >= 0.45) return '#D97706';
  return '#15803D';
}

function stationIcon() {
  return L.divIcon({
    className: 'cv-station-pin',
    html: `<div style="width:28px;height:28px;border-radius:50%;background:#112B4F;border:2.5px solid #C8963E;color:#FFF;display:flex;align-items:center;justify-content:center;font-weight:700;font-size:11px;box-shadow:0 2px 6px rgba(0,0,0,0.35);">PS</div>`,
    iconSize: [28, 28],
    iconAnchor: [14, 14],
    popupAnchor: [0, -14]
  });
}

export default function LahoreMap({ points = [], stations = [], height = 430, isBeat = false }) {
  const hostRef = useRef(null);
  const mapRef = useRef(null);
  const layersRef = useRef({ hotspots: null, stations: null, street: null, satellite: null });
  const [showHotspots, setShowHotspots] = useState(true);
  const [showStations, setShowStations] = useState(true);
  const [mapStyle, setMapStyle] = useState('street');

  // Initialize Leaflet map once with free, keyless OpenStreetMap + Esri Satellite tiles
  useEffect(() => {
    if (!hostRef.current || mapRef.current) return;
    const map = L.map(hostRef.current, { center: LAHORE_CENTER, zoom: 11, scrollWheelZoom: true });
    const street = L.tileLayer('https://tile.openstreetmap.org/{z}/{x}/{y}.png', {
      attribution: '&copy; OpenStreetMap contributors',
      maxZoom: 19
    });
    const satellite = L.tileLayer('https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}', {
      attribution: 'Tiles &copy; Esri &mdash; World Imagery',
      maxZoom: 18
    });
    street.addTo(map);
    layersRef.current.street = street;
    layersRef.current.satellite = satellite;
    layersRef.current.hotspots = L.layerGroup().addTo(map);
    layersRef.current.stations = L.layerGroup().addTo(map);
    mapRef.current = map;
    return () => {
      map.remove();
      mapRef.current = null;
    };
  }, []);

  // Switch between Street (OpenStreetMap) and Satellite (Esri World Imagery)
  useEffect(() => {
    const map = mapRef.current;
    const { street, satellite } = layersRef.current;
    if (!map || !street || !satellite) return;
    if (mapStyle === 'satellite') {
      if (map.hasLayer(street)) map.removeLayer(street);
      if (!map.hasLayer(satellite)) satellite.addTo(map);
    } else {
      if (map.hasLayer(satellite)) map.removeLayer(satellite);
      if (!map.hasLayer(street)) street.addTo(map);
    }
  }, [mapStyle]);

  // Re-render hotspot bubbles & station pins when data or toggles change
  useEffect(() => {
    const map = mapRef.current;
    const hsLayer = layersRef.current.hotspots;
    const stLayer = layersRef.current.stations;
    if (!map || !hsLayer || !stLayer) return;

    hsLayer.clearLayers();
    stLayer.clearLayers();
    const bounds = [];

    if (showHotspots) {
      for (const p of points) {
        if (p.latitude == null || p.longitude == null) continue;
        const lat = Number(p.latitude), lng = Number(p.longitude);
        const col = intensityColor(Number(p.intensity || 0));
        const r = Math.max(8, Math.min(26, 7 + Number(p.incident_count || 1) * 1.1));

        // Soft outer halo for hotspot heatmap feel
        L.circleMarker([lat, lng], {
          radius: r + 7, color: 'transparent', fillColor: col, fillOpacity: 0.16, interactive: false
        }).addTo(hsLayer);

        const m = L.circleMarker([lat, lng], {
          radius: r, color: '#FFFFFF', weight: 1.5, fillColor: col, fillOpacity: 0.82
        });
        m.bindPopup(`
          <div style="font-family:Segoe UI,sans-serif;font-size:12.5px;min-width:210px;line-height:1.45">
            <div style="font-weight:700;color:#112B4F;font-size:13.5px;margin-bottom:3px">${esc(p.area_name)}</div>
            <div style="color:#475467;font-size:11.5px;margin-bottom:6px">${esc(p.address)}</div>
            <div><b>Station:</b> ${esc(p.station_name)}</div>
            <div><b>Incidents:</b> <span style="color:${col};font-weight:700">${esc(p.incident_count)}</span> (${Math.round((p.intensity || 0) * 100)}% intensity)</div>
            <div><b>Top Offence:</b> ${esc(p.top_category || '-')}</div>
            <div><b>Peak Hour:</b> ${String(p.peak_hour ?? 0).padStart(2, '0')}:00</div>
            <div style="color:#667085;font-size:11px;margin-top:4px">${lat.toFixed(4)}, ${lng.toFixed(4)}</div>
          </div>
        `);
        m.addTo(hsLayer);
        bounds.push([lat, lng]);
      }
    }

    if (showStations) {
      for (const s of stations) {
        if (s.latitude == null || s.longitude == null) continue;
        const lat = Number(s.latitude), lng = Number(s.longitude);
        const m = L.marker([lat, lng], { icon: stationIcon() });
        const caseHtml = !isBeat && s.open_cases !== null
          ? `<div><b>FIRs / Cases:</b> ${esc(s.fir_count)} FIRs · ${esc(s.open_cases)} open · ${esc(s.closed_cases)} closed</div>`
          : '';
        m.bindPopup(`
          <div style="font-family:Segoe UI,sans-serif;font-size:12.5px;min-width:235px;line-height:1.45">
            <div style="font-weight:700;color:#112B4F;font-size:13.5px;border-bottom:2px solid #C8963E;padding-bottom:3px;margin-bottom:5px">
              ${esc(s.station_name)}
            </div>
            <div><b>Division:</b> ${esc(s.division_name || '-')}</div>
            <div><b>Circle (SDPO):</b> ${esc(s.sub_division_name || '-')}</div>
            <div style="color:#475467;font-size:11px;margin-bottom:4px"><i>SDPO Office:</i> ${esc(s.sdpo_office_address || '-')}</div>
            <div><b>SHO (Operations):</b> ${esc(s.sho_ops_name || '-')}</div>
            <div><b>I/C Investigation:</b> ${esc(s.ic_inv_name || '-')}</div>
            <div><b>Coverage Area:</b> ${esc(s.area_sq_km ?? '-')} km&sup2; &middot; <b>${esc(s.crimes_per_sq_km ?? 0)}</b>/km&sup2;</div>
            <div><b>Incidents:</b> ${esc(s.incident_count ?? 0)} (${esc(s.ops_officers ?? 0)} Ops / ${esc(s.inv_officers ?? 0)} Inv officers)</div>
            ${caseHtml}
          </div>
        `);
        m.addTo(stLayer);
        bounds.push([lat, lng]);
      }
    }

    if (bounds.length > 1) {
      map.fitBounds(bounds, { padding: [36, 36], maxZoom: 14 });
    } else if (bounds.length === 1) {
      map.setView(bounds[0], 13);
    } else {
      map.setView(LAHORE_CENTER, 11);
    }
  }, [points, stations, showHotspots, showStations, isBeat]);

  const resetView = () => {
    if (mapRef.current) mapRef.current.setView(LAHORE_CENTER, 11);
  };

  return (
    <div style={{ marginBottom: 14 }}>
      <div style={{ display: 'flex', flexWrap: 'wrap', alignItems: 'center', justifyContent: 'space-between', gap: 8, marginBottom: 8 }}>
        <div style={{ display: 'flex', flexWrap: 'wrap', gap: 6 }}>
          <button type="button" className={'btn sm ' + (showHotspots ? '' : 'ghost')} onClick={() => setShowHotspots(v => !v)}>
            {showHotspots ? '✓ ' : ''}Crime Hotspots ({points.length})
          </button>
          <button type="button" className={'btn sm ' + (showStations ? 'gold' : 'ghost')} onClick={() => setShowStations(v => !v)}>
            {showStations ? '✓ ' : ''}Police Stations ({stations.length})
          </button>
          <button
            type="button"
            className="btn sm ghost"
            onClick={() => setMapStyle(s => (s === 'street' ? 'satellite' : 'street'))}
          >
            {mapStyle === 'street' ? 'Satellite View' : 'Street Map'}
          </button>
          <button type="button" className="btn sm ghost" onClick={resetView}>Reset Lahore View</button>
        </div>
        <div className="small muted" style={{ display: 'flex', alignItems: 'center', gap: 10, flexWrap: 'wrap' }}>
          <span><i style={{ display: 'inline-block', width: 10, height: 10, borderRadius: '50%', background: '#D92D20', marginRight: 4 }} />High (&ge;75%)</span>
          <span><i style={{ display: 'inline-block', width: 10, height: 10, borderRadius: '50%', background: '#D97706', marginRight: 4 }} />Medium</span>
          <span><i style={{ display: 'inline-block', width: 10, height: 10, borderRadius: '50%', background: '#15803D', marginRight: 4 }} />Low</span>
          <span><i style={{ display: 'inline-block', width: 10, height: 10, borderRadius: '50%', background: '#112B4F', border: '1.5px solid #C8963E', marginRight: 4 }} />Police Station (Thana)</span>
        </div>
      </div>
      <div
        ref={hostRef}
        className="cv-map-host"
        style={{ width: '100%', height, borderRadius: 10, border: '1px solid #CFD9E6', overflow: 'hidden', zIndex: 1 }}
      />
    </div>
  );
}
