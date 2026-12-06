import 'dart:convert';
import 'package:flutter/material.dart';

class AppSettings {
  const AppSettings({
    this.autoSubdomain = true,
    this.threads = 8,
    this.timeoutMs = 3500,
    this.ports = '80,443',
    this.probeHttp = true,
    this.customSni = '',
    this.themeMode = ThemeMode.dark,
  });

  final bool autoSubdomain;
  final int threads;
  final int timeoutMs;
  final String ports;
  final bool probeHttp;
  final String customSni;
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
    bool? autoSubdomain,
    int? threads,
    int? timeoutMs,
    String? ports,
    bool? probeHttp,
    String? customSni,
    ThemeMode? themeMode,
  }) {
    return AppSettings(
      autoSubdomain: autoSubdomain ?? this.autoSubdomain,
      threads: threads ?? this.threads,
      timeoutMs: timeoutMs ?? this.timeoutMs,
      ports: ports ?? this.ports,
      probeHttp: probeHttp ?? this.probeHttp,
      customSni: customSni ?? this.customSni,
      themeMode: themeMode ?? this.themeMode,
    );
  }

  Map<String, dynamic> toJson() => {
        'autoSubdomain': autoSubdomain,
        'threads': threads,
        'timeoutMs': timeoutMs,
        'ports': ports,
        'probeHttp': probeHttp,
        'customSni': customSni,
        'themeMode': themeMode.name,
      };

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    final themeName = json['themeMode'] as String?;
    return AppSettings(
      autoSubdomain: (json['autoSubdomain'] as bool?) ?? true,
      threads: ((json['threads'] as num?)?.toInt() ?? 8).clamp(1, 25),
      timeoutMs: ((json['timeoutMs'] as num?)?.toInt() ?? 3500).clamp(1000, 10000),
      ports: (json['ports'] as String?) ?? '80,443',
      probeHttp: (json['probeHttp'] as bool?) ?? true,
      customSni: (json['customSni'] as String?) ?? '',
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
