// Copyright (C) 2026 Pally-assisted private modification
// Modified 2026-12-12 to add Passwall2 management support.
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:yet_another_luci_app/models/router.dart' as model;
import 'package:yet_another_luci_app/services/interfaces/api_service_interface.dart';
import '../models/passwall2_configuration.dart';

class Passwall2ActionResult {
  final bool configurationSaved;
  final bool restartAccepted;
  final String message;

  const Passwall2ActionResult({
    required this.configurationSaved,
    required this.restartAccepted,
    required this.message,
  });

  bool get success => configurationSaved && restartAccepted;
}

/// Passwall2 integration using the same authenticated LuCI RPC session as YALA.
/// It only writes the verified Passwall2 global `enabled` and `node` options.
class Passwall2Service {
  final IApiService _apiService;
  final model.Router _router;
  final String _sysauth;
  final bool Function() _isTargetCurrent;

  const Passwall2Service({
    required IApiService apiService,
    required model.Router router,
    required String sysauth,
    required bool Function() isTargetCurrent,
  }) : _apiService = apiService,
       _router = router,
       _sysauth = sysauth,
       _isTargetCurrent = isTargetCurrent;

  Future<Passwall2Configuration> readConfiguration() async {
    if (!_isTargetCurrent()) {
      return Passwall2Configuration.unavailable(
        'The active router session changed before Passwall2 could be read.',
      );
    }
    try {
      final response = await _apiService.call(
        _router.ipAddress,
        _sysauth,
        _router.useHttps,
        object: 'uci',
        method: 'get',
        params: const {'config': 'passwall2'},
      );
      if (!_isTargetCurrent()) {
        return Passwall2Configuration.unavailable(
          'The active router session changed while Passwall2 was being read.',
        );
      }
      return Passwall2Configuration.fromUciResponse(response);
    } catch (_) {
      return Passwall2Configuration.unavailable(
        'Could not read Passwall2 configuration. Check that luci-app-passwall2 is installed and the signed-in LuCI account can read UCI settings.',
      );
    }
  }

  Future<Passwall2ActionResult> setEnabled(
    Passwall2Configuration current,
    bool enabled,
  ) => _writeGlobalOption(current, 'enabled', enabled ? '1' : '0');

  Future<Passwall2ActionResult> selectNode(
    Passwall2Configuration current,
    String nodeId,
  ) {
    if (!current.nodes.any((node) => node.id == nodeId)) {
      return Future.value(
        const Passwall2ActionResult(
          configurationSaved: false,
          restartAccepted: false,
          message: 'That node is no longer in the router configuration. Refresh and choose a current node.',
        ),
      );
    }
    return _writeGlobalOption(current, 'node', nodeId);
  }

  Future<Passwall2ActionResult> _writeGlobalOption(
    Passwall2Configuration current,
    String option,
    String value,
  ) async {
    final section = current.globalSection;
    if (!current.isConfigured || section == null || section.isEmpty) {
      return const Passwall2ActionResult(
        configurationSaved: false,
        restartAccepted: false,
        message: 'Passwall2 global settings are unavailable. Refresh before changing them.',
      );
    }
    if (option != 'enabled' && option != 'node') {
      return const Passwall2ActionResult(
        configurationSaved: false,
        restartAccepted: false,
        message: 'This Passwall2 option is outside the supported change set.',
      );
    }
    if (!_isTargetCurrent()) {
      return const Passwall2ActionResult(
        configurationSaved: false,
        restartAccepted: false,
        message: 'The active router session changed. No Passwall2 change was sent.',
      );
    }

    try {
      final setResponse = await _apiService.uciSet(
        _router.ipAddress,
        _sysauth,
        _router.useHttps,
        config: 'passwall2',
        section: section,
        values: {option: value},
      );
      if (!_rpcSucceeded(setResponse)) {
        return const Passwall2ActionResult(
          configurationSaved: false,
          restartAccepted: false,
          message: 'The router did not accept the Passwall2 setting.',
        );
      }
      if (!_isTargetCurrent()) {
        return const Passwall2ActionResult(
          configurationSaved: false,
          restartAccepted: false,
          message: 'The router changed after the setting was staged. Commit and restart were skipped; refresh the original router before retrying.',
        );
      }

      final commitResponse = await _apiService.uciCommit(
        _router.ipAddress,
        _sysauth,
        _router.useHttps,
        config: 'passwall2',
      );
      if (!_rpcSucceeded(commitResponse)) {
        return const Passwall2ActionResult(
          configurationSaved: false,
          restartAccepted: false,
          message: 'The router did not confirm saving the Passwall2 configuration. Refresh before retrying.',
        );
      }
      if (!_isTargetCurrent()) {
        return const Passwall2ActionResult(
          configurationSaved: true,
          restartAccepted: false,
          message: 'The setting was saved on the original router. Restart was skipped because the active router changed.',
        );
      }

      final restarted = await _apiService.manageServiceAction(
        _router.ipAddress,
        _sysauth,
        _router.useHttps,
        serviceName: 'passwall2',
        action: 'restart',
      );
      if (!restarted) {
        return const Passwall2ActionResult(
          configurationSaved: true,
          restartAccepted: false,
          message: 'The setting was saved, but the router did not confirm a Passwall2 restart. Check Passwall2 logs before retrying.',
        );
      }
      return const Passwall2ActionResult(
        configurationSaved: true,
        restartAccepted: true,
        message: 'The setting was saved and the router accepted the Passwall2 restart command. This does not verify proxy-core health.',
      );
    } catch (_) {
      return const Passwall2ActionResult(
        configurationSaved: false,
        restartAccepted: false,
        message: 'The Passwall2 update could not be completed. Refresh the configuration before retrying.',
      );
    }
  }

  static bool _rpcSucceeded(Object? response) {
    if (response == 0 || response == '0') return true;
    if (response is List) {
      return response.isNotEmpty && _rpcSucceeded(response.first);
    }
    if (response is Map && response.containsKey('result')) {
      return _rpcSucceeded(response['result']);
    }
    if (response is Map && response.containsKey('code')) {
      return _rpcSucceeded(response['code']);
    }
    return false;
  }
}
