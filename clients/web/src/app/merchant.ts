import { Component, inject, OnInit, OnDestroy, signal } from '@angular/core';
import { FormsModule } from '@angular/forms';
import { CommonModule } from '@angular/common';
import { Api } from './api';
import { SettlementViewer } from './settlement-viewer';
import { acceptanceSeconds, kitchenQueue } from './kitchen-queue';
import { filterCatalog, duplicateProduct, upsertOption, previewProduct } from './merchant-catalog';

@Component({
  selector: 'merchant-workspace',
  imports: [FormsModule, CommonModule, SettlementViewer],
  templateUrl: './merchant.html',
  styleUrl: './app.css',
})
export class MerchantWorkspace implements OnInit, OnDestroy {
  readonly weekdays = ['Domingo', 'Lunes', 'Martes', 'Miércoles', 'Jueves', 'Viernes', 'Sábado'];
  weeklyHours = this.weekdays.map((label, day) => ({
    label,
    day,
    windows: [{ from: '09:00', to: '22:00' }],
  }));
  feedStatus = signal('Esperando actualización');
  lastUpdated = signal<Date | null>(null);
  newOrders = signal(0);
  clockTick = signal(0);
  cancellationPending = signal(false);
  private clock?: ReturnType<typeof setInterval>;
  private orderIntents = new Map<string, { operationId: string; reason: string }>();
  readonly nextActions: Record<string, { state: string; label: string }> = {
    confirmed: { state: 'accepted', label: 'Aceptar pedido' },
    accepted: { state: 'preparing', label: 'Iniciar preparación' },
    preparing: { state: 'ready', label: 'Listo para retiro' },
  };
  remaining(item: any) {
    this.clockTick();
    return acceptanceSeconds(item, this.api.serverNow());
  }
  countdown(item: any) {
    const seconds = this.remaining(item);
    return seconds > 0
      ? `Aceptar en ${Math.floor(seconds / 60)}:${String(seconds % 60).padStart(2, '0')}`
      : 'Plazo vencido · pendiente de cancelación';
  }
  feedFresh() {
    this.clockTick();
    const updated = this.lastUpdated();
    return !!updated && this.api.serverNow() - updated.getTime() < 30000;
  }
  async quickAction(item: any) {
    const action = this.nextActions[item.state];
    if (!action) return;
    if (!this.feedFresh()) throw new Error('Actualiza la cola antes de operar.');
    if (item.state === 'confirmed' && this.remaining(item) === 0)
      throw new Error('El plazo para aceptar venció. Actualiza la cola.');
    await this.performOrderAction(item.id, action.state, action.label + ' desde cocina');
  }
  private destroyed = false;
  private branchGeneration = 0;
  private polling?: ReturnType<typeof setInterval>;
  private refreshing = false;
  private knownOrders = new Set<string>();
  private unseenOrders = new Set<string>();
  private stockValues = new Map<string, number>();
  private resumeFeed = () => {
    if (!document.hidden) void this.refreshOrders();
  };
  ngOnDestroy() {
    this.destroyed = true;
    this.branchGeneration++;
    clearInterval(this.polling);
    clearInterval(this.clock);
    document.removeEventListener('visibilitychange', this.resumeFeed);
    window.removeEventListener('online', this.resumeFeed);
  }
  async refreshOrders() {
    if (this.destroyed || this.refreshing || this.busy() || !this.branchId) return;
    const generation = this.branchGeneration;
    const branch = this.branchId;
    const selected = this.selectedOrder()?.id;
    this.refreshing = true;
    try {
      const orders = await this.api.call<any[]>('/orders?branchId=' + branch);
      const detail = selected ? await this.api.call('/orders/' + selected) : null;
      let delivery = null;
      if (selected) {
        try {
          delivery = await this.api.call('/deliveries/' + selected);
        } catch {
          /* Not assigned or access revoked. */
        }
      }
      if (
        this.destroyed ||
        generation !== this.branchGeneration ||
        branch !== this.branchId ||
        this.busy()
      )
        return;
      const confirmed = orders.filter((item) => item.state === 'confirmed');
      const current = new Set<string>(confirmed.map((item) => item.id));
      this.unseenOrders = new Set([...this.unseenOrders].filter((id) => current.has(id)));
      confirmed
        .filter((item) => !this.knownOrders.has(item.id))
        .forEach((item) => this.unseenOrders.add(item.id));
      this.knownOrders = current;
      this.newOrders.set(this.unseenOrders.size);
      this.orders.set(orders);
      if (selected === this.selectedOrder()?.id) {
        this.selectedOrder.set(detail);
        this.delivery.set(delivery);
      }
      this.lastUpdated.set(new Date(this.api.serverNow()));
      this.feedStatus.set('Pedidos actualizados automáticamente');
    } catch {
      if (!this.destroyed && generation === this.branchGeneration) {
        this.delivery.set(null);
        this.feedStatus.set('Sin actualización. Reintentaremos en 10 segundos.');
      }
    } finally {
      this.refreshing = false;
    }
  }
  showNewOrders() {
    this.unseenOrders.clear();
    this.newOrders.set(0);
    this.orderFilter.set('confirmed');
    this.workspace.set('orders');
  }
  addWindow(day: number) {
    if (this.weeklyHours[day].windows.length < 3)
      this.weeklyHours[day].windows.push({ from: '09:00', to: '22:00' });
  }
  stockFor(item: any) {
    return this.stockValues.get(item.id) ?? item.stock;
  }
  setStock(id: string, value: number) {
    this.stockValues.set(id, value);
  }
  async quickProduct(item: any, toggle = false) {
    const stock = toggle ? item.stock : this.stockFor(item);
    if (!Number.isSafeInteger(stock) || stock < 0)
      throw new Error('El stock debe ser un entero mayor o igual a cero.');
    const branch = this.branchId;
    try {
      await this.api.call(
        '/merchant/branches/' + branch + '/products/' + item.id + '/inventory',
        'PATCH',
        toggle ? { available: !item.available } : { stock, expectedStock: item.stock },
      );
    } catch (error) {
      this.stockValues.delete(item.id);
      try {
        this.products.set(await this.api.call('/merchant/branches/' + branch + '/products'));
      } catch {
        /* Keep the original failure. */
      }
      throw error;
    }
    this.products.set(await this.api.call('/merchant/branches/' + branch + '/products'));
    const updated = this.products().find((product) => product.id === this.productId);
    if (updated) {
      this.product.stock = updated.stock;
      this.product.available = updated.available;
    }
    this.stockValues.delete(item.id);
    this.notice.set(toggle ? 'Disponibilidad actualizada.' : 'Stock actualizado.');
  }
  workspace = signal('orders');
  orderFilter = signal('active');
  readonly orderStages = [
    { id: 'active', label: 'En curso' },
    { id: 'confirmed', label: 'Nuevos' },
    { id: 'preparing', label: 'En cocina' },
    { id: 'ready', label: 'Listos' },
    { id: 'history', label: 'Historial' },
  ];
  ordersFor(stage: string) {
    return kitchenQueue(this.orders(), stage);
  }
  stateLabel(state: string) {
    const labels: Record<string, string> = {
      confirmed: 'Nuevo',
      accepted: 'Aceptado',
      preparing: 'En cocina',
      ready: 'Listo para retiro',
      in_transit: 'En camino',
      delivered: 'Entregado',
      closed: 'Completado',
      cancelled: 'Cancelado',
      payment_pending: 'Pago pendiente',
    };
    return labels[state] || state;
  }
  editingBranchId = '';
  editBranch() {
    const item = this.branches().find((branch) => branch.id === this.branchId);
    if (!item) return;
    const time = (minute: number) =>
      String(Math.floor(minute / 60)).padStart(2, '0') + ':' + String(minute % 60).padStart(2, '0');
    this.editingBranchId = item.id;
    this.weeklyHours = this.weekdays.map((label, day) => ({
      label,
      day,
      windows: item.hours
        .filter((h: any) => h.day === day)
        .map((h: any) => ({
          from: time(h.fromMinute),
          to: h.toMinute === 1440 ? '00:00' : time(h.toMinute),
        })),
    }));
    this.merchantId = item.merchantId;
    this.branch = {
      name: item.name,
      latitude: item.location.latitude,
      longitude: item.location.longitude,
      minimumOrder: item.minimumOrder / 100,
      preparationMinutes: item.preparationMinutes,
      active: item.active,
    };
  }
  private api = inject(Api);
  busy = signal(false);
  error = signal('');
  notice = signal('');
  businesses = signal<any[]>([]);
  branches = signal<any[]>([]);
  products = signal<any[]>([]);
  orders = signal<any[]>([]);
  merchantId = '';
  branchId = '';
  productId = '';
  private productDraftId = '';
  catalogText = '';
  catalogCategory = '';
  catalogAvailability = 'all';
  editingOptionId = '';
  previewIds: string[] = [];
  previewQuantity = 1;
  previewOpen = false;
  previewImageFailed = false;
  pauseMinutes = 60;
  pauseReason = '';
  private pauseIntent?: { branch: string; minutes: number; reason: string; until: string | null };
  catalogRows() {
    return filterCatalog(
      this.products(),
      this.catalogText,
      this.catalogCategory,
      this.catalogAvailability,
    );
  }
  catalogCategories() {
    return [...new Set<string>(this.products().map((item) => item.category))].sort();
  }
  previewResult() {
    return previewProduct(this.product, this.previewIds, this.previewQuantity);
  }
  togglePreview(id: string) {
    this.previewIds = this.previewIds.includes(id)
      ? this.previewIds.filter((value) => value !== id)
      : [...this.previewIds, id];
  }
  resetOptions() {
    this.editingOptionId = '';
    this.option = {
      name: '',
      price: 0,
      group: 'extras',
      minimumSelections: 0,
      maximumSelections: 5,
    };
    this.previewIds = [];
  }
  editOption(item: any) {
    this.editingOptionId = item.id;
    this.option = { ...item };
  }
  removeOption(id: string) {
    this.product.modifiers = this.product.modifiers.filter((item) => item.id !== id);
    this.resetOptions();
  }
  duplicate(item: any) {
    this.editProduct(duplicateProduct(item, () => crypto.randomUUID()));
    this.productId = '';
    this.productDraftId = crypto.randomUUID();
    this.notice.set('Copia en borrador, pausada y sin stock. Revisa y guarda para crearla.');
  }
  pauseState() {
    this.clockTick();
    const branch = this.branches().find((item) => item.id === this.branchId);
    return branch?.pausedUntil && Date.parse(branch.pausedUntil) > this.api.serverNow()
      ? branch.pausedUntil
      : null;
  }
  selectedOrder = signal<any>(null);
  delivery = signal<any>(null);
  statement = signal<any>(null);
  settlementId = signal('');
  application = { name: '', taxId: '', bankAccount: '', documentIds: [] as string[] };
  branch = {
    name: '',
    latitude: -12.0464,
    longitude: -77.0428,
    minimumOrder: 0,
    preparationMinutes: 20,
    active: true,
  };
  product = {
    name: '',
    category: '',
    description: '',
    imageUrl: '',
    allergens: '',
    price: 0,
    stock: 10,
    available: true,
    modifiers: [] as any[],
  };
  option = { name: '', price: 0, group: 'extras', minimumSelections: 0, maximumSelections: 5 };
  memberEmail = '';
  memberId = '';
  memberRole = 'operator';
  team = signal<any[]>([]);
  async loadTeam() {
    this.team.set(await this.api.call('/merchant/branches/' + this.branchId + '/members'));
  }
  async saveMember() {
    await this.api.call('/merchant/branches/' + this.branchId + '/members', 'PUT', {
      userId: '00000000-0000-0000-0000-000000000000',
      email: this.memberEmail,
      role: this.memberRole,
    });
    await this.loadTeam();
    this.notice.set('Equipo actualizado.');
  }
  async removeMember(userId: string) {
    await this.api.call('/merchant/branches/' + this.branchId + '/members', 'PUT', {
      userId,
      role: 'remove',
    });
    await this.loadTeam();
  }
  reason = '';
  async ngOnInit() {
    await this.run(this.reload.bind(this));
    if (this.destroyed) return;
    this.clock = setInterval(() => {
      if (!document.hidden) this.clockTick.update((value) => value + 1);
    }, 1000);
    this.polling = setInterval(() => {
      if (!document.hidden) void this.refreshOrders();
    }, 10000);
    document.addEventListener('visibilitychange', this.resumeFeed);
    window.addEventListener('online', this.resumeFeed);
  }
  async run(work: () => Promise<void>) {
    if (this.busy()) return;
    this.branchGeneration++;
    this.busy.set(true);
    this.error.set('');
    this.notice.set('');
    try {
      await work();
    } catch (error) {
      this.error.set(error instanceof Error ? error.message : 'Operación fallida.');
    } finally {
      this.busy.set(false);
    }
  }
  money(value: number) {
    return new Intl.NumberFormat('es-PE', { style: 'currency', currency: 'PEN' }).format(
      value / 100,
    );
  }
  async reload() {
    this.businesses.set(await this.api.call('/merchants'));
    this.branches.set(
      (await this.api.call('/merchant/branches')).map((item: any) => ({
        ...item.branch,
        hours: item.hours,
        pausedUntil: item.pausedUntil,
        active: item.active,
      })),
    );
    this.merchantId ||= this.businesses()[0]?.id || '';
    this.branchId ||= this.branches()[0]?.id || '';
    if (this.branchId) await this.selectBranch();
  }
  async upload(event: Event) {
    const files = (event.target as HTMLInputElement).files;
    if (!files) return;
    for (const file of Array.from(files)) {
      const form = new FormData();
      form.append('file', file);
      const stored = await this.api.call('/documents', 'POST', form);
      this.application.documentIds.push(stored.id);
    }
    this.notice.set('Documentos adjuntados.');
  }
  async apply() {
    await this.api.call('/merchants', 'POST', this.application);
    this.notice.set('Solicitud enviada para revisión.');
    await this.reload();
  }
  async saveBranch() {
    const minute = (value: string) => {
      const [h, m] = value.split(':').map(Number);
      return h * 60 + m;
    };
    const hours = this.weeklyHours.flatMap((day) =>
      day.windows.map((window) => ({
        day: day.day,
        fromMinute: minute(window.from),
        toMinute: window.to === '00:00' ? 1440 : minute(window.to),
      })),
    );
    if (
      !hours.length ||
      hours.some(
        (h) =>
          !Number.isInteger(h.fromMinute) ||
          !Number.isInteger(h.toMinute) ||
          h.fromMinute >= h.toMinute,
      )
    )
      throw new Error(
        'Configura al menos un turno válido. Para terminar al final del día usa 00:00.',
      );
    for (let day = 0; day < 7; day++) {
      const shifts = hours.filter((h) => h.day === day).sort((a, b) => a.fromMinute - b.fromMinute);
      if (shifts.some((shift, index) => index > 0 && shifts[index - 1].toMinute > shift.fromMinute))
        throw new Error('Los turnos del mismo día no pueden superponerse.');
    }
    await this.api.call(
      '/merchants/' +
        this.merchantId +
        '/branches' +
        (this.editingBranchId ? '/' + this.editingBranchId : ''),
      this.editingBranchId ? 'PUT' : 'POST',
      {
        name: this.branch.name,
        location: { latitude: this.branch.latitude, longitude: this.branch.longitude },
        minimumOrder: Math.round(this.branch.minimumOrder * 100),
        preparationMinutes: this.branch.preparationMinutes,
        active: this.branch.active,
        pausedUntil: null,
        hours,
      },
    );
    await this.reload();
    this.notice.set('Sucursal guardada.');
    this.editingBranchId = '';
  }
  async selectBranch() {
    const generation = ++this.branchGeneration;
    const branch = this.branchId;
    this.selectedOrder.set(null);
    this.cancellationPending.set(false);
    this.delivery.set(null);
    this.team.set([]);
    this.statement.set(null);
    this.settlementId.set('');
    this.reason = '';
    this.catalogText = '';
    this.catalogCategory = '';
    this.catalogAvailability = 'all';
    this.pauseReason = '';
    this.pauseIntent = undefined;
    this.newProduct();
    this.products.set([]);
    this.orders.set([]);
    this.stockValues.clear();
    this.newOrders.set(0);
    this.unseenOrders.clear();
    this.lastUpdated.set(null);
    const [products, orders] = await Promise.all([
      this.api.call('/merchant/branches/' + branch + '/products'),
      this.api.call('/orders?branchId=' + branch),
    ]);
    if (this.destroyed || generation !== this.branchGeneration || branch !== this.branchId) return;
    this.products.set(products);
    this.orders.set(orders);
    this.knownOrders = new Set(
      orders.filter((item: any) => item.state === 'confirmed').map((item: any) => item.id),
    );
    this.lastUpdated.set(new Date(this.api.serverNow()));
    this.feedStatus.set('Pedidos actualizados automáticamente');
  }
  async pause(minutes: number) {
    const reason = this.pauseReason.trim();
    if (
      !reason ||
      reason.length > 500 ||
      !Number.isInteger(minutes) ||
      minutes < 0 ||
      minutes > 1440
    )
      throw new Error(
        'Indica un motivo de hasta 500 caracteres y una duración de 1 a 1440 minutos.',
      );
    if (
      !this.pauseIntent ||
      this.pauseIntent.branch !== this.branchId ||
      this.pauseIntent.minutes !== minutes ||
      this.pauseIntent.reason !== reason
    )
      this.pauseIntent = {
        branch: this.branchId,
        minutes,
        reason,
        until: minutes ? new Date(this.api.serverNow() + minutes * 60000).toISOString() : null,
      };
    await this.api.call(
      '/merchant/branches/' + this.branchId + '/pause',
      'PUT',
      { until: this.pauseIntent.until, reason },
      false,
    );
    this.pauseIntent = undefined;
    await this.reload();
    this.notice.set(
      minutes
        ? `Pausa guardada por ${minutes} minutos. Los pedidos aceptados continúan.`
        : 'Pausa retirada. Los horarios y el estado de la sucursal siguen aplicándose.',
    );
  }
  editProduct(item: any) {
    this.resetOptions();
    this.previewOpen = false;
    this.previewQuantity = 1;
    this.previewImageFailed = false;
    this.productId = item.id;
    this.product = {
      ...item,
      price: item.price / 100,
      imageUrl: item.imageUrl || '',
      allergens: item.allergens.join(', '),
      modifiers: item.modifiers.map((m: any) => ({ ...m, price: m.price / 100 })),
    };
  }
  newProduct() {
    this.productId = '';
    this.productDraftId = '';
    this.resetOptions();
    this.previewOpen = false;
    this.previewQuantity = 1;
    this.product = {
      name: '',
      category: '',
      description: '',
      imageUrl: '',
      allergens: '',
      price: 0,
      stock: 10,
      available: true,
      modifiers: [],
    };
  }
  async addOption() {
    this.product.modifiers = upsertOption(
      this.product.modifiers,
      this.editingOptionId,
      this.option,
      () => crypto.randomUUID(),
    );
    this.resetOptions();
  }
  async saveProduct() {
    if (this.editingOptionId)
      throw new Error('Guarda o cancela la edición de la opción antes de guardar el producto.');
    const body = {
      ...this.product,
      price: Math.round(this.product.price * 100),
      imageUrl: this.product.imageUrl || null,
      allergens: this.product.allergens
        .split(',')
        .map((s) => s.trim())
        .filter(Boolean),
      modifiers: this.product.modifiers.map((m) => ({ ...m, price: Math.round(m.price * 100) })),
    };
    this.productDraftId ||= crypto.randomUUID();
    await this.api.call(
      '/merchant/branches/' +
        this.branchId +
        '/products/' +
        (this.productId || this.productDraftId),
      'PUT',
      body,
      false,
    );
    await this.selectBranch();
    this.newProduct();
    this.notice.set('Producto guardado.');
  }
  async openOrder(id: string) {
    this.cancellationPending.set(false);
    this.delivery.set(null);
    this.reason = '';
    this.selectedOrder.set(await this.api.call('/orders/' + id));
    try {
      this.delivery.set(await this.api.call('/deliveries/' + id));
    } catch {
      this.delivery.set(null);
    }
  }
  async action(state: string) {
    const item = this.selectedOrder();
    if (!item || !this.feedFresh()) throw new Error('Actualiza la cola antes de operar.');
    if (state === 'cancelled' && !this.cancellationPending()) return;
    const reason =
      this.reason.trim() || (state !== 'cancelled' ? this.nextActions[item.state]?.label : '');
    if (!reason) throw new Error('Indica el motivo de la cancelación.');
    if (state === 'accepted' && this.remaining(item) === 0)
      throw new Error('El plazo para aceptar venció. Actualiza la cola.');
    await this.performOrderAction(item.id, state, reason);
  }
  private async performOrderAction(id: string, state: string, reason: string) {
    const key = id + ':' + state;
    let intent = this.orderIntents.get(key);
    if (!intent || intent.reason !== reason) {
      intent = { operationId: crypto.randomUUID(), reason };
      this.orderIntents.set(key, intent);
    }
    let failure: unknown;
    try {
      await this.api.call('/orders/' + id + '/actions', 'POST', { ...intent, state });
    } catch (error) {
      failure = error;
    }
    // Consult after success or uncertainty; never replay a mutation automatically.
    this.orders.set(await this.api.call('/orders?branchId=' + this.branchId));
    this.lastUpdated.set(new Date(this.api.serverNow()));
    if (this.selectedOrder()?.id === id) await this.openOrder(id);
    if (failure && this.orders().find((item) => item.id === id)?.state !== state) throw failure;
    this.orderIntents.delete(key);
    this.notice.set('Pedido actualizado: ' + this.stateLabel(state) + '.');
  }
  async report() {
    this.settlementId.set('');
    this.statement.set(null);
    this.statement.set(await this.api.call('/statements/merchant/' + this.merchantId));
  }
}
