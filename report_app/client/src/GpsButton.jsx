import { useState } from 'react';
import { useT } from './i18n';

// One tap fills latitude and longitude. If permission is denied or GPS is missing, the officer types them by hand.
export default function GpsButton({ onFix }) {
  const tr = useT();
  const [st, setSt] = useState({ busy: false, msg: '' });

  function go() {
    if (!navigator.geolocation) {
      setSt({ busy: false, msg: 'GPS is not available on this device. Type the coordinates by hand.' });
      return;
    }
    setSt({ busy: true, msg: '' });
    navigator.geolocation.getCurrentPosition(
      pos => {
        const acc = Math.round(pos.coords.accuracy);
        onFix({ lat: pos.coords.latitude.toFixed(6), lng: pos.coords.longitude.toFixed(6) });
        setSt({ busy: false, msg: 'Location captured (accuracy about ' + acc + ' m).' });
      },
      err => setSt({
        busy: false,
        msg: err.code === 1 ? 'Location permission was denied. Type latitude and longitude by hand.'
                            : 'Could not get your location. Type latitude and longitude by hand.'
      }),
      { enableHighAccuracy: true, timeout: 10000, maximumAge: 30000 }
    );
  }

  return (
    <div className="cv-gps">
      <button type="button" className="btn gold" onClick={go} disabled={st.busy}>
        {st.busy ? tr('Getting location...') : tr('Use My Current GPS Location')}
      </button>
      {st.msg && <div className="small muted">{st.msg}</div>}
    </div>
  );
}