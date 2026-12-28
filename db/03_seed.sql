-- 1. Seed a few known, clean vendors into clean_core
INSERT INTO clean_core.vendors (name, normalized_name, tax_id)
VALUES
    ('Acme Supply Corp.', 'acme supply corp', 'TAX-1001'),
    ('Northstar Logistics Ltd.', 'northstar logistics ltd', 'TAX-2002'),
    ('Summit Industrial Parts', 'summit industrial parts', 'TAX-3003')
ON CONFLICT (tax_id) DO NOTHING;

-- 2. Simulate a messy incoming webhook payload with a typo ("Acme Suply Crp")
INSERT INTO raw_staging.raw_documents (idempotency_key, source_system, raw_payload)
VALUES (
    'webhook-acme-inv-9001',
    'vendor_email_webhook',
    '{
        "vendor": "Acme Suply Crp",
        "invoice_no": "INV-9001",
        "total": "1450.00",
        "date": "2026-12-28"
    }'::jsonb
)
ON CONFLICT (idempotency_key) DO NOTHING;