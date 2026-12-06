import 'dart:collection';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../data/repositories/scan_repository.dart';
import '../../../../data/services/cdn_detector.dart';
import '../../../../domain/models/app_settings.dart';
import '../../../../domain/models/scan_models.dart';

enum ResultFilter { all, active, cf, otherCdn, nonCf, ws }

enum ResultSort { newest, latency, activeFirst }

class ScannerViewModel extends ChangeNotifier {
  ScannerViewModel({required ScanRepository repository}) : _repo = repository;

  final ScanRepository _repo;

  AppSettings _settings = const AppSettings();
  AppSettings get settings => _settings;

  List<DomainScanResult> _results = [];
  List<DomainScanResult> get results => List.unmodifiable(_results);

  List<ScanHistoryEntry> _history = [];
  List<ScanHistoryEntry> get history => List.unmodifiable(_history);

  DeviceNetworkInfo? _networkInfo;
  DeviceNetworkInfo? get networkInfo => _networkInfo;

  bool _isCheckingNetwork = false;
  bool get isCheckingNetwork => _isCheckingNetwork;

  bool _isScanning = false;
  bool get isScanning => _isScanning;

  bool _stopRequested = false;

  int _totalQueueCount = 0;
  int get totalQueueCount => _totalQueueCount;

  int _completedCount = 0;
  int get completedCount => _completedCount;

  double get progress =>
      _totalQueueCount == 0 ? 0.0 : (_completedCount / _totalQueueCount).clamp(0.0, 1.0);

  String _statusLabel = 'SIAP';
  String get statusLabel => _statusLabel;

  String _liveActivity = '';
  String get liveActivity => _liveActivity;

  ResultFilter _filter = ResultFilter.all;
  ResultFilter get filter => _filter;

  ResultSort _sort = ResultSort.newest;
  ResultSort get sort => _sort;

  String _searchQuery = '';
  String get searchQuery => _searchQuery;

  String _rawInput = '';
  String get rawInput => _rawInput;

  int get parsedTargetCount => _repo.parseTargets(_rawInput).length;

  int get activeCount => _results.where((r) => r.isActive).length;

  int get activeCfIpCount => _results
      .where((r) => r.isActive)
      .expand((r) => r.ipResults)
      .where((ip) => ip.isCf && ip.hasOpenPort)
      .map((ip) => ip.ip)
      .toSet()
      .length;

  int get wsOrCdnActiveCount => _results
      .where((r) => r.isActive && (r.hasWebSocket || r.hasCloudflare || r.hasOtherCdn))
      .length;

  List<DomainScanResult> get filteredResults {
    final q = _searchQuery.trim().toLowerCase();
    final filtered = _results.where((item) {
      switch (_filter) {
        case ResultFilter.all:
          break;
        case ResultFilter.active:
          if (!item.isActive) return false;
        case ResultFilter.cf:
          if (!item.isActive || !item.hasCloudflare) return false;
        case ResultFilter.otherCdn:
          if (!item.isActive || !item.hasOtherCdn) return false;
        case ResultFilter.nonCf:
          if (!item.isActive || item.hasCloudflare) return false;
        case ResultFilter.ws:
          if (!item.hasWebSocket) return false;
      }

      if (q.isEmpty) return true;
      final hay = StringBuffer(item.target.toLowerCase());
      for (final c in item.cnames) {
        hay
          ..write(' ')
          ..write(c.toLowerCase());
      }
      for (final ip in item.ipResults) {
        hay
          ..write(' ')
          ..write(ip.ip)
          ..write(' ')
          ..write(ip.country.toLowerCase())
          ..write(' ')
          ..write(ip.isp.toLowerCase())
          ..write(' ')
          ..write((ip.cdn ?? '').toLowerCase())
          ..write(' ')
          ..write((ip.probe?.server ?? '').toLowerCase());
      }
      return hay.toString().contains(q);
    }).toList();

    switch (_sort) {
      case ResultSort.newest:
        return filtered.reversed.toList();
      case ResultSort.latency:
        filtered.sort((a, b) => a.bestLatency.compareTo(b.bestLatency));
        return filtered;
      case ResultSort.activeFirst:
        filtered.sort((a, b) => (b.isActive ? 1 : 0).compareTo(a.isActive ? 1 : 0));
        return filtered;
    }
  }

  Future<void> initialize() async {
    _settings = await _repo.loadSettings();
    _history = await _repo.loadHistory();
    notifyListeners();
  }

  Future<void> refreshDeviceNetwork() async {
    if (_isCheckingNetwork) return;
    _isCheckingNetwork = true;
    notifyListeners();
    _networkInfo = await _repo.fetchDeviceNetworkInfo();
    _isCheckingNetwork = false;
    notifyListeners();
  }

  void setRawInput(String value) {
    _rawInput = value;
    notifyListeners();
  }

  String dedupeInput() {
    final cleaned = _repo.parseTargets(_rawInput);
    _rawInput = cleaned.join('\n');
    notifyListeners();
    return _rawInput;
  }

  void setFilter(ResultFilter next) {
    _filter = next;
    notifyListeners();
  }

  void setSort(ResultSort next) {
    _sort = next;
    notifyListeners();
  }

  void setSearchQuery(String query) {
    _searchQuery = query;
    notifyListeners();
  }

  Future<void> updateSettings(AppSettings next) async {
    _settings = next;
    await _repo.saveSettings(next);
    notifyListeners();
  }

  Future<void> toggleAutoSubdomain(bool enabled) async {
    await updateSettings(_settings.copyWith(autoSubdomain: enabled));
  }

  Future<void> toggleTheme() async {
    final nextMode = _settings.themeMode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    await updateSettings(_settings.copyWith(themeMode: nextMode));
  }

  /// Fully automatic scan:
  /// - Accepts any Domain, IPv4, IP:Port, or CIDR cleanly.
  /// - Immediately scans initial targets so results appear right away.
  /// - If Auto Subdomain is ON and domains exist, discovers & scans subdomains automatically.
  Future<String> startScan() async {
    if (_isScanning) return 'Pemindaian sedang berlangsung.';

    final initialTargets = _repo.parseTargets(_rawInput);
    if (initialTargets.isEmpty) {
      return 'Masukkan minimal 1 domain, IP, atau CIDR yang valid.';
    }

    _isScanning = true;
    _stopRequested = false;
    _results = [];
    _completedCount = 0;
    _totalQueueCount = initialTargets.length;
    _statusLabel = 'SCANNING';
    _liveActivity = 'Memulai pemindaian ${initialTargets.length} target...';
    notifyListeners();

    final seenTargets = <String>{...initialTargets};
    final queue = Queue<String>.from(initialTargets);
    bool discoveryDone = true;

    final domainRoots = initialTargets.where((t) => !CdnDetector.isIpv4(t)).toList();
    Future<void>? discoveryFuture;

    if (_settings.autoSubdomain && domainRoots.isNotEmpty) {
      discoveryDone = false;
      discoveryFuture = () async {
        int foundTotal = 0;
        for (final root in domainRoots) {
          if (_stopRequested) break;
          _liveActivity = 'Mencari subdomain otomatis untuk $root...';
          notifyListeners();
          try {
            final subs = await _repo.discoverSubdomains(root);
            int addedForRoot = 0;
            for (final sub in subs) {
              if (_stopRequested) break;
              if (seenTargets.add(sub)) {
                queue.add(sub);
                _totalQueueCount++;
                addedForRoot++;
                foundTotal++;
              }
            }
            if (addedForRoot > 0) {
              _liveActivity = 'Menemukan $foundTotal subdomain, memindai otomatis...';
              notifyListeners();
            }
          } catch (_) {}
        }
        discoveryDone = true;
        notifyListeners();
      }();
    }

    Future<void> worker() async {
      while (!_stopRequested) {
        if (queue.isEmpty) {
          if (discoveryDone) break;
          await Future<void>.delayed(const Duration(milliseconds: 120));
          continue;
        }
        final target = queue.removeFirst();
        _liveActivity = 'Memindai $target...';
        notifyListeners();

        try {
          final outcome = await _repo.scanTarget(
            target: target,
            settings: _settings,
          );
          _results.add(outcome);
        } catch (e) {
          _results.add(
            DomainScanResult(
              target: target,
              ipResults: const [],
              isActive: false,
              diagnosticNote: 'Gagal memindai: $e',
            ),
          );
        }
        _completedCount++;
        notifyListeners();
      }
    }

    final workerCount = _settings.threads.clamp(1, 25);
    await Future.wait([
      if (discoveryFuture != null) discoveryFuture,
      ...List.generate(workerCount, (_) => worker()),
    ]);

    _isScanning = false;
    _statusLabel = _stopRequested ? 'DIHENTIKAN' : 'SELESAI';
    _liveActivity = _stopRequested
        ? 'Dihentikan pada $_completedCount/$_totalQueueCount target.'
        : 'Selesai: $activeCount aktif dari $_completedCount target.';

    if (_results.isNotEmpty) {
      final entry = ScanHistoryEntry(
        id: DateTime.now().millisecondsSinceEpoch,
        timestamp: DateTime.now(),
        totalTargets: _completedCount,
        activeCount: activeCount,
        cfCount: activeCfIpCount,
        results: List<DomainScanResult>.from(_results),
      );
      _history = [entry, ..._history].take(20).toList();
      await _repo.saveHistory(_history);
    }

    notifyListeners();
    if (_stopRequested) return 'Pemindaian dihentikan.';
    return 'Scan selesai! $activeCount target aktif dari $_completedCount target.';
  }

  void stopScan() {
    if (!_isScanning) return;
    _stopRequested = true;
    notifyListeners();
  }

  void loadHistoryEntry(ScanHistoryEntry entry) {
    _results = List<DomainScanResult>.from(entry.results);
    _totalQueueCount = entry.totalTargets;
    _completedCount = entry.results.length;
    _statusLabel = 'RIWAYAT';
    _liveActivity = 'Menampilkan riwayat (${entry.activeCount} aktif dari ${entry.totalTargets}).';
    notifyListeners();
  }

  Future<void> clearHistory() async {
    _history = [];
    await _repo.clearHistory();
    notifyListeners();
  }

  Future<String> copyActiveToClipboard() async {
    if (activeCount == 0) return 'Belum ada target aktif untuk disalin.';
    final text = _repo.formatActiveReport(_results);
    await Clipboard.setData(ClipboardData(text: text));
    return 'Hasil $activeCount target aktif disalin ke clipboard!';
  }

  Future<String> shareReport({bool asCsv = false}) async {
    if (_results.isEmpty) return 'Lakukan scan terlebih dahulu.';
    if (!asCsv) {
      final text = _repo.formatActiveReport(_results);
      await Share.share(text, subject: 'Hasil Scanbug Pro v3.1');
      return 'Membuka dialog bagikan...';
    }
    try {
      final csv = _repo.formatCsvReport(_results);
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/scanbug-${DateTime.now().millisecondsSinceEpoch}.csv');
      await file.writeAsString(csv);
      await Share.shareXFiles([XFile(file.path)], text: 'Export CSV Scanbug Pro v3.1');
      return 'CSV siap dibagikan!';
    } catch (_) {
      final text = _repo.formatCsvReport(_results);
      await Share.share(text, subject: 'CSV Scanbug Pro v3.1');
      return 'Membagikan teks CSV...';
    }
  }

  Future<String> shareQrisImage() async {
    try {
      final bytes = await rootBundle.load('assets/images/qris.jpeg');
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/QRIS-Mas-Angga-Store.jpg');
      await file.writeAsBytes(bytes.buffer.asUint8List());
      await Share.shareXFiles(
        [XFile(file.path)],
        text: 'QRIS Donasi Sukarela Scanbug Pro — MAS ANGGA STORE',
      );
      return 'Membuka dialog simpan / bagikan QRIS...';
    } catch (_) {
      return 'Gagal menyiapkan gambar QRIS.';
    }
  }
}
