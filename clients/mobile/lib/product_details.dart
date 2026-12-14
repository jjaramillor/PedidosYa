import 'package:flutter/material.dart';

String? productSelectionError(
    Map<String, dynamic> product, Iterable<String> ids) {
  final options = List<Map<String, dynamic>>.from(product['modifiers'] ?? []);
  final selected = ids.toSet();
  if (selected.any((id) => !options.any((option) => option['id'] == id))) {
    return 'Hay opciones que ya no están disponibles.';
  }
  final groups = options.map((option) => option['group'].toString()).toSet();
  for (final group in groups) {
    final choices =
        options.where((option) => option['group'] == group).toList();
    final minimum = choices.first['minimumSelections'] as int? ?? 0;
    final maximum = choices.first['maximumSelections'] as int? ?? 99;
    final count =
        choices.where((option) => selected.contains(option['id'])).length;
    if (count < minimum || count > maximum) {
      return 'Revisa las opciones de $group: de $minimum a $maximum.';
    }
  }
  return null;
}

List<dynamic> addCartSelection(List<dynamic> cart, Map<String, dynamic> product,
    String branchId, int quantity, List<String> ids) {
  if (cart.isNotEmpty && cart.first['branchId'] != branchId) {
    throw Exception('Vacía el carrito antes de cambiar de restaurante.');
  }
  final error = productSelectionError(product, ids);
  if (error != null) throw Exception(error);
  final current = cart
      .where((line) => line['productId'] == product['id'])
      .fold<int>(0, (sum, line) => sum + line['quantity'] as int);
  if (product['available'] != true ||
      quantity < 1 ||
      quantity > 99 ||
      current + quantity > (product['stock'] as int)) {
    throw Exception('No hay stock suficiente para esa cantidad.');
  }
  final selected = ids.toSet();
  final result = cart.map((line) => Map<String, dynamic>.from(line)).toList();
  final matching = result
      .where((line) =>
          line['productId'] == product['id'] &&
          Set<String>.from(line['modifierIds']).length == selected.length &&
          Set<String>.from(line['modifierIds']).containsAll(selected))
      .firstOrNull;
  if (matching != null) {
    if ((matching['quantity'] as int) + quantity > 99) {
      throw Exception('Una línea admite hasta 99 unidades.');
    }
    matching['quantity'] += quantity;
  } else {
    if (result.length >= 100) {
      throw Exception('El carrito admite hasta 100 líneas.');
    }
    result.add({
      'branchId': branchId,
      'productId': product['id'],
      'name': product['name'],
      'quantity': quantity,
      'modifierIds': ids,
      'optionNames': [
        for (final option in product['modifiers'] ?? [])
          if (selected.contains(option['id'])) option['name']
      ],
      'stock': product['stock'],
      'unavailable': false
    });
  }
  return result;
}

class ProductDetails extends StatefulWidget {
  const ProductDetails(
      {super.key, required this.product, required this.remainingStock});
  final Map<String, dynamic> product;
  final int remainingStock;
  @override
  State<ProductDetails> createState() => _ProductDetailsState();
}

class _ProductDetailsState extends State<ProductDetails> {
  final selected = <String>{};
  int quantity = 1;
  String money(int value) => 'S/ ${(value / 100).toStringAsFixed(2)}';
  @override
  Widget build(BuildContext context) {
    final product = widget.product;
    final options = List<Map<String, dynamic>>.from(product['modifiers'] ?? []);
    final groups = options.map((option) => option['group'].toString()).toSet();
    final unit = (product['price'] as int) +
        options
            .where((option) => selected.contains(option['id']))
            .fold<int>(0, (sum, option) => sum + option['price'] as int);
    final error = productSelectionError(product, selected);
    final image = Uri.tryParse((product['imageUrl'] ?? '').toString());
    final available = product['available'] == true && widget.remainingStock > 0;
    return Scaffold(
        appBar: AppBar(title: Text(product['name'])),
        body: ListView(padding: const EdgeInsets.all(20), children: [
          if (image?.scheme == 'https')
            ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Image.network(image.toString(),
                    height: 200,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const SizedBox(
                        height: 120,
                        child: Icon(Icons.restaurant_outlined, size: 64)))),
          Text(product['name'],
              style: Theme.of(context).textTheme.headlineSmall),
          Text(product['description'] ?? ''),
          Text(money(product['price'])),
          const SizedBox(height: 16),
          Text('Alérgenos declarados',
              style: Theme.of(context).textTheme.titleMedium),
          Text((product['allergens'] as List? ?? []).isEmpty
              ? 'El comercio no ha informado alérgenos.'
              : (product['allergens'] as List).join(', ')),
          for (final group in groups) ...[
            const Divider(),
            Text(group, style: Theme.of(context).textTheme.titleMedium),
            Builder(builder: (context) {
              final choices =
                  options.where((option) => option['group'] == group).toList();
              final minimum = choices.first['minimumSelections'] as int? ?? 0;
              final maximum = choices.first['maximumSelections'] as int? ?? 99;
              final count = choices
                  .where((option) => selected.contains(option['id']))
                  .length;
              return Column(children: [
                Text(minimum == maximum
                    ? 'Elige $minimum'
                    : 'Elige entre $minimum y $maximum'),
                for (final option in choices)
                  CheckboxListTile(
                      title: Text(
                          '${option['name']} (+${money(option['price'])})'),
                      value: selected.contains(option['id']),
                      onChanged: !available ||
                              (!selected.contains(option['id']) &&
                                  count >= maximum &&
                                  maximum != 1)
                          ? null
                          : (value) => setState(() {
                                if (value == true) {
                                  if (maximum == 1) {
                                    selected.removeAll(choices.map(
                                        (choice) => choice['id'] as String));
                                  }
                                  selected.add(option['id']);
                                } else {
                                  selected.remove(option['id']);
                                }
                              })),
              ]);
            }),
          ],
          const Divider(),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            IconButton(
                tooltip: 'Reducir cantidad',
                onPressed:
                    quantity <= 1 ? null : () => setState(() => quantity--),
                icon: const Icon(Icons.remove)),
            Text('Cantidad: $quantity'),
            IconButton(
                tooltip: 'Aumentar cantidad',
                onPressed: !available ||
                        quantity >= widget.remainingStock ||
                        quantity >= 99
                    ? null
                    : () => setState(() => quantity++),
                icon: const Icon(Icons.add)),
          ]),
          if (!available) const Text('Producto sin disponibilidad.'),
          if (error != null) Text(error),
          FilledButton(
              onPressed: !available || error != null
                  ? null
                  : () => Navigator.pop(context,
                      {'quantity': quantity, 'modifierIds': selected.toList()}),
              child: Text('Añadir · ${money(unit * quantity)}')),
          const Text(
              'El precio y la disponibilidad se confirman al calcular y confirmar el pedido.'),
        ]));
  }
}
