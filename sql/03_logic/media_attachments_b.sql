-- media_attachments_b.sql (Member B)
-- Immutability triggers, validated upload stored procedure, and view for forensic
-- media attachments (photos, PDFs, CCTV videos, and live voice audio recordings)
-- linked to evidence items or CrPC s.161 statements.

CREATE OR ALTER TRIGGER dbo.trg_media_attachments_block_update
ON dbo.media_attachments
INSTEAD OF UPDATE
AS
BEGIN
  SET NOCOUNT ON;
  THROW 50390, 'Forensic media attachments are immutable and cannot be modified. Upload a new attachment instead.', 1;
END;
GO

CREATE OR ALTER TRIGGER dbo.trg_media_attachments_block_delete
ON dbo.media_attachments
INSTEAD OF DELETE
AS
BEGIN
  SET NOCOUNT ON;
  THROW 50391, 'Forensic media attachments cannot be deleted: digital evidence and audio statements are permanent records.', 1;
END;
GO

CREATE OR ALTER PROCEDURE dbo.sp_add_media_attachment
  @case_id           INT,
  @evidence_id       INT = NULL,
  @statement_id      INT = NULL,
  @media_type        VARCHAR(20),
  @original_filename VARCHAR(255),
  @stored_filename   VARCHAR(255),
  @mime_type         VARCHAR(100),
  @file_size_bytes   BIGINT,
  @duration_seconds  INT = NULL,
  @sha256_hash       CHAR(64),
  @caption           VARCHAR(300) = NULL,
  @uploaded_by       INT,
  @attachment_id     INT = NULL OUTPUT
AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  SET @attachment_id = NULL;

  BEGIN TRY
    IF @media_type IS NULL OR @media_type NOT IN ('Photo', 'Document', 'Audio', 'Video')
      THROW 50392, 'Media type must be Photo, Document, Audio, or Video.', 1;
    IF (@evidence_id IS NULL AND @statement_id IS NULL) OR (@evidence_id IS NOT NULL AND @statement_id IS NOT NULL)
      THROW 50393, 'An attachment must link to either an evidence item or a statement, not both.', 1;
    IF @original_filename IS NULL OR LEN(LTRIM(RTRIM(@original_filename))) = 0
      THROW 50394, 'Original filename is required.', 1;
    IF @stored_filename IS NULL OR LEN(LTRIM(RTRIM(@stored_filename))) = 0
      THROW 50394, 'Stored filename is required.', 1;
    IF @file_size_bytes IS NULL OR @file_size_bytes <= 0
      THROW 50394, 'Attachment file cannot be empty.', 1;
    IF @sha256_hash IS NULL OR LEN(LTRIM(RTRIM(@sha256_hash))) <> 64
      THROW 50394, 'A valid 64-character SHA-256 integrity hash is required.', 1;
    IF NOT EXISTS (SELECT 1 FROM dbo.cases WHERE case_id = @case_id)
      THROW 50371, 'Case does not exist.', 1;

    DECLARE @case_st INT = dbo.fn_case_station_id(@case_id);

    IF @evidence_id IS NOT NULL
    BEGIN
      IF NOT EXISTS (SELECT 1 FROM dbo.evidence WHERE evidence_id = @evidence_id AND case_id = @case_id)
        THROW 50395, 'Evidence item does not belong to this case.', 1;
      IF NOT (dbo.fn_officer_can(@uploaded_by, 'evidence.collect') = 1 AND dbo.fn_has_active_assignment(@uploaded_by, @case_id) = 1)
         AND dbo.fn_officer_can_in_station(@uploaded_by, 'evidence.custody', @case_st) = 0
        THROW 50396, 'Permission denied: only an assigned IO (evidence.collect) or in-scope Evidence Custodian (evidence.custody) can attach media to evidence.', 1;
    END
    ELSE
    BEGIN
      IF NOT EXISTS (
        SELECT 1
        FROM dbo.statements st
        JOIN dbo.case_participants cp ON cp.participant_id = st.participant_id
        WHERE st.statement_id = @statement_id AND cp.case_id = @case_id)
        THROW 50395, 'Statement does not belong to this case.', 1;
      IF NOT (dbo.fn_officer_can(@uploaded_by, 'statement.record') = 1 AND dbo.fn_has_active_assignment(@uploaded_by, @case_id) = 1)
        THROW 50396, 'Permission denied: only an assigned Investigation Officer (statement.record) can attach audio or files to an s.161 statement.', 1;
    END

    BEGIN TRANSACTION;
    INSERT INTO dbo.media_attachments (
      case_id, evidence_id, statement_id, media_type,
      original_filename, stored_filename, mime_type,
      file_size_bytes, duration_seconds, sha256_hash, caption, uploaded_by
    )
    VALUES (
      @case_id, @evidence_id, @statement_id, @media_type,
      LTRIM(RTRIM(@original_filename)), LTRIM(RTRIM(@stored_filename)), LTRIM(RTRIM(@mime_type)),
      @file_size_bytes, @duration_seconds, LOWER(LTRIM(RTRIM(@sha256_hash))),
      NULLIF(LTRIM(RTRIM(@caption)), ''), @uploaded_by
    );
    SET @attachment_id = SCOPE_IDENTITY();

    DECLARE @user_id INT = (SELECT TOP 1 user_id FROM dbo.user_accounts WHERE officer_id = @uploaded_by);
    EXEC dbo.sp_write_audit @user_id, 'UPLOAD_MEDIA_ATTACHMENT', 'media_attachments', @attachment_id;
    COMMIT TRANSACTION;
  END TRY
  BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
  END CATCH
END;
GO

CREATE OR ALTER VIEW dbo.v_media_attachments AS
SELECT ma.attachment_id,
       ma.case_id,
       ma.evidence_id,
       ma.statement_id,
       CASE WHEN ma.evidence_id IS NOT NULL THEN 'Evidence' ELSE 'Statement (s.161)' END AS target_kind,
       ma.media_type,
       ma.original_filename,
       ma.stored_filename,
       ma.mime_type,
       ma.file_size_bytes,
       ma.duration_seconds,
       ma.sha256_hash,
       ma.caption,
       ma.uploaded_by,
       o.full_name AS uploaded_by_name,
       rk.short_code AS uploaded_by_rank,
       ma.uploaded_at,
       e.description AS evidence_description,
       p.full_name AS statement_person_name
FROM dbo.media_attachments ma
JOIN dbo.officers o ON o.officer_id = ma.uploaded_by
JOIN dbo.ranks rk ON rk.rank_id = o.rank_id
LEFT JOIN dbo.evidence e ON e.evidence_id = ma.evidence_id
LEFT JOIN dbo.statements st ON st.statement_id = ma.statement_id
LEFT JOIN dbo.case_participants cp ON cp.participant_id = st.participant_id
LEFT JOIN dbo.persons p ON p.person_id = cp.person_id;
GO
