export interface KitchenOrder {
  id: string;
  state: string;
  createdAt: string;
  acceptBy?: string | null;
}
const active = ['confirmed', 'accepted', 'preparing', 'ready'];
export function acceptanceSeconds(order: KitchenOrder, now: number): number {
  const deadline = Date.parse(order.acceptBy || '');
  return order.state === 'confirmed' && Number.isFinite(deadline)
    ? Math.max(0, Math.ceil((deadline - now) / 1000))
    : 0;
}
export function kitchenQueue<T extends KitchenOrder>(orders: T[], stage: string): T[] {
  const selected = orders.filter((item) =>
    stage === 'active'
      ? active.includes(item.state)
      : stage === 'history'
        ? !active.includes(item.state)
        : stage === 'preparing'
          ? ['accepted', 'preparing'].includes(item.state)
          : item.state === stage,
  );
  const age = (item: KitchenOrder) => Date.parse(item.createdAt) || 0;
  return selected.sort((a, b) => {
    if (stage === 'history') return age(b) - age(a);
    if (a.state === 'confirmed' && b.state !== 'confirmed') return -1;
    if (b.state === 'confirmed' && a.state !== 'confirmed') return 1;
    if (a.state === 'confirmed' && b.state === 'confirmed') {
      const deadline = (item: KitchenOrder) => Date.parse(item.acceptBy || '') || 0;
      return deadline(a) - deadline(b) || age(a) - age(b);
    }
    return age(a) - age(b);
  });
}
