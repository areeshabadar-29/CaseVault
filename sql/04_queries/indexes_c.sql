-- indexes_c.sql  
-- indexes for People and Evidence.
-- SQL Server does not index foreign key columns automatically.
-- Safe to run more than once: each index is created only if it does not exist yet.

-- Composite: the custody chain of one item, in order (v_evidence_custody_chain, Q3, Q4, Report 3)
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'idx_evidence_transfers_evidence_time' AND object_id = OBJECT_ID('evidence_transfers'))
  CREATE NONCLUSTERED INDEX idx_evidence_transfers_evidence_time
    ON evidence_transfers (evidence_id, transferred_at) INCLUDE (from_officer_id, to_officer_id);
GO

-- All evidence of one case (fn_case_has_open_evidence, Q5, Report 3 case filter)
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'idx_evidence_case_disposition' AND object_id = OBJECT_ID('evidence'))
  CREATE NONCLUSTERED INDEX idx_evidence_case_disposition
    ON evidence (case_id, disposition_status);
GO

-- All cases a person takes part in (Q1a, Q1b, v_persons_in_multiple_cases)
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'idx_case_participants_person' AND object_id = OBJECT_ID('case_participants'))
  CREATE NONCLUSTERED INDEX idx_case_participants_person
    ON case_participants (person_id) INCLUDE (case_id, role_in_case);
GO