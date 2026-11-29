-- test_people_c.sql  (Member C)
-- Checks the people rules from the Uncertainties document: U40 to U45 and U48 (and U41's view).
--   U40 same person is a victim in one case and a suspect in another     -> allowed
--   U41 same suspect in several cases                                    -> one person, many participations, listed by a view
--   U42 unknown suspect later identified                                 -> participation is pointed at the real person, statements stay
--   U43 same person entered twice                                        -> rejected by the unique national_id
--   U44 person with no national id                                       -> allowed (several of them)
--   U45 person involved in an incident that never becomes a case         -> kept in incident_participants
--   U48 suspect details for someone who is not a suspect                 -> rejected
--
-- Needs: a database built from build_all.sql (seeds 01-09 loaded).
-- EXPECTED: every row of the result grid shows PASS and the last grid says "0 FAIL".
-- The script runs inside a transaction that is ROLLED BACK at the end, so it leaves no data behind
-- and can be run as often as you like.

SET NOCOUNT ON;
SET QUOTED_IDENTIFIER ON;

DECLARE @r TABLE (
  step      INT IDENTITY(1,1),
  test_name VARCHAR(150) NOT NULL,
  expected  VARCHAR(80)  NOT NULL,
  actual    VARCHAR(80)  NOT NULL
);
DECLARE @n INT, @new_person INT, @new_participant INT;

BEGIN TRANSACTION;

-- ===== U40: a person can be a victim in one case and a suspect in another =====
-- Hamza Tariq (person 3) is the Victim of case 2 and a Suspect in case 4 in the seed data.
SET @n = (SELECT COUNT(DISTINCT role_in_case) FROM case_participants WHERE person_id = 3);
INSERT @r (test_name, expected, actual) VALUES ('U40 person 3 has two different roles in two cases', '2', CAST(@n AS VARCHAR(10)));

-- the same person, same case, same role twice is rejected
BEGIN TRY
  INSERT INTO case_participants (case_id, person_id, role_in_case) VALUES (1, 2, 'Victim');   -- person 2 is already Victim in case 1
  INSERT @r (test_name, expected, actual) VALUES ('U40b same person, same case, same role twice', 'error 2627', 'accepted');
END TRY
BEGIN CATCH
  INSERT @r (test_name, expected, actual) VALUES ('U40b same person, same case, same role twice', 'error 2627', CONCAT('error ', ERROR_NUMBER()));
END CATCH;

-- the same person with a different role in the same case is allowed
BEGIN TRY
  INSERT INTO case_participants (case_id, person_id, role_in_case) VALUES (1, 2, 'Witness');
  INSERT @r (test_name, expected, actual) VALUES ('U40c same person, same case, different role', 'ok', 'ok');
END TRY
BEGIN CATCH
  INSERT @r (test_name, expected, actual) VALUES ('U40c same person, same case, different role', 'ok', CONCAT('error ', ERROR_NUMBER()));
END CATCH;

-- ===== U41: the view lists real people who are in more than one case =====
SET @n = (SELECT COUNT(*) FROM v_persons_in_multiple_cases WHERE person_id = 4);
INSERT @r (test_name, expected, actual) VALUES ('U41 Rashid Mehmood (cases 1 and 7) is listed', '1', CAST(@n AS VARCHAR(10)));

SET @n = (SELECT COUNT(*) FROM v_persons_in_multiple_cases WHERE person_id = 3);
INSERT @r (test_name, expected, actual) VALUES ('U41b Hamza Tariq (cases 2 and 4) is listed', '1', CAST(@n AS VARCHAR(10)));

SET @n = (SELECT COUNT(*) FROM v_persons_in_multiple_cases WHERE person_id = 5);
INSERT @r (test_name, expected, actual) VALUES ('U41c the Unknown Suspect placeholder is not listed', '0', CAST(@n AS VARCHAR(10)));

-- ===== U42: an unknown suspect is identified later =====
-- Placeholder person 5 is participant 8 (Suspect, case 3). A statement is recorded, then the real person is found.
SET @n = (SELECT is_placeholder FROM persons WHERE person_id = 5);
INSERT @r (test_name, expected, actual) VALUES ('U42 person 5 is a placeholder', '1', CAST(@n AS VARCHAR(10)));

INSERT INTO statements (participant_id, recorded_by, statement_text)
VALUES (8, 6, N'Statement taken while the suspect was still unidentified.');

INSERT INTO persons (full_name, national_id, is_placeholder) VALUES ('Identified Suspect (test)', '35202-9999999-9', 0);
SET @new_person = SCOPE_IDENTITY();

UPDATE case_participants SET person_id = @new_person WHERE participant_id = 8;

SET @n = (SELECT COUNT(*) FROM case_participants WHERE participant_id = 8 AND person_id = @new_person);
INSERT @r (test_name, expected, actual) VALUES ('U42b the participation now points at the real person', '1', CAST(@n AS VARCHAR(10)));

SET @n = (SELECT COUNT(*) FROM statements WHERE participant_id = 8);
INSERT @r (test_name, expected, actual) VALUES ('U42c the statement stayed with the participation', '1', CAST(@n AS VARCHAR(10)));

SET @n = (SELECT COUNT(*) FROM suspect_details WHERE participant_id = 8);
INSERT @r (test_name, expected, actual) VALUES ('U42d the suspect_details row stayed too', '1', CAST(@n AS VARCHAR(10)));

-- ===== U43: the same person entered twice (same national id) =====
BEGIN TRY
  INSERT INTO persons (full_name, national_id, is_placeholder) VALUES ('Muhammad Ahmed Raza again', '35202-1000001-1', 0);
  INSERT @r (test_name, expected, actual) VALUES ('U43 second person with an existing national_id', 'error 2601', 'accepted');
END TRY
BEGIN CATCH
  INSERT @r (test_name, expected, actual) VALUES ('U43 second person with an existing national_id', 'error 2601', CONCAT('error ', ERROR_NUMBER()));
END CATCH;

-- ===== U44: people without a national id are allowed, and there can be many =====
BEGIN TRY
  INSERT INTO persons (full_name, national_id, is_placeholder) VALUES ('Child without an ID (test 1)', NULL, 0);
  INSERT INTO persons (full_name, national_id, is_placeholder) VALUES ('Foreigner without an ID (test 2)', NULL, 0);
  INSERT @r (test_name, expected, actual) VALUES ('U44 two people with no national_id', 'ok', 'ok');
END TRY
BEGIN CATCH
  INSERT @r (test_name, expected, actual) VALUES ('U44 two people with no national_id', 'ok', CONCAT('error ', ERROR_NUMBER()));
END CATCH;

-- an empty string is not a missing id: it is rejected
BEGIN TRY
  INSERT INTO persons (full_name, national_id, is_placeholder) VALUES ('Empty id (test)', '   ', 0);
  INSERT @r (test_name, expected, actual) VALUES ('U44b a blank national_id is rejected', 'error 547', 'accepted');
END TRY
BEGIN CATCH
  INSERT @r (test_name, expected, actual) VALUES ('U44b a blank national_id is rejected', 'error 547', CONCAT('error ', ERROR_NUMBER()));
END CATCH;

-- ===== U45: a person in an incident that never becomes a case =====
-- Incident 13 ("lost phone, no investigation needed") has no case.
SET @n = (SELECT COUNT(*) FROM case_incidents WHERE incident_id = 13);
INSERT @r (test_name, expected, actual) VALUES ('U45 incident 13 has no case', '0', CAST(@n AS VARCHAR(10)));

BEGIN TRY
  INSERT INTO incident_participants (incident_id, person_id, role_in_incident) VALUES (13, 2, 'Witness');
  INSERT @r (test_name, expected, actual) VALUES ('U45b the person is kept at incident level', 'ok', 'ok');
END TRY
BEGIN CATCH
  INSERT @r (test_name, expected, actual) VALUES ('U45b the person is kept at incident level', 'ok', CONCAT('error ', ERROR_NUMBER()));
END CATCH;

-- ===== U48: suspect_details only for participants whose role is Suspect =====
-- participant 1 is the Complainant of case 1
BEGIN TRY
  INSERT INTO suspect_details (participant_id, role_in_case, alias, suspect_status) VALUES (1, 'Suspect', 'Not a suspect', 'Suspected');
  INSERT @r (test_name, expected, actual) VALUES ('U48 suspect_details for a Complainant', 'error 547', 'accepted');
END TRY
BEGIN CATCH
  INSERT @r (test_name, expected, actual) VALUES ('U48 suspect_details for a Complainant', 'error 547', CONCAT('error ', ERROR_NUMBER()));
END CATCH;

-- participant 3 is a Suspect and already has a row: a second row for the same participant is rejected
BEGIN TRY
  INSERT INTO suspect_details (participant_id, role_in_case, alias, suspect_status) VALUES (3, 'Suspect', 'Second row', 'Suspected');
  INSERT @r (test_name, expected, actual) VALUES ('U48b a second suspect_details row for one participant', 'error 2627', 'accepted');
END TRY
BEGIN CATCH
  INSERT @r (test_name, expected, actual) VALUES ('U48b a second suspect_details row for one participant', 'error 2627', CONCAT('error ', ERROR_NUMBER()));
END CATCH;

-- the role stored in suspect_details cannot be anything except Suspect
BEGIN TRY
  INSERT INTO suspect_details (participant_id, role_in_case, alias, suspect_status) VALUES (2, 'Victim', 'Victim as suspect', 'Suspected');
  INSERT @r (test_name, expected, actual) VALUES ('U48c suspect_details with a role other than Suspect', 'error 547', 'accepted');
END TRY
BEGIN CATCH
  INSERT @r (test_name, expected, actual) VALUES ('U48c suspect_details with a role other than Suspect', 'error 547', CONCAT('error ', ERROR_NUMBER()));
END CATCH;

-- ---------- undo everything this script did ----------
ROLLBACK TRANSACTION;

SET @n = (SELECT COUNT(*) FROM persons WHERE full_name LIKE '%(test%');
INSERT @r (test_name, expected, actual) VALUES ('Z1 the rollback left no test persons behind', '0', CAST(@n AS VARCHAR(10)));

SELECT step, test_name, expected, actual,
       CASE WHEN expected = actual THEN 'PASS' ELSE 'FAIL' END AS result
FROM @r ORDER BY step;

SELECT CONCAT(SUM(CASE WHEN expected <> actual THEN 1 ELSE 0 END), ' FAIL of ', COUNT(*), ' checks') AS summary FROM @r;