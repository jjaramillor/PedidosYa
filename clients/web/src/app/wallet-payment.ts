import { Component, Input, OnChanges, OnDestroy, inject, signal } from '@angular/core';
import { CommonModule } from '@angular/common';
import { FormsModule } from '@angular/forms';
import { Api } from './api';
import { manualState, canTransfer } from './manual-payment-controls';
@Component({
  selector: 'wallet-payment',
  imports: [CommonModule, FormsModule],
  template: ` <section aria-label="Pago de billetera">
    <h3>Pago Yape/Plin · verificación manual</h3>
    @if (error()) {
      <p role="alert">{{ error() }}</p>
    }
    <button [disabled]="busy()" (click)="load()">Actualizar pago pendiente</button>
    @if (data(); as detail) {
      <p>
        Estado: {{ stateLabel(detail.payment.state) }} · Total PEN
        {{ detail.payment.amount / 100 | number: '1.2-2' }}
      </p>
      @if (canPay()) {
        <p>
          Usa {{ detail.payment.method | uppercase }}. Titular de la plataforma:
          <strong>{{ detail.destination.holder }}</strong>
        </p>
        <p>
          Cuenta/número: {{ detail.destination.account }} · Límite para verificar:
          {{ detail.expiresAt | date: 'short' }}
        </p>
        @if (!imageFailed && !detail.customerReference) {
          <img
            [src]="detail.destination.qrUrl"
            alt="QR de la cuenta de la plataforma"
            style="max-width:260px;width:100%"
            (error)="imageFailed = true"
          />
        } @else if (imageFailed && !detail.customerReference) {
          <p>
            No se pudo cargar el QR. No transfieras si no puedes comprobar el destino; contacta con
            soporte.
          </p>
        }
        <p>
          Comprueba el titular antes de transferir el importe exacto. No vuelvas a pagar al
          actualizar o reabrir esta pantalla.
        </p>
        @if (!detail.customerReference) {
          <label>Referencia de tu operación<input maxlength="100" [(ngModel)]="reference" /></label>
          <button [disabled]="busy() || !reference.trim()" (click)="report()">
            Reportar transferencia realizada
          </button>
        } @else {
          <p>
            Referencia reportada: {{ detail.customerReference }}. Esperando verificación; no pagues
            otra vez.
          </p>
        }
        <p>
          Reportar la transferencia no confirma el abono. Un operador debe verificarlo antes de que
          el restaurante reciba el pedido.
        </p>
      } @else {
        <p>
          No realices otra transferencia. Si pagaste y está vencido/cancelado, contacta con soporte
          para revisar el abono y devolución.
        </p>
      }
    }
  </section>`,
})
export class WalletPayment implements OnChanges, OnDestroy {
  @Input({ required: true }) orderId = '';
  private api = inject(Api);
  data = signal<any>(null);
  busy = signal(false);
  error = signal('');
  reference = '';
  imageFailed = false;
  private generation = 0;
  private timer?: ReturnType<typeof setInterval>;
  ngOnChanges() {
    this.generation++;
    this.data.set(null);
    this.reference = '';
    this.imageFailed = false;
    clearInterval(this.timer);
    void this.load();
    this.timer = setInterval(() => {
      if (!document.hidden) void this.load();
    }, 10000);
  }
  ngOnDestroy() {
    this.generation++;
    clearInterval(this.timer);
  }
  canPay() {
    return canTransfer(this.data(), this.api.serverNow());
  }
  readonly stateLabel = manualState;
  async load() {
    if (this.busy()) return;
    const version = this.generation;
    const id = this.orderId;
    this.busy.set(true);
    try {
      const value = await this.api.call('/orders/' + id + '/manual-payment');
      if (version === this.generation) {
        this.data.set(value);
        this.error.set('');
      }
    } catch {
      if (version === this.generation) {
        this.data.set(null);
        this.error.set(
          'El pago todavía no está disponible o no hay conexión. Actualiza antes de transferir.',
        );
      }
    } finally {
      this.busy.set(false);
    }
  }
  async report() {
    if (this.busy()) return;
    this.busy.set(true);
    this.error.set('');
    let failure = '';
    try {
      await this.api.call(
        '/orders/' + this.orderId + '/manual-payment/report',
        'PUT',
        { message: this.reference },
        false,
      );
    } catch (e) {
      failure = e instanceof Error ? e.message : 'No se pudo confirmar el reporte.';
    } finally {
      this.busy.set(false);
    }
    await this.load();
    if (failure) this.error.set(failure);
  }
}
