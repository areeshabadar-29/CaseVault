-- views_summons_b.sql  (Phase 4)
-- How many times each case participant has been called. A cancelled summons does not count as a call.
CREATE OR ALTER VIEW dbo.v_summons_count
AS
SELECT cp.participant_id,
       cp.case_id,
       cp.person_id,
       cp.role_in_case,
       COUNT(CASE WHEN s.status <> 'Cancelled' THEN 1 END)  AS times_called,
       COUNT(CASE WHEN s.status = 'Appeared' THEN 1 END)    AS times_appeared,
       COUNT(CASE WHEN s.status = 'Did Not Appear' THEN 1 END) AS times_not_appeared,
       COUNT(CASE WHEN s.status = 'Issued' THEN 1 END)      AS waiting,
       MAX(s.issued_on)                                     AS last_summons_on
FROM dbo.case_participants cp
JOIN dbo.summons s ON s.participant_id = cp.participant_id
GROUP BY cp.participant_id, cp.case_id, cp.person_id, cp.role_in_case;
GO
