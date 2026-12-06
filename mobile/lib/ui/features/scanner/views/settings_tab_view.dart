import 'package:flutter/material.dart';

import '../../../../domain/models/app_settings.dart';
import '../view_models/scanner_view_model.dart';

class SettingsTabView extends StatefulWidget {
  const SettingsTabView({
    super.key,
    required this.viewModel,
    required this.onNotify,
  });

  final ScannerViewModel viewModel;
  final void Function(String message, {bool isError}) onNotify;

  @override
  State<SettingsTabView> createState() => _SettingsTabViewState();
}

class _SettingsTabViewState extends State<SettingsTabView> {
  late TextEditingController _portsCtrl;
  late TextEditingController _sniCtrl;
  late bool _autoSubdomain;
  late int _threads;
  late int _timeoutMs;
  late bool _probeHttp;
  late ThemeMode _themeMode;

  @override
  void initState() {
    super.initState();
    final s = widget.viewModel.settings;
    _portsCtrl = TextEditingController(text: s.ports);
    _sniCtrl = TextEditingController(text: s.customSni);
    _autoSubdomain = s.autoSubdomain;
    _threads = s.threads;
    _timeoutMs = s.timeoutMs;
    _probeHttp = s.probeHttp;
    _themeMode = s.themeMode;
  }

  @override
  void dispose() {
    _portsCtrl.dispose();
    _sniCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final next = AppSettings(
      autoSubdomain: _autoSubdomain,
      threads: _threads,
      timeoutMs: _timeoutMs,
      ports: _portsCtrl.text.trim().isEmpty ? '80,443' : _portsCtrl.text.trim(),
      probeHttp: _probeHttp,
      customSni: _sniCtrl.text.trim(),
      themeMode: _themeMode,
    );
    await widget.viewModel.updateSettings(next);
    widget.onNotify('Pengaturan berhasil disimpan!');
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'PARAMETER SCANNER (MODE DATA HP)',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.6,
                      ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _portsCtrl,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
                  decoration: const InputDecoration(
                    labelText: 'Target Ports (pisahkan koma)',
                    hintText: '80,443',
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  children: [
                    ActionChip(
                      label: const Text('80,443 (Cepat)', style: TextStyle(fontSize: 11)),
                      onPressed: () => setState(() => _portsCtrl.text = '80,443'),
                    ),
                    ActionChip(
                      label: const Text('80,443,8080,8443', style: TextStyle(fontSize: 11)),
                      onPressed: () => setState(() => _portsCtrl.text = '80,443,8080,8443'),
                    ),
                    ActionChip(
                      label: const Text('CF Full', style: TextStyle(fontSize: 11)),
                      onPressed: () => setState(
                        () => _portsCtrl.text = '80,443,2052,2082,2086,2095,8080,8443',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _sniCtrl,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
                  decoration: const InputDecoration(
                    labelText: 'Custom SNI / Host Header (Opsional)',
                    hintText: 'Kosongkan untuk pakai domain target asli',
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Concurrency / Threads', style: TextStyle(fontSize: 12)),
                    Text('$_threads', style: const TextStyle(fontWeight: FontWeight.bold)),
                  ],
                ),
                Slider(
                  value: _threads.toDouble(),
                  min: 1,
                  max: 25,
                  divisions: 24,
                  onChanged: (v) => setState(() => _threads = v.round()),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Timeout per koneksi', style: TextStyle(fontSize: 12)),
                    Text('$_timeoutMs ms', style: const TextStyle(fontWeight: FontWeight.bold)),
                  ],
                ),
                Slider(
                  value: _timeoutMs.toDouble(),
                  min: 1000,
                  max: 10000,
                  divisions: 18,
                  onChanged: (v) => setState(() => _timeoutMs = v.round()),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Auto Cari Subdomain',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text(
                    'Otomatis cari & scan subdomain saat memasukkan domain',
                    style: TextStyle(fontSize: 11),
                  ),
                  value: _autoSubdomain,
                  onChanged: (v) => setState(() => _autoSubdomain = v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'HTTP / TLS / WebSocket Probe',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text(
                    'Cek status HTTP, header Server, CDN & dukungan WebSocket',
                    style: TextStyle(fontSize: 11),
                  ),
                  value: _probeHttp,
                  onChanged: (v) => setState(() => _probeHttp = v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Mode Gelap (Dark Theme)',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  value: _themeMode == ThemeMode.dark,
                  onChanged: (isDark) => setState(
                    () => _themeMode = isDark ? ThemeMode.dark : ThemeMode.light,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.save_rounded),
            label: const Text('Simpan Pengaturan'),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
          ),
        ),
      ],
    );
  }
}
