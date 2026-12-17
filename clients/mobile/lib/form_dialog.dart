import 'package:flutter/material.dart';

/// Controllers live as long as the dialog route, including its exit animation.
class FormDialog extends StatefulWidget {
  const FormDialog(
      {super.key,
      required this.title,
      required this.labels,
      this.actionLabel = 'Guardar'});
  final String title;
  final List<String> labels;
  final String actionLabel;
  @override
  State<FormDialog> createState() => _FormDialogState();
}

class _FormDialogState extends State<FormDialog> {
  late final controllers = {
    for (final label in widget.labels) label: TextEditingController()
  };
  @override
  void dispose() {
    for (final controller in controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
          title: Text(widget.title),
          content: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
            for (final label in widget.labels)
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
                child: Text(widget.actionLabel))
          ]);
}
