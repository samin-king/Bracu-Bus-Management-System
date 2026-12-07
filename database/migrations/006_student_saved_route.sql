CREATE TABLE student_saved_routes (
 student_id BIGINT PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
 variant_id BIGINT NOT NULL REFERENCES transport_variants(id) ON DELETE CASCADE,
 updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
