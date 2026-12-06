import 'package:flutter/material.dart';

import '../view_models/scanner_view_model.dart';
import 'history_tab_view.dart';
import 'home_tab_view.dart';
import 'results_tab_view.dart';
import 'settings_tab_view.dart';

class ScannerShellView extends StatefulWidget {
  const ScannerShellView({super.key, required this.viewModel});

  final ScannerViewModel viewModel;

  @override
  State<ScannerShellView> createState() => _ScannerShellViewState();
}

class _ScannerShellViewState extends State<ScannerShellView> {
  int _tabIndex = 0;

  void _notify(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: isError ? Colors.red.shade800 : null,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 3),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final vm = widget.viewModel;
    return ListenableBuilder(
      listenable: vm,
      builder: (context, _) {
        final pct = (vm.progress * 100).round();
        return Scaffold(
          appBar: AppBar(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Scanbug Pro v3.0',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
                ),
                Text(
                  '${vm.completedCount}/${vm.totalQueueCount} ($pct%) • ${vm.statusLabel}',
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ],
            ),
            actions: [
              IconButton(
                tooltip: 'Ubah Tema',
                onPressed: vm.toggleTheme,
                icon: Icon(
                  vm.settings.themeMode == ThemeMode.dark
                      ? Icons.light_mode_rounded
                      : Icons.dark_mode_rounded,
                ),
              ),
            ],
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(3),
              child: LinearProgressIndicator(
                value: vm.totalQueueCount == 0 ? 0 : vm.progress,
                minHeight: 3,
              ),
            ),
          ),
          body: IndexedStack(
            index: _tabIndex,
            children: [
              HomeTabView(
                viewModel: vm,
                onNotify: _notify,
                onOpenResults: () => setState(() => _tabIndex = 1),
              ),
              ResultsTabView(
                viewModel: vm,
                onNotify: _notify,
              ),
              HistoryTabView(
                viewModel: vm,
                onOpenResults: () => setState(() => _tabIndex = 1),
                onNotify: _notify,
              ),
              SettingsTabView(
                viewModel: vm,
                onNotify: _notify,
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () async {
              if (vm.isScanning) {
                vm.stopScan();
                _notify('Menghentikan pemindaian...', isError: true);
              } else {
                setState(() => _tabIndex = 1);
                final msg = await vm.startScan();
                _notify(msg);
              }
            },
            backgroundColor: vm.isScanning ? Colors.redAccent : Theme.of(context).colorScheme.primary,
            foregroundColor: Colors.white,
            icon: Icon(vm.isScanning ? Icons.stop_rounded : Icons.play_arrow_rounded),
            label: Text(vm.isScanning ? 'Stop' : 'Scan'),
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _tabIndex,
            onDestinationSelected: (idx) => setState(() => _tabIndex = idx),
            destinations: const [
              NavigationDestination(icon: Icon(Icons.home_rounded), label: 'Home'),
              NavigationDestination(icon: Icon(Icons.bolt_rounded), label: 'Hasil'),
              NavigationDestination(icon: Icon(Icons.history_rounded), label: 'Riwayat'),
              NavigationDestination(icon: Icon(Icons.tune_rounded), label: 'Setting'),
            ],
          ),
        );
      },
    );
  }
}
