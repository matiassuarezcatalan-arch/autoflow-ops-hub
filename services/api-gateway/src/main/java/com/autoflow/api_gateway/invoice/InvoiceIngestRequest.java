package com.autoflow.api_gateway.invoice;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import tools.jackson.databind.JsonNode;

public record InvoiceIngestRequest(
    @NotBlank(message = "idempotencyKey is required")
    String idempotencyKey,

    @NotBlank(message = "sourceSystem is required")
    String sourceSystem,

    @NotNull(message = "payload is required")
    JsonNode payload
) {}