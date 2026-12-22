// seed_demo_media.js
// Deterministically generates genuine, viewable/playable demo forensic files in report_app/uploads/
// (PNG evidence photos, PDF PFSA lab reports, and playable WAV s.161 voice recordings)
// whose exact byte-for-byte SHA-256 hashes match sql/02_seed/26_seed_presentation_demo.sql.
// Safe to re-run anytime on any machine: node report_app/seed_demo_media.js
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');
const zlib = require('zlib');

const UPLOAD_DIR = path.join(__dirname, 'uploads');
fs.mkdirSync(UPLOAD_DIR, { recursive: true });

// ---- 1. Minimal deterministic PNG generator (zero external dependencies) ----
function crc32(buf) {
  let c = 0xffffffff;
  for (let i = 0; i < buf.length; i++) {
    c ^= buf[i];
    for (let k = 0; k < 8; k++) c = (c >>> 1) ^ (0xedb88320 & -(c & 1));
  }
  return (c ^ 0xffffffff) >>> 0;
}

function pngChunk(type, data) {
  const len = Buffer.alloc(4);
  len.writeUInt32BE(data.length, 0);
  const t = Buffer.from(type, 'ascii');
  const crc = Buffer.alloc(4);
  crc.writeUInt32BE(crc32(Buffer.concat([t, data])), 0);
  return Buffer.concat([len, t, data, crc]);
}

function makeEvidencePng(w, h, mode) {
  const raw = Buffer.alloc((w * 3 + 1) * h);
  for (let y = 0; y < h; y++) {
    const rowStart = y * (w * 3 + 1);
    raw[rowStart] = 0; // filter None
    for (let x = 0; x < w; x++) {
      const idx = rowStart + 1 + x * 3;
      let r, g, b;
      if (mode === 'cctv') {
        // Dark security-camera frame with navy header bar, gold timestamp strip, and subtle scanlines
        if (y < 44) { r = 17; g = 43; b = 79; }
        else if (y < 48) { r = 200; g = 150; b = 62; }
        else if (y > h - 32) { r = 12; g = 24; b = 42; }
        else {
          const scan = (y % 4 === 0) ? -10 : 0;
          const road = y > 175 ? 48 : 74;
          const shop = (x > 60 && x < 240 && y > 75 && y < 175) ? 105 : road;
          const highlight = (x > 260 && x < 340 && y > 120 && y < 210) ? 155 : shop;
          r = Math.max(0, Math.min(255, highlight + scan));
          g = Math.max(0, Math.min(255, highlight + 4 + scan));
          b = Math.max(0, Math.min(255, highlight + 12 + scan));
        }
        // Recording red indicator dot in top-right
        if (Math.hypot(x - (w - 28), y - 22) < 7) { r = 220; g = 38; b = 38; }
      } else {
        // Physical evidence tag card (crisp lab mat with Punjab Police navy/gold evidence label)
        if (x < 14 || x > w - 15 || y < 14 || y > h - 15) { r = 17; g = 43; b = 79; }
        else if (y < 64) { r = 200; g = 150; b = 62; }
        else if (x > 48 && x < w - 48 && y > 90 && y < h - 46) {
          const grid = (x % 20 === 0 || y % 20 === 0) ? 215 : 242;
          r = grid; g = grid + 3; b = Math.min(255, grid + 8);
        } else {
          r = 228; g = 236; b = 246;
        }
      }
      raw[idx] = r; raw[idx + 1] = g; raw[idx + 2] = b;
    }
  }
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(w, 0); ihdr.writeUInt32BE(h, 4);
  ihdr[8] = 8; ihdr[9] = 2; // 8-bit RGB
  const idat = zlib.deflateSync(raw, { level: 9 });
  return Buffer.concat([
    Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]),
    pngChunk('IHDR', ihdr),
    pngChunk('IDAT', idat),
    pngChunk('IEND', Buffer.alloc(0))
  ]);
}

// ---- 2. Minimal valid deterministic PDF 1.4 generator ----
function makeForensicPdf(title, subtitle, lines) {
  const esc = s => String(s).replace(/\\/g, '\\\\').replace(/\(/g, '\\(').replace(/\)/g, '\\)');
  const cmds = [
    '0.067 0.169 0.310 rg 36 742 540 62 re f',
    '0.784 0.588 0.243 rg 36 738 540 4 re f',
    'BT /F1 16 Tf 1 1 1 rg 52 776 Td (' + esc(title) + ') Tj ET',
    'BT /F1 10 Tf 0.92 0.85 0.68 rg 52 756 Td (' + esc(subtitle) + ') Tj ET',
    '0.10 0.14 0.22 rg'
  ];
  let y = 706;
  for (const line of lines) {
    cmds.push(`BT /F1 11 Tf 48 ${y} Td (${esc(line)}) Tj ET`);
    y -= 20;
  }
  cmds.push('0.82 0.86 0.91 RG 36 120 m 576 120 l S');
  cmds.push('BT /F1 9 Tf 0.35 0.42 0.52 rg 48 100 Td (CaseVault Digital Forensics Archive - Verified via SHA-256 Chain of Custody) Tj ET');
  const stream = cmds.join('\n');

  const objs = [
    '1 0 obj << /Type /Catalog /Pages 2 0 R >> endobj\n',
    '2 0 obj << /Type /Pages /Kids [3 0 R] /Count 1 >> endobj\n',
    '3 0 obj << /Type /Page /Parent 2 0 R /MediaBox [0 0 612 842] /Resources << /Font << /F1 4 0 R >> >> /Contents 5 0 R >> endobj\n',
    '4 0 obj << /Type /Font /Subtype /Type1 /BaseFont /Helvetica >> endobj\n',
    `5 0 obj << /Length ${Buffer.byteLength(stream, 'ascii')} >>\nstream\n${stream}\nendstream\nendobj\n`
  ];
  let pdf = '%PDF-1.4\n';
  const offsets = [0];
  for (const o of objs) {
    offsets.push(Buffer.byteLength(pdf, 'ascii'));
    pdf += o;
  }
  const xrefPos = Buffer.byteLength(pdf, 'ascii');
  pdf += `xref\n0 ${objs.length + 1}\n0000000000 65535 f \n`;
  for (let i = 1; i < offsets.length; i++) {
    pdf += String(offsets[i]).padStart(10, '0') + ' 00000 n \n';
  }
  pdf += `trailer << /Size ${objs.length + 1} /Root 1 0 R >>\nstartxref\n${xrefPos}\n%%EOF\n`;
  return Buffer.from(pdf, 'ascii');
}

// ---- 3. Playable deterministic 16-bit PCM WAV audio clip generator ----
function makeVoiceDemoWav(seconds, freqs) {
  const sampleRate = 8000;
  const numSamples = sampleRate * seconds;
  const dataSize = numSamples * 2;
  const buf = Buffer.alloc(44 + dataSize);
  buf.write('RIFF', 0);
  buf.writeUInt32LE(36 + dataSize, 4);
  buf.write('WAVE', 8);
  buf.write('fmt ', 12);
  buf.writeUInt32LE(16, 16);
  buf.writeUInt16LE(1, 20);  // PCM
  buf.writeUInt16LE(1, 22);  // mono
  buf.writeUInt32LE(sampleRate, 24);
  buf.writeUInt32LE(sampleRate * 2, 28);
  buf.writeUInt16LE(2, 32);
  buf.writeUInt16LE(16, 34);
  buf.write('data', 36);
  buf.writeUInt32LE(dataSize, 40);

  const seg = Math.floor(numSamples / freqs.length);
  for (let i = 0; i < numSamples; i++) {
    const f = freqs[Math.min(freqs.length - 1, Math.floor(i / seg))];
    const localPos = (i % seg) / seg;
    const env = Math.sin(Math.PI * localPos); // smooth click-free tone envelope
    const sample = Math.round(env * 10000 * Math.sin(2 * Math.PI * f * (i / sampleRate)));
    buf.writeInt16LE(sample, 44 + i * 2);
  }
  return buf;
}

const files = [
  {
    name: 'demo_case1_cctv_still.png',
    buf: makeEvidencePng(420, 260, 'cctv')
  },
  {
    name: 'demo_case1_pfsa_forensic_report.pdf',
    buf: makeForensicPdf(
      'PUNJAB FORENSIC SCIENCE AGENCY (PFSA) — LAHORE',
      'Digital Forensics Division · Thokar Niaz Baig, Lahore · Ref: PFSA-DF-2026-0118',
      [
        'FIR No: 1/2026 (Case #1)  |  Police Station: Gulberg, Cantt Division, Lahore',
        'Parcel Seal No: LHR-PFSA-2026-1001  |  Exhibit: CCTV DVR Hard Drive (Evidence #1)',
        'Submitting Officer: SI Ayesha Khan (Investigation Wing, Gulberg PS)',
        '--------------------------------------------------------------------------------',
        'EXAMINATION SUMMARY:',
        '1. Bit-stream forensic image extracted using hardware write-blocker.',
        '2. Camera CH-04 (Liberty Market Entrance) footage verified authentic (no splice).',
        '3. Timestamp 2026-11-01 21:14:08 PKT clearly shows two suspects forcing shutter.',
        '4. Vehicle registration partial plate LEL-48xx enhanced for IO follow-up.',
        '--------------------------------------------------------------------------------',
        'CONCLUSION: Digital video exhibit is authentic and tamper-free.',
        'Forensic Scientist: Dr. Kamran Siddiqui (Digital Forensics, PFSA Lahore)'
      ]
    )
  },
  {
    name: 'demo_case1_witness_s161_audio.wav',
    buf: makeVoiceDemoWav(3, [440, 523.25, 659.25])
  },
  {
    name: 'demo_case2_scene_photo.png',
    buf: makeEvidencePng(420, 260, 'tag')
  },
  {
    name: 'demo_case2_bystander_audio.wav',
    buf: makeVoiceDemoWav(3, [392, 493.88, 587.33])
  },
  {
    name: 'demo_case4_pfsa_digital_report.pdf',
    buf: makeForensicPdf(
      'PUNJAB FORENSIC SCIENCE AGENCY (PFSA) — LAHORE',
      'Audio-Visual & Mobile Forensics · Ref: PFSA-AV-2026-0244',
      [
        'FIR No: 4/2026 (Case #4)  |  Police Station: Model Town, Model Town Division',
        'Parcel Seal No: LHR-PFSA-2026-2004  |  Exhibit: Shop CCTV Footage (Evidence #7)',
        'Submitting Officer: Inspector Sana Malik (Investigation Wing, Model Town PS)',
        '--------------------------------------------------------------------------------',
        'EXAMINATION SUMMARY:',
        '1. Original H.264 stream verified intact; metadata matches shop DVR clock.',
        '2. Key frames extracted showing assault sequence outside Link Road plaza.',
        '3. Exhibit sealed and returned to Malkhana Evidence Custodian via chain of custody.',
        '--------------------------------------------------------------------------------',
        'CONCLUSION: Video frames admissible for CrPC s.173 Challan submission.',
        'Forensic Scientist: Engr. Hina Tariq (PFSA Lahore)'
      ]
    )
  }
];

for (const f of files) {
  const full = path.join(UPLOAD_DIR, f.name);
  fs.writeFileSync(full, f.buf);
  const sha = crypto.createHash('sha256').update(f.buf).digest('hex');
  console.log(`${f.name} | bytes=${f.buf.length} | sha256=${sha}`);
}
