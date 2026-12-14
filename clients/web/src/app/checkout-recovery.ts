export type PendingCheckout = { operationId: string; quoteId: string; method: string };
export function saveCheckout(storage: Storage, user: string, intent: PendingCheckout) {
  if (!user || !['yape', 'plin', 'cash'].includes(intent.method))
    throw new Error('No se puede guardar esta solicitud de compra.');
  storage.setItem(
    'delivery.checkout.' + user,
    JSON.stringify({
      operationId: intent.operationId,
      quoteId: intent.quoteId,
      method: intent.method,
    }),
  );
}
export function readCheckout(storage: Storage, user: string): PendingCheckout | null {
  try {
    const value = JSON.parse(storage.getItem('delivery.checkout.' + user) || 'null');
    return value &&
      typeof value.operationId === 'string' &&
      typeof value.quoteId === 'string' &&
      ['yape', 'plin', 'cash'].includes(value.method)
      ? value
      : null;
  } catch {
    return null;
  }
}
export function clearCheckout(storage: Storage, user: string) {
  storage.removeItem('delivery.checkout.' + user);
}
