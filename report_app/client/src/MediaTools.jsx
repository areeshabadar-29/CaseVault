import { useEffect, useRef, useState } from 'react';
import { api, getToken } from './api';
import { Pill, fmtDT } from './ui';

function fmtBytes(n) {
  if (!n && n !== 0) return '';
  if (n < 1024) return n + ' B';
  if (n < 1024 * 1024) return (n / 1024).toFixed(1) + ' KB';
  return (n / (1024 * 1024)).toFixed(2) + ' MB';
}

function fmtSec(s) {
  if (s === null || s === undefined) return '';
  const m = Math.floor(s / 60), r = s % 60;
  return `${m}:${String(r).padStart(2, '0')}`;
}

function blobToBase64(blob) {
  return new Promise((resolve, reject) => {
    const reader = new FileReader();
    reader.onloadend = () => resolve(String(reader.result || ''));
    reader.onerror = () => reject(new Error('Failed to read file data.'));
    reader.readAsDataURL(blob);
  });
}

export function MediaAttachModal({ caseId, targetKind, targetId, targetLabel, defaultMode = 'upload', onClose }) {
  const [mode, setMode] = useState(defaultMode); // 'upload' | 'record'
  const [caption, setCaption] = useState('');
  const [file, setFile] = useState(null);
  const [recording, setRecording] = useState(false);
  const [seconds, setSeconds] = useState(0);
  const [audioBlob, setAudioBlob] = useState(null);
  const [audioUrl, setAudioUrl] = useState('');
  const [err, setErr] = useState('');
  const [busy, setBusy] = useState(false);

  const recRef = useRef(null);
  const streamRef = useRef(null);
  const timerRef = useRef(null);
  const chunksRef = useRef([]);

  useEffect(() => () => {
    clearInterval(timerRef.current);
    if (streamRef.current) streamRef.current.getTracks().forEach(t => t.stop());
    if (audioUrl) URL.revokeObjectURL(audioUrl);
  }, [audioUrl]);

  async function startRecording() {
    setErr('');
    if (!navigator.mediaDevices || !navigator.mediaDevices.getUserMedia || typeof MediaRecorder === 'undefined') {
      setErr('Live microphone recording is not supported in this browser. Switch to "Upload File" to attach an audio file instead.');
      return;
    }
    try {
      const stream = await navigator.mediaDevices.getUserMedia({ audio: true });
      streamRef.current = stream;
      const mime = MediaRecorder.isTypeSupported('audio/webm') ? 'audio/webm'
        : (MediaRecorder.isTypeSupported('audio/ogg') ? 'audio/ogg' : '');
      const rec = mime ? new MediaRecorder(stream, { mimeType: mime }) : new MediaRecorder(stream);
      chunksRef.current = [];
      rec.ondataavailable = e => { if (e.data && e.data.size > 0) chunksRef.current.push(e.data); };
      rec.onstop = () => {
        const type = rec.mimeType || mime || 'audio/webm';
        const blob = new Blob(chunksRef.current, { type });
        setAudioBlob(blob);
        if (audioUrl) URL.revokeObjectURL(audioUrl);
        setAudioUrl(URL.createObjectURL(blob));
        stream.getTracks().forEach(t => t.stop());
        streamRef.current = null;
      };
      recRef.current = rec;
      setAudioBlob(null);
      setSeconds(0);
      rec.start();
      setRecording(true);
      timerRef.current = setInterval(() => setSeconds(s => s + 1), 1000);
    } catch (e) {
      setErr('Microphone access denied or unavailable: ' + e.message + '. You can still upload an existing audio file.');
    }
  }

  function stopRecording() {
    clearInterval(timerRef.current);
    setRecording(false);
    if (recRef.current && recRef.current.state !== 'inactive') recRef.current.stop();
  }

  async function submit(e) {
    e.preventDefault();
    setErr('');
    setBusy(true);
    try {
      let data_base64 = '', filename = '', mime_type = '', duration_seconds = null;
      if (mode === 'record') {
        if (!audioBlob) throw new Error('Record an audio clip first before saving.');
        mime_type = (audioBlob.type || 'audio/webm').split(';')[0];
        const ext = mime_type.includes('ogg') ? '.ogg' : (mime_type.includes('mp4') ? '.m4a' : '.webm');
        filename = `${targetKind === 'statement' ? 's161_statement' : 'evidence'}_${targetId}_audio${ext}`;
        data_base64 = await blobToBase64(audioBlob);
        duration_seconds = seconds;
      } else {
        if (!file) throw new Error('Select a file to upload.');
        if (file.size > 15 * 1024 * 1024) throw new Error('File exceeds the 15 MB limit.');
        mime_type = (file.type || '').split(';')[0];
        filename = file.name;
        data_base64 = await blobToBase64(file);
      }

      const payload = {
        ...(targetKind === 'evidence' ? { evidence_id: targetId } : { statement_id: targetId }),
        filename,
        mime_type,
        data_base64,
        duration_seconds,
        caption: caption.trim() || undefined
      };
      await api(`/cases/${caseId}/attachments`, { method: 'POST', body: payload });
      onClose(true);
    } catch (ex) {
      setErr(ex.message);
      setBusy(false);
    }
  }

  return (
    <div className="scrim" onMouseDown={e => e.target === e.currentTarget && onClose(false)}>
      <div className="modal">
        <h3>{targetKind === 'statement' ? 'Attach Audio / File to s.161 Statement' : 'Upload Evidence File or Voice Note'}</h3>
        <p className="muted small" style={{ marginTop: 0 }}>
          {targetLabel}. Stored immutably with an automatic SHA-256 forensic integrity hash.
        </p>

        <div style={{ display: 'flex', gap: 6, marginBottom: 12 }}>
          <button type="button" className={'btn sm ' + (mode === 'upload' ? '' : 'ghost')} onClick={() => setMode('upload')}>
            Upload File (Photo / PDF / Audio / Video)
          </button>
          <button type="button" className={'btn sm ' + (mode === 'record' ? 'gold' : 'ghost')} onClick={() => setMode('record')}>
            Record Live Audio
          </button>
        </div>

        <form onSubmit={submit}>
          {mode === 'upload' ? (
            <div className="field">
              <label>Select File (JPG, PNG, WEBP, PDF, MP3/WAV/WEBM/OGG/M4A, MP4 — max 15 MB)</label>
              <input
                type="file"
                accept="image/jpeg,image/png,image/webp,application/pdf,audio/*,video/mp4,video/webm"
                onChange={e => setFile(e.target.files?.[0] || null)}
              />
              {file && <div className="small muted" style={{ marginTop: 4 }}>{file.name} ({fmtBytes(file.size)})</div>}
            </div>
          ) : (
            <div className="field" style={{ padding: 12, background: '#F4F7FB', borderRadius: 6, border: '1px solid #D8E2F0' }}>
              <label style={{ marginBottom: 8 }}>Live Microphone Recorder</label>
              <div style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
                {!recording ? (
                  <button type="button" className="btn sm gold" onClick={startRecording}>Start Recording</button>
                ) : (
                  <button type="button" className="btn sm" style={{ background: '#B42318' }} onClick={stopRecording}>Stop Recording</button>
                )}
                <span className="small" style={{ fontWeight: 600, color: recording ? '#B42318' : '#112B4F' }}>
                  {recording ? `Recording... ${fmtSec(seconds)}` : (audioBlob ? `Recorded (${fmtSec(seconds)}, ${fmtBytes(audioBlob.size)})` : 'Ready')}
                </span>
              </div>
              {audioUrl && (
                <div style={{ marginTop: 10 }}>
                  <audio controls src={audioUrl} style={{ width: '100%' }} />
                </div>
              )}
            </div>
          )}

          <div className="field">
            <label>Caption / Description (optional)</label>
            <input value={caption} onChange={e => setCaption(e.target.value)} placeholder="e.g. Witness voice statement recorded at Gulberg PS" />
          </div>

          {err && <div className="err">{err}</div>}
          <div className="actions">
            <button type="button" className="btn ghost" onClick={() => onClose(false)}>Cancel</button>
            <button className="btn" disabled={busy || recording}>
              {busy ? 'Uploading & Hashing...' : 'Save Immutable Attachment'}
            </button>
          </div>
        </form>
      </div>
    </div>
  );
}

export function AttachmentViewer({ item }) {
  const [url, setUrl] = useState('');
  const [loading, setLoading] = useState(false);
  const [err, setErr] = useState('');
  const [integ, setInteg] = useState(null);
  const [hist, setHist] = useState([]);
  const [vBusy, setVBusy] = useState(false);

  useEffect(() => () => { if (url) URL.revokeObjectURL(url); }, [url]);

  async function verifyNow() {
    setVBusy(true); setErr('');
    try {
      setInteg(await api(`/attachments/${item.attachment_id}/verify`, { method: 'POST', body: {} }));
      setHist(await api(`/attachments/${item.attachment_id}/integrity`) || []);
    } catch (e) { setErr(e.message); }
    finally { setVBusy(false); }
  }

  async function loadMedia() {
    if (url) {
      if (item.media_type === 'Document') window.open(url, '_blank', 'noopener');
      return;
    }
    setLoading(true);
    setErr('');
    try {
      const r = await fetch(`/api/attachments/${item.attachment_id}/file`, {
        headers: { Authorization: 'Bearer ' + getToken() }
      });
      if (!r.ok) {
        let msg = 'HTTP ' + r.status;
        try { msg = (await r.json()).error || msg; } catch {}
        throw new Error(msg);
      }
      const blob = await r.blob();
      const objUrl = URL.createObjectURL(blob);
      setUrl(objUrl);
      if (item.media_type === 'Document') window.open(objUrl, '_blank', 'noopener');
    } catch (e) {
      setErr(e.message);
    } finally {
      setLoading(false);
    }
  }

  const kindColor = item.media_type === 'Audio' ? 'amber' : (item.media_type === 'Photo' ? 'green' : 'blue');
  const badge = integ && (integ.status === 'Verified'
    ? { bg: '#E7F6EC', bd: '#17663A', fg: '#17663A', text: 'Integrity Verified (Hash Match)' }
    : integ.status === 'Tampered'
      ? { bg: '#FDECEC', bd: '#B42318', fg: '#B42318', text: 'TAMPER ALERT: Hash Mismatch' }
      : { bg: '#FFF4E0', bd: '#8A5A00', fg: '#8A5A00', text: 'FILE MISSING on storage' });

  return (
    <div style={{ padding: '6px 8px', background: '#F8FAFD', border: '1px solid #DCE5F2', borderRadius: 6, marginTop: 6 }}>
      <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 8, flexWrap: 'wrap' }}>
        <div className="small">
          <Pill kind={kindColor}>{item.media_type}</Pill>{' '}
          <b>{item.original_filename}</b>{' '}
          <span className="muted">({fmtBytes(item.file_size_bytes)}{item.duration_seconds != null ? `, ${fmtSec(item.duration_seconds)}` : ''})</span>
          {item.caption && <div className="muted">{item.caption}</div>}
          <div className="muted" style={{ fontSize: 11 }} title={'SHA-256: ' + item.sha256_hash}>
            SHA-256: <code>{String(item.sha256_hash || '').slice(0, 16)}…</code> · {item.uploaded_by_rank} {item.uploaded_by_name} · {fmtDT(item.uploaded_at)}
          </div>
        </div>
        <div className="row-actions">
          <button type="button" className="btn sm ghost" disabled={loading} onClick={loadMedia}>
            {loading ? 'Loading...' : (item.media_type === 'Audio' ? (url ? 'Loaded' : 'Play Audio') : (item.media_type === 'Document' ? 'Open PDF' : (url ? 'Loaded' : 'Preview')))}
          </button>
          <button type="button" className="btn sm gold" disabled={vBusy} onClick={verifyNow}>
            {vBusy ? 'Verifying...' : 'Verify SHA-256 Integrity'}
          </button>
        </div>
      </div>
      {badge && (
        <div style={{ marginTop: 6, padding: '6px 10px', borderRadius: 6, background: badge.bg, border: `1px solid ${badge.bd}`, color: badge.fg, fontWeight: 700 }}>
          {badge.text}
          <div className="small" style={{ fontWeight: 400, color: '#10233F' }}>
            Stored: <code>{String(integ.expected_sha256).slice(0, 16)}…</code> · Now: <code>{integ.actual_sha256 ? String(integ.actual_sha256).slice(0, 16) + '…' : 'n/a'}</code> · {fmtDT(integ.checked_at)}
          </div>
        </div>
      )}
      {hist.length > 0 && (
        <details style={{ marginTop: 4 }}>
          <summary className="small muted">Verification history ({hist.length})</summary>
          {hist.map(x => (
            <div key={x.check_id} className="small muted">{fmtDT(x.checked_at)} · {x.status} · {x.checked_by_name}</div>
          ))}
        </details>
      )}
      {err && <div className="err" style={{ marginTop: 4 }}>{err}</div>}
      {url && item.media_type === 'Audio' && <audio controls src={url} style={{ width: '100%', marginTop: 6 }} />}
      {url && item.media_type === 'Photo' && <img src={url} alt={item.original_filename} style={{ maxWidth: '100%', maxHeight: 260, marginTop: 6, borderRadius: 4, border: '1px solid #D8E2F0' }} />}
      {url && item.media_type === 'Video' && <video controls src={url} style={{ maxWidth: '100%', maxHeight: 260, marginTop: 6, borderRadius: 4 }} />}
    </div>
  );
}