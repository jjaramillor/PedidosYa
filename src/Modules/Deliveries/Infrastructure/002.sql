CREATE INDEX ix_delivery_history ON deliveries.deliveries(courier_id,updated_at DESC,order_id DESC) WHERE state IN('delivered','returned','cancelled');
