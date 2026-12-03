import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/perms.dart';
import '../core/store.dart';
import '../core/util.dart';
import '../ui.dart';
import 'forms.dart';
import 'notifications_screen.dart';
import 'reports_screen.dart';
import 'users_screen.dart';
import 'backup_screen.dart';


/// One module of the app (a tile on the phone dashboard, an entry in the Windows sidebar).
class Module {
  final IconData icon;
  final String label;
  final Color color;
  final bool Function() visible;
  final Widget Function() build;
  final bool badge; // pending-approval badge
  const Module(this.icon, this.label, this.color, this.visible, this.build, {this.badge = false});
}

List<Module> allModules() => [
      Module(Icons.people_alt_rounded, 'Catalogue', const Color(0xFF2F6AE0), () => Perms.canRead(tProduct), () => EntityListScreen(spec: specProduct)),
      Module(Icons.receipt_long_rounded, 'Stock movements', const Color(0xFF2EA66B), () => Perms.canRead(tMove), () => EntityListScreen(spec: specMove, prefill: {'moveDate': dateStr(today())})),
      Module(Icons.inventory_2_rounded, 'Customers', const Color(0xFFF08A24), () => Perms.canRead(tCustomer), () => EntityListScreen(spec: specCustomer)),
      Module(Icons.event_note_rounded, 'Orders', const Color(0xFF8B6CF0), () => Perms.canRead(tOrder), () => EntityListScreen(spec: specOrder, prefill: {'orderDate': dateStr(today())})),
      Module(Icons.assignment_rounded, 'Returns and refunds', const Color(0xFFE5484D), () => Perms.canRead(tRet), () => EntityListScreen(spec: specRet, prefill: {'retDate': dateStr(today())})),
      Module(Icons.payments_rounded, 'Shipping rates', const Color(0xFF0EA5C6), () => Perms.canRead(tRate), () => EntityListScreen(spec: specRate)),
      Module(Icons.build_rounded, 'Payments and settlements', const Color(0xFFF0668F), () => Perms.canRead(tSettlement), () => EntityListScreen(spec: specSettlement)),
      Module(Icons.folder_rounded, 'Coupons and offers', const Color(0xFF6B7A90), () => Perms.canRead(tCoupon), () => EntityListScreen(spec: specCoupon)),

      Module(Icons.apartment_rounded, 'Branches', const Color(0xFF8B6CF0), () => Perms.canRead(tUnit), () => EntityListScreen(spec: specUnit)),
      Module(Icons.notifications_active_rounded, 'Alerts', accentViolet, () => true, () => const NotificationsScreen()),
      Module(Icons.insights_rounded, 'Reports', accentSky, () => Perms.reports, () => const ReportsScreen()),
      Module(Icons.manage_accounts_rounded, 'Users', accentViolet, () => AppState.instance.isAdmin, () => const UsersScreen()),
      Module(Icons.how_to_reg_rounded, 'Approvals', accentPink, () => AppState.instance.isAdmin, () => const UsersScreen(), badge: true),
      Module(Icons.backup_rounded, 'Backup', accentGreen, () => true, () => const BackupScreen()),
    ];

List<Module> visibleModules() => [for (final m in allModules()) if (m.visible()) m];

/// "+" shortcuts. Only what this person's roles may add.
List<(IconData, String, Color, Widget Function())> quickAddItems() => [
      if (Perms.canWrite(tProduct)) (Icons.people_alt_rounded, 'Add product', const Color(0xFF2F6AE0), () => EntityEditScreen(spec: specProduct)),
      if (Perms.canWrite(tMove)) (Icons.receipt_long_rounded, 'Add stock movement', const Color(0xFF2EA66B), () => EntityEditScreen(spec: specMove, prefill: {'moveDate': dateStr(today())})),
      if (Perms.canWrite(tCustomer)) (Icons.inventory_2_rounded, 'Add customer', const Color(0xFFF08A24), () => EntityEditScreen(spec: specCustomer)),
      if (Perms.canWrite(tOrder)) (Icons.event_note_rounded, 'Add order', const Color(0xFF8B6CF0), () => EntityEditScreen(spec: specOrder, prefill: {'orderDate': dateStr(today())})),
      if (Perms.canWrite(tRet)) (Icons.assignment_rounded, 'Add return / refund', const Color(0xFFE5484D), () => EntityEditScreen(spec: specRet, prefill: {'retDate': dateStr(today())})),
      if (Perms.canWrite(tRate)) (Icons.payments_rounded, 'Add courier rate', const Color(0xFF0EA5C6), () => EntityEditScreen(spec: specRate)),
      if (Perms.canWrite(tSettlement)) (Icons.build_rounded, 'Add settlement', const Color(0xFFF0668F), () => EntityEditScreen(spec: specSettlement)),
      if (Perms.canWrite(tCoupon)) (Icons.folder_rounded, 'Add coupon', const Color(0xFF6B7A90), () => EntityEditScreen(spec: specCoupon)),

    ];
