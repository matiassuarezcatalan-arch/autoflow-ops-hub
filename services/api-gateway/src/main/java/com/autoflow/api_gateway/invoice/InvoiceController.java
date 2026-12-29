package com.autoflow.api_gateway.invoice;

import jakarta.validation.Valid;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.web.bind.annotation.*;

import java.util.Map;

@RestController
@RequestMapping("/api/v1/invoices")
public class InvoiceController {

    private final JdbcTemplate jdbcTemplate;

    public InvoiceController(JdbcTemplate jdbcTemplate) {
        this.jdbcTemplate = jdbcTemplate;
    }

    @PostMapping
    public ResponseEntity<Map<String, String>> ingestInvoice(
            @Valid @RequestBody InvoiceIngestRequest request) {

        String sql = """
            INSERT INTO raw_staging.raw_documents (idempotency_key, source_system, raw_payload)
            VALUES (?, ?, ?::jsonb)
            ON CONFLICT (idempotency_key) DO NOTHING
            """;

        int rowsInserted = jdbcTemplate.update(
            sql,
            request.idempotencyKey(),
            request.sourceSystem(),
            request.payload().toString()
        );

        if (rowsInserted == 0) {
            return ResponseEntity.ok(Map.of(
                "status", "DUPLICATE_IGNORED",
                "idempotencyKey", request.idempotencyKey()
            ));
        }

        return ResponseEntity.status(HttpStatus.ACCEPTED).body(Map.of(
            "status", "RECEIVED",
            "idempotencyKey", request.idempotencyKey()
        ));
    }
}
