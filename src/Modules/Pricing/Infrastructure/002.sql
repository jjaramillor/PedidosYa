CREATE INDEX ix_coupon_uses_coupon_customer ON pricing.coupon_uses(coupon_id,customer_id,released);
