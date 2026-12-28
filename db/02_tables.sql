-- ==========================================
-- 1. RAW STAGING: Untouched incoming payloads
-- ==========================================
CREATE TABLE IF NOT EXISTS raw_staging.raw_documents (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    idempotency_key VARCHAR(255) NOT NULL UNIQUE,
    source_system   VARCHAR(100) NOT NULL,
    raw_payload     JSONB NOT NULL,
    status          VARCHAR(50) NOT NULL DEFAULT 'RECEIVED'
                    CHECK (status IN ('RECEIVED', 'PROCESSING', 'CLEANSED', 'FAILED')),
    error_message   TEXT,
    received_at     TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ==========================================
-- 2. CLEAN CORE: Normalized business entities
-- ==========================================
CREATE TABLE IF NOT EXISTS clean_core.vendors (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name            VARCHAR(255) NOT NULL,
    normalized_name VARCHAR(255) NOT NULL,
    tax_id          VARCHAR(100) UNIQUE,
    embedding       vector(768),
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Fuzzy-matching index for catching vendor typos (e.g., "Acme Corp" vs "ACME Crp")
CREATE INDEX IF NOT EXISTS idx_vendors_normalized_name_trgm
    ON clean_core.vendors USING gin (normalized_name gin_trgm_ops);

CREATE TABLE IF NOT EXISTS clean_core.invoices (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    raw_document_id     UUID NOT NULL REFERENCES raw_staging.raw_documents(id),
    vendor_id           UUID REFERENCES clean_core.vendors(id),
    invoice_number      VARCHAR(100) NOT NULL,
    po_number           VARCHAR(100),
    currency            CHAR(3) NOT NULL DEFAULT 'USD',
    total_amount        NUMERIC(12, 2) NOT NULL CHECK (total_amount >= 0),
    invoice_date        DATE NOT NULL,
    status              VARCHAR(50) NOT NULL DEFAULT 'CLEANSED'
                        CHECK (status IN ('CLEANSED', 'MATCHED', 'NEEDS_REVIEW', 'APPROVED', 'EXPORTED')),
    ai_confidence_score NUMERIC(4, 3) CHECK (ai_confidence_score BETWEEN 0.000 AND 1.000),
    created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (vendor_id, invoice_number)
);

-- Partial index: makes querying active exceptions instant for ops teams
CREATE INDEX IF NOT EXISTS idx_invoices_needs_review
    ON clean_core.invoices (created_at)
    WHERE status = 'NEEDS_REVIEW';

-- ==========================================
-- 3. AUDIT LOG: Append-only state history
-- ==========================================
CREATE TABLE IF NOT EXISTS audit_log.state_transitions (
    id              BIGSERIAL PRIMARY KEY,
    entity_type     VARCHAR(50) NOT NULL,
    entity_id       UUID NOT NULL,
    from_status     VARCHAR(50),
    to_status       VARCHAR(50) NOT NULL,
    changed_by      VARCHAR(100) NOT NULL,
    reason          TEXT,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);