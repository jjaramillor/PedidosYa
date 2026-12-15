import { Component, OnInit, inject, signal } from '@angular/core';
import { CommonModule } from '@angular/common';
import { Api } from './api';

@Component({
  selector: 'operational-status',
  imports: [CommonModule],
  template: `<section aria-label="Estado operativo">
    <h3>Estado operativo</h3>
    <p>Consulta de colas. No confirma entrega de correos ni disponibilidad bancaria.</p>
    <button [disabled]="busy()" (click)="load()">
      {{ busy() ? 'Consultando…' : 'Actualizar estado' }}
    </button>
    @if (error()) {
      <p role="alert">{{ error() }}</p>
    }
    @if (data(); as status) {
      <p>
        Consulta: {{ status.observedAt | date: 'medium' }} · Trabajador
        {{ status.workerEnabled ? 'habilitado en configuración' : 'deshabilitado' }}.
      </p>
      <p>
        Habilitado no acredita que el proceso esté funcionando. Actualiza para observar evolución.
      </p>
      @if (status.attention.length) {
        <ul aria-label="Requiere atención">
          @for (code of status.attention; track code) {
            <li>{{ label(code) }}</li>
          }
        </ul>
      } @else {
        <p role="status">
          Sin señales de atención en esta consulta. No equivale a aceptación del piloto.
        </p>
      }
      <dl>
        <dt>Mensajes pendientes (incluye agotados)</dt>
        <dd>{{ status.outbox.pending }}</dd>
        <dt>Listos para intentar</dt>
        <dd>{{ status.outbox.due }}</dd>
        <dt>Con reintentos (1–9)</dt>
        <dd>{{ status.outbox.retrying }}</dd>
        <dt>Intentos agotados (10 o más)</dt>
        <dd>{{ status.outbox.exhausted }}</dd>
        <dt>Antigüedad del mensaje pendiente más antiguo</dt>
        <dd>{{ status.outbox.oldestPendingSeconds }} segundos</dd>
        <dt>Umbral de aviso de cola</dt>
        <dd>{{ status.backlogWarningSeconds }} segundos</dd>
        <dt>Billeteras por verificar</dt>
        <dd>{{ status.manualPayments.awaitingVerification }}</dd>
        <dt>Plazo vencido aún sin procesar</dt>
        <dd>{{ status.manualPayments.overdue }}</dd>
        <dt>Devoluciones pendientes</dt>
        <dd>{{ status.manualPayments.refundPending }}</dd>
      </dl>
      <p>
        Para devoluciones y revisión de abonos, acudir a Finanzas. No reenvíes OTP ni repitas cobros
        para desbloquear una cola.
      </p>
    }
  </section>`,
})
export class OperationalStatus implements OnInit {
  private api = inject(Api);
  busy = signal(false);
  error = signal('');
  data = signal<any>(null);
  private labels: Record<string, string> = {
    worker_disabled: 'El trabajador está deshabilitado: no avanzan las colas automáticamente.',
    outbox_exhausted: 'Hay mensajes con intentos agotados. Requieren diagnóstico técnico.',
    outbox_backlog: 'Hay mensajes que superan el umbral de espera configurado.',
    manual_expiry_overdue: 'Hay pagos vencidos cuyo vencimiento aún no ha sido procesado.',
    manual_refund_pending:
      'Hay abonos que requieren una devolución real y su registro en Finanzas.',
  };
  label(code: string) {
    return this.labels[code] || 'Revisar estado operativo.';
  }
  ngOnInit() {
    void this.load();
  }
  async load() {
    if (this.busy()) return;
    this.busy.set(true);
    this.error.set('');
    this.data.set(null);
    try {
      this.data.set(await this.api.call('/admin/operations/status'));
    } catch {
      this.error.set('No se pudo consultar el estado. No hay datos actuales; vuelve a intentar.');
    } finally {
      this.busy.set(false);
    }
  }
}
