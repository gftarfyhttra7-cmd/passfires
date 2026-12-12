// Copyright (C) 2026 Pally-assisted private modification
// Modified 2026-12-12 to add Passwall2 management support.
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:yet_another_luci_app/main.dart';
import '../models/passwall2_configuration.dart';
import '../services/passwall2_service.dart';

class Passwall2Screen extends ConsumerStatefulWidget {
  const Passwall2Screen({super.key});

  @override
  ConsumerState<Passwall2Screen> createState() => _Passwall2ScreenState();
}

class _Passwall2ScreenState extends ConsumerState<Passwall2Screen> {
  Passwall2Configuration? _configuration;
  Passwall2Service? _service;
  bool _loading = true;
  bool _busy = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
  }

  Future<void> _refresh() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _errorMessage = null;
    });

    final appState = ref.read(appStateProvider);
    if (appState.reviewerModeEnabled) {
      if (!mounted) return;
      setState(() {
        _configuration = Passwall2Configuration.reviewerPreview();
        _service = null;
        _loading = false;
      });
      return;
    }

    final router = appState.selectedRouter;
    final apiService = appState.apiService;
    final sysauth = appState.sysauth;
    if (router == null || apiService == null || sysauth == null || sysauth.isEmpty) {
      if (!mounted) return;
      setState(() {
        _configuration = null;
        _service = null;
        _errorMessage = 'Sign in to a router before managing Passwall2.';
        _loading = false;
      });
      return;
    }

    final routerId = router.id;
    final service = Passwall2Service(
      apiService: apiService,
      router: router,
      sysauth: sysauth,
      isTargetCurrent: () {
        if (!mounted) return false;
        try {
          final current = ref.read(appStateProvider);
          return current.selectedRouter?.id == routerId &&
              current.sysauth == sysauth &&
              identical(current.apiService, apiService);
        } catch (_) {
          return false;
        }
      },
    );
    _service = service;
    final configuration = await service.readConfiguration();
    if (!mounted) return;
    setState(() {
      _configuration = configuration;
      _errorMessage = configuration.errorMessage;
      _loading = false;
    });
  }

  Future<bool> _confirm(String title, String message) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Restart Passwall2'),
          ),
        ],
      ),
    );
    return result == true;
  }

  Future<void> _setEnabled(bool value) async {
    final configuration = _configuration;
    if (configuration == null || _busy) return;
    final confirmed = await _confirm(
      value ? 'Enable Passwall2?' : 'Disable Passwall2?',
      'This changes only the Passwall2 main switch and restarts the service. Network traffic may be interrupted briefly.',
    );
    if (!confirmed || !mounted) return;
    if (ref.read(appStateProvider).reviewerModeEnabled) {
      setState(() => _configuration = configuration.copyWith(enabled: value));
      _showMessage('Reviewer Mode preview. No router setting was changed.');
      return;
    }
    final service = _service;
    if (service == null) {
      _showMessage('Router session is not ready. Refresh and try again.');
      return;
    }
    await _apply(() => service.setEnabled(configuration, value));
  }

  Future<void> _selectNode(String nodeId) async {
    final configuration = _configuration;
    if (configuration == null || _busy) return;
    Passwall2Node? node;
    for (final candidate in configuration.nodes) {
      if (candidate.id == nodeId) {
        node = candidate;
        break;
      }
    }
    if (node == null) {
      _showMessage('That node is no longer in the router configuration. Refresh first.');
      return;
    }
    final confirmed = await _confirm(
      'Select ${node.displayName}?',
      'This changes Passwall2’s single global rule-node selection and restarts the service. Network traffic may be interrupted briefly. The node configuration itself will not be edited.',
    );
    if (!confirmed || !mounted) return;
    if (ref.read(appStateProvider).reviewerModeEnabled) {
      setState(() => _configuration = configuration.copyWith(selectedNodeId: nodeId));
      _showMessage('Reviewer Mode preview. No router setting was changed.');
      return;
    }
    final service = _service;
    if (service == null) {
      _showMessage('Router session is not ready. Refresh and try again.');
      return;
    }
    await _apply(() => service.selectNode(configuration, nodeId));
  }

  Future<void> _apply(Future<Passwall2ActionResult> Function() action) async {
    setState(() => _busy = true);
    Passwall2ActionResult result;
    try {
      result = await action();
    } catch (_) {
      result = const Passwall2ActionResult(
        configurationSaved: false,
        restartAccepted: false,
        message: 'The Passwall2 update could not be completed. Refresh before retrying.',
      );
    }
    if (!mounted) return;
    setState(() => _busy = false);
    _showMessage(result.message);
    await _refresh();
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final configuration = _configuration;
    final reviewerMode = ref.watch(appStateProvider).reviewerModeEnabled;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Passwall2'),
        actions: [
          IconButton(
            tooltip: 'Refresh Passwall2 configuration',
            onPressed: _loading || _busy ? null : _refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            if (_loading) const LinearProgressIndicator(),
            if (reviewerMode)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(12),
                  child: Text('Reviewer Mode: sample data only. Router changes are disabled.'),
                ),
              ),
            if (_errorMessage != null)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.warning_amber_rounded),
                      const SizedBox(height: 8),
                      Text(_errorMessage!, style: theme.textTheme.bodyMedium),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: _loading ? null : _refresh,
                        icon: const Icon(Icons.refresh),
                        label: const Text('Try again'),
                      ),
                    ],
                  ),
                ),
              ),
            if (configuration != null && configuration.isConfigured) ...[
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: Icon(
                        Icons.shield_outlined,
                        color: configuration.enabled == true
                            ? theme.colorScheme.primary
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                      title: const Text('Configuration switch'),
                      subtitle: Text(
                        configuration.enabled == null
                            ? 'The global enabled option is missing or has an unknown value.'
                            : configuration.enabled!
                                ? 'Enabled in /etc/config/passwall2'
                                : 'Disabled in /etc/config/passwall2',
                      ),
                    ),
                    const Divider(height: 1),
                    SwitchListTile.adaptive(
                      title: const Text('Enable Passwall2'),
                      subtitle: const Text('Saves global.enabled, then restarts Passwall2.'),
                      value: configuration.enabled == true,
                      onChanged: _busy || configuration.enabled == null
                          ? null
                          : _setEnabled,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Global rule node', style: theme.textTheme.titleMedium),
                      const SizedBox(height: 6),
                      const Text('Passwall2 uses one global node selection; this screen does not create, edit, or delete node profiles.'),
                      const SizedBox(height: 12),
                      if (configuration.nodes.isEmpty)
                        const Text('No Passwall2 nodes were returned by the router.')
                      else
                        DropdownButtonFormField<String>(
                          key: const ValueKey('passwall2-node-selector'),
                          value: configuration.nodes.any((node) => node.id == configuration.selectedNodeId)
                              ? configuration.selectedNodeId
                              : null,
                          decoration: const InputDecoration(labelText: 'Selected node'),
                          items: configuration.nodes.map((node) {
                            final suffix = node.detail.isEmpty ? '' : ' · ${node.detail}';
                            return DropdownMenuItem<String>(
                              value: node.id,
                              child: Text(
                                '${node.displayName}$suffix',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            );
                          }).toList(),
                          onChanged: _busy ? null : (value) {
                            if (value != null && value != configuration.selectedNodeId) {
                              _selectNode(value);
                            }
                          },
                        ),
                      if (configuration.selectedNodeId != null && configuration.selectedNode == null) ...[
                        const SizedBox(height: 10),
                        Text(
                          'Saved node reference “${configuration.selectedNodeId}” was not found in the current nodes list. Refresh after checking subscription changes in Passwall2.',
                          style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error),
                        ),
                      ],
                      if (configuration.nodes.isNotEmpty && configuration.selectedNodeId == null) ...[
                        const SizedBox(height: 8),
                        Text('No global node is currently selected.', style: theme.textTheme.bodySmall),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('This page reads Passwall2 UCI configuration. It does not claim that Xray or sing-box is running or healthy. A service restart may briefly interrupt routed traffic.'),
                ),
              ),
            ],
            if (_busy) ...[
              const SizedBox(height: 12),
              const Center(child: CircularProgressIndicator()),
            ],
          ],
        ),
      ),
    );
  }
}
