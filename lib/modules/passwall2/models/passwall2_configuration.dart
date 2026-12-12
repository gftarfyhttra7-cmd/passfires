// Copyright (C) 2026 Pally-assisted private modification
// Modified 2026-12-12 to add Passwall2 management support.
// SPDX-License-Identifier: GPL-3.0-or-later

/// A Passwall2 entry from a router's `nodes` UCI sections.
class Passwall2Node {
  final String id;
  final String remarks;
  final String type;
  final String protocol;

  const Passwall2Node({
    required this.id,
    required this.remarks,
    required this.type,
    required this.protocol,
  });

  String get displayName => remarks.trim().isNotEmpty ? remarks.trim() : id;

  String get detail {
    final parts = <String>[];
    if (type.trim().isNotEmpty) parts.add(type.trim());
    if (protocol.trim().isNotEmpty) parts.add(protocol.trim());
    return parts.join(' · ');
  }
}

/// Read-only view of the Passwall2 global options and configured nodes.
///
/// `enabled` is the value stored in the `global.enabled` UCI option. It is not
/// a probe of the proxy core's runtime health.
class Passwall2Configuration {
  final bool isConfigured;
  final String? globalSection;
  final bool? enabled;
  final String? selectedNodeId;
  final List<Passwall2Node> nodes;
  final String? errorMessage;

  Passwall2Configuration({
    required this.isConfigured,
    required this.globalSection,
    required this.enabled,
    required this.selectedNodeId,
    required List<Passwall2Node> nodes,
    this.errorMessage,
  }) : nodes = List<Passwall2Node>.unmodifiable(nodes);

  factory Passwall2Configuration.unavailable(String message) =>
      Passwall2Configuration(
        isConfigured: false,
        globalSection: null,
        enabled: null,
        selectedNodeId: null,
        nodes: const [],
        errorMessage: message,
      );

  /// Parses the ubus `uci.get` response used by current Passwall2 releases.
  /// Supports both the usual `[0, {values: ...}]` response and wrapper maps
  /// returned by some LuCI JSON-RPC builds.
  factory Passwall2Configuration.fromUciResponse(Object? response) {
    final values = extractUciSections(response);
    if (values == null) {
      return Passwall2Configuration.unavailable(
        'Could not read Passwall2 configuration. Check that luci-app-passwall2 is installed and the signed-in LuCI account can read UCI settings.',
      );
    }

    MapEntry<String, Map<String, dynamic>>? global;
    for (final entry in values.entries) {
      final type = entry.value['.type']?.toString();
      final id = entry.key;
      if (type == 'global' ||
          id == 'global' ||
          id == '@global[0]' ||
          id.startsWith('@global[')) {
        global = entry;
        break;
      }
    }
    if (global == null) {
      return Passwall2Configuration.unavailable(
        'Passwall2 returned configuration data without a global section. This screen expects the global enabled and node options.',
      );
    }

    final nodes = <Passwall2Node>[];
    for (final entry in values.entries) {
      if (entry.value['.type']?.toString() != 'nodes') continue;
      final id = entry.key.trim();
      if (id.isEmpty) continue;
      nodes.add(
        Passwall2Node(
          id: id,
          remarks: _clean(entry.value['remarks']),
          type: _clean(entry.value['type']),
          protocol: _clean(entry.value['protocol']),
        ),
      );
    }
    nodes.sort((a, b) => a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase()));

    return Passwall2Configuration(
      isConfigured: true,
      globalSection: global.key,
      enabled: _parseBoolean(global.value['enabled']),
      selectedNodeId: _cleanNullable(global.value['node']),
      nodes: nodes,
    );
  }

  Passwall2Configuration copyWith({bool? enabled, String? selectedNodeId}) =>
      Passwall2Configuration(
        isConfigured: isConfigured,
        globalSection: globalSection,
        enabled: enabled ?? this.enabled,
        selectedNodeId: selectedNodeId ?? this.selectedNodeId,
        nodes: nodes,
        errorMessage: errorMessage,
      );

  Passwall2Node? get selectedNode {
    final id = selectedNodeId;
    if (id == null) return null;
    for (final node in nodes) {
      if (node.id == id) return node;
    }
    return null;
  }

  /// Safe sample data shown only in YALA Reviewer Mode.
  factory Passwall2Configuration.reviewerPreview() =>
      Passwall2Configuration(
        isConfigured: true,
        globalSection: 'global',
        enabled: true,
        selectedNodeId: 'rule-node',
        nodes: const [
          Passwall2Node(
            id: 'rule-node',
            remarks: 'Example rule node',
            type: 'Xray',
            protocol: '_shunt',
          ),
          Passwall2Node(
            id: 'server-node',
            remarks: 'Example server',
            type: 'Xray',
            protocol: 'socks',
          ),
        ],
      );

  static Map<String, Map<String, dynamic>>? extractUciSections(
    Object? response,
  ) {
    dynamic payload = response;
    for (var depth = 0; depth < 5; depth++) {
      if (payload is List) {
        if (payload.length < 2 || !_isZero(payload[0])) return null;
        payload = payload[1];
        continue;
      }
      if (payload is Map) {
        if (payload.containsKey('result')) {
          payload = payload['result'];
          continue;
        }
        if (payload['values'] is Map) {
          payload = payload['values'];
          break;
        }
        break;
      }
      return null;
    }
    if (payload is! Map) return null;
    final sections = <String, Map<String, dynamic>>{};
    for (final entry in payload.entries) {
      if (entry.value is Map) {
        sections[entry.key.toString()] = Map<String, dynamic>.from(
          entry.value as Map,
        );
      }
    }
    return sections;
  }

  static bool? _parseBoolean(Object? value) {
    if (value is bool) return value;
    if (value is num) {
      if (value == 1) return true;
      if (value == 0) return false;
      return null;
    }
    switch (value?.toString().trim().toLowerCase()) {
      case '1':
      case 'true':
      case 'yes':
      case 'on':
        return true;
      case '0':
      case 'false':
      case 'no':
      case 'off':
        return false;
      default:
        return null;
    }
  }

  static String _clean(Object? value) =>
      value?.toString().replaceAll(RegExp(r'\s+'), ' ').trim() ?? '';

  static String? _cleanNullable(Object? value) {
    final result = _clean(value);
    return result.isEmpty ? null : result;
  }

  static bool _isZero(Object? value) => value == 0 || value == '0';
}
