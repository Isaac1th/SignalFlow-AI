-- Application table for persisted AI lead qualification results.
-- n8n uses the same PostgreSQL instance via its own schema/tables.

CREATE TABLE IF NOT EXISTS lead_results (
  id SERIAL PRIMARY KEY,
  request_id UUID NOT NULL UNIQUE,
  lead_email TEXT NOT NULL,
  lead_payload JSONB NOT NULL,
  ai_result JSONB NOT NULL,
  status TEXT NOT NULL DEFAULT 'processed',
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_lead_results_created_at ON lead_results (created_at DESC);
CREATE INDEX IF NOT EXISTS idx_lead_results_lead_email ON lead_results (lead_email);

-- Error log table used by the error-handler sub-workflow
CREATE TABLE IF NOT EXISTS workflow_errors (
  id SERIAL PRIMARY KEY,
  request_id UUID,
  workflow_name TEXT NOT NULL,
  node_name TEXT,
  error_message TEXT NOT NULL,
  error_details JSONB,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_workflow_errors_created_at ON workflow_errors (created_at DESC);
