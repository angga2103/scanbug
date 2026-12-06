import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../../domain/models/scan_models.dart';
import 'cdn_detector.dart';

class GeoInfo {
  const GeoInfo({required this.country, this.isp = ''});
  final String country;
  final String isp;
}

class LocalScannerService {
  LocalScannerService({http.Client? httpClient})
      : _client = httpClient ?? http.Client();

  final http.Client _client;
  final Map<String, GeoInfo> _geoCache = {};
  final Map<String, List<String>> _subCache = {};

  Future<List<String>> resolveIps(String target) async {
    if (CdnDetector.isIpv4(target)) {
      return [target];
    }

    try {
      final addrs = await InternetAddress.lookup(
        target,
        type: InternetAddressType.IPv4,
      ).timeout(const Duration(seconds: 4));
      final ips = addrs.map((e) => e.address).where(CdnDetector.isIpv4).toSet().toList();
      if (ips.isNotEmpty) return ips;
    } catch (_) {}

    // Fallback to Google DoH
    try {
      final uri = Uri.parse('https://dns.google/resolve?name=${Uri.encodeComponent(target)}&type=A');
      final res = await _client.get(uri).timeout(const Duration(seconds: 4));
      if (res.statusCode == 200) {
        final json = jsonDecode(res.body) as Map<String, dynamic>;
        final answers = (json['Answer'] as List?) ?? const [];
        return answers
            .whereType<Map<String, dynamic>>()
            .where((a) => a['type'] == 1)
            .map((a) => (a['data'] as String?) ?? '')
            .where(CdnDetector.isIpv4)
            .toSet()
            .toList();
      }
    } catch (_) {}

    return const [];
  }

  Future<PortResult> checkTcpPort(String ip, int port, {int timeoutMs = 3000}) async {
    final sw = Stopwatch()..start();
    try {
      final socket = await Socket.connect(
        ip,
        port,
        timeout: Duration(milliseconds: timeoutMs),
      );
      sw.stop();
      socket.destroy();
      return PortResult(port: port, ok: true, latencyMs: sw.elapsedMilliseconds);
    } catch (_) {
      sw.stop();
      return PortResult(port: port, ok: false, latencyMs: -1);
    }
  }

  Future<GeoInfo> lookupGeo(String ip) async {
    if (_geoCache.containsKey(ip)) return _geoCache[ip]!;
    var info = const GeoInfo(country: 'UNK');
    try {
      final uri = Uri.parse(
        'http://ip-api.com/json/${Uri.encodeComponent(ip)}?fields=status,countryCode,isp',
      );
      final res = await _client.get(uri).timeout(const Duration(milliseconds: 2500));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        if (data['status'] == 'success') {
          info = GeoInfo(
            country: (data['countryCode'] as String?) ?? 'UNK',
            isp: (data['isp'] as String?) ?? '',
          );
        }
      }
    } catch (_) {}

    if (_geoCache.length > 1000) _geoCache.clear();
    _geoCache[ip] = info;
    return info;
  }

  Future<ProbeResult> probeHttpWs({
    required String host,
    required String ip,
    required int port,
    int timeoutMs = 4000,
  }) async {
    final useTls = port == 443 || port == 8443 || port == 2053 || port == 2083 || port == 2087 || port == 2096;
    final protocol = useTls ? 'https' : 'http';
    final sw = Stopwatch()..start();

    Socket? socket;
    try {
      if (useTls) {
        socket = await SecureSocket.connect(
          ip,
          port,
          timeout: Duration(milliseconds: timeoutMs),
          onBadCertificate: (_) => true,
        );
      } else {
        socket = await Socket.connect(
          ip,
          port,
          timeout: Duration(milliseconds: timeoutMs),
        );
      }

      final req = 'GET / HTTP/1.1\r\n'
          'Host: $host\r\n'
          'User-Agent: ScanbugPro/3.0\r\n'
          'Connection: Upgrade\r\n'
          'Upgrade: websocket\r\n'
          'Sec-WebSocket-Version: 13\r\n'
          'Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\n\r\n';
      socket.write(req);
      await socket.flush();

      final buffer = StringBuffer();
      final completer = Completer<String>();
      late StreamSubscription<List<int>> sub;

      sub = socket.listen(
        (chunk) {
          buffer.write(utf8.decode(chunk, allowMalformed: true));
          final text = buffer.toString();
          if (text.contains('\r\n\r\n') || text.length > 4096) {
            if (!completer.isCompleted) completer.complete(text);
            sub.cancel();
          }
        },
        onError: (_) {
          if (!completer.isCompleted) completer.complete(buffer.toString());
        },
        onDone: () {
          if (!completer.isCompleted) completer.complete(buffer.toString());
        },
      );

      final rawResponse = await completer.future.timeout(
        Duration(milliseconds: timeoutMs),
        onTimeout: () {
          sub.cancel();
          return buffer.toString();
        },
      );
      sw.stop();
      socket.destroy();

      if (rawResponse.isEmpty) {
        return ProbeResult(
          ok: false,
          port: port,
          protocol: protocol,
          statusCode: 0,
          latencyMs: -1,
          error: 'EMPTY_RESPONSE',
        );
      }

      final headerBlock = rawResponse.split('\r\n\r\n').first;
      final lines = headerBlock.split('\r\n');
      final statusParts = lines.first.split(' ');
      final statusCode = statusParts.length >= 2 ? (int.tryParse(statusParts[1]) ?? 0) : 0;

      final headers = <String, String>{};
      for (final line in lines.skip(1)) {
        final idx = line.indexOf(':');
        if (idx > 0) {
          headers[line.substring(0, idx).trim().toLowerCase()] =
              line.substring(idx + 1).trim();
        }
      }

      final upgrade = (headers['upgrade'] ?? '').toLowerCase();
      final isWs = statusCode == 101 || upgrade.contains('websocket');
      final cdn = CdnDetector.detectByHeaders(headers) ?? CdnDetector.detectByIp(ip);

      return ProbeResult(
        ok: statusCode > 0,
        port: port,
        protocol: protocol,
        statusCode: statusCode,
        latencyMs: sw.elapsedMilliseconds,
        server: headers['server'] ?? '',
        cfRay: headers['cf-ray'] ?? '',
        location: headers['location'] ?? '',
        websocket: isWs,
        cdn: cdn,
      );
    } catch (e) {
      sw.stop();
      socket?.destroy();
      return ProbeResult(
        ok: false,
        port: port,
        protocol: protocol,
        statusCode: 0,
        latencyMs: -1,
        error: e.toString(),
      );
    }
  }

  Future<IpScanResult> scanIp({
    required String targetHost,
    required String ip,
    required List<int> ports,
    required int timeoutMs,
    required bool probeHttp,
  }) async {
    final geoFuture = lookupGeo(ip);
    final portResults = await Future.wait(
      ports.map((p) => checkTcpPort(ip, p, timeoutMs: timeoutMs)),
    );
    final geo = await geoFuture;

    ProbeResult? probe;
    final openPorts = portResults.where((p) => p.ok).toList();
    if (probeHttp && openPorts.isNotEmpty) {
      final preferred = openPorts.firstWhere(
        (p) => p.port == 443 || p.port == 80,
        orElse: () => openPorts.first,
      );
      probe = await probeHttpWs(
        host: targetHost,
        ip: ip,
        port: preferred.port,
        timeoutMs: timeoutMs,
      );
    }

    final cdn = probe?.cdn ?? CdnDetector.detectByIp(ip);
    return IpScanResult(
      ip: ip,
      country: geo.country,
      isp: geo.isp,
      cdn: cdn,
      isCf: CdnDetector.isCloudflareIp(ip) || cdn == 'Cloudflare',
      ports: portResults,
      probe: probe,
    );
  }

  Future<List<String>> grabSubdomains(String rawDomain) async {
    final domain = CdnDetector.sanitizeDomain(rawDomain);
    if (domain == null) return const [];
    if (_subCache.containsKey(domain)) return _subCache[domain]!;

    final encoded = Uri.encodeComponent(domain);
    final subs = <String>{};
    const headers = {'User-Agent': 'ScanbugPro/3.0'};

    void addCandidate(String raw) {
      final cleaned = CdnDetector.sanitizeDomain(raw);
      if (cleaned != null && cleaned != domain && cleaned.endsWith('.$domain')) {
        subs.add(cleaned);
      }
    }

    await Future.wait([
      // 1. JLDC Anubis
      _client
          .get(Uri.parse('https://jldc.me/anubis/subdomains/$encoded'), headers: headers)
          .timeout(const Duration(seconds: 10))
          .then((r) {
        if (r.statusCode == 200) {
          final data = jsonDecode(r.body);
          if (data is List) {
            for (final item in data) {
              addCandidate(item.toString());
            }
          }
        }
      }).catchError((_) {}),

      // 2. crt.sh
      _client
          .get(Uri.parse('https://crt.sh/?q=%25.$encoded&output=json'), headers: headers)
          .timeout(const Duration(seconds: 12))
          .then((r) {
        if (r.statusCode == 200) {
          final data = jsonDecode(r.body);
          if (data is List) {
            for (final entry in data) {
              if (entry is Map && entry['name_value'] is String) {
                for (final line in (entry['name_value'] as String).split('\n')) {
                  addCandidate(line);
                }
              }
            }
          }
        }
      }).catchError((_) {}),

      // 3. AlienVault OTX
      _client
          .get(
            Uri.parse('https://otx.alienvault.com/api/v1/indicators/domain/$encoded/passive_dns'),
            headers: headers,
          )
          .timeout(const Duration(seconds: 10))
          .then((r) {
        if (r.statusCode == 200) {
          final data = jsonDecode(r.body);
          if (data is Map && data['passive_dns'] is List) {
            for (final entry in data['passive_dns'] as List) {
              if (entry is Map && entry['hostname'] != null) {
                addCandidate(entry['hostname'].toString());
              }
            }
          }
        }
      }).catchError((_) {}),

      // 4. ThreatMiner
      _client
          .get(
            Uri.parse('https://api.threatminer.org/v2/domain.php?q=$encoded&rt=5'),
            headers: headers,
          )
          .timeout(const Duration(seconds: 10))
          .then((r) {
        if (r.statusCode == 200) {
          final data = jsonDecode(r.body);
          if (data is Map && data['results'] is List) {
            for (final s in data['results'] as List) {
              addCandidate(s.toString());
            }
          }
        }
      }).catchError((_) {}),

      // 5. HackerTarget
      _client
          .get(Uri.parse('https://api.hackertarget.com/hostsearch/?q=$encoded'), headers: headers)
          .timeout(const Duration(seconds: 10))
          .then((r) {
        if (r.statusCode == 200 &&
            !r.body.toLowerCase().contains('error') &&
            !r.body.contains('API count')) {
          for (final line in r.body.split('\n')) {
            final host = line.split(',').first;
            if (host.isNotEmpty) addCandidate(host);
          }
        }
      }).catchError((_) {}),

      // 6. RapidDNS
      _client
          .get(Uri.parse('https://rapiddns.io/subdomain/$encoded?full=1'), headers: headers)
          .timeout(const Duration(seconds: 10))
          .then((r) {
        if (r.statusCode == 200) {
          final matches = RegExp(r'[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}').allMatches(r.body);
          for (final m in matches) {
            final val = m.group(0);
            if (val != null) addCandidate(val);
          }
        }
      }).catchError((_) {}),
    ]);

    final sorted = subs.toList()..sort();
    _subCache[domain] = sorted;
    return sorted;
  }
}
