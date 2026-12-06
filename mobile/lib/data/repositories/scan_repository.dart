import '../../domain/models/app_settings.dart';
import '../../domain/models/scan_models.dart';
import '../services/cdn_detector.dart';
import '../services/local_scanner_service.dart';
import '../services/remote_api_service.dart';
import '../services/storage_service.dart';

class ScanRepository {
  ScanRepository({
    required LocalScannerService localService,
    required RemoteApiService remoteService,
    required StorageService storageService,
  })  : _localService = localService,
        _remoteService = remoteService,
        _storageService = storageService;

  final LocalScannerService _localService;
  final RemoteApiService _remoteService;
  final StorageService _storageService;

  Future<AppSettings> loadSettings() => _storageService.loadSettings();
  Future<void> saveSettings(AppSettings s) => _storageService.saveSettings(s);
  Future<List<ScanHistoryEntry>> loadHistory() => _storageService.loadHistory();
  Future<void> saveHistory(List<ScanHistoryEntry> h) => _storageService.saveHistory(h);
  Future<void> clearHistory() => _storageService.clearHistory();

  Future<RemoteHealthResult> testVpsConnection(AppSettings settings) {
    return _remoteService.testConnection(
      baseUrl: settings.vpsUrl,
      licenseKey: settings.licenseKey,
    );
  }

  Future<({List<String> subdomains, AuthInfo? auth})> grabSubdomains({
    required String domain,
    required AppSettings settings,
    required String batchId,
  }) async {
    if (settings.engineMode == EngineMode.vps) {
      return _remoteService.grabSubdomains(
        baseUrl: settings.vpsUrl,
        domain: domain,
        licenseKey: settings.licenseKey,
        batchId: batchId,
      );
    }
    final subs = await _localService.grabSubdomains(domain);
    return (subdomains: subs, auth: null);
  }

  Future<({DomainScanResult result, AuthInfo? auth})> scanTarget({
    required String target,
    required AppSettings settings,
    required String batchId,
  }) async {
    final ips = await _localService.resolveIps(target);
    final ipResults = <IpScanResult>[];
    AuthInfo? lastAuth;

    for (final ip in ips) {
      if (settings.engineMode == EngineMode.vps) {
        final remote = await _remoteService.scanIp(
          baseUrl: settings.vpsUrl,
          targetHost: target,
          ip: ip,
          ports: settings.parsedPorts,
          timeoutMs: settings.timeoutMs,
          licenseKey: settings.licenseKey,
          batchId: batchId,
          probeHttp: settings.probeHttp,
        );
        ipResults.add(remote.result);
        if (remote.auth != null) lastAuth = remote.auth;
      } else {
        final local = await _localService.scanIp(
          targetHost: target,
          ip: ip,
          ports: settings.parsedPorts,
          timeoutMs: settings.timeoutMs,
          probeHttp: settings.probeHttp,
        );
        ipResults.add(local);
      }
    }

    final isActive = ipResults.any((r) => r.hasOpenPort);
    return (
      result: DomainScanResult(
        target: target,
        ipResults: ipResults,
        isActive: isActive,
      ),
      auth: lastAuth,
    );
  }

  String formatActiveReport(List<DomainScanResult> results) {
    final active = results.where((r) => r.isActive).toList();
    final buf = StringBuffer('=== IP AKTIF SCANBUG PRO v3.0 ===\n\n');
    for (final item in active) {
      buf.writeln('Target: ${item.target}');
      for (final ip in item.ipResults) {
        final openPorts = ip.ports
            .where((p) => p.ok)
            .map((p) => '${p.port}(${p.latencyMs}ms)')
            .join(', ');
        if (openPorts.isEmpty) continue;
        final cdn = ip.cdn ?? 'NON-CF';
        final ws = ip.probe?.websocket == true ? ' [WS]' : '';
        final httpCode = (ip.probe?.statusCode ?? 0) > 0 ? ' HTTP:${ip.probe!.statusCode}' : '';
        buf.writeln('  IP: ${ip.ip} [$cdn] [${ip.country}] Ports: $openPorts$httpCode$ws');
      }
      buf.writeln('---------------------------------');
    }
    return buf.toString();
  }

  String formatCsvReport(List<DomainScanResult> results) {
    final buf = StringBuffer(
      'Target,Status,IP,Country,CDN,OpenPorts,MinLatencyMs,HttpStatus,Server,WebSocket\n',
    );
    String esc(Object? v) => '"${(v ?? '').toString().replaceAll('"', '""')}"';

    for (final item in results) {
      if (item.ipResults.isEmpty) {
        buf.writeln('${esc(item.target)},${esc(item.isActive ? "Active" : "Dead")},"","","","","","","",""');
        continue;
      }
      for (final ip in item.ipResults) {
        final open = ip.ports.where((p) => p.ok).map((p) => p.port).join('|');
        buf.writeln([
          esc(item.target),
          esc(item.isActive ? 'Active' : 'Dead'),
          esc(ip.ip),
          esc(ip.country),
          esc(ip.cdn ?? 'NON-CF'),
          esc(open),
          esc(ip.minLatency ?? ''),
          esc(ip.probe?.statusCode ?? ''),
          esc(ip.probe?.server ?? ''),
          esc(ip.probe?.websocket == true ? 'YES' : 'NO'),
        ].join(','));
      }
    }
    return buf.toString();
  }

  List<String> parseTargets(String raw) => CdnDetector.parseTargets(raw);
}
