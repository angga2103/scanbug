import 'dart:convert';
import 'package:http/http.dart' as http;

import '../../domain/models/scan_models.dart';
import 'cdn_detector.dart';

class RemoteQuotaExceededException implements Exception {
  RemoteQuotaExceededException(this.message);
  final String message;

  @override
  String toString() => message;
}

class RemoteHealthResult {
  const RemoteHealthResult({
    required this.ok,
    required this.latencyMs,
    this.version = '',
    this.statusSummary = '',
    this.auth,
  });

  final bool ok;
  final int latencyMs;
  final String version;
  final String statusSummary;
  final AuthInfo? auth;
}

class RemoteApiService {
  RemoteApiService({http.Client? httpClient})
      : _client = httpClient ?? http.Client();

  final http.Client _client;

  String _cleanBase(String url) => url.trim().replaceAll(RegExp(r'/+$'), '');

  Future<RemoteHealthResult> testConnection({
    required String baseUrl,
    String licenseKey = '',
  }) async {
    final clean = _cleanBase(baseUrl);
    final sw = Stopwatch()..start();
    try {
      final res = await _client
          .get(Uri.parse('$clean/health'))
          .timeout(const Duration(seconds: 6));
      sw.stop();
      if (res.statusCode != 200) {
        return RemoteHealthResult(
          ok: false,
          latencyMs: sw.elapsedMilliseconds,
          statusSummary: 'HTTP ${res.statusCode}',
        );
      }
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      final version = (body['version'] as String?) ?? 'unknown';

      String summary = 'Server Online v$version (${sw.elapsedMilliseconds}ms)';
      AuthInfo? auth;
      try {
        final stRes = await _client
            .get(Uri.parse('$clean/status?key=${Uri.encodeComponent(licenseKey)}'))
            .timeout(const Duration(seconds: 4));
        final st = jsonDecode(stRes.body) as Map<String, dynamic>;
        if (st['isPremium'] == true) {
          final pts = (st['points'] as num?)?.toInt();
          summary += ' • VIP ($pts Poin)';
          auth = AuthInfo(allowed: true, isPremium: true, points: pts);
        } else if (st['limits'] is Map) {
          final limits = st['limits'] as Map;
          summary += ' • Gratis (Grab:${limits['grab']}, Scan:${limits['scan']})';
          auth = AuthInfo(
            allowed: true,
            isPremium: false,
            freeLimitRemaining: (limits['scan'] as num?)?.toInt(),
          );
        } else if (st['error'] != null) {
          summary += ' • ${st['error']}';
        }
      } catch (_) {}

      return RemoteHealthResult(
        ok: true,
        latencyMs: sw.elapsedMilliseconds,
        version: version,
        statusSummary: summary,
        auth: auth,
      );
    } catch (_) {
      sw.stop();
      return RemoteHealthResult(
        ok: false,
        latencyMs: sw.elapsedMilliseconds,
        statusSummary: 'Tidak dapat terhubung ke server VPS.',
      );
    }
  }

  Future<({List<String> subdomains, AuthInfo? auth})> grabSubdomains({
    required String baseUrl,
    required String domain,
    required String licenseKey,
    required String batchId,
  }) async {
    final clean = _cleanBase(baseUrl);
    final uri = Uri.parse(
      '$clean/subdomain?domain=${Uri.encodeComponent(domain)}'
      '&key=${Uri.encodeComponent(licenseKey)}'
      '&batch=${Uri.encodeComponent(batchId)}',
    );
    final res = await _client.get(uri).timeout(const Duration(seconds: 20));
    final body = jsonDecode(res.body) as Map<String, dynamic>;

    if (res.statusCode == 403 || (body['auth'] is Map && body['auth']['allowed'] == false)) {
      throw RemoteQuotaExceededException(
        (body['error'] as String?) ?? 'Batas harian / poin VIP habis.',
      );
    }

    final auth = body['auth'] is Map<String, dynamic>
        ? AuthInfo.fromJson(body['auth'] as Map<String, dynamic>)
        : null;
    final subs = ((body['subdomains'] as List?) ?? const [])
        .map((e) => e.toString())
        .toList();
    return (subdomains: subs, auth: auth);
  }

  Future<({IpScanResult result, AuthInfo? auth})> scanIp({
    required String baseUrl,
    required String targetHost,
    required String ip,
    required List<int> ports,
    required int timeoutMs,
    required String licenseKey,
    required String batchId,
    required bool probeHttp,
  }) async {
    final clean = _cleanBase(baseUrl);
    final tcpUri = Uri.parse(
      '$clean/tcp?ip=${Uri.encodeComponent(ip)}'
      '&ports=${ports.join(',')}'
      '&timeout=$timeoutMs'
      '&key=${Uri.encodeComponent(licenseKey)}'
      '&batch=${Uri.encodeComponent(batchId)}',
    );

    final res = await _client.get(tcpUri).timeout(Duration(milliseconds: timeoutMs + 5000));
    final body = jsonDecode(res.body) as Map<String, dynamic>;

    if (res.statusCode == 403 || (body['auth'] is Map && body['auth']['allowed'] == false)) {
      throw RemoteQuotaExceededException(
        (body['error'] as String?) ?? 'Batas harian / poin VIP habis.',
      );
    }

    final auth = body['auth'] is Map<String, dynamic>
        ? AuthInfo.fromJson(body['auth'] as Map<String, dynamic>)
        : null;
    final portList = ((body['results'] as List?) ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(PortResult.fromJson)
        .toList();

    ProbeResult? probe;
    final openPorts = portList.where((p) => p.ok).toList();
    if (probeHttp && openPorts.isNotEmpty) {
      final preferred = openPorts.firstWhere(
        (p) => p.port == 443 || p.port == 80,
        orElse: () => openPorts.first,
      );
      final proto = (preferred.port == 443 || preferred.port == 8443) ? 'https' : 'http';
      try {
        final probeUri = Uri.parse(
          '$clean/probe?host=${Uri.encodeComponent(targetHost)}'
          '&port=${preferred.port}'
          '&protocol=$proto'
          '&timeout=$timeoutMs'
          '&key=${Uri.encodeComponent(licenseKey)}'
          '&batch=${Uri.encodeComponent(batchId)}',
        );
        final pRes = await _client.get(probeUri).timeout(Duration(milliseconds: timeoutMs + 4000));
        if (pRes.statusCode == 200) {
          probe = ProbeResult.fromJson(jsonDecode(pRes.body) as Map<String, dynamic>);
        }
      } catch (_) {}
    }

    final cdn = (body['cdn'] as String?) ?? probe?.cdn ?? CdnDetector.detectByIp(ip);
    return (
      result: IpScanResult(
        ip: ip,
        country: (body['country'] as String?) ?? 'UNK',
        isp: (body['isp'] as String?) ?? '',
        cdn: cdn,
        isCf: (body['isCf'] as bool?) ?? CdnDetector.isCloudflareIp(ip),
        ports: portList,
        probe: probe,
      ),
      auth: auth,
    );
  }
}
