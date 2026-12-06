import 'dart:collection';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../data/repositories/scan_repository.dart';
import '../../../../data/services/cdn_detector.dart';
import '../../../../data/services/remote_api_service.dart';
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

  AuthInfo? _authInfo;
  AuthInfo? get authInfo => _authInfo;

  bool _isScanning = false;
  bool get isScanning => _isScanning;

  bool _isGrabbing = false;
  bool get isGrabbing => _isGrabbing;

  bool _stopRequested = false;

  int _totalQueueCount = 0;
  int get totalQueueCount => _totalQueueCount;

  int _completedCount = 0;
  int get completedCount => _completedCount;

  double get progress =>
      _totalQueueCount == 0 ? 0.0 : (_completedCount / _totalQueueCount).clamp(0.0, 1.0);

  String _statusLabel = 'IDLE';
  String get statusLabel => _statusLabel;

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

  String? _lastHealthMessage;
  String? get lastHealthMessage => _lastHealthMessage;

  bool _isTestingHealth = false;
  bool get isTestingHealth => _isTestingHealth;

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
      for (final ip in item.ipResults) {
        hay
          ..write(' ')
          ..write(ip.ip)
          ..write(' ')
          ..write(ip.country.toLowerCase())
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

  Future<void> toggleTheme() async {
    final nextMode = _settings.themeMode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    await updateSettings(_settings.copyWith(themeMode: nextMode));
  }

  Future<RemoteHealthResult> testVpsConnection(AppSettings candidate) async {
    _isTestingHealth = true;
    _lastHealthMessage = 'Menghubungi server...';
    notifyListeners();

    final res = await _repo.testVpsConnection(candidate);
    _isTestingHealth = false;
    _lastHealthMessage = res.statusSummary;
    if (res.auth != null) _authInfo = res.auth;
    notifyListeners();
    return res;
  }

  Future<String> grabSubdomains() async {
    if (_isGrabbing) return 'Sedang mengambil subdomain...';
    final domains = _repo
        .parseTargets(_rawInput)
        .where((t) => !CdnDetector.isIpv4(t))
        .toList();
    if (domains.isEmpty) {
      return 'Masukkan minimal 1 domain utama terlebih dahulu.';
    }
    if (_settings.engineMode == EngineMode.vps && _settings.vpsUrl.trim().isEmpty) {
      return 'URL Server VPS belum diatur di menu Setting.';
    }

    _isGrabbing = true;
    notifyListeners();

    final batchId = 'GRAB-${DateTime.now().millisecondsSinceEpoch}';
    final discovered = <String>{};
    String? errorMsg;

    try {
      for (final dom in domains) {
        final res = await _repo.grabSubdomains(
          domain: dom,
          settings: _settings,
          batchId: batchId,
        );
        if (res.auth != null) _authInfo = res.auth;
        discovered.addAll(res.subdomains);
      }
    } on RemoteQuotaExceededException catch (e) {
      errorMsg = e.message;
    } catch (e) {
      errorMsg = 'Sebagian sumber gagal dihubungi.';
    } finally {
      _isGrabbing = false;
    }

    if (discovered.isNotEmpty) {
      final merged = {..._repo.parseTargets(_rawInput), ...discovered}.toList();
      _rawInput = merged.join('\n');
      notifyListeners();
      return 'Berhasil menemukan ${discovered.length} subdomain!';
    }
    notifyListeners();
    return errorMsg ?? 'Tidak ada subdomain baru ditemukan.';
  }

  Future<String> startScan() async {
    if (_isScanning) return 'Pemindaian sedang berlangsung.';
    final targets = _repo.parseTargets(_rawInput);
    if (targets.isEmpty) return 'Isi minimal 1 target domain, IP, atau CIDR.';
    if (_settings.engineMode == EngineMode.vps && _settings.vpsUrl.trim().isEmpty) {
      return 'Mode VPS aktif, tetapi URL Server belum diisi di Setting.';
    }

    _isScanning = true;
    _stopRequested = false;
    _results = [];
    _totalQueueCount = targets.length;
    _completedCount = 0;
    _statusLabel = 'SCANNING';
    notifyListeners();

    final queue = Queue<String>.from(targets);
    final batchId = 'SCAN-${DateTime.now().millisecondsSinceEpoch}';
    String? quotaError;

    Future<void> worker() async {
      while (queue.isNotEmpty && !_stopRequested && quotaError == null) {
        final target = queue.removeFirst();
        try {
          final outcome = await _repo.scanTarget(
            target: target,
            settings: _settings,
            batchId: batchId,
          );
          if (outcome.auth != null) _authInfo = outcome.auth;
          _results.add(outcome.result);
        } on RemoteQuotaExceededException catch (e) {
          quotaError = e.message;
          break;
        } catch (_) {
          _results.add(DomainScanResult(target: target, ipResults: const [], isActive: false));
        }
        _completedCount++;
        notifyListeners();
      }
    }

    final workerCount = _settings.threads.clamp(1, targets.length);
    await Future.wait(List.generate(workerCount, (_) => worker()));

    _isScanning = false;
    _statusLabel = _stopRequested ? 'STOPPED' : 'DONE';

    if (_results.isNotEmpty) {
      final entry = ScanHistoryEntry(
        id: DateTime.now().millisecondsSinceEpoch,
        timestamp: DateTime.now(),
        totalTargets: _totalQueueCount,
        activeCount: activeCount,
        cfCount: activeCfIpCount,
        engineLabel: _settings.engineMode == EngineMode.local ? 'Lokal' : 'VPS',
        results: List<DomainScanResult>.from(_results),
      );
      _history = [entry, ..._history].take(15).toList();
      await _repo.saveHistory(_history);
    }

    notifyListeners();
    if (quotaError != null) return quotaError!;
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
    _statusLabel = 'HISTORY';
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
      await Share.share(text, subject: 'Hasil Scanbug Pro v3.0');
      return 'Membuka dialog bagikan...';
    }
    try {
      final csv = _repo.formatCsvReport(_results);
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/scanbug-${DateTime.now().millisecondsSinceEpoch}.csv');
      await file.writeAsString(csv);
      await Share.shareXFiles([XFile(file.path)], text: 'Export CSV Scanbug Pro v3.0');
      return 'CSV siap dibagikan!';
    } catch (_) {
      final text = _repo.formatCsvReport(_results);
      await Share.share(text, subject: 'CSV Scanbug Pro v3.0');
      return 'Membagikan teks CSV...';
    }
  }
}
