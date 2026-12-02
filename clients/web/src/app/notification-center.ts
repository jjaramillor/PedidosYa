import { CommonModule } from '@angular/common';
import { Component, OnDestroy, OnInit, inject, signal } from '@angular/core';
import { Api } from './api';

@Component({
  selector: 'notification-center',
  imports: [CommonModule],
  template: `
    <div class="notification-toolbar">
      <button
        class="secondary"
        [attr.aria-expanded]="expanded()"
        aria-controls="notification-panel"
        (click)="toggle()"
      >
        Avisos
        @if (unread()) {
          <strong>({{ unread() }} sin leer)</strong>
        }
      </button>
    </div>
    @if (expanded()) {
      <section id="notification-panel" class="panel" aria-label="Centro de notificaciones">
        <div class="section-heading">
          <div>
            <p class="eyebrow">AL DÍA CON TUS PEDIDOS</p>
            <h2>Notificaciones</h2>
          </div>
          <button class="secondary" [disabled]="busy()" (click)="refresh()">Actualizar</button>
        </div>
        <p>Últimos 100 avisos. Se actualizan cada 20 segundos con esta pestaña abierta.</p>
        @if (error()) {
          <p class="error" role="alert">{{ error() }}</p>
        }
        <div class="row">
          <button
            class="secondary"
            [attr.aria-pressed]="!onlyUnread()"
            (click)="onlyUnread.set(false)"
          >
            Todos
          </button>
          <button
            class="secondary"
            [attr.aria-pressed]="onlyUnread()"
            (click)="onlyUnread.set(true)"
          >
            Sin leer ({{ unread() }})
          </button>
          <button [disabled]="busy() || !unread()" (click)="markRead(items().filter(isUnread))">
            Marcar estos avisos como leídos
          </button>
        </div>
        @for (item of visible(); track item.id) {
          <article class="notification-item" [class.notification-unread]="!item.read">
            <div>
              <h3>{{ item.title }}</h3>
              <p>{{ item.body }}</p>
              <small
                >{{ item.createdAt | date: 'dd/MM/yyyy HH:mm' }} · Pedido #{{
                  item.orderId.slice(0, 8)
                }}
                · {{ item.read ? 'Leída' : 'Sin leer' }}</small
              >
            </div>
            @if (!item.read) {
              <button class="secondary" [disabled]="busy()" (click)="markRead([item])">
                Marcar leída
              </button>
            }
          </article>
        } @empty {
          <p class="empty-state">
            {{
              onlyUnread()
                ? 'No tienes avisos sin leer.'
                : 'Tus novedades de pedidos aparecerán aquí.'
            }}
          </p>
        }
      </section>
    }
  `,
  styleUrl: './notification-center.css',
})
export class NotificationCenter implements OnInit, OnDestroy {
  private api = inject(Api);
  private timer?: ReturnType<typeof setInterval>;
  private destroyed = false;
  expanded = signal(false);
  onlyUnread = signal(false);
  busy = signal(false);
  error = signal('');
  items = signal<any[]>([]);
  readonly isUnread = (item: any) => !item.read;
  unread() {
    return this.items().filter(this.isUnread).length;
  }
  visible() {
    return this.onlyUnread() ? this.items().filter(this.isUnread) : this.items();
  }
  private resume = () => {
    if (!document.hidden) void this.refresh();
  };
  ngOnInit() {
    void this.refresh();
    this.timer = setInterval(this.resume, 20000);
    document.addEventListener('visibilitychange', this.resume);
    window.addEventListener('online', this.resume);
  }
  ngOnDestroy() {
    this.destroyed = true;
    clearInterval(this.timer);
    document.removeEventListener('visibilitychange', this.resume);
    window.removeEventListener('online', this.resume);
  }
  toggle() {
    this.expanded.update((value) => !value);
    if (this.expanded()) void this.refresh();
  }
  async refresh() {
    if (this.busy() || this.destroyed) return;
    this.busy.set(true);
    try {
      const rows = await this.api.call('/notifications');
      if (!this.destroyed) {
        this.items.set(rows);
        this.error.set('');
      }
    } catch {
      if (!this.destroyed) this.error.set('No pudimos actualizar los avisos. Puedes reintentar.');
    } finally {
      if (!this.destroyed) this.busy.set(false);
    }
  }
  async markRead(rows: any[]) {
    if (this.busy() || this.destroyed || !rows.length) return;
    this.busy.set(true);
    const ids = rows.map((item) => item.id);
    try {
      await this.api.call('/notifications/read', 'POST', { ids });
      if (!this.destroyed) {
        this.items.update((items) =>
          items.map((item) => (ids.includes(item.id) ? { ...item, read: true } : item)),
        );
        this.error.set('');
      }
    } catch {
      if (!this.destroyed) this.error.set('No se pudo guardar la lectura. Inténtalo de nuevo.');
    } finally {
      if (!this.destroyed) this.busy.set(false);
    }
  }
}
