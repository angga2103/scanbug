import 'dart:convert';
import 'package:flutter/material.dart';

enum EngineMode {
  local,
  vps,
}

class AppSettings {
  const AppSettings({
    this.engineMode = EngineMode.local,
    this.vpsUrl = '',
    this.licenseKey = '',
    this.threads = 10,
    this.timeoutMs = 3000,
    this.ports = '80,443,8080,8443',
    this.probeHttp = true,
    this.themeMode = ThemeMode.dark,
  });

  final EngineMode engineMode;
  final String vpsUrl;
  final String licenseKey;
  final int threads;
  final int timeoutMs;
  final String ports;
  final bool probeHttp;
  final ThemeMode themeMode;

  List<int> get parsedPorts {
    final result = <int>{};
    for (final raw in ports.split(',')) {
      final value = int.tryParse(raw.trim());
      if (value != null && value >= 1 && value <= 65535) {
        result.add(value);
      }
    }
    return result.isEmpty ? [80, 443] : result.toList();
  }

  AppSettings copyWith({
    EngineMode? engineMode,
    String? vpsUrl,
    String? licenseKey,
    int? threads,
    int? timeoutMs,
    String? ports,
    bool? probeHttp,
    ThemeMode? themeMode,
  }) {
    return AppSettings(
      engineMode: engineMode ?? this.engineMode,
      vpsUrl: vpsUrl ?? this.vpsUrl,
      licenseKey: licenseKey ?? this.licenseKey,
      threads: threads ?? this.threads,
      timeoutMs: timeoutMs ?? this.timeoutMs,
      ports: ports ?? this.ports,
      probeHttp: probeHttp ?? this.probeHttp,
      themeMode: themeMode ?? this.themeMode,
    );
  }

  Map<String, dynamic> toJson() => {
        'engineMode': engineMode.name,
        'vpsUrl': vpsUrl,
        'licenseKey': licenseKey,
        'threads': threads,
        'timeoutMs': timeoutMs,
        'ports': ports,
        'probeHttp': probeHttp,
        'themeMode': themeMode.name,
      };

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    final modeName = json['engineMode'] as String?;
    final themeName = json['themeMode'] as String?;
    return AppSettings(
      engineMode: EngineMode.values.firstWhere(
        (m) => m.name == modeName,
        orElse: () => EngineMode.local,
      ),
      vpsUrl: (json['vpsUrl'] as String?) ?? '',
      licenseKey: (json['licenseKey'] as String?) ?? '',
      threads: ((json['threads'] as num?)?.toInt() ?? 10).clamp(1, 30),
      timeoutMs: ((json['timeoutMs'] as num?)?.toInt() ?? 3000).clamp(500, 10000),
      ports: (json['ports'] as String?) ?? '80,443,8080,8443',
      probeHttp: (json['probeHttp'] as bool?) ?? true,
      themeMode: ThemeMode.values.firstWhere(
        (t) => t.name == themeName,
        orElse: () => ThemeMode.dark,
      ),
    );
  }

  String toJsonString() => jsonEncode(toJson());

  factory AppSettings.fromJsonString(String raw) {
    try {
      return AppSettings.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return const AppSettings();
    }
  }
}
