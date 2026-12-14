const { test } = require('node:test');
const assert = require('node:assert/strict');
const path = require('node:path');
const { execFileSync } = require('node:child_process');
const fs = require('node:fs');
const web = path.resolve(__dirname, '..');
const output = path.resolve(web, '../../.artifacts/validation/tracking-tests');
fs.mkdirSync(output, { recursive: true });
execFileSync(process.execPath, [
  require.resolve('typescript/bin/tsc'),
  path.join(web, 'src/app/tracking-session.ts'),
  path.join(web, 'src/app/admin-sections.ts'),
  path.join(web, 'src/app/refund-intent.ts'),
  path.join(web, 'src/app/account-controls.ts'),
  path.join(web, 'src/app/kitchen-queue.ts'),
  path.join(web, 'src/app/merchant-catalog.ts'),
  path.join(web, 'src/app/coupon-controls.ts'),
  path.join(web, 'src/app/support-controls.ts'),
  path.join(web, 'src/app/checkout-recovery.ts'),
  path.join(web, 'src/app/manual-payment-controls.ts'),
  '--target',
  'ES2022',
  '--module',
  'commonjs',
  '--strict',
  '--skipLibCheck',
  '--outDir',
  output,
]);
const { TrackingSession, TrackingRefresh } = require(path.join(output, 'tracking-session.js'));
const { acceptanceSeconds, kitchenQueue } = require(path.join(output, 'kitchen-queue.js'));
const { saveCheckout, readCheckout, clearCheckout } = require(
  path.join(output, 'checkout-recovery.js'),
);
const { canTransfer, manualState } = require(path.join(output, 'manual-payment-controls.js'));
test('checkout recovery isolates users and retains only idempotent intent, never card tokens', () => {
  const entries = new Map();
  const storage = {
    getItem: (key) => entries.get(key) || null,
    setItem: (key, value) => entries.set(key, value),
    removeItem: (key) => entries.delete(key),
  };
  saveCheckout(storage, 'alice', {
    operationId: 'order-1',
    quoteId: 'quote-1',
    method: 'yape',
    cardToken: 'sensitive',
  });
  assert.deepEqual(readCheckout(storage, 'alice'), {
    operationId: 'order-1',
    quoteId: 'quote-1',
    method: 'yape',
  });
  assert.equal(readCheckout(storage, 'bob'), null);
  assert.ok(!entries.get('delivery.checkout.alice').includes('sensitive'));
  clearCheckout(storage, 'bob');
  assert.ok(readCheckout(storage, 'alice'));
  clearCheckout(storage, 'alice');
  assert.equal(readCheckout(storage, 'alice'), null);
  assert.throws(() =>
    saveCheckout(storage, 'alice', { operationId: 'o', quoteId: 'q', method: 'card' }),
  );
});
test('manual transfer instructions close at deadline and after cancellation or receipt', () => {
  const now = Date.parse('2026-12-14T12:00:00Z');
  const data = {
    orderState: 'payment_pending',
    payment: { state: 'awaiting_verification' },
    expiresAt: '2026-12-14T12:00:01Z',
  };
  assert.equal(canTransfer(data, now), true);
  assert.equal(canTransfer(data, now + 1000), false);
  assert.equal(canTransfer({ ...data, orderState: 'cancelled' }, now), false);
  assert.equal(canTransfer({ ...data, payment: { state: 'captured' } }, now), false);
  assert.equal(manualState('refund_pending'), 'Devolución pendiente');
});
const { supportQueue, SupportReplyIntent } = require(path.join(output, 'support-controls.js'));
test('support queue prioritizes oldest active SLA and combines owner state and text filters', () => {
  const now = Date.parse('2026-12-13T12:00:00Z');
  const rows = [
    {
      id: 'closed',
      state: 'closed',
      dueAt: '2026-12-13T09:00:00Z',
      subject: 'Cerrado',
      orderId: 'o0',
      assignedTo: null,
    },
    {
      id: 'late',
      state: 'open',
      dueAt: '2026-12-13T11:00:00Z',
      subject: 'Demora',
      orderId: 'o1',
      assignedTo: 'me',
    },
    {
      id: 'new',
      state: 'investigating',
      dueAt: '2026-12-13T13:00:00Z',
      subject: 'Ayuda',
      orderId: 'o2',
      assignedTo: null,
    },
  ];
  assert.deepEqual(
    supportQueue(rows, 'all', 'all', '', 'me', now).map((r) => r.id),
    ['late', 'new', 'closed'],
  );
  assert.deepEqual(
    supportQueue(rows, 'overdue', 'mine', 'DEMORA', 'me', now).map((r) => r.id),
    ['late'],
  );
  assert.deepEqual(
    supportQueue(rows, 'active', 'unassigned', 'o2', 'me', now).map((r) => r.id),
    ['new'],
  );
  assert.equal(rows[0].id, 'closed');
});
test('support reply retries preserve operation only for the same case and trimmed message', () => {
  let sequence = 0;
  const intent = new SupportReplyIntent(() => String(++sequence));
  assert.equal(intent.operation('a', ' Hola ').id, intent.operation('a', 'Hola').id);
  const original = intent.operation('a', 'Hola').id;
  assert.notEqual(intent.operation('b', 'Hola').id, original);
  const second = intent.operation('b', 'Hola').id;
  assert.notEqual(intent.operation('b', 'Otro').id, second);
  intent.complete();
  assert.notEqual(intent.operation('a', 'Hola').id, original);
  assert.throws(() => intent.operation('a', ' '));
  assert.throws(() => intent.operation('a', 'x'.repeat(3001)));
});
const { couponPayload, couponStatus, localCouponDate } = require(
  path.join(output, 'coupon-controls.js'),
);
test('coupon editor preserves date instants and converts money percentages and scope', () => {
  const value = '2026-12-13T13:14:15.123Z';
  assert.equal(new Date(localCouponDate(value)).toISOString(), value);
  const draft = {
    code: ' promo ',
    branchId: 'branch',
    startsAt: localCouponDate(value),
    endsAt: localCouponDate('2026-12-14T13:14:15.123Z'),
    minimumOrder: 25.5,
    discountPercent: 12.5,
    maximumDiscount: 10.25,
    totalLimit: 10,
    perCustomerLimit: 1,
    merchantFunded: true,
    active: true,
  };
  const body = couponPayload(draft, ' motivo ');
  assert.equal(body.code, 'PROMO');
  assert.equal(body.branchId, 'branch');
  assert.equal(body.minimumOrder, 2550);
  assert.equal(body.discountBasisPoints, 1250);
  assert.equal(body.maximumDiscount, 1025);
  assert.equal(body.reason, 'motivo');
  assert.equal(couponPayload({ ...draft, branchId: '' }, 'ok').branchId, null);
  assert.throws(() => couponPayload({ ...draft, endsAt: draft.startsAt }, 'ok'));
  assert.throws(() => couponPayload({ ...draft, totalLimit: 1.5 }, 'ok'));
  assert.throws(() => couponPayload({ ...draft, discountPercent: 101 }, 'ok'));
  assert.throws(() => couponPayload(draft, ''));
});
test('coupon state separates habilitation schedule expiry and occupied capacity', () => {
  const now = Date.parse('2026-12-13T12:00:00Z');
  const item = {
    active: true,
    startsAt: '2026-12-13T11:00:00Z',
    endsAt: '2026-12-13T13:00:00Z',
    remaining: 1,
  };
  assert.equal(couponStatus(item, now), 'Vigente');
  assert.equal(couponStatus({ ...item, active: false }, now), 'Pausado');
  assert.equal(couponStatus({ ...item, startsAt: '2026-12-13T12:00:01Z' }, now), 'Programado');
  assert.equal(couponStatus({ ...item, endsAt: '2026-12-13T12:00:00Z' }, now), 'Vencido');
  assert.equal(couponStatus({ ...item, remaining: 0 }, now), 'Agotado');
});
const { filterCatalog, duplicateProduct, upsertOption, previewProduct } = require(
  path.join(output, 'merchant-catalog.js'),
);
test('catalog filters combine accent insensitive search category availability and stock', () => {
  const rows = [
    { name: 'Café', description: 'Caliente', category: 'Bebidas', available: true, stock: 2 },
    { name: 'Cafe helado', description: 'Frío', category: 'Bebidas', available: false, stock: 4 },
    { name: 'Pan', description: '', category: 'Panadería', available: true, stock: 0 },
  ];
  assert.deepEqual(filterCatalog(rows, 'CAFE', 'Bebidas', 'available'), [rows[0]]);
  assert.deepEqual(filterCatalog(rows, '', 'Bebidas', 'paused'), [rows[1]]);
  assert.deepEqual(filterCatalog(rows, '', '', 'empty'), [rows[2]]);
  assert.equal(filterCatalog(rows, 'sin resultados', '', 'all').length, 0);
});
test('duplicating a product creates independent paused zero stock draft with new options', () => {
  const source = {
    name: 'Almuerzo',
    price: 2500,
    stock: 10,
    available: true,
    modifiers: [{ id: 'old', name: 'Extra', price: 100 }],
  };
  const copy = duplicateProduct(source, () => 'new');
  assert.equal(copy.available, false);
  assert.equal(copy.stock, 0);
  assert.equal(copy.modifiers[0].id, 'new');
  copy.modifiers[0].name = 'Changed';
  assert.equal(source.modifiers[0].name, 'Extra');
  assert.equal(source.stock, 10);
  assert.equal(copy.price, 2500);
});
test('option editing preserves identity normalizes group limits without mutating saved rows', () => {
  const rows = [
    { id: 'a', name: 'A', group: 'extras', price: 1, minimumSelections: 0, maximumSelections: 2 },
    { id: 'b', name: 'B', group: 'extras', price: 2, minimumSelections: 0, maximumSelections: 2 },
  ];
  const edited = upsertOption(
    rows,
    'a',
    { ...rows[0], name: 'Nuevo', minimumSelections: 1, maximumSelections: 1 },
    () => {
      throw Error('must not allocate');
    },
  );
  assert.equal(edited[0].id, 'a');
  assert.equal(edited[1].minimumSelections, 1);
  assert.equal(rows[1].minimumSelections, 0);
  assert.equal(rows[0].name, 'A');
  assert.throws(() => upsertOption(rows, 'a', { ...rows[0], price: -1 }, () => ''));
  assert.throws(() => upsertOption(rows, 'missing', rows[0], () => ''));
});
test('preview enforces required groups and calculates rounded additional amounts per unit', () => {
  const product = {
    price: 10.1,
    modifiers: [
      { id: 'a', group: 'Tamaño', price: 2.35, minimumSelections: 1, maximumSelections: 1 },
    ],
  };
  assert.ok(previewProduct(product, [], 1).error);
  assert.equal(previewProduct(product, ['a'], 2).total, 2490);
  assert.ok(previewProduct(product, ['missing'], 1).error);
  assert.ok(previewProduct(product, ['a'], 1.5).error);
  assert.ok(previewProduct(product, ['a', 'a'], 1).error);
});
test('kitchen acceptance closes exactly at deadline and never accepts missing or invalid deadlines', () => {
  const now = Date.parse('2026-12-02T12:00:00Z');
  const order = { id: 'a', state: 'confirmed', createdAt: '', acceptBy: '2026-12-02T12:00:01Z' };
  assert.equal(acceptanceSeconds(order, now), 1);
  assert.equal(acceptanceSeconds(order, now + 1000), 0);
  assert.equal(acceptanceSeconds({ ...order, acceptBy: null }, now), 0);
  assert.equal(acceptanceSeconds({ ...order, acceptBy: 'invalid' }, now), 0);
  assert.equal(acceptanceSeconds({ ...order, state: 'accepted' }, now), 0);
});
test('kitchen prioritizes acceptance deadline and oldest preparation while keeping history newest first', () => {
  const rows = [
    { id: 'new', state: 'preparing', createdAt: '2026-12-02T12:00:00Z' },
    {
      id: 'urgent',
      state: 'confirmed',
      createdAt: '2026-12-02T11:00:00Z',
      acceptBy: '2026-12-02T12:01:00Z',
    },
    {
      id: 'later',
      state: 'confirmed',
      createdAt: '2026-12-02T10:00:00Z',
      acceptBy: '2026-12-02T12:02:00Z',
    },
    { id: 'old', state: 'accepted', createdAt: '2026-12-02T10:00:00Z' },
    { id: 'closed', state: 'closed', createdAt: '2026-12-02T09:00:00Z' },
    { id: 'cancelled', state: 'cancelled', createdAt: '2026-12-02T11:00:00Z' },
  ];
  assert.deepEqual(
    kitchenQueue(rows, 'active').map((row) => row.id),
    ['urgent', 'later', 'old', 'new'],
  );
  assert.deepEqual(
    kitchenQueue(rows, 'preparing').map((row) => row.id),
    ['old', 'new'],
  );
  assert.deepEqual(
    kitchenQueue(rows, 'history').map((row) => row.id),
    ['cancelled', 'closed'],
  );
  assert.equal(rows[0].id, 'new');
});
class Connection {
  events = {};
  calls = [];
  stopped = 0;
  failStart = false;
  failSubscribe = false;
  on(name, callback) {
    this.events[name] = callback;
  }
  onreconnecting(callback) {
    this.reconnecting = callback;
  }
  onreconnected(callback) {
    this.reconnected = callback;
  }
  onclose(callback) {
    this.closed = callback;
  }
  async start() {
    if (this.failStart) throw Error('offline');
  }
  async stop() {
    this.stopped++;
    this.closed?.();
  }
  async invoke(method, order) {
    this.calls.push([method, order]);
    if (this.failSubscribe) throw Error('forbidden');
  }
}
const tick = () => new Promise((resolve) => setImmediate(resolve));
test('reconnect subscribes again and reads changes missed while disconnected', async () => {
  const connection = new Connection();
  const states = [];
  let reads = 0;
  const tracking = new TrackingSession(
    async () => connection,
    (value) => states.push(value),
  );
  await tracking.watch('a', () => reads++);
  connection.reconnecting();
  assert.equal(states.at(-1), 'reconnecting');
  connection.reconnected();
  await tick();
  assert.equal(states.at(-1), 'live');
  assert.equal(reads, 2);
  assert.deepEqual(connection.calls, [
    ['Subscribe', 'a'],
    ['Subscribe', 'a'],
  ]);
});
test('closed connection can be replaced manually without a page reload', async () => {
  const first = new Connection(),
    second = new Connection();
  let created = 0;
  const states = [];
  const tracking = new TrackingSession(
    async () => (created++ ? second : first),
    (value) => states.push(value),
  );
  await tracking.watch('a', () => {});
  first.closed();
  assert.equal(states.at(-1), 'offline');
  await tracking.watch('a', () => {});
  assert.equal(states.at(-1), 'live');
  assert.equal(first.stopped, 1);
});
test('failed initial connection is retired and the next watch succeeds', async () => {
  const first = new Connection();
  first.failStart = true;
  const second = new Connection();
  let created = 0;
  const states = [];
  const tracking = new TrackingSession(
    async () => (created++ ? second : first),
    (value) => states.push(value),
  );
  await assert.rejects(tracking.watch('a', () => {}));
  assert.equal(states.at(-1), 'offline');
  await tracking.watch('a', () => {});
  assert.equal(states.at(-1), 'live');
});
test('events and callbacks from a former subscription cannot update another order', async () => {
  const first = new Connection(),
    second = new Connection();
  let created = 0,
    reads = 0;
  const tracking = new TrackingSession(
    async () => (created++ ? second : first),
    () => {},
  );
  await tracking.watch('a', () => {});
  await tracking.watch('b', () => reads++);
  first.events.orderChanged({ orderId: 'a' });
  first.reconnected();
  second.events.orderChanged({ orderId: 'a' });
  await tick();
  assert.equal(reads, 1);
  second.events.orderChanged({ orderId: 'b' });
  assert.equal(reads, 2);
});
test('rejected resubscription remains offline and never announces stale data as live', async () => {
  const connection = new Connection(),
    states = [];
  let reads = 0;
  const tracking = new TrackingSession(
    async () => connection,
    (value) => states.push(value),
  );
  await tracking.watch('a', () => reads++);
  connection.failSubscribe = true;
  connection.reconnecting();
  connection.reconnected();
  await tick();
  assert.equal(states.at(-1), 'offline');
  assert.equal(reads, 1);
  assert.equal(connection.stopped, 1);
});
test('logout during connection creation cannot revive tracking', async () => {
  let ready;
  const pending = new Promise((resolve) => (ready = resolve));
  const connection = new Connection(),
    states = [];
  const tracking = new TrackingSession(
    () => pending,
    (value) => states.push(value),
  );
  const starting = tracking.watch('a', () => assert.fail('retired callback'));
  await tick();
  await tracking.stop();
  ready(connection);
  await starting;
  assert.equal(states.at(-1), 'idle');
  assert.deepEqual(connection.calls, []);
  assert.equal(connection.stopped, 1);
});
test('an event received during a read forces one trailing refresh', async () => {
  let release;
  let reads = 0;
  const pending = new Promise((resolve) => (release = resolve));
  const refresh = new TrackingRefresh(async () => {
    if (++reads === 1) await pending;
  });
  const first = refresh.request();
  await refresh.request();
  await refresh.request();
  release();
  await first;
  assert.equal(reads, 2);
});
test('a failed read does not block later refreshes', async () => {
  let reads = 0;
  const refresh = new TrackingRefresh(async () => {
    if (++reads === 1) throw Error('offline');
  });
  await assert.rejects(refresh.request());
  await refresh.request();
  assert.equal(reads, 2);
});

const { visibleAdminSections } = require(path.join(output, 'admin-sections.js'));
test('administration only exposes sections authorized by permissions', () => {
  assert.deepEqual(visibleAdminSections([]), []);
  assert.deepEqual(
    visibleAdminSections(['support.manage']).map((x) => x.id),
    ['support'],
  );
  assert.deepEqual(
    visibleAdminSections(['finance.manage', 'payments.refund']).map((x) => x.id),
    ['finance'],
  );
  assert.deepEqual(
    visibleAdminSections(['identity.roles.manage']).map((x) => x.id),
    ['participants'],
  );
  assert.deepEqual(
    visibleAdminSections(['promotions.manage', 'configuration.manage']).map((x) => x.id),
    ['configuration'],
  );
});

const { RefundIntent } = require(path.join(output, 'refund-intent.js'));
test('a lost refund response keeps its idempotency key and a successful acknowledgement clears it', () => {
  let created = 0;
  const intent = new RefundIntent(() => String(++created));
  const first = intent.payload('order-a', 100, 'QA');
  assert.deepEqual(intent.payload('order-a', 100, 'QA'), first);
  assert.notEqual(intent.payload('order-b', 100, 'QA').operationId, first.operationId);
  const changed = intent.payload('order-a', 200, 'new QA');
  assert.deepEqual(intent.payload('order-a', 200, 'new QA'), changed);
  intent.complete();
  assert.notEqual(intent.payload('order-a', 200, 'new QA').operationId, changed.operationId);
});

const { canDeleteCustomRole } = require(path.join(output, 'admin-sections.js'));
test('role deletion UI recognizes the systemRole contract and rejects unknown roles', () => {
  const roles = [
    { id: 'admin', name: 'Administrador', permissions: [], systemRole: true },
    { id: 'qa-role', name: 'QA', permissions: [], systemRole: false },
  ];
  assert.equal(canDeleteCustomRole(roles, 'admin'), false);
  assert.equal(canDeleteCustomRole(roles, 'missing'), false);
  assert.equal(canDeleteCustomRole(roles, 'qa-role'), true);
});

const { OtpCooldown, validCoordinates, currentCoverage } = require(
  path.join(output, 'account-controls.js'),
);
test('OTP cooldown follows the normalized email across form and purpose changes', () => {
  let now = 100000;
  const cooldown = new OtpCooldown(() => now);
  cooldown.sent(' User@Example.Test ', 60);
  assert.equal(cooldown.remaining('user@example.test'), 60);
  assert.equal(cooldown.remaining('other@example.test'), 0);
  now += 59001;
  assert.equal(cooldown.remaining('USER@example.test'), 1);
  now += 999;
  assert.equal(cooldown.remaining('user@example.test'), 0);
});
test('coverage becomes stale after either coordinate changes and rejects empty or invalid input', () => {
  const result = { latitude: -12, longitude: -77, name: 'Zona QA' };
  assert.equal(currentCoverage(result, { latitude: -12, longitude: -77 }), 'Zona QA');
  assert.equal(currentCoverage(result, { latitude: -12.01, longitude: -77 }), '');
  assert.equal(currentCoverage(result, { latitude: -12, longitude: -77.01 }), '');
  for (const point of [
    { latitude: null, longitude: -77 },
    { latitude: NaN, longitude: 0 },
    { latitude: 91, longitude: 0 },
    { latitude: 0, longitude: Infinity },
    { latitude: 0, longitude: -181 },
  ]) {
    assert.equal(validCoordinates(point), false);
    assert.equal(currentCoverage(result, point), '');
  }
  assert.equal(validCoordinates({ latitude: 90, longitude: -180 }), true);
});
