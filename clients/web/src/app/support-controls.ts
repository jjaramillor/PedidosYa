export const caseLabels: Record<string, string> = {
  open: 'Abierto',
  investigating: 'En investigación',
  resolved: 'Resuelto',
  closed: 'Cerrado',
};
export function supportQueue(
  rows: any[],
  state: string,
  assignee: string,
  text: string,
  me: string,
  now: number,
) {
  const query = text.trim().toLocaleLowerCase('es');
  const active = (r: any) => ['open', 'investigating'].includes(r.state);
  return rows
    .filter(
      (r) =>
        (state === 'all' ||
          (state === 'active'
            ? active(r)
            : state === 'overdue'
              ? active(r) && Date.parse(r.dueAt) < now
              : r.state === state)) &&
        (assignee === 'all' || (assignee === 'mine' ? r.assignedTo === me : !r.assignedTo)) &&
        (!query || `${r.subject} ${r.orderId}`.toLocaleLowerCase('es').includes(query)),
    )
    .sort(
      (a, b) =>
        Number(active(b)) - Number(active(a)) ||
        Date.parse(a.dueAt) - Date.parse(b.dueAt) ||
        a.id.localeCompare(b.id),
    );
}
export class SupportReplyIntent {
  private value?: { caseId: string; message: string; id: string };
  constructor(private uuid: () => string) {}
  operation(caseId: string, message: string) {
    const trimmed = message.trim();
    if (!trimmed || trimmed.length > 3000)
      throw new Error('Escribe un mensaje de hasta 3000 caracteres.');
    if (!this.value || this.value.caseId !== caseId || this.value.message !== trimmed)
      this.value = { caseId, message: trimmed, id: this.uuid() };
    return this.value;
  }
  complete() {
    this.value = undefined;
  }
}
