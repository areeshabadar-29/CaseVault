-- 05b_ranks.sql  (Phase 1)
-- Police ranks. A higher rank_level outranks a lower one. bps_scale is the pay scale (BPS) usually linked to the rank.
CREATE TABLE ranks (
  rank_id    INT IDENTITY(1,1) PRIMARY KEY,
  rank_name  VARCHAR(50) NOT NULL,
  rank_level TINYINT NOT NULL,
  bps_scale  TINYINT NOT NULL,
  CONSTRAINT uq_ranks_name  UNIQUE (rank_name),
  CONSTRAINT uq_ranks_level UNIQUE (rank_level),
  CONSTRAINT chk_ranks_bps  CHECK (bps_scale BETWEEN 1 AND 22)
);
GO
