import os
from decimal import Decimal
from dotenv import load_dotenv
import psycopg

load_dotenv()

CONFIDENCE_THRESHOLD = 0.50


def get_connection():
    return psycopg.connect(
        host=os.getenv("DB_HOST", "localhost"),
        port=os.getenv("DB_PORT", "5433"),
        dbname=os.getenv("DB_NAME", "autoflow_db"),
        user=os.getenv("DB_USER", "autoflow"),
        password=os.getenv("DB_PASSWORD", "autoflow_dev_password"),
    )


def process_pending_documents():
    with get_connection() as conn:
        with conn.cursor() as cur:
            # 1. Grab pending Bronze records safely (SKIP LOCKED prevents double-processing)
            cur.execute("""
                SELECT id, idempotency_key, raw_payload
                FROM raw_staging.raw_documents
                WHERE status = 'RECEIVED'
                FOR UPDATE SKIP LOCKED
            """)
            pending_docs = cur.fetchall()

            if not pending_docs:
                print("No pending documents to process.")
                return

            for raw_id, idempotency_key, payload in pending_docs:
                raw_vendor = (payload.get("vendor") or "").strip()
                invoice_no = payload.get("invoice_no")
                total_amount = Decimal(str(payload.get("total", "0")))
                invoice_date = payload.get("date")

                # 2. Fuzzy-match the messy vendor name against clean_core.vendors using pg_trgm
                cur.execute("""
                    SELECT id, name, ROUND(similarity(normalized_name, lower(%s))::numeric, 3) AS score
                    FROM clean_core.vendors
                    WHERE normalized_name %% lower(%s)
                    ORDER BY score DESC
                    LIMIT 1
                """, (raw_vendor, raw_vendor))
                match = cur.fetchone()

                if match and float(match[2]) >= CONFIDENCE_THRESHOLD:
                    vendor_id, matched_name, score = match
                    invoice_status = "CLEANSED"
                    reason = f"Fuzzy-matched '{raw_vendor}' to '{matched_name}' (score={score})"
                else:
                    vendor_id = match[0] if match else None
                    score = match[2] if match else Decimal("0.000")
                    invoice_status = "NEEDS_REVIEW"
                    reason = f"Low confidence match for '{raw_vendor}' (score={score})"

                # 3. Insert into Silver layer (clean_core.invoices)
                cur.execute("""
                    INSERT INTO clean_core.invoices (
                        raw_document_id, vendor_id, invoice_number,
                        total_amount, invoice_date, status, ai_confidence_score
                    )
                    VALUES (%s, %s, %s, %s, %s, %s, %s)
                    ON CONFLICT (vendor_id, invoice_number) DO NOTHING
                    RETURNING id
                """, (
                    raw_id, vendor_id, invoice_no,
                    total_amount, invoice_date, invoice_status, score
                ))
                inserted = cur.fetchone()

                # 4. Write Gold layer audit trail (audit_log.state_transitions)
                if inserted:
                    invoice_id = inserted[0]
                    cur.execute("""
                        INSERT INTO audit_log.state_transitions (
                            entity_type, entity_id, from_status, to_status, changed_by, reason
                        )
                        VALUES ('INVOICE', %s, 'RECEIVED', %s, 'cleansing-worker', %s)
                    """, (invoice_id, invoice_status, reason))

                # 5. Mark the Bronze record as PROCESSED
                cur.execute("""
                    UPDATE raw_staging.raw_documents
                    SET status = 'CLEANSED'
                    WHERE id = %s
                """, (raw_id,))

                print(f"[OK] {idempotency_key} -> {invoice_status} | {reason}")

        # Commit all changes atomically
        conn.commit()


if __name__ == "__main__":
    process_pending_documents()