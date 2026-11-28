-- v_evidence_custody_chain (H8): one row per handover, with the evidence facts repeated on each
-- row. step_no counts the handovers of an item (1, 2, 3 ...). Evidence that was never transferred
-- still appears once, with step_no and the transfer columns NULL. Feeds Report 3.
CREATE OR ALTER VIEW dbo.v_evidence_custody_chain AS
SELECT e.evidence_id,
       e.case_id,
       e.description          AS evidence_description,
       e.collected_at,
       e.collected_by         AS collected_by_id,
       oc.full_name           AS collected_by_name,
       l.address              AS collected_location,
       e.disposition_status,
       e.current_holder_id,
       oh.full_name           AS current_holder_name,
       CASE WHEN t.transfer_id IS NULL THEN NULL
            ELSE ROW_NUMBER() OVER (PARTITION BY e.evidence_id ORDER BY t.transferred_at, t.transfer_id)
       END                    AS step_no,
       t.transfer_id,
       t.transferred_at,
       t.from_officer_id,
       ofr.full_name          AS from_officer_name,
       t.to_officer_id,
       otr.full_name          AS to_officer_name,
       t.authorized_by,
       oa.full_name           AS authorized_by_name,
       t.reason
FROM evidence e
JOIN officers oc                 ON oc.officer_id  = e.collected_by
JOIN officers oh                 ON oh.officer_id  = e.current_holder_id
LEFT JOIN locations l            ON l.location_id  = e.collected_location_id
LEFT JOIN evidence_transfers t   ON t.evidence_id  = e.evidence_id
LEFT JOIN officers ofr           ON ofr.officer_id = t.from_officer_id
LEFT JOIN officers otr           ON otr.officer_id = t.to_officer_id
LEFT JOIN officers oa            ON oa.officer_id  = t.authorized_by;
GO

-- v_persons_in_multiple_cases (U41): real persons who take part in more than one case, which can
-- justify linking those cases. Placeholder persons ("Unknown Suspect") are left out because they
-- are not one real person.
CREATE OR ALTER VIEW dbo.v_persons_in_multiple_cases AS
SELECT p.person_id,
       p.full_name,
       p.national_id,
       x.case_count,
       x.suspect_case_count,
       STUFF((SELECT ', ' + CAST(d.case_id AS VARCHAR(10))
              FROM (SELECT DISTINCT cp2.case_id
                    FROM case_participants cp2
                    WHERE cp2.person_id = p.person_id) d
              ORDER BY d.case_id
              FOR XML PATH('')), 1, 2, '') AS case_ids
FROM persons p
JOIN (SELECT person_id,
             COUNT(DISTINCT case_id) AS case_count,
             COUNT(DISTINCT CASE WHEN role_in_case = 'Suspect' THEN case_id END) AS suspect_case_count
      FROM case_participants
      GROUP BY person_id
      HAVING COUNT(DISTINCT case_id) > 1) x ON x.person_id = p.person_id
WHERE p.is_placeholder = 0;
GO