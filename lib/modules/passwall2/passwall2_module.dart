// Copyright (C) 2026 Pally-assisted private modification
// Modified 2026-12-12 to add Passwall2 management support.
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/material.dart';
import '../core/luci_module.dart';
import 'screens/passwall2_screen.dart';

class Passwall2Module extends LuciModule {
  @override
  String get id => 'passwall2';

  @override
  String get name => 'Passwall2';

  @override
  String get description =>
      'Passwall2 configuration switch, global rule-node selection, and service restart';

  @override
  IconData get icon => Icons.shield_outlined;

  @override
  IconData get selectedIcon => Icons.shield;

  @override
  LuciModuleCategory get category => LuciModuleCategory.network;

  @override
  int get priority => 39;

  @override
  bool get showInBottomNav => false;

  @override
  Widget buildScreen(BuildContext context, {Map<String, dynamic>? params}) =>
      const Passwall2Screen();
}
