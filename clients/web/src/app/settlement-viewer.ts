import { Component, Input, OnChanges, OnDestroy, inject, signal } from '@angular/core';
import { CommonModule } from '@angular/common';
import { Api } from './api';

@Component({
  selector: 'settlement-viewer',
  imports: [CommonModule],
  template: `
    <section aria-label="Detalle de liquidación">
      <h3>Detalle de liquidación</h3>
      @if (error()) {
        <p role="alert">{{ error() }}</p>
      }
      @if (busy()) {
        <p role="status">Cargando movimientos…</p>
      }
      @if (data(); as detail) {
        <p>Código: {{ detail.settlement.id }}</p>
        <p>
          Importe liquidado:
          <strong>{{ money(detail.settlement.amount, detail.settlement.currency) }}</strong>
        </p>
        <p>Cierre: {{ detail.settlement.closedAt | date: 'dd/MM/yyyy HH:mm' }}</p>
        <p>
          {{ detail.settlement.paidAt ? 'Pago registrado' : 'Sin registro de pago' }}
          @if (detail.settlement.paidAt) {
            · {{ detail.settlement.paidAt | date: 'dd/MM/yyyy HH:mm' }}
          }
        </p>
        @if (detail.settlement.externalReference) {
          <p>Referencia: {{ detail.settlement.externalReference }}</p>
        }
        <p>El registro de pago no verifica una transferencia bancaria.</p>
        <p [class.mismatch]="!detail.consistent">
          {{
            detail.consistent
              ? 'La suma de movimientos coincide con el importe liquidado.'
              : 'La suma no coincide. Requiere revisión de Finanzas.'
          }}
          Total: {{ money(detail.movementTotal, detail.settlement.currency) }}
        </p>
        <p>{{ rows().length }} de {{ detail.movementCount }} movimientos</p>
        @for (row of rows(); track row.id) {
          <article>
            <strong
              >{{ kindLabel(row.kind) }} ·
              {{ money(row.amount, detail.settlement.currency) }}</strong
            >
            <p>
              {{ row.at | date: 'dd/MM/yyyy HH:mm' }}
              @if (row.orderId !== emptyId) {
                · Pedido #{{ row.orderId.slice(0, 8) }}
              }
            </p>
          </article>
        }
        @if (detail.nextCursor) {
          <button [disabled]="busy()" (click)="load(true)">Ver más movimientos</button>
        }
      }
      <button [disabled]="busy()" (click)="load(false)">Actualizar detalle</button>
    </section>
  `,
  styles: [
    `
      section {
        border: 1px solid #d8e0da;
        border-radius: 12px;
        padding: 20px;
        margin: 16px 0;
        overflow-wrap: anywhere;
      }
      article {
        border-bottom: 1px solid #d8e0da;
        padding: 12px 0;
      }
      .mismatch,
      [role='alert'] {
        color: #9d351e;
      }
      button {
        font: inherit;
        padding: 10px 16px;
        border: 1px solid #bccbc2;
        border-radius: 10px;
        background: white;
        color: #203c32;
        margin: 8px 8px 0 0;
        cursor: pointer;
      }
      button:disabled {
        opacity: 0.5;
      }
      button:focus-visible {
        outline: 3px solid #c75b35;
        outline-offset: 3px;
      }
    `,
  ],
})
export class SettlementViewer implements OnChanges, OnDestroy {
  @Input({ required: true }) settlementId = '';
  private api = inject(Api);
  private generation = 0;
  private destroyed = false;
  readonly emptyId = '00000000-0000-0000-0000-000000000000';
  data = signal<any>(null);
  rows = signal<any[]>([]);
  busy = signal(false);
  error = signal('');
  ngOnChanges() {
    this.generation++;
    this.data.set(null);
    this.rows.set([]);
    this.busy.set(false);
    void this.load(false);
  }
  ngOnDestroy() {
    this.destroyed = true;
    this.generation++;
  }
  money(amount: number, currency: string) {
    return new Intl.NumberFormat('es-PE', { style: 'currency', currency }).format(amount / 100);
  }
  kindLabel(kind: string) {
    return (
      (
        {
          delivery: 'Ganancia de entrega',
          capture: 'Efectivo recibido',
          refund: 'Devolución',
          incentive: 'Incentivo',
          'cash-collection': 'Rendición de efectivo',
        } as Record<string, string>
      )[kind] || kind
    );
  }
  async load(more: boolean) {
    if (this.busy() || !this.settlementId || this.destroyed) return;
    const generation = this.generation;
    const cursor = more ? this.data()?.nextCursor : null;
    if (more && !cursor) return;
    this.busy.set(true);
    this.error.set('');
    try {
      const detail = await this.api.call(
        '/settlements/' + this.settlementId + '?limit=50' + (cursor ? '&after=' + cursor : ''),
      );
      if (this.destroyed || generation !== this.generation) return;
      this.rows.set(more ? [...this.rows(), ...detail.movements] : detail.movements);
      this.data.set(detail);
    } catch {
      if (!this.destroyed && generation === this.generation)
        this.error.set('No pudimos cargar la liquidación. Reintenta.');
    } finally {
      if (!this.destroyed && generation === this.generation) this.busy.set(false);
    }
  }
}
