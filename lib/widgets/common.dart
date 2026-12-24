import 'package:flutter/material.dart';
import '../models/records.dart';

void showMessage(BuildContext context, Object message) {
  ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(message.toString())));
}

Future<bool> confirm(
    BuildContext context, String title, String message, String action) async {
  return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
                title: Text(title),
                content: Text(message),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Cancel')),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: Text(action)),
                ],
              )) ??
      false;
}

class ContentStatePanel extends StatelessWidget {
  final IconData icon;
  final String title, message;
  const ContentStatePanel(
      {super.key,
      required this.icon,
      required this.title,
      required this.message});
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          Icon(icon, size: 38, color: Theme.of(context).colorScheme.primary),
          const SizedBox(height: 12),
          Text(title, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 6),
          Text(message, textAlign: TextAlign.center)
        ],
      ));
}

// Polymorphism: both Meeting and Commitment expose displayTitle differently.
class RecordTitle extends StatelessWidget {
  final ApplicationRecordBase record;
  const RecordTitle({super.key, required this.record});
  @override
  Widget build(BuildContext context) =>
      Text(record.displayTitle, maxLines: 2, overflow: TextOverflow.ellipsis);
}

class SectionTitle extends StatelessWidget {
  final String title;
  const SectionTitle(this.title, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 8),
      child: Text(title, style: Theme.of(context).textTheme.titleLarge));
}
