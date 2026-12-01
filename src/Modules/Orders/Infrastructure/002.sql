CREATE INDEX ix_order_accepted_at ON orders.transitions(order_id,occurred_at) WHERE to_state='accepted';
