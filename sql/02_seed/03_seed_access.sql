-- Demo password for every account: Pass@1234 (hashed). Real systems should use bcrypt in the application.
INSERT INTO user_accounts (user_id, officer_id, role_id, username, password_hash, is_active) VALUES
 (1, 1, 2,'tariq.mahmood', SHA2('Pass@1234',256), TRUE),
 (2, 5, 2,'imran.sheikh',  SHA2('Pass@1234',256), TRUE),
 (3, 2, 3,'ayesha.khan',   SHA2('Pass@1234',256), TRUE),
 (4, 3, 4,'bilal.ahmed',   SHA2('Pass@1234',256), TRUE),
 (5, 9, 1,'nadia.hussain', SHA2('Pass@1234',256), TRUE),
 (6, 11,5,'zainab.iqbal',  SHA2('Pass@1234',256), TRUE);

-- Leave 1 is current (officer 4 is On Leave); leave 2 is in the past.
INSERT INTO officer_leaves (leave_id, officer_id, approved_by, from_date, to_date, reason) VALUES
 (1, 4, 1,'2026-11-20','2026-12-05','Medical leave'),
 (2, 7, 5,'2026-10-05','2026-10-12','Family event');

INSERT INTO audit_logs (user_id, action, table_name, record_id, logged_at) VALUES
 (5,'INSERT','user_accounts',1,'2026-11-20 09:00:00'),
 (1,'INSERT','officer_leaves',1,'2026-11-20 10:15:00'),
 (5,'INSERT','user_accounts',6,'2026-11-20 09:05:00');