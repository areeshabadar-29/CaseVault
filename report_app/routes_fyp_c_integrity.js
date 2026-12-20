// Member C (C3): live SHA-256 forensic integrity verification of stored attachments.
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');

module.exports = function mountIntegrity(router, ctx) {
  const { rows, one, execRows, canAny, h, me, num, canReadMedia, INT, VC } = ctx;
  const UPLOAD_DIR = path.join(__dirname, 'uploads');
  const VIEW_PERMS = ['case.update_diary', 'station.read', 'subdivision.read', 'district.read', 'evidence.custody'];

  const sha256File = p => new Promise((resolve, reject) => {
    const hs = crypto.createHash('sha256');
    const s = fs.createReadStream(p);
    s.on('error', reject);
    s.on('data', d => hs.update(d));
    s.on('end', () => resolve(hs.digest('hex')));
  });

  router.post('/attachments/:id/verify', canAny(VIEW_PERMS), h(async (req, res) => {
    const att = await one('SELECT attachment_id, case_id, stored_filename FROM media_attachments WHERE attachment_id = @id', { id: num(req.params.id) });
    if (!att) return res.status(404).json({ error: 'Attachment not found.' });
    if (!(await canReadMedia(req, att.case_id))) return res.status(404).json({ error: 'Attachment not found or outside your visibility scope.' });
    const root = path.resolve(UPLOAD_DIR);
    const full = path.resolve(root, path.basename(att.stored_filename));
    let actual = null;
    if (full.startsWith(root) && fs.existsSync(full)) {
      try { actual = await sha256File(full); } catch { actual = null; }
    }
    const out = await execRows('sp_log_integrity_check', [
      ['officer_id', INT, me(req)], ['attachment_id', INT, att.attachment_id], ['actual_sha256', VC(64), actual]
    ]);
    res.json(out[0]);
  }));

  router.get('/attachments/:id/integrity', canAny(VIEW_PERMS), h(async (req, res) => {
    const att = await one('SELECT attachment_id, case_id FROM media_attachments WHERE attachment_id = @id', { id: num(req.params.id) });
    if (!att || !(await canReadMedia(req, att.case_id))) return res.status(404).json({ error: 'Attachment not found or outside your visibility scope.' });
    res.json(await rows(`SELECT TOP 5 l.check_id, l.checked_at, l.status, l.expected_sha256, l.actual_sha256, o.full_name AS checked_by_name
                         FROM attachment_integrity_logs l JOIN officers o ON o.officer_id = l.checked_by
                         WHERE l.attachment_id = @id ORDER BY l.checked_at DESC, l.check_id DESC`, { id: att.attachment_id }));
  }));
};