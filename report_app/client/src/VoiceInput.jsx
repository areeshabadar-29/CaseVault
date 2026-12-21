import { useEffect, useRef, useState } from 'react';
import { useT } from './i18n';

const SR = typeof window !== 'undefined' ? (window.SpeechRecognition || window.webkitSpeechRecognition) : null;

// Voice dictation (browser Speech API, Urdu ur-PK or English en-PK). Hidden when the browser has no support.
export default function VoiceInput({ onText }) {
  const tr = useT();
  const [lang, setLang] = useState(document.documentElement.lang === 'ur' ? 'ur-PK' : 'en-PK');
  const [on, setOn] = useState(false);
  const [msg, setMsg] = useState('');
  const rec = useRef(null);

  useEffect(() => () => { try { rec.current && rec.current.stop(); } catch { /* ignore */ } }, []);

  if (!SR) return null;

  function start() {
    setMsg('');
    const r = new SR();
    r.lang = lang;
    r.continuous = true;
    r.interimResults = false;
    r.onresult = e => {
      let t = '';
      for (let i = e.resultIndex; i < e.results.length; i++) {
        if (e.results[i].isFinal) t += e.results[i][0].transcript + ' ';
      }
      if (t.trim()) onText(t.trim());
    };
    r.onerror = e => {
      setMsg(e.error === 'not-allowed' ? 'Microphone permission was denied.'
        : e.error === 'no-speech' ? 'No speech heard. Try again.'
        : e.error === 'network' ? 'Voice dictation needs an internet connection.'
        : 'Voice error: ' + e.error);
      setOn(false);
    };
    r.onend = () => setOn(false);
    rec.current = r;
    try { r.start(); setOn(true); } catch { setOn(false); }
  }

  function stop() {
    try { rec.current && rec.current.stop(); } catch { /* ignore */ }
    setOn(false);
  }

  return (
    <div className="cv-voice">
      <select aria-label="Dictation language" value={lang} onChange={e => setLang(e.target.value)} disabled={on}>
        <option value="ur-PK">اردو (ur-PK)</option>
        <option value="en-PK">English (en-PK)</option>
      </select>
      <button type="button" className={'btn sm ' + (on ? 'rec' : 'gold')} onClick={on ? stop : start}>
        {on ? tr('Stop') : tr('Start dictation')}
      </button>
      {on && <span className="small muted">{tr('Listening...')}</span>}
      {msg && <span className="small" style={{ color: '#B42318' }}>{msg}</span>}
    </div>
  );
}