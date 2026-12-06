class PortResult {
  const PortResult({
    required this.port,
    required this.ok,
    required this.latencyMs,
  });

  final int port;
  final bool ok;
  final int latencyMs;

  Map<String, dynamic> toJson() => {
        'port': port,
        'ok': ok,
        'latency': latencyMs,
      };

  factory PortResult.fromJson(Map<String, dynamic> json) => PortResult(
        port: (json['port'] as num?)?.toInt() ?? 0,
        ok: (json['ok'] as bool?) ?? false,
        latencyMs: (json['latency'] as num?)?.toInt() ?? -1,
      );
}

class ProbeResult {
  const ProbeResult({
    required this.ok,
    required this.port,
    required this.protocol,
    required this.statusCode,
    required this.latencyMs,
    this.server = '',
    this.cfRay = '',
    this.location = '',
    this.websocket = false,
    this.cdn,
    this.error,
  });

  final bool ok;
  final int port;
  final String protocol;
  final int statusCode;
  final int latencyMs;
  final String server;
  final String cfRay;
  final String location;
  final bool websocket;
  final String? cdn;
  final String? error;

  Map<String, dynamic> toJson() => {
        'ok': ok,
        'port': port,
        'protocol': protocol,
        'statusCode': statusCode,
        'latency': latencyMs,
        'server': server,
        'cfRay': cfRay,
        'location': location,
        'websocket': websocket,
        'cdn': cdn,
        'error': error,
      };

  factory ProbeResult.fromJson(Map<String, dynamic> json) => ProbeResult(
        ok: (json['ok'] as bool?) ?? false,
        port: (json['port'] as num?)?.toInt() ?? 80,
        protocol: (json['protocol'] as String?) ?? 'http',
        statusCode: (json['statusCode'] as num?)?.toInt() ?? 0,
        latencyMs: (json['latency'] as num?)?.toInt() ?? -1,
        server: (json['server'] as String?) ?? '',
        cfRay: (json['cfRay'] as String?) ?? '',
        location: (json['location'] as String?) ?? '',
        websocket: (json['websocket'] as bool?) ?? false,
        cdn: json['cdn'] as String?,
        error: json['error'] as String?,
      );
}

class IpScanResult {
  const IpScanResult({
    required this.ip,
    required this.country,
    required this.ports,
    this.isp = '',
    this.cdn,
    this.isCf = false,
    this.probe,
  });

  final String ip;
  final String country;
  final String isp;
  final String? cdn;
  final bool isCf;
  final List<PortResult> ports;
  final ProbeResult? probe;

  bool get hasOpenPort => ports.any((p) => p.ok);

  int? get minLatency {
    final open = ports.where((p) => p.ok && p.latencyMs >= 0).map((p) => p.latencyMs);
    if (open.isEmpty) return null;
    return open.reduce((a, b) => a < b ? a : b);
  }

  Map<String, dynamic> toJson() => {
        'ip': ip,
        'country': country,
        'isp': isp,
        'cdn': cdn,
        'isCf': isCf,
        'ports': ports.map((p) => p.toJson()).toList(),
        'probe': probe?.toJson(),
      };

  factory IpScanResult.fromJson(Map<String, dynamic> json) => IpScanResult(
        ip: (json['ip'] as String?) ?? '',
        country: (json['country'] as String?) ?? 'UNK',
        isp: (json['isp'] as String?) ?? '',
        cdn: json['cdn'] as String?,
        isCf: (json['isCf'] as bool?) ?? false,
        ports: ((json['ports'] as List?) ?? [])
            .map((e) => PortResult.fromJson(e as Map<String, dynamic>))
            .toList(),
        probe: json['probe'] != null
            ? ProbeResult.fromJson(json['probe'] as Map<String, dynamic>)
            : null,
      );
}

class DomainScanResult {
  const DomainScanResult({
    required this.target,
    required this.ipResults,
    required this.isActive,
  });

  final String target;
  final List<IpScanResult> ipResults;
  final bool isActive;

  bool get hasCloudflare => ipResults.any((r) => r.isCf);
  bool get hasOtherCdn => ipResults.any((r) => r.cdn != null && r.cdn != 'Cloudflare');
  bool get hasWebSocket => ipResults.any((r) => r.probe?.websocket == true);

  int get bestLatency {
    int? min;
    for (final ip in ipResults) {
      final lat = ip.minLatency;
      if (lat != null && (min == null || lat < min)) {
        min = lat;
      }
    }
    return min ?? 999999;
  }

  Map<String, dynamic> toJson() => {
        'target': target,
        'isActive': isActive,
        'ipResults': ipResults.map((e) => e.toJson()).toList(),
      };

  factory DomainScanResult.fromJson(Map<String, dynamic> json) => DomainScanResult(
        target: (json['target'] as String?) ?? '',
        isActive: (json['isActive'] as bool?) ?? false,
        ipResults: ((json['ipResults'] as List?) ?? [])
            .map((e) => IpScanResult.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

class AuthInfo {
  const AuthInfo({
    required this.allowed,
    this.isPremium = false,
    this.points,
    this.freeLimitRemaining,
    this.error,
  });

  final bool allowed;
  final bool isPremium;
  final int? points;
  final int? freeLimitRemaining;
  final String? error;

  factory AuthInfo.fromJson(Map<String, dynamic> json) => AuthInfo(
        allowed: (json['allowed'] as bool?) ?? true,
        isPremium: (json['isPremium'] as bool?) ?? false,
        points: (json['points'] as num?)?.toInt(),
        freeLimitRemaining: (json['limit'] as num?)?.toInt(),
        error: json['error'] as String?,
      );
}

class ScanHistoryEntry {
  const ScanHistoryEntry({
    required this.id,
    required this.timestamp,
    required this.totalTargets,
    required this.activeCount,
    required this.cfCount,
    required this.engineLabel,
    required this.results,
  });

  final int id;
  final DateTime timestamp;
  final int totalTargets;
  final int activeCount;
  final int cfCount;
  final String engineLabel;
  final List<DomainScanResult> results;

  Map<String, dynamic> toJson() => {
        'id': id,
        'timestamp': timestamp.toIso8601String(),
        'totalTargets': totalTargets,
        'activeCount': activeCount,
        'cfCount': cfCount,
        'engineLabel': engineLabel,
        'results': results.map((e) => e.toJson()).toList(),
      };

  factory ScanHistoryEntry.fromJson(Map<String, dynamic> json) => ScanHistoryEntry(
        id: (json['id'] as num?)?.toInt() ?? 0,
        timestamp: DateTime.tryParse((json['timestamp'] as String?) ?? '') ?? DateTime.now(),
        totalTargets: (json['totalTargets'] as num?)?.toInt() ?? 0,
        activeCount: (json['activeCount'] as num?)?.toInt() ?? 0,
        cfCount: (json['cfCount'] as num?)?.toInt() ?? 0,
        engineLabel: (json['engineLabel'] as String?) ?? 'Lokal',
        results: ((json['results'] as List?) ?? [])
            .map((e) => DomainScanResult.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}
