CREATE TABLE dispatch.branch_policies(
 branch_id uuid PRIMARY KEY,
 policy jsonb NOT NULL,
 updated_at timestamptz NOT NULL DEFAULT now()
);
