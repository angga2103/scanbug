import 'package:flutter/material.dart';

import '../view_models/scanner_view_model.dart';

class HistoryTabView extends StatelessWidget {
  const HistoryTabView({
    super.key,
    required this.viewModel,
    required this.onOpenResults,
    required this.onNotify,
  });

  final ScannerViewModel viewModel;
  final VoidCallback onOpenResults;
  final void Function(String message, {bool isError}) onNotify;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: viewModel,
      builder: (context, _) {
        final history = viewModel.history;
        if (history.isEmpty) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.history_rounded,
                  size: 44,
                  color: Theme.of(context).colorScheme.outline,
                ),
                const SizedBox(height: 10),
                Text(
                  'Belum ada riwayat pemindaian tersimpan.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          );
        }

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
          children: [
            Row(
              children: [
                Text(
                  'RIWAYAT PEMINDAIAN (${history.length})',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.6,
                      ),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () async {
                    await viewModel.clearHistory();
                    onNotify('Semua riwayat berhasil dihapus');
                  },
                  style: TextButton.styleFrom(foregroundColor: Colors.redAccent),
                  child: const Text('Hapus Semua', style: TextStyle(fontSize: 11)),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ...history.map((entry) {
              final sample = entry.results.take(3).map((e) => e.target).join(', ');
              final dt = entry.timestamp;
              final formatted =
                  '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year} '
                  '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';

              return Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  title: Text(
                    sample.isEmpty ? 'Sesi Scan' : sample,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                  subtitle: Text(
                    '$formatted • [${entry.engineLabel}] • ${entry.totalTargets} target • ${entry.activeCount} aktif • ${entry.cfCount} CF',
                    style: const TextStyle(fontSize: 11),
                  ),
                  trailing: FilledButton.tonal(
                    onPressed: () {
                      viewModel.loadHistoryEntry(entry);
                      onOpenResults();
                      onNotify('Riwayat dimuat ke tab Hasil');
                    },
                    style: FilledButton.styleFrom(visualDensity: VisualDensity.compact),
                    child: const Text('Buka', style: TextStyle(fontSize: 11)),
                  ),
                ),
              );
            }),
          ],
        );
      },
    );
  }
}
