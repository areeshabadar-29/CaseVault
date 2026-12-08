-- 03_seed_access.sql
-- Demo password for every account: Pass@1234 (SHA-256, stored as a hex string)
SET IDENTITY_INSERT user_accounts ON;
INSERT INTO user_accounts (user_id, officer_id, role_id, username, password_hash, is_active) VALUES
 (1, 1, 2,'tariq.mahmood', CONVERT(VARCHAR(255), HASHBYTES('SHA2_256','Pass@1234'), 2), 1),
 (2, 5, 2,'imran.sheikh',  CONVERT(VARCHAR(255), HASHBYTES('SHA2_256','Pass@1234'), 2), 1),
 (3, 2, 3,'ayesha.khan',   CONVERT(VARCHAR(255), HASHBYTES('SHA2_256','Pass@1234'), 2), 1),
 (4, 3, 4,'bilal.ahmed',   CONVERT(VARCHAR(255), HASHBYTES('SHA2_256','Pass@1234'), 2), 1),
 (5, 9, 1,'nadia.hussain', CONVERT(VARCHAR(255), HASHBYTES('SHA2_256','Pass@1234'), 2), 1),
 (6, 11,5,'zainab.iqbal',  CONVERT(VARCHAR(255), HASHBYTES('SHA2_256','Pass@1234'), 2), 1);
SET IDENTITY_INSERT user_accounts OFF;

-- Leave 1 is current (officer 4 is On Leave); leave 2 is in the past.
SET IDENTITY_INSERT officer_leaves ON;
INSERT INTO officer_leaves (leave_id, officer_id, approved_by, from_date, to_date, reason) VALUES
 (1, 4, 1, DATEADD(DAY, -14, CAST(SYSDATETIME() AS DATE)), DATEADD(DAY, 14, CAST(SYSDATETIME() AS DATE)), 'Medical leave'),
 (2, 7, 5,'2026-10-05','2026-10-12','Family event');
SET IDENTITY_INSERT officer_leaves OFF;

INSERT INTO audit_logs (user_id, action, table_name, record_id, logged_at) VALUES
 (5,'INSERT','user_accounts',1,'2026-11-20T09:00:00'),
 (1,'INSERT','officer_leaves',1,'2026-11-20T10:15:00'),
 (5,'INSERT','user_accounts',6,'2026-11-20T09:05:00');
GO