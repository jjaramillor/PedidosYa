CREATE TABLE support.history(id uuid PRIMARY KEY,case_id uuid NOT NULL REFERENCES support.cases(id),actor_id uuid NOT NULL,kind text NOT NULL,detail text NOT NULL,created_at timestamptz NOT NULL DEFAULT now());
CREATE INDEX ix_support_history_case ON support.history(case_id,created_at DESC,id DESC);
