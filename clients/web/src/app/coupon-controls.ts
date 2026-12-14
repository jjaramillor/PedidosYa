export function localCouponDate(value: string) {
  const date = new Date(value);
  return new Date(date.getTime() - date.getTimezoneOffset() * 60000).toISOString().slice(0, 23);
}
export function couponStatus(item: any, now: number) {
  if (!item.active) return 'Pausado';
  if (Date.parse(item.startsAt) > now) return 'Programado';
  if (Date.parse(item.endsAt) <= now) return 'Vencido';
  if (item.remaining <= 0) return 'Agotado';
  return 'Vigente';
}
export function couponPayload(draft: any, reason: string) {
  const starts = new Date(draft.startsAt),
    ends = new Date(draft.endsAt);
  if (
    !draft.code.trim() ||
    draft.code.trim().length > 30 ||
    !Number.isFinite(starts.getTime()) ||
    !Number.isFinite(ends.getTime()) ||
    ends <= starts ||
    !Number.isFinite(draft.minimumOrder) ||
    draft.minimumOrder < 0 ||
    !Number.isFinite(draft.maximumDiscount) ||
    draft.maximumDiscount < 0.01 ||
    !Number.isFinite(draft.discountPercent) ||
    draft.discountPercent < 0.01 ||
    draft.discountPercent > 100 ||
    !Number.isInteger(draft.totalLimit) ||
    draft.totalLimit < 1 ||
    !Number.isInteger(draft.perCustomerLimit) ||
    draft.perCustomerLimit < 1 ||
    !reason.trim() ||
    reason.trim().length > 500
  )
    throw new Error('Revisa código, fechas, importes, límites y motivo del cupón.');
  return {
    code: draft.code.trim().toUpperCase(),
    branchId: draft.branchId || null,
    startsAt: starts.toISOString(),
    endsAt: ends.toISOString(),
    minimumOrder: Math.round(draft.minimumOrder * 100),
    discountBasisPoints: Math.round(draft.discountPercent * 100),
    maximumDiscount: Math.round(draft.maximumDiscount * 100),
    totalLimit: draft.totalLimit,
    perCustomerLimit: draft.perCustomerLimit,
    merchantFunded: draft.merchantFunded,
    active: draft.active,
    reason: reason.trim(),
  };
}
