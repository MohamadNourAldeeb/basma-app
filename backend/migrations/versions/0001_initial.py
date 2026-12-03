"""initial schema

Revision ID: 0001
Revises:
"""
from alembic import op

revision = "0001"
down_revision = None
branch_labels = None
depends_on = None

UPGRADE = r"""
CREATE EXTENSION IF NOT EXISTS vector;

CREATE TABLE users (
    id uuid PRIMARY KEY,
    username varchar(64) NOT NULL,
    full_name varchar(120) NOT NULL,
    role varchar(16) NOT NULL CHECK (role IN ('admin', 'searcher')),
    password_hash text NOT NULL,
    is_active boolean NOT NULL DEFAULT true,
    token_version integer NOT NULL DEFAULT 0,
    created_at timestamptz NOT NULL DEFAULT now(),
    last_login_at timestamptz,
    CONSTRAINT users_username_format CHECK (username ~ '^[a-z0-9._-]{3,64}$')
);
CREATE UNIQUE INDEX users_username_key ON users (lower(username));

CREATE TABLE refresh_tokens (
    id uuid PRIMARY KEY,
    user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    family_id uuid NOT NULL,
    token_hash varchar(64) NOT NULL UNIQUE,
    expires_at timestamptz NOT NULL,
    revoked_at timestamptz,
    created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX refresh_tokens_user_idx ON refresh_tokens (user_id);
CREATE INDEX refresh_tokens_family_idx ON refresh_tokens (family_id);

CREATE TABLE groups (
    id uuid PRIMARY KEY,
    name varchar(80) NOT NULL CHECK (length(btrim(name)) > 0),
    created_at timestamptz NOT NULL DEFAULT now()
);
CREATE UNIQUE INDEX groups_name_key ON groups (lower(name));

CREATE TABLE persons (
    id uuid PRIMARY KEY,
    full_name varchar(120) NOT NULL CHECK (length(btrim(full_name)) > 0),
    code varchar(40) NOT NULL CHECK (length(btrim(code)) > 0),
    group_id uuid REFERENCES groups(id) ON DELETE SET NULL,
    birth_date date,
    phone varchar(32),
    notes text CHECK (notes IS NULL OR length(notes) <= 2000),
    match_count integer NOT NULL DEFAULT 0 CHECK (match_count >= 0),
    last_matched_at timestamptz,
    created_by uuid REFERENCES users(id) ON DELETE SET NULL,
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE UNIQUE INDEX persons_code_key ON persons (lower(code));
CREATE INDEX persons_group_idx ON persons (group_id);
CREATE INDEX persons_name_idx ON persons (lower(full_name) text_pattern_ops);

CREATE TABLE photos (
    id uuid PRIMARY KEY,
    person_id uuid NOT NULL REFERENCES persons(id) ON DELETE CASCADE,
    file_name varchar(80) NOT NULL UNIQUE,
    embedding vector(512) NOT NULL,
    det_score real NOT NULL,
    face_px integer NOT NULL,
    sharpness real NOT NULL,
    model_name varchar(40) NOT NULL,
    created_by uuid REFERENCES users(id) ON DELETE SET NULL,
    created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX photos_person_idx ON photos (person_id);
CREATE INDEX photos_embedding_hnsw ON photos USING hnsw (embedding vector_cosine_ops) WITH (m = 16, ef_construction = 128);

CREATE TABLE searches (
    id uuid PRIMARY KEY,
    user_id uuid NOT NULL REFERENCES users(id) ON DELETE RESTRICT,
    status varchar(16) NOT NULL CHECK (status IN ('match', 'possible', 'no_match')),
    similarity double precision,
    person_id uuid REFERENCES persons(id) ON DELETE SET NULL,
    photo_id uuid REFERENCES photos(id) ON DELETE SET NULL,
    group_id uuid REFERENCES groups(id) ON DELETE SET NULL,
    elapsed_ms integer NOT NULL,
    feedback boolean,
    created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX searches_user_created_idx ON searches (user_id, created_at DESC);
CREATE INDEX searches_created_idx ON searches (created_at);

CREATE TABLE audit_log (
    id uuid PRIMARY KEY,
    created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    actor_id uuid REFERENCES users(id) ON DELETE RESTRICT,
    type varchar(32) NOT NULL,
    summary varchar(600) NOT NULL,
    search_id uuid,
    similarity double precision,
    status varchar(16),
    ip varchar(64)
);
CREATE INDEX audit_created_idx ON audit_log (created_at DESC);
CREATE INDEX audit_actor_idx ON audit_log (actor_id, created_at DESC);
CREATE INDEX audit_type_idx ON audit_log (type, created_at DESC);

-- The audit log is append-only: refuse UPDATE, DELETE and TRUNCATE at the database level.
CREATE FUNCTION audit_log_block_change() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    RAISE EXCEPTION 'audit_log is append-only';
END;
$$;
CREATE TRIGGER audit_log_no_update BEFORE UPDATE OR DELETE ON audit_log
    FOR EACH ROW EXECUTE FUNCTION audit_log_block_change();
CREATE TRIGGER audit_log_no_truncate BEFORE TRUNCATE ON audit_log
    FOR EACH STATEMENT EXECUTE FUNCTION audit_log_block_change();

CREATE TABLE app_settings (
    key varchar(64) PRIMARY KEY,
    value jsonb NOT NULL,
    updated_at timestamptz NOT NULL DEFAULT now()
);
"""

DOWNGRADE = r"""
DROP TABLE IF EXISTS app_settings;
DROP TABLE IF EXISTS audit_log;
DROP FUNCTION IF EXISTS audit_log_block_change();
DROP TABLE IF EXISTS searches;
DROP TABLE IF EXISTS photos;
DROP TABLE IF EXISTS persons;
DROP TABLE IF EXISTS groups;
DROP TABLE IF EXISTS refresh_tokens;
DROP TABLE IF EXISTS users;
"""


def upgrade() -> None:
    op.execute(UPGRADE)


def downgrade() -> None:
    op.execute(DOWNGRADE)
