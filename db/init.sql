-- Enable fuzzy text matching and vector embeddings
CREATE EXTENSION IF NOT EXISTS pg_trgm;
CREATE EXTENSION IF NOT EXISTS vector;

-- Create the 3-layer medallion schemas
CREATE SCHEMA IF NOT EXISTS raw_staging;
CREATE SCHEMA IF NOT EXISTS clean_core;
CREATE SCHEMA IF NOT EXISTS audit_log;