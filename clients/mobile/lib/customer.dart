import 'dart:async';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';
import 'api.dart';
import 'presentation.dart';
import 'notifications.dart';
import 'address_book.dart';
import 'account.dart';
import 'support_inbox.dart';
import 'order_history.dart';
import 'product_details.dart';
import 'order_aftercare.dart';
import 'wallet_payment.dart';

class CustomerArea extends StatefulWidget {
  const CustomerArea({super.key, required this.api});
  final DeliveryApi api;
  @override
  State<CustomerArea> createState() => _CustomerAreaState();
}

class _CustomerAreaState extends State<CustomerArea>
    with WidgetsBindingObserver {
  bool busy = false;
  int destination = 0;
  String? error;
  String? cartNotice;
  bool cartLoaded = false;
  bool cartUncertain = false;
  String? addressId;
  double latitude = -12.0464, longitude = -77.0428;
  List<dynamic> addresses = [],
      branches = [],
      products = [],
      orders = [],
      cart = [];
  dynamic branch, quote, order, delivery;
  final search = TextEditingController(),
      category = TextEditingController(),
      maximumPrice = TextEditingController(),
      maximumMinutes = TextEditingController(),
      coupon = TextEditingController(),
      tip = TextEditingController(text: '0');
  String method = 'cash';
  dynamic settings;
  Timer? polling;
  bool refreshing = false;
  int orderVersion = 0;
  double radius = 5;
  int minimumRating = 0;
  String? coverageName;
  String? checkoutId;
  Map<String, dynamic>? pendingCheckout;
  String? cancellationOrder, cancellationOperation, cancellationReason;
  String money(dynamic value) => 'S/ ${(value / 100).toStringAsFixed(2)}';
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    run(reload);
  }

  @override
  void dispose() {
    orderVersion++;
    polling?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    search.dispose();
    category.dispose();
    maximumPrice.dispose();
    maximumMinutes.dispose();
    coupon.dispose();
    tip.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      polling?.cancel();
      polling = null;
    }
  }

  Future<void> run(Future<void> Function() work) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await work();
    } catch (exception) {
      if (mounted) {
        setState(
            () => error = exception.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> reload() async {
    addresses = await widget.api.call('/addresses');
    if (!addresses.any((address) => address['id'] == addressId)) {
      addressId = addresses.isEmpty ? null : addresses.first['id'];
    }
    settings = await widget.api.call('/payments/settings');
    final enabledMethods = {
      'cash',
      if (settings?['provider'] == 'sandbox') 'card',
      for (final wallet in settings?['wallets'] ?? []) wallet['method']
    };
    if (!enabledMethods.contains(method)) method = 'cash';
    orders = await widget.api.call('/orders');
    pendingCheckout = await widget.api.pendingCheckout();
    if (!cartLoaded) await restoreCart();
    await browse();
  }

  Future<void> restoreCart() async {
    cartNotice = null;
    final saved = await widget.api.call('/cart');
    final restored = <dynamic>[];
    if (saved != null && (saved['lines'] as List).isNotEmpty) {
      List<dynamic> catalogue = [];
      try {
        catalogue = (await widget.api
            .call('/catalog/branches/${saved['branchId']}'))['products'];
      } catch (_) {
        cartNotice =
            'No pudimos comprobar el catálogo del carrito. Puedes reintentar o vaciarlo.';
      }
      for (final line in saved['lines']) {
        final product = catalogue
            .where((item) => item['id'] == line['productId'])
            .firstOrNull;
        final ids = List<String>.from(line['modifierIds']);
        restored.add({
          ...Map<String, dynamic>.from(line),
          'branchId': saved['branchId'],
          'name': product?['name'] ?? 'Producto no disponible',
          'optionNames': [
            for (final option in product?['modifiers'] ?? [])
              if (ids.contains(option['id'])) option['name']
          ],
          'stock': product?['stock'] ?? 0,
          'unavailable': product == null ||
              product['available'] != true ||
              productSelectionError(Map<String, dynamic>.from(product), ids) !=
                  null,
        });
      }
      cartNotice ??=
          'Carrito recuperado. Calcula el total para confirmar precios y disponibilidad.';
    }
    cart = restored;
    for (final line in cart) {
      final total = cart
          .where((other) => other['productId'] == line['productId'])
          .fold<int>(0, (sum, other) => sum + other['quantity'] as int);
      if (total > line['stock']) line['unavailable'] = true;
    }
    cartLoaded = true;
    cartUncertain = false;
    quote = null;
    checkoutId = null;
  }

  Future<void> commitCart(List<dynamic> next, String branchId) async {
    quote = null;
    checkoutId = null;
    try {
      await widget.api.call('/cart', method: 'PUT', body: {
        'branchId': branchId,
        'lines': next
            .map((line) => {
                  'productId': line['productId'],
                  'quantity': line['quantity'],
                  'modifierIds': line['modifierIds']
                })
            .toList()
      });
    } catch (exception) {
      cartUncertain =
          exception is! DeliveryApiException || exception.statusCode >= 500;
      cartNotice = cartUncertain
          ? 'No pudimos confirmar el carrito. Actualiza el carrito guardado antes de calcular o confirmar.'
          : 'El servidor rechazó el cambio. Revisa la disponibilidad o actualiza el carrito.';
      rethrow;
    }
    cart = next;
    cartUncertain = false;
    quote = null;
    checkoutId = null;
    cartNotice = null;
  }

  Future<void> changeQuantity(int index, int quantity) async {
    if (quantity < 1 || quantity > 99) return;
    final next = cart.map((line) => Map<String, dynamic>.from(line)).toList();
    next[index]['quantity'] = quantity;
    await commitCart(next, cart.first['branchId']);
  }

  Future<void> clearCart() async {
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
                title: const Text('¿Vaciar carrito?'),
                content:
                    const Text('Se quitarán los productos de este pedido.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Conservar')),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Vaciar carrito')),
                ]));
    if (confirmed == true && mounted && cart.isNotEmpty) {
      await commitCart([], cart.first['branchId']);
    }
  }

  Future<void> browse() async {
    branches = [];
    branch = null;
    products = [];
    coverageName = null;
    final address = addresses.where((a) => a['id'] == addressId).firstOrNull;
    if (address != null) {
      latitude = address['location']['latitude'];
      longitude = address['location']['longitude'];
    } else {
      latitude = -12.0464;
      longitude = -77.0428;
    }
    final price = maximumPrice.text.trim().isEmpty
        ? null
        : double.tryParse(maximumPrice.text.trim());
    final minutes = maximumMinutes.text.trim().isEmpty
        ? null
        : int.tryParse(maximumMinutes.text.trim());
    if ((maximumPrice.text.trim().isNotEmpty &&
            (price == null ||
                !price.isFinite ||
                price < 0 ||
                price > 1000000)) ||
        (maximumMinutes.text.trim().isNotEmpty &&
            (minutes == null || minutes < 1 || minutes > 240))) {
      throw Exception(
          'Indica un precio válido y un tiempo entre 1 y 240 minutos.');
    }
    final coverage = await widget.api.call('/coverage',
        method: 'POST', body: {'latitude': latitude, 'longitude': longitude});
    coverageName = coverage['name'];
    final query = Uri(queryParameters: {
      'latitude': latitude.toString(),
      'longitude': longitude.toString(),
      'onlyOpen': 'true',
      'text': search.text.trim(),
      'category': category.text.trim(),
      'radius': radius.toString(),
      'minimumRating': minimumRating.toString(),
      if (price != null) 'maximumPrice': (price * 100).round().toString(),
      if (minutes != null) 'maximumMinutes': minutes.toString(),
    }).query;
    branches = await widget.api.call('/catalog/search?$query');
  }

  Future<Map<String, String>?> form(String title, List<String> labels,
      {String actionLabel = 'Guardar'}) async {
    final controllers = {
      for (final label in labels) label: TextEditingController()
    };
    final result = await showDialog<Map<String, String>>(
        context: context,
        builder: (context) => AlertDialog(
                title: Text(title),
                content: SingleChildScrollView(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                  for (final label in labels)
                    TextField(
                        controller: controllers[label],
                        decoration: InputDecoration(labelText: label))
                ])),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Cancelar')),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, {
                            for (final entry in controllers.entries)
                              entry.key: entry.value.text.trim()
                          }),
                      child: Text(actionLabel))
                ]));
    for (final controller in controllers.values) {
      controller.dispose();
    }
    return result;
  }

  Future<void> address() async {
    final selected = await Navigator.of(context).push<String>(MaterialPageRoute(
        builder: (_) => AddressBook(api: widget.api, selectedId: addressId)));
    if (!mounted) return;
    if (selected != null) addressId = selected;
    quote = null;
    checkoutId = null;
    branch = null;
    products = [];
    await reload();
  }

  Future<void> openBranch(dynamic selected) async {
    final result = await widget.api.call('/catalog/branches/${selected['id']}');
    branch = result['branch'];
    products = result['products'];
  }

  Future<void> add(dynamic product) async {
    final item = Map<String, dynamic>.from(product);
    final already = cart
        .where((line) => line['productId'] == item['id'])
        .fold<int>(0, (sum, line) => sum + line['quantity'] as int);
    final selected = await Navigator.push<Map<String, dynamic>>(
        context,
        MaterialPageRoute(
            builder: (_) => ProductDetails(
                product: item,
                remainingStock: (item['stock'] as int) - already)));
    if (selected == null || !mounted) return;
    final next = addCartSelection(cart, item, branch['id'],
        selected['quantity'], List<String>.from(selected['modifierIds']));
    await commitCart(next, branch['id']);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: const Text('Añadido a tu carrito'),
          action: SnackBarAction(
              label: 'Ver carrito',
              onPressed: () => setState(() => destination = 1))));
    }
  }

  List<Map<String, dynamic>> lines() => cart
      .map((item) => {
            'productId': item['productId'],
            'quantity': item['quantity'],
            'modifierIds': item['modifierIds']
          })
      .toList();
  Future<void> saveCart() async {
    if (cart.isNotEmpty) {
      await widget.api.call('/cart',
          method: 'PUT',
          body: {'branchId': cart.first['branchId'], 'lines': lines()});
    }
  }

  Future<void> calculate() async {
    if (cartUncertain) {
      throw Exception(
          'Actualiza el carrito guardado antes de calcular el total.');
    }
    if (addressId == null || cart.isEmpty) {
      throw Exception('Selecciona una dirección y añade productos.');
    }
    checkoutId = null;
    quote = await widget.api.call('/quotes', method: 'POST', body: {
      'addressId': addressId,
      'branchId': cart.first['branchId'],
      'lines': lines(),
      'coupon': coupon.text.isEmpty ? null : coupon.text,
      'tip': ((double.tryParse(tip.text) ?? 0) * 100).round()
    });
  }

  Future<void> checkout() async {
    if (pendingCheckout != null ||
        orders.any((item) => item['state'] == 'payment_pending')) {
      throw Exception(
          'Recupera la compra pendiente desde Pedidos antes de crear otra.');
    }
    if (quote == null) throw Exception('Calcula el total.');
    checkoutId ??= const Uuid().v4();
    final body = {
      'operationId': checkoutId,
      'quoteId': quote['id'],
      'method': method,
      'cardToken': method == 'card'
          ? '${'{'}"token":"sandbox-approved","paymentMethodId":"visa","issuerId":null}'
          : null
    };
    if (method != 'card') {
      pendingCheckout = {
        'operationId': checkoutId,
        'quoteId': quote['id'],
        'method': method
      };
      await widget.api.saveCheckout(pendingCheckout!);
    }
    dynamic placed;
    try {
      placed = await widget.api
          .call('/orders', method: 'POST', body: body, retry: false);
    } on DeliveryApiException catch (e) {
      if ([
        'quote_expired',
        'quote_used',
        'checkout_pending',
        'cash_disabled',
        'wallet_disabled',
        'invalid_checkout'
      ].contains(e.code)) {
        await widget.api.clearCheckout();
        pendingCheckout = null;
        quote = null;
        checkoutId = null;
      }
      rethrow;
    }
    await widget.api.clearCheckout();
    pendingCheckout = null;
    cartNotice =
        'Solicitud recibida. Conservamos tu carrito; consulta el resultado en Pedidos y no vuelvas a pagar.';
    quote = null;
    orders = await widget.api.call('/orders');
    await openOrder(placed['id']);
    destination = 2;
  }

  Future<void> recoverCheckout(bool retry) async {
    final intent = pendingCheckout;
    if (intent == null) return;
    dynamic recovered;
    try {
      recovered = retry
          ? await widget.api.call('/orders',
              method: 'POST',
              body: {...intent, 'cardToken': null},
              retry: false)
          : await widget.api.call('/orders/${intent['operationId']}');
    } on DeliveryApiException catch (e) {
      if (retry &&
          [
            'quote_expired',
            'quote_used',
            'checkout_pending',
            'cash_disabled',
            'wallet_disabled',
            'invalid_checkout'
          ].contains(e.code)) {
        await widget.api.clearCheckout();
        pendingCheckout = null;
        quote = null;
        checkoutId = null;
        orders = await widget.api.call('/orders');
      }
      rethrow;
    }
    await widget.api.clearCheckout();
    pendingCheckout = null;
    quote = null;
    checkoutId = null;
    await openOrder(recovered['id']);
    orders = await widget.api.call('/orders');
    destination = 2;
  }

  Future<void> webCheckout() async {
    if (pendingCheckout != null ||
        orders.any((item) => item['state'] == 'payment_pending')) {
      throw Exception('Recupera tu compra pendiente antes de crear otra.');
    }
    if (cartUncertain) {
      throw Exception('Actualiza el carrito guardado antes de ir al pago.');
    }
    await saveCart();
    final uri = Uri.parse(const String.fromEnvironment('WEB_URL',
        defaultValue: 'https://localhost:4200'));
    if (uri.scheme != 'https' && !const bool.fromEnvironment('ALLOW_HTTP')) {
      throw Exception('El checkout requiere HTTPS.');
    }
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      throw Exception('No se pudo abrir el checkout seguro.');
    }
  }

  Future<void> openOrder(String id) async {
    final version = ++orderVersion;
    polling?.cancel();
    polling = null;
    final selected = await widget.api.call('/orders/$id');
    dynamic fulfillment;
    try {
      fulfillment = await widget.api.call('/deliveries/$id');
    } catch (_) {/* Not assigned yet. */}
    if (!mounted || version != orderVersion) return;
    order = selected;
    delivery = fulfillment;
    if (!['closed', 'cancelled', 'returned'].contains(order['state'])) {
      polling = Timer.periodic(const Duration(seconds: 10), (_) async {
        if (busy || refreshing || version != orderVersion) return;
        refreshing = true;
        try {
          final fresh = await widget.api.call('/orders/$id');
          dynamic fulfillment;
          try {
            fulfillment = await widget.api.call('/deliveries/$id');
          } catch (_) {}
          if (mounted && version == orderVersion) {
            setState(() {
              order = fresh;
              delivery = fulfillment;
            });
          }
          if (version == orderVersion &&
              ['closed', 'cancelled', 'returned'].contains(fresh['state'])) {
            polling?.cancel();
            polling = null;
          }
        } catch (exception) {
          if (mounted && version == orderVersion) {
            setState(() => error = exception.toString());
          }
        } finally {
          refreshing = false;
        }
      });
    }
  }

  Future<void> aftercare() async {
    final changed = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
            builder: (_) => OrderAftercare(
                api: widget.api, order: Map<String, dynamic>.from(order))));
    if (!mounted) return;
    await run(() async {
      quote = null;
      checkoutId = null;
      cartUncertain = true;
      await restoreCart();
      if (changed == true) destination = 1;
    });
  }

  Future<void> support() async {
    final input = await form('Solicitar ayuda', ['Asunto', 'Descripción']);
    if (input == null) return;
    await widget.api.call('/support/cases', method: 'POST', body: {
      'orderId': order['id'],
      'subject': input['Asunto'],
      'description': input['Descripción'],
      'evidenceIds': []
    });
  }

  Future<void> cancelOrder() async {
    final id = order['id'] as String;
    final input = await form('Cancelar pedido', ['Motivo de cancelación'],
        actionLabel: 'Continuar');
    if (input == null || !mounted) return;
    final reason = input['Motivo de cancelación']!.trim();
    if (reason.isEmpty || reason.length > 500) {
      throw Exception('Indica un motivo de hasta 500 caracteres.');
    }
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
                title: const Text('¿Confirmar cancelación?'),
                content: const Text(
                    'El pedido no podrá reabrirse. La cancelación depende de que el restaurante todavía no lo haya aceptado.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Conservar pedido')),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Confirmar cancelación'))
                ]));
    if (confirmed != true || !mounted) return;
    if (cancellationOrder != id || cancellationReason != reason) {
      cancellationOrder = id;
      cancellationReason = reason;
      cancellationOperation = const Uuid().v4();
    }
    Object? failure;
    try {
      await widget.api.call('/orders/$id/actions', method: 'POST', body: {
        'operationId': cancellationOperation,
        'state': 'cancelled',
        'reason': reason
      });
    } catch (exception) {
      failure = exception;
    }
    await openOrder(id);
    orders = await widget.api.call('/orders');
    if (failure != null && order['state'] != 'cancelled') throw failure;
    cancellationOperation = null;
    cancellationOrder = null;
    cancellationReason = null;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: const Text('delivery · a tu gusto'), actions: [
        AccountButton(api: widget.api),
        NotificationButton(api: widget.api)
      ]),
      bottomNavigationBar: NavigationBar(
          selectedIndex: destination,
          onDestinationSelected:
              busy ? null : (value) => setState(() => destination = value),
          destinations: const [
            NavigationDestination(
                icon: Icon(Icons.restaurant_outlined), label: 'Explorar'),
            NavigationDestination(
                icon: Icon(Icons.shopping_bag_outlined), label: 'Carrito'),
            NavigationDestination(
                icon: Icon(Icons.receipt_long_outlined), label: 'Pedidos')
          ]),
      body: SafeArea(
          top: false,
          child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              children: [
                if (busy) const LinearProgressIndicator(),
                if (error != null)
                  Text(error!,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.error)),
                if (destination == 0) ...[
                  const IntroPanel(
                      eyebrow: 'A TU GUSTO. A TU PUERTA.',
                      title: 'Hoy se come rico.',
                      description:
                          'Explora los restaurantes de tu zona y encuentra tu próximo favorito.'),
                  const SectionTitle('Tu dirección de entrega'),
                  DropdownButton<String>(
                      isExpanded: true,
                      value: addresses.any((a) => a['id'] == addressId)
                          ? addressId
                          : null,
                      hint: const Text('Dirección de entrega'),
                      items: [
                        for (final item in addresses)
                          DropdownMenuItem(
                              value: item['id'] as String,
                              child:
                                  Text('${item['label']} · ${item['street']}'))
                      ],
                      onChanged: busy
                          ? null
                          : (value) {
                              setState(() {
                                addressId = value;
                                quote = null;
                                checkoutId = null;
                                branch = null;
                                products = [];
                                branches = [];
                                coverageName = null;
                              });
                              run(browse);
                            }),
                  OutlinedButton(
                      onPressed: busy ? null : () => run(address),
                      child: const Text('Gestionar direcciones')),
                  if (coverageName != null) Text('Cobertura: $coverageName'),
                  TextField(
                      controller: search,
                      decoration: const InputDecoration(
                          labelText: 'Restaurante o producto')),
                  FilledButton(
                      onPressed: busy ? null : () => run(browse),
                      child: const Text('Buscar restaurantes')),
                  ExpansionTile(
                      title: const Text('Filtros de búsqueda'),
                      children: [
                        TextField(
                            controller: category,
                            decoration: const InputDecoration(
                                labelText: 'Categoría',
                                hintText: 'Pizza, criollo…')),
                        Text('Distancia máxima: ${radius.round()} km'),
                        Slider(
                            value: radius,
                            min: 1,
                            max: 50,
                            divisions: 49,
                            label: '${radius.round()} km',
                            onChanged: busy
                                ? null
                                : (value) => setState(() => radius = value)),
                        TextField(
                            controller: maximumPrice,
                            keyboardType: const TextInputType.numberWithOptions(
                                decimal: true),
                            decoration: const InputDecoration(
                                labelText: 'Precio máximo de producto (S/)')),
                        TextField(
                            controller: maximumMinutes,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                                labelText: 'Tiempo máximo estimado (minutos)')),
                        DropdownButtonFormField<int>(
                            key: ValueKey(minimumRating),
                            value: minimumRating,
                            decoration: const InputDecoration(
                                labelText: 'Valoración mínima'),
                            items: [
                              for (final stars in [0, 3, 4, 5])
                                DropdownMenuItem(
                                    value: stars,
                                    child: Text(stars == 0
                                        ? 'Cualquiera'
                                        : '$stars estrellas')),
                            ],
                            onChanged: busy
                                ? null
                                : (value) =>
                                    setState(() => minimumRating = value ?? 0)),
                        TextButton(
                            onPressed: busy
                                ? null
                                : () {
                                    setState(() {
                                      category.clear();
                                      maximumPrice.clear();
                                      maximumMinutes.clear();
                                      radius = 5;
                                      minimumRating = 0;
                                    });
                                    run(browse);
                                  },
                            child: const Text('Limpiar filtros')),
                        FilledButton(
                            onPressed: busy ? null : () => run(browse),
                            child: const Text('Aplicar filtros')),
                      ]),
                  const SectionTitle('¿Qué se te antoja?'),
                  if (!busy && branches.isEmpty)
                    const Text(
                        'No encontramos restaurantes. Prueba otra búsqueda o dirección.'),
                  for (final item in branches)
                    Card(
                        child: ListTile(
                            leading: const CircleAvatar(
                                backgroundColor: Color(0xffeeeee3),
                                child:
                                    Icon(Icons.restaurant_rounded, color: ink)),
                            trailing: const Icon(Icons.arrow_forward_rounded),
                            title: Text(item['branch']['name']),
                            subtitle: Text(
                                '${item['etaMinutes']} min · ★ ${item['rating']}'),
                            onTap: busy
                                ? null
                                : () => run(() => openBranch(item['branch'])))),
                  if (branch != null) ...[
                    Text(branch['name'],
                        style: const TextStyle(
                            fontSize: 24, fontWeight: FontWeight.bold)),
                    for (final product in products)
                      Card(
                          child: ListTile(
                              title: Text(product['name']),
                              subtitle: Text(
                                  '${product['description']} · ${money(product['price'])}'),
                              trailing: const Icon(Icons.chevron_right),
                              onTap:
                                  busy ? null : () => run(() => add(product))))
                  ],
                ],
                if (destination == 1) ...[
                  const SectionTitle('Tu carrito',
                      subtitle: 'Revisa tu pedido antes de confirmar.'),
                  if (cart.isEmpty)
                    const Text(
                        'Tu carrito está vacío. Explora restaurantes para añadir algo rico.'),
                  if (cart.isNotEmpty) ...[
                    if (cartNotice != null) Text(cartNotice!),
                    OutlinedButton(
                        onPressed: busy ? null : () => run(clearCart),
                        child: const Text('Vaciar carrito')),
                    TextButton(
                        onPressed: busy
                            ? null
                            : () => run(() async {
                                  cartNotice = null;
                                  await restoreCart();
                                }),
                        child: const Text('Actualizar carrito guardado')),
                    const Divider(),
                    for (var i = 0; i < cart.length; i++)
                      ListTile(
                          title: Text(
                              '${cart[i]['quantity']} × ${cart[i]['name']}'),
                          subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text((cart[i]['optionNames'] as List? ?? [])
                                    .join(', ')),
                                if (cart[i]['unavailable'] == true)
                                  const Text(
                                      'Revisa la disponibilidad de este producto antes de confirmar.'),
                                Row(children: [
                                  IconButton(
                                      tooltip: 'Reducir unidades',
                                      onPressed:
                                          busy || cart[i]['quantity'] <= 1
                                              ? null
                                              : () => run(() => changeQuantity(
                                                  i, cart[i]['quantity'] - 1)),
                                      icon: const Icon(Icons.remove)),
                                  IconButton(
                                      tooltip: 'Aumentar unidades',
                                      onPressed:
                                          busy || cart[i]['quantity'] >= 99
                                              ? null
                                              : () => run(() => changeQuantity(
                                                  i, cart[i]['quantity'] + 1)),
                                      icon: const Icon(Icons.add)),
                                ]),
                              ]),
                          trailing: IconButton(
                              icon: const Icon(Icons.delete_outline),
                              onPressed: busy
                                  ? null
                                  : () => run(() async {
                                        final branchId = cart[i]['branchId'];
                                        final next = List<dynamic>.from(cart)
                                          ..removeAt(i);
                                        await commitCart(next, branchId);
                                      }))),
                    TextField(
                        controller: coupon,
                        decoration: const InputDecoration(labelText: 'Cupón'),
                        onChanged: (_) => setState(() => quote = null)),
                    TextField(
                        controller: tip,
                        keyboardType: TextInputType.number,
                        decoration:
                            const InputDecoration(labelText: 'Propina (S/)'),
                        onChanged: (_) => setState(() => quote = null)),
                    OutlinedButton(
                        onPressed: busy ? null : () => run(calculate),
                        child: const Text('Calcular total')),
                    if (quote != null) ...[
                      Text('Productos: ${money(quote['subtotal'])}'),
                      Text(
                          'Entrega: ${money(quote['delivery'])} · Servicio: ${money(quote['service'])}'),
                      Text(
                          'Descuento: ${money(quote['discount'])} · Propina: ${money(quote['tip'])}'),
                      Text('Total: ${money(quote['total'])}',
                          style: const TextStyle(
                              fontSize: 22, fontWeight: FontWeight.bold)),
                      DropdownButton<String>(
                          value: method,
                          items: [
                            const DropdownMenuItem(
                                value: 'cash',
                                child: Text('Efectivo (si está habilitado)')),
                            if (settings?['provider'] == 'sandbox')
                              const DropdownMenuItem(
                                  value: 'card',
                                  child: Text(
                                      'Tarjeta de prueba, sin cobro real')),
                            for (final wallet in settings?['wallets'] ?? [])
                              DropdownMenuItem(
                                  value: wallet['method'] as String,
                                  child: Text(
                                      '${wallet['method'].toString().toUpperCase()} · verificación manual'))
                          ],
                          onChanged: busy
                              ? null
                              : (value) => setState(() => method = value!)),
                      FilledButton(
                          onPressed: busy ? null : () => run(checkout),
                          child: const Text('Confirmar pedido')),
                      if (settings?['provider'] == 'mercadopago')
                        OutlinedButton(
                            onPressed: busy ? null : () => run(webCheckout),
                            child: const Text(
                                'Pagar con tarjeta en el checkout seguro'))
                    ]
                  ],
                ],
                if (destination == 2) ...[
                  const Divider(),
                  const Text('Mis pedidos',
                      style:
                          TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
                  OutlinedButton(
                      onPressed: busy ? null : () => run(reload),
                      child: const Text('Actualizar')),
                  if (!busy && orders.isEmpty)
                    const Text(
                        'Aún no tienes pedidos. Cuando confirmes uno podrás seguirlo aquí.'),
                  if (pendingCheckout != null) ...[
                    const Text(
                        'Solicitud sin confirmar. Recupera antes de crear otra compra; el carrito se conserva.'),
                    OutlinedButton(
                        onPressed: busy
                            ? null
                            : () => run(() => recoverCheckout(false)),
                        child: const Text('Recuperar solicitud de compra')),
                    OutlinedButton(
                        onPressed: busy
                            ? null
                            : () => run(() => recoverCheckout(true)),
                        child: const Text('Reintentar la misma solicitud')),
                  ],
                  for (final item in orders)
                    ListTile(
                        title: Text(item['quote']['branch']['name']),
                        subtitle: Text(
                            '${deliveryStateLabel(item['state'] as String)} · ${money(item['quote']['total'])}'),
                        onTap: busy
                            ? null
                            : () => run(() => openOrder(item['id']))),
                  if (order != null) ...[
                    if (['yape', 'plin'].contains(order['method']))
                      OutlinedButton(
                          onPressed: busy
                              ? null
                              : () => Navigator.push(
                                  context,
                                  MaterialPageRoute<void>(
                                      builder: (_) => WalletPayment(
                                          api: widget.api,
                                          orderId: order['id']))),
                          child: const Text('Ver pago Yape / Plin pendiente')),
                    Text(
                        'Estado: ${deliveryStateLabel(order['state'] as String)}'),
                    Text('Destino: ${order['quote']['address']['street']}'),
                    OutlinedButton.icon(
                        onPressed: busy
                            ? null
                            : () => Navigator.push(
                                context,
                                MaterialPageRoute<void>(
                                    builder: (_) => OrderHistory(
                                        api: widget.api,
                                        orderId: order['id']))),
                        icon: const Icon(Icons.history),
                        label: const Text('Historial del pedido')),
                    if (['payment_pending', 'confirmed']
                        .contains(order['state']))
                      OutlinedButton(
                          onPressed: busy ? null : () => run(cancelOrder),
                          child: const Text('Cancelar pedido')),
                    if (delivery?['deliveryPin'] != null)
                      Text('Código de entrega: ${delivery['deliveryPin']}',
                          style: const TextStyle(
                              fontSize: 24, fontWeight: FontWeight.bold)),
                    if (delivery?['etaMinutes'] != null)
                      Text('Llegada estimada: ${delivery['etaMinutes']} min'),
                    OutlinedButton(
                        onPressed: busy ? null : aftercare,
                        child: const Text('Detalle, pago y valoración')),
                    OutlinedButton(
                        onPressed: busy ? null : () => run(support),
                        child: const Text('Solicitar ayuda')),
                    OutlinedButton(
                        onPressed: busy
                            ? null
                            : () => Navigator.push(
                                context,
                                MaterialPageRoute<void>(
                                    builder: (_) => SupportInbox(
                                        api: widget.api,
                                        orderId: order['id']))),
                        child: const Text('Ver solicitudes de este pedido')),
                  ]
                ],
              ])));
}
