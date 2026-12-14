export function manualState(state: string) {
  return (
    (
      {
        awaiting_verification: 'Pendiente de verificación',
        captured: 'Pago verificado',
        refund_pending: 'Devolución pendiente',
        refunded: 'Devuelto',
        cancelled: 'Cancelado',
        expired: 'Vencido',
        rejected: 'Rechazado',
      } as Record<string, string>
    )[state] || state
  );
}
export function canTransfer(data: any, now: number) {
  return (
    data?.orderState === 'payment_pending' &&
    data?.payment?.state === 'awaiting_verification' &&
    Date.parse(data.expiresAt) > now
  );
}
