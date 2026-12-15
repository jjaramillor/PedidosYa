import { Component, OnInit, inject, signal } from '@angular/core';
import { CommonModule } from '@angular/common';
import { FormsModule } from '@angular/forms';
import { Api } from './api';
import { manualState } from './manual-payment-controls';
@Component({
  selector: 'wallet-admin',
  imports: [CommonModule, FormsModule],
  template: ` <section aria-label="Pagos manuales de billetera">
    <h3>Yape y Plin · cobro de la plataforma</h3>
    <p>
      Configura la cuenta y una URL HTTPS de su QR cuando estén disponibles. Sin configurar
      permanecen deshabilitados. Verifica que el QR recibe pagos desde ambas billeteras antes de
      habilitarlas.
    </p>
    @if (error()) {
      <p role="alert">{{ error() }}</p>
    }
    @if (notice()) {
      <p role="status">{{ notice() }}</p>
    }
    <label
      >Motivo de configuración o revisión<input
        maxlength="500"
        [(ngModel)]="reason"
        [disabled]="busy()"
    /></label>
    @for (wallet of wallets(); track wallet.method) {
      <details>
        <summary>Configurar {{ wallet.method | uppercase }}</summary>
        <label>Titular de la plataforma<input [(ngModel)]="wallet.holder" maxlength="200" /></label>
        <label
          >Cuenta o número receptor<input [(ngModel)]="wallet.account" maxlength="100"
        /></label>
        <label>URL HTTPS del QR<input type="url" [(ngModel)]="wallet.qrUrl" /></label>
        <label
          >Minutos para verificación<input
            type="number"
            min="5"
            max="60"
            [(ngModel)]="wallet.minutes"
        /></label>
        <label
          ><input type="checkbox" [(ngModel)]="wallet.enabled" />Habilitado con datos
          verificados</label
        >
        <button [disabled]="busy() || !reason.trim()" (click)="run(save.bind(this, wallet))">
          Guardar {{ wallet.method }}
        </button>
      </details>
    }
    <button [disabled]="busy()" (click)="run(load.bind(this))">Actualizar pagos manuales</button>
    <label>Buscar un pedido por su ID<input [(ngModel)]="lookupId" /></label
    ><button
      [disabled]="busy() || !lookupId.trim()"
      (click)="run(open.bind(this, lookupId.trim()))"
    >
      Consultar pago del pedido
    </button>
    <fieldset [disabled]="busy()">
      <legend>Buscar pagos</legend>
      <label
        >Estado<select [(ngModel)]="queueState">
          <option value="">Por atender e incidencias</option>
          <option value="awaiting_verification">Por verificar</option>
          <option value="refund_pending">Por devolver</option>
          <option value="expired">Vencidos</option>
          <option value="cancelled">Cancelados</option>
          <option value="rejected">Rechazados</option>
          <option value="captured">Abonos registrados</option>
          <option value="refunded">Devueltos</option>
        </select></label
      >
      <label
        >Billetera<select [(ngModel)]="queueMethod">
          <option value="">Ambas</option>
          <option value="yape">Yape</option>
          <option value="plin">Plin</option>
        </select></label
      >
      <label
        ><input type="checkbox" [(ngModel)]="reportedOnly" />Solo con referencia del cliente</label
      >
      <button (click)="run(search.bind(this))">Aplicar filtros</button>
    </fieldset>
    <p role="status">
      {{ total() }} resultados · Página {{ page() }}. Primero devoluciones y luego pagos por vencer.
      La referencia del cliente no acredita un abono.
    </p>
    @if (queueError()) {
      <p role="alert">No se pudo actualizar la cola. Vuelve a consultar antes de continuar.</p>
    }
    @for (row of queue(); track row.orderId) {
      <p>
        {{ row.method | uppercase }} · {{ stateLabel(row.state) }} · PEN
        {{ row.amount / 100 | number: '1.2-2' }} · Vence {{ row.expiresAt | date: 'short' }} ·
        Referencia del cliente: {{ row.customerReference || 'Sin reporte' }}
        <button [disabled]="busy()" (click)="run(open.bind(this, row.orderId))">
          Revisar {{ row.orderId }}
        </button>
      </p>
    }
    @if (!busy() && !queueError() && queue().length === 0) {
      <p>No hay pagos para esta consulta.</p>
    }
    <button [disabled]="busy() || page() <= 1" (click)="run(previous.bind(this))">Anterior</button>
    <button [disabled]="busy() || page() * 50 >= total()" (click)="run(next.bind(this))">
      Siguiente
    </button>
    @if (detail(); as data) {
      <section class="panel">
        <h4>Pedido {{ data.payment.orderId }}</h4>
        <p>
          {{ data.payment.method | uppercase }} · {{ stateLabel(data.payment.state) }} · Total PEN
          {{ data.payment.amount / 100 | number: '1.2-2' }}
        </p>
        <p>
          Cuenta mostrada al cliente: {{ data.destination.holder }} · {{ data.destination.account }}
        </p>
        <p>
          Abono registrado: {{ data.reference || 'Sin referencia verificada' }} · Recibido
          {{ data.payment.captured / 100 | number: '1.2-2' }} · Devuelto
          {{ data.payment.refunded / 100 | number: '1.2-2' }}
        </p>
        <p>
          Referencia reportada por el cliente (sin verificar):
          {{ data.customerReference || 'No reportada' }}
        </p>
        <label
          >Referencia real del abono o devolución<input [(ngModel)]="reference" maxlength="100"
        /></label>
        <label
          >Importe comprobado (PEN)<input type="number" min="0.01" step="0.01" [(ngModel)]="amount"
        /></label>
        <label
          ><input type="checkbox" [(ngModel)]="verified" />He comprobado la operación en la cuenta
          de la plataforma</label
        >
        @if (!data.reference) {
          <p>Registrar un abono vencido/cancelado no reabre la compra: queda por devolver.</p>
          <button
            [disabled]="busy() || !verified || !reference.trim() || !reason.trim()"
            (click)="run(review.bind(this, true))"
          >
            Registrar abono real
          </button>
          <button [disabled]="busy() || !reason.trim()" (click)="run(review.bind(this, false))">
            Rechazar: no se recibió el abono
          </button>
        }
        @if (data.payment.captured > data.payment.refunded) {
          <p>
            La devolución se hace fuera de esta aplicación. Este botón registra una transferencia ya
            realizada; no envía dinero.
          </p>
          <button
            [disabled]="busy() || !verified || !reference.trim() || !reason.trim()"
            (click)="run(refund.bind(this))"
          >
            Registrar devolución realizada
          </button>
        }
      </section>
    }
  </section>`,
  styleUrl: './app.css',
})
export class WalletAdmin implements OnInit {
  readonly stateLabel = manualState;
  lookupId = '';
  private api = inject(Api);
  wallets = signal<any[]>([]);
  queue = signal<any[]>([]);
  total = signal(0);
  page = signal(1);
  queueError = signal(false);
  queueState = '';
  queueMethod = '';
  reportedOnly = false;
  private applied = { state: '', method: '', reportedOnly: false };
  detail = signal<any>(null);
  busy = signal(false);
  error = signal('');
  notice = signal('');
  reason = '';
  reference = '';
  amount = 0;
  verified = false;
  private refundIntent?: { key: string; id: string };
  ngOnInit() {
    void this.run(this.load.bind(this));
  }
  async run(action: () => Promise<void>) {
    if (this.busy()) return;
    this.busy.set(true);
    this.error.set('');
    this.notice.set('');
    try {
      await action();
    } catch (e) {
      this.error.set(
        e instanceof Error ? e.message : 'No se pudo confirmar. Actualiza antes de continuar.',
      );
    } finally {
      this.busy.set(false);
    }
  }
  async load() {
    const [wallets] = await Promise.all([
      this.api.call<any[]>('/admin/payments/wallets'),
      this.loadQueue(this.page()),
    ]);
    this.wallets.set(wallets);
  }
  async search() {
    this.applied = {
      state: this.queueState,
      method: this.queueMethod,
      reportedOnly: this.reportedOnly,
    };
    await this.loadQueue(1);
  }
  async previous() {
    await this.loadQueue(this.page() - 1);
  }
  async next() {
    await this.loadQueue(this.page() + 1);
  }
  async loadQueue(page: number) {
    this.queue.set([]);
    this.total.set(0);
    this.queueError.set(false);
    try {
      const query = new URLSearchParams({
        ...this.applied,
        reportedOnly: String(this.applied.reportedOnly),
        page: String(page),
        pageSize: '50',
      });
      const result = await this.api.call('/admin/payments/manual/queue?' + query);
      // A concurrent review may have removed the final row on this page.
      if (page > 1 && !result.rows.length && result.total > 0) {
        await this.loadQueue(Math.ceil(result.total / 50));
        return;
      }
      this.page.set(result.total ? page : 1);
      this.total.set(result.total);
      this.queue.set(result.rows);
    } catch (e) {
      this.queueError.set(true);
      throw e;
    }
  }
  async save(wallet: any) {
    await this.api.call(
      '/admin/payments/wallets/' + wallet.method,
      'PUT',
      { ...wallet, reason: this.reason },
      false,
    );
    await this.load();
    this.notice.set('Configuración guardada; los pedidos previos conservan su destino.');
  }
  async open(id: string) {
    this.detail.set(null);
    this.reference = '';
    this.verified = false;
    this.refundIntent = undefined;
    const data = await this.api.call('/orders/' + id + '/manual-payment');
    this.detail.set(data);
    this.amount = data.payment.amount / 100;
  }
  async review(accepted: boolean) {
    const id = this.detail().payment.orderId;
    await this.api.call(
      '/admin/orders/' + id + '/manual-payment',
      'POST',
      {
        accepted,
        amount: Math.round(this.amount * 100),
        reference: this.reference,
        reason: this.reason,
      },
      false,
    );
    this.verified = false;
    await this.load();
    this.detail.set(await this.api.call('/orders/' + id + '/manual-payment'));
    this.notice.set('Revisión registrada. El estado del pedido se actualiza de forma asíncrona.');
  }
  async refund() {
    const id = this.detail().payment.orderId;
    const body = {
      amount: Math.round(this.amount * 100),
      reference: this.reference.trim(),
      reason: this.reason.trim(),
    };
    const key = JSON.stringify([id, body]);
    if (this.refundIntent?.key !== key) this.refundIntent = { key, id: crypto.randomUUID() };
    await this.api.call(
      '/admin/orders/' + id + '/manual-refunds',
      'POST',
      { ...body, operationId: this.refundIntent.id },
      false,
    );
    this.refundIntent = undefined;
    this.verified = false;
    await this.load();
    this.detail.set(await this.api.call('/orders/' + id + '/manual-payment'));
    this.notice.set('Devolución realizada registrada.');
  }
}
