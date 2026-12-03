import 'package:flutter/material.dart';

import 'app_state.dart';
import 'db.dart';
import 'perms.dart';
import 'store.dart';
import 'util.dart';
import '../widgets.dart';

// ====================================================================== record types
const tUnit = 'unit'; // branch / department: the scope a person is assigned to
const tProduct = 'product';
const tMove = 'move';
const tCustomer = 'customer';
const tOrder = 'order';
const tRet = 'ret';
const tRate = 'rate';
const tSettlement = 'settlement';
const tCoupon = 'coupon';
const tAudit = 'audit';
const tSettings = 'settings';
const entityTypes = {tUnit, tProduct, tMove, tCustomer, tOrder, tRet, tRate, tSettlement, tCoupon, tAudit, tSettings};
/// Types where the newest write simply wins (no conflict dialog).
const lastWriterWinsTypes = {tAudit, tSettings};
/// Types that must reach a new device before the records that refer to them.
const syncFirstTypes = {tUnit, tProduct, tCustomer, tRate, tSettlement, tCoupon};

// ====================================================================== field model
enum FT { text, multiline, number, money, date, time, choice, ref, multiref, flag, phone, email }

class Fld {
  final String key, label;
  final FT t;
  final List<String> opts;
  final String? ref; // record type this field points to
  final bool req;
  final String? hint;
  final String? def;
  const Fld(this.key, this.label, this.t, {this.opts = const [], this.ref, this.req = false, this.hint, this.def});
}

/// A one-tap workflow button on a record (Approve, Resolve, Check out ...): sets fields and saves.
class RecAction {
  final String label;
  final IconData icon;
  final Set<String>? roles; // null = anyone who may edit the record
  final bool Function(Rec) visible;
  final Map<String, dynamic> Function(Rec) apply;
  final String? confirm;
  const RecAction(this.label, this.icon, this.visible, this.apply, {this.roles, this.confirm});
}

/// Records of another type that point to this one (replies of a ticket, movements of an item ...), shown on the detail screen.
class ChildDef {
  final String type, refKey, label;
  const ChildDef(this.type, this.refKey, this.label);
}

typedef SpecBefore = Future<Map<String, dynamic>?> Function(Map<String, dynamic> data, Rec? existing);
typedef SpecAfter = Future<void> Function(Rec rec);

/// 0 = none, 1 = fine (green), 2 = soon (orange), 3 = overdue / expired (light red).
Color? alertTint(int level) => switch (level) { 3 => const Color(0xFFFFDADA), 2 => const Color(0xFFFFE8CC), 1 => const Color(0xFFDDF3E1), _ => null };
Color alertColor(int level) => switch (level) { 3 => const Color(0xFFE5484D), 2 => const Color(0xFFF08A24), _ => const Color(0xFF2EA66B) };

class Spec {
  final String type, title, plural;
  final IconData icon;
  final Color color;
  final List<Fld> fields;
  final String Function(Rec) titleOf;
  final String Function(Rec) subtitleOf;
  final String? statusKey; // field shown as a coloured chip
  final String? numberPrefix; // e.g. 'TKT' -> TKT-2026-001 in field `no`
  final String? dateKey; // used to sort
  final bool descending;
  final int Function(Rec)? alert; // colour coding of a row (see alertTint)
  final List<RecAction> actions;
  final List<ChildDef> children;
  final SpecBefore? beforeSave;
  final SpecAfter? afterSave;
  final int? alertRecent; // the Alerts screen only lists records of the last N days (history types)
  final String? privType; // (not used by the generated apps)
  final List<Fld> privFields;
  const Spec({
    required this.type, required this.title, required this.plural, required this.icon, required this.color, required this.fields,
    required this.titleOf, required this.subtitleOf, this.statusKey, this.numberPrefix, this.dateKey, this.descending = false,
    this.alert, this.actions = const [], this.children = const [], this.beforeSave, this.afterSave, this.alertRecent, this.privType, this.privFields = const [],
  });

  Fld? field(String k) {
    for (final f in [...fields, ...privFields]) {
      if (f.key == k) return f;
    }
    return null;
  }
}

String _s(Rec r, String k) => r.s(k);

/// 1234567.5 -> "12,34,567.50" (Indian digit grouping).
String money(num v) {
  final neg = v < 0;
  final parts = v.abs().toStringAsFixed(2).split('.');
  var i = parts[0];
  if (i.length > 3) {
    final last3 = i.substring(i.length - 3);
    var rest = i.substring(0, i.length - 3);
    final g = <String>[];
    while (rest.length > 2) {
      g.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) g.insert(0, rest);
    i = '${g.join(',')},$last3';
  }
  return '${neg ? '-' : ''}$i.${parts[1]}';
}

/// Colour of a status chip.
Color statusColor(String s) {
  const green = {'Active', 'Approved', 'Completed', 'Resolved', 'Closed', 'Done', 'Present', 'Received', 'Valid', 'Delivered', 'Paid', 'Available', 'Verified', 'Passed', 'Fixed'};
  const orange = {'Pending', 'Planned', 'Requested', 'Submitted', 'New', 'Open', 'In progress', 'In Progress', 'On hold', 'On Hold', 'Assigned', 'Waiting', 'Late', 'Half day', 'Draft', 'Scheduled', 'Due soon', 'Low stock'};
  const red = {'Rejected', 'Cancelled', 'Inactive', 'Absent', 'Overdue', 'Expired', 'Breached', 'Urgent', 'Failed', 'Out of stock', 'Suspended'};
  if (green.contains(s)) return const Color(0xFF2E9E5B);
  if (orange.contains(s)) return const Color(0xFFE08A00);
  if (red.contains(s)) return const Color(0xFFD64545);
  return const Color(0xFF3F7FEA);
}

double num_(Rec r, String k) => double.tryParse(r.s(k)) ?? 0;
String _joinNonEmpty(Iterable<String> a, [String sep = ' · ']) => a.where((x) => x.trim().isNotEmpty).join(sep);
int daysTo(String? date) {
  final d = parseDate(date);
  return d == null ? 99999 : d.difference(today()).inDays;
}
/// Light red when the date has passed, orange when it is within [soon] days, green otherwise (0 when there is no date).
int dateAlert(String? date, [int soon = 10]) {
  if (date == null || date.isEmpty) return 0;
  final n = daysTo(date);
  return n < 0 ? 3 : (n <= soon ? 2 : 1);
}

// ====================================================================== choices
const productUnit = ['Piece', 'Kg', 'Litre', 'Pack', 'Box', 'Metre'];
const productStatus = ['Active', 'Draft', 'Inactive'];
const moveKind = ['Restock', 'Sale', 'Return in', 'Damage', 'Count gain', 'Count loss'];
const orderPaymode = ['Prepaid', 'COD'];
const orderPaystatus = ['Pending', 'Paid', 'Refunded'];
const orderStatus = ['New', 'Packed', 'Shipped', 'Delivered', 'Cancelled', 'Returned'];
const retStatus = ['Requested', 'Approved', 'Refunded', 'Rejected'];
const settlementGateway = ['Razorpay', 'PayU', 'Paytm', 'COD remittance', 'Other'];
const settlementStatus = ['Pending', 'Settled'];
const couponStatus = ['Active', 'Paused', 'Expired'];

final specUnit = Spec(
  type: tUnit, title: 'Branch', plural: 'Branches', icon: Icons.apartment_rounded, color: const Color(0xFF8B6CF0),
  fields: const [
    Fld('name', 'Name', FT.text, req: true),
    Fld('code', 'Code', FT.text),
    Fld('address', 'Address / location', FT.multiline),
    Fld('head', 'Head / in-charge', FT.text),
  ],
  titleOf: (r) => _s(r, 'name'), subtitleOf: (r) => _joinNonEmpty([_s(r, 'code'), _s(r, 'head')]),
);

final specProduct = Spec(
  type: tProduct, title: 'Product', plural: 'Catalogue', icon: Icons.people_alt_rounded, color: const Color(0xFF2F6AE0),
  fields: [
    Fld('name', 'Name', FT.text, req: true),
    Fld('code', 'Code', FT.text),
    Fld('category', 'Category', FT.text),
    Fld('unit', 'Unit', FT.choice, opts: productUnit, def: 'Piece'),
    Fld('price', 'Price', FT.money),
    Fld('taxPct', 'Tax %', FT.number, def: '0'),
    Fld('stock', 'Stock', FT.number),
    Fld('reorderLevel', 'Reorder level', FT.number),
    Fld('offerPrice', 'Offer price', FT.money),
    Fld('variants', 'Variants', FT.text),
    Fld('imageLink', 'Image link', FT.text),
    Fld('description', 'Description', FT.text),
    Fld('reserved', 'Reserved', FT.number),
    Fld('status', 'Status', FT.choice, opts: productStatus, def: 'Active'),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('name')]),
  subtitleOf: (r) => _joinNonEmpty([r.s('category'), (r.s('price').isEmpty ? '' : money(num_(r, 'price'))), r.s('stock')]),
  statusKey: 'status',
  alert: (r) => productAlert(r),
  beforeSave: productBefore,
  children: [ChildDef(tMove, 'productId', 'Stock movements')],
);

final specMove = Spec(
  type: tMove, title: 'Stock movement', plural: 'Stock movements', icon: Icons.receipt_long_rounded, color: const Color(0xFF2EA66B),
  fields: [
    Fld('productId', 'Product', FT.ref, ref: tProduct, req: true),
    Fld('moveDate', 'Move date', FT.date, req: true),
    Fld('kind', 'Kind', FT.choice, opts: moveKind, def: 'Restock'),
    Fld('qty', 'Qty', FT.number, req: true),
    Fld('batch', 'Batch', FT.text),
    Fld('note', 'Note', FT.text),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('productName'), r.s('kind'), r.s('qty')]),
  subtitleOf: (r) => _joinNonEmpty([fmtDate(r.s('moveDate')), r.s('batch')]),
  dateKey: 'moveDate',
  descending: true,
  beforeSave: moveBefore,
  afterSave: moveAfter,
);

final specCustomer = Spec(
  type: tCustomer, title: 'Customer', plural: 'Customers', icon: Icons.inventory_2_rounded, color: const Color(0xFFF08A24),
  fields: [
    Fld('name', 'Name', FT.text, req: true),
    Fld('mobile', 'Mobile', FT.phone),
    Fld('email', 'Email', FT.email),
    Fld('addresses', 'Addresses', FT.multiline),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('name')]),
  subtitleOf: (r) => _joinNonEmpty([r.s('mobile'), r.s('email')]),
  beforeSave: customerBefore,
);

final specOrder = Spec(
  type: tOrder, title: 'Order', plural: 'Orders', icon: Icons.event_note_rounded, color: const Color(0xFF8B6CF0),
  fields: [
    Fld('customerId', 'Customer', FT.ref, ref: tCustomer, req: true),
    Fld('orderDate', 'Order date', FT.date, req: true),
    Fld('items', 'Items', FT.multiline),
    Fld('amount', 'Amount', FT.money),
    Fld('shipping', 'Shipping', FT.money),
    Fld('discount', 'Discount', FT.money),
    Fld('total', 'Total', FT.money),
    Fld('couponCode', 'Coupon code', FT.text),
    Fld('payMode', 'Payment mode', FT.choice, opts: orderPaymode, def: 'Prepaid'),
    Fld('payStatus', 'Payment status', FT.choice, opts: orderPaystatus, def: 'Pending'),
    Fld('shipTo', 'Ship to address', FT.text),
    Fld('courier', 'Courier', FT.text),
    Fld('awb', 'AWB', FT.text),
    Fld('expectedDate', 'Expected date', FT.date),
    Fld('status', 'Status', FT.choice, opts: orderStatus, def: 'New'),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('no'), r.s('customerName')]),
  subtitleOf: (r) => _joinNonEmpty([fmtDate(r.s('orderDate')), (r.s('total').isEmpty ? '' : money(num_(r, 'total'))), r.s('status')]),
  statusKey: 'status',
  numberPrefix: 'ORD',
  dateKey: 'orderDate',
  descending: true,
  alert: (r) => orderAlert(r),
  beforeSave: orderBefore,
  actions: [
      RecAction('Pack', Icons.play_arrow_rounded, (r) => r.s('status') == 'New', (r) => {'status': 'Packed'}, roles: {'org_admin', 'owner', 'orders'}, ),
      RecAction('Ship', Icons.local_shipping_rounded, (r) => r.s('status') == 'Packed', (r) => {'status': 'Shipped'}, roles: {'org_admin', 'owner', 'orders'}, ),
      RecAction('Delivered', Icons.task_alt, (r) => r.s('status') == 'Shipped', (r) => {'status': 'Delivered', 'payStatus': r.s('payMode') == 'COD' ? 'Paid' : r.s('payStatus')}, roles: {'org_admin', 'owner', 'orders'}, ),
      RecAction('Cancel', Icons.thumb_down_alt_rounded, (r) => r.s('status') == 'New' || r.s('status') == 'Packed', (r) => {'status': 'Cancelled'}, roles: {'org_admin', 'owner', 'orders', 'support'}, confirm: 'Cancel this order?', ),
    ],
  children: [ChildDef(tRet, 'orderId', 'Returns and refunds')],
);

final specRet = Spec(
  type: tRet, title: 'Return / refund', plural: 'Returns and refunds', icon: Icons.assignment_rounded, color: const Color(0xFFE5484D),
  fields: [
    Fld('orderId', 'Order', FT.ref, ref: tOrder, req: true),
    Fld('retDate', 'Ret date', FT.date, req: true),
    Fld('reason', 'Reason', FT.text),
    Fld('refund', 'Refund', FT.money),
    Fld('status', 'Status', FT.choice, opts: retStatus, def: 'Requested'),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('no'), r.s('orderName')]),
  subtitleOf: (r) => _joinNonEmpty([fmtDate(r.s('retDate')), (r.s('refund').isEmpty ? '' : money(num_(r, 'refund'))), r.s('status')]),
  statusKey: 'status',
  numberPrefix: 'RTN',
  dateKey: 'retDate',
  descending: true,
  alert: (r) => retAlert(r),
  actions: [
      RecAction('Approve', Icons.thumb_up_alt_rounded, (r) => r.s('status') == 'Requested', (r) => {'status': 'Approved'}, roles: {'org_admin', 'owner', 'support'}, ),
      RecAction('Reject', Icons.thumb_down_alt_rounded, (r) => r.s('status') == 'Requested', (r) => {'status': 'Rejected'}, roles: {'org_admin', 'owner', 'support'}, ),
      RecAction('Refunded', Icons.payments_rounded, (r) => r.s('status') == 'Approved', (r) => {'status': 'Refunded'}, roles: {'org_admin', 'owner', 'accountant'}, ),
    ],
);

final specRate = Spec(
  type: tRate, title: 'Courier rate', plural: 'Shipping rates', icon: Icons.payments_rounded, color: const Color(0xFF0EA5C6),
  fields: [
    Fld('courier', 'Courier', FT.text, req: true),
    Fld('zone', 'Zone', FT.text),
    Fld('ratePerKg', 'Rate per kg', FT.money),
    Fld('minCharge', 'Minimum charge', FT.money),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('courier'), r.s('zone')]),
  subtitleOf: (r) => _joinNonEmpty([(r.s('ratePerKg').isEmpty ? '' : money(num_(r, 'ratePerKg'))), (r.s('minCharge').isEmpty ? '' : money(num_(r, 'minCharge')))]),
  
);

final specSettlement = Spec(
  type: tSettlement, title: 'Settlement', plural: 'Payments and settlements', icon: Icons.build_rounded, color: const Color(0xFFF0668F),
  fields: [
    Fld('gateway', 'Gateway', FT.choice, opts: settlementGateway, def: 'Razorpay'),
    Fld('period', 'Period', FT.text, req: true),
    Fld('amount', 'Amount', FT.money),
    Fld('fees', 'Fees', FT.money),
    Fld('net', 'Net', FT.money),
    Fld('settledOn', 'Settled on', FT.date),
    Fld('status', 'Status', FT.choice, opts: settlementStatus, def: 'Pending'),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('gateway'), r.s('period')]),
  subtitleOf: (r) => _joinNonEmpty([(r.s('amount').isEmpty ? '' : money(num_(r, 'amount'))), (r.s('net').isEmpty ? '' : money(num_(r, 'net'))), r.s('status')]),
  statusKey: 'status',
  dateKey: 'settledOn',
  descending: true,
  beforeSave: settlementBefore,
  actions: [
      RecAction('Settled', Icons.task_alt, (r) => r.s('status') == 'Pending', (r) => {'status': 'Settled', 'settledOn': dateStr(today())}, roles: {'org_admin', 'owner', 'accountant'}, ),
    ],
);

final specCoupon = Spec(
  type: tCoupon, title: 'Coupon', plural: 'Coupons and offers', icon: Icons.folder_rounded, color: const Color(0xFF6B7A90),
  fields: [
    Fld('code', 'Code', FT.text, req: true),
    Fld('discountPct', 'Discount %', FT.number),
    Fld('validTill', 'Valid till', FT.date),
    Fld('usageLimit', 'Usage limit', FT.number),
    Fld('used', 'Used', FT.number, def: '0'),
    Fld('status', 'Status', FT.choice, opts: couponStatus, def: 'Active'),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('code')]),
  subtitleOf: (r) => _joinNonEmpty([r.s('discountPct'), fmtDate(r.s('validTill')), r.s('used')]),
  statusKey: 'status',
  dateKey: 'validTill',
  descending: true,
  alert: (r) => couponAlert(r),
  beforeSave: couponBefore,
);

final Map<String, Spec> specs = {
  tUnit: specUnit,
  tProduct: specProduct,
  tMove: specMove,
  tCustomer: specCustomer,
  tOrder: specOrder,
  tRet: specRet,
  tRate: specRate,
  tSettlement: specSettlement,
  tCoupon: specCoupon,
};

/// Choices a person may pick (approvals can only be given by the right roles; the spreadsheet script refuses them from anyone else).
List<String> domainOptions(Spec spec, Fld f, Map<String, dynamic> v) {
  if (spec.type == tRet && f.key == 'status' && !Perms.hasAny({'org_admin', 'owner', 'accountant'})) return [for (final o in f.opts) if (o != 'Refunded') o];
  return f.opts;
}

/// Called when a field changes in a form (dependent choices).
void domainOnChange(Spec spec, String key, Map<String, dynamic> v) {
}

void _say(String m) {
  final c = navKey.currentContext;
  if (c != null) toast(c, m);
}

double _r2(double v) => double.parse(v.toStringAsFixed(2));

double _nv(dynamic v) => double.tryParse('${v ?? ''}') ?? 0;


int productAlert(Rec r) => num_(r, 'stock') <= 0 ? 3 : (num_(r, 'stock') <= num_(r, 'reorderLevel') ? 2 : 1);

Future<Map<String, dynamic>?> productBefore(Map<String, dynamic> data, Rec? existing) async {
  final d = data;
  if (existing == null && '${d['name'] ?? ''}'.isNotEmpty) {
    if ((await Store.list(tProduct)).any((x) => x.s('name').toLowerCase() == '${d['name'] ?? ''}'.toLowerCase())) {
      _say('This name already exists.');
      return null;
    }
  }
  return d;
}

Future<Map<String, dynamic>?> moveBefore(Map<String, dynamic> data, Rec? existing) async {
  final d = data;
  if (_nv(d['qty']) <= 0) {
    _say('Quantity must be more than zero.');
    return null;
  }
  final pid = '${d['productId'] ?? ''}';
  if (pid.isNotEmpty) {
    final p = await Store.get(pid);
    if (p != null) {
      var cur = 0.0;
      for (final c in await Store.list(tMove)) {
        if (c.s('productId') != pid || c.id == existing?.id) continue;
        cur += _nv(c.data['qty']) * ({'Sale', 'Damage', 'Count loss'}.contains('${c.data['kind'] ?? ''}') ? -1 : 1);
      }
      if (cur + _nv(d['qty']) * ({'Sale', 'Damage', 'Count loss'}.contains('${d['kind'] ?? ''}') ? -1 : 1) < -0.0001) {
        _say('Not enough available: only ${cur.toStringAsFixed(0)} left.');
        return null;
      }
    }
  }
  return d;
}

Future<void> moveAfter(Rec rec) async {
  final pid = rec.s('productId');
  if (pid.isNotEmpty) {
    final p = await Store.get(pid);
    if (p != null) {
      var sum = 0.0;
      for (final c in await Store.list(tMove)) {
        if (c.s('productId') != pid) continue;
        sum += _nv(c.data['qty']) * ({'Sale', 'Damage', 'Count loss'}.contains('${c.data['kind'] ?? ''}') ? -1 : 1);
      }
      final nd = <String, dynamic>{...p.data, 'stock': double.parse(sum.toStringAsFixed(2))};
      final nd2 = await productBefore(nd, p);
      if (nd2 == null) return;
      await Store.save(tProduct, id: p.id, data: nd2, audit: false);
    }
  }
}

Future<Map<String, dynamic>?> customerBefore(Map<String, dynamic> data, Rec? existing) async {
  final d = data;
  if (existing == null && '${d['mobile'] ?? ''}'.isNotEmpty) {
    if ((await Store.list(tCustomer)).any((x) => x.s('mobile').toLowerCase() == '${d['mobile'] ?? ''}'.toLowerCase())) {
      _say('This mobile already exists.');
      return null;
    }
  }
  return d;
}

int orderAlert(Rec r) => {'Delivered', 'Cancelled', 'Returned'}.contains(r.s('status')) ? 1 : (dateAlert(r.s('expectedDate'), 2));

Map<String, dynamic> _calcOrder(Map<String, dynamic> d) {
  d['total'] = double.parse((_nv(d['amount'])+_nv(d['shipping'])-_nv(d['discount'])).toStringAsFixed(2));
  return d;
}

Future<Map<String, dynamic>?> orderBefore(Map<String, dynamic> data, Rec? existing) async {
  final d = data;
  if (_nv(d['discount']) > _nv(d['amount']) + _nv(d['shipping'])) {
    _say('Discount cannot be more than the order value.');
    return null;
  }
  _calcOrder(d);
  return d;
}

int retAlert(Rec r) {
  if ({'Refunded', 'Rejected'}.contains(r.s('status'))) return 1;
  return dateAlert(r.s('retDate'), 3);
}

Map<String, dynamic> _calcSettlement(Map<String, dynamic> d) {
  d['net'] = double.parse((_nv(d['amount'])-_nv(d['fees'])).toStringAsFixed(2));
  return d;
}

Future<Map<String, dynamic>?> settlementBefore(Map<String, dynamic> data, Rec? existing) async {
  final d = data;
  _calcSettlement(d);
  return d;
}

int couponAlert(Rec r) {
  if ({'Expired', 'Paused'}.contains(r.s('status'))) return 1;
  return dateAlert(r.s('validTill'), 5);
}

Future<Map<String, dynamic>?> couponBefore(Map<String, dynamic> data, Rec? existing) async {
  final d = data;
  if (existing == null && '${d['code'] ?? ''}'.isNotEmpty) {
    if ((await Store.list(tCoupon)).any((x) => x.s('code').toLowerCase() == '${d['code'] ?? ''}'.toLowerCase())) {
      _say('This code already exists.');
      return null;
    }
  }
  return d;
}