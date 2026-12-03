import 'db.dart';
import 'store.dart';
import 'util.dart';

class ReportTable {
  final String title;
  final List<String> headers;
  final List<List<String>> rows;
  final List<String> notes;
  ReportTable(this.title, this.headers, this.rows, {this.notes = const []});
}

class DateRange {
  final DateTime from, to; // inclusive
  const DateRange(this.from, this.to);
  bool has(String? s) {
    final d = parseDate(s);
    return d != null && !d.isBefore(from) && !d.isAfter(to);
  }

  String get label => '${fmtDate(dateStr(from))} to ${fmtDate(dateStr(to))}';
}

String _n(num v) => v % 1 == 0 ? '${v.toInt()}' : v.toStringAsFixed(1);
String d(Rec x, String k) => x.s(k).isEmpty ? '' : fmtDate(x.s(k));

/// The reports of the requirements document. Every figure is calculated from the recorded data, not typed in.
const reportNames = ['Catalogue', 'Catalogue by status', 'Overdue catalogue', 'Stock movements', 'Customers', 'Orders', 'Orders by status', 'Orders by pay status', 'Overdue orders', 'Returns and refunds', 'Returns and refunds by status', 'Overdue returns and refunds', 'Shipping rates', 'Payments and settlements', 'Payments and settlements by status', 'Payments and settlements by gateway', 'Coupons and offers'];

Future<ReportTable> buildReport(String name, DateRange r) async {
  switch (name) {
    case 'Catalogue':
      final rows = [for (final x in await Store.sorted(tProduct)) if (true) [x.s('name'), x.s('code'), x.s('category'), x.s('unit'), x.s('price'), x.s('taxPct')]];
      return ReportTable(name, ['Name', 'Code', 'Category', 'Unit', 'Price', 'Tax %'], rows, notes: []);
    case 'Catalogue by status':
      final rs = [for (final x in await Store.list(tProduct)) x];
      final by = <String, int>{};
      for (final x in rs) {
        final k = x.s('status').isEmpty ? '(none)' : x.s('status');
        by[k] = (by[k] ?? 0) + 1;
      }
      final rows = [for (final e in by.entries) [e.key, '${e.value}']];
      rows.sort((a, b) => a[0].compareTo(b[0]));
      return ReportTable(name, ['Status', 'Count'], rows, notes: [r.label]);
    case 'Overdue catalogue':
      final rows = [for (final x in await Store.sorted(tProduct)) if ((productAlert(x) == 3)) [x.s('name'), x.s('code'), x.s('category'), x.s('unit'), x.s('price'), x.s('taxPct')]];
      return ReportTable(name, ['Name', 'Code', 'Category', 'Unit', 'Price', 'Tax %'], rows, notes: ['Records whose date has passed and which are not finished.']);
    case 'Stock movements':
      final rows = [for (final x in await Store.sorted(tMove)) if (r.has(x.s('moveDate'))) [x.s('productName'), d(x, 'moveDate'), x.s('kind'), x.s('qty'), x.s('batch'), x.s('note')]];
      return ReportTable(name, ['Product', 'Move date', 'Kind', 'Qty', 'Batch', 'Note'], rows, notes: []);
    case 'Customers':
      final rows = [for (final x in await Store.sorted(tCustomer)) if (true) [x.s('name'), x.s('mobile'), x.s('email')]];
      return ReportTable(name, ['Name', 'Mobile', 'Email'], rows, notes: []);
    case 'Orders':
      final rows = [for (final x in await Store.sorted(tOrder)) if (r.has(x.s('orderDate'))) [x.s('no'), x.s('customerName'), d(x, 'orderDate'), x.s('amount'), x.s('shipping'), x.s('discount'), x.s('total')]];
      return ReportTable(name, ['No', 'Customer', 'Order date', 'Amount', 'Shipping', 'Discount', 'Total'], rows, notes: []);
    case 'Orders by status':
      final rs = [for (final x in await Store.list(tOrder)) if (r.has(x.s('orderDate'))) x];
      final by = <String, int>{};
      for (final x in rs) {
        final k = x.s('status').isEmpty ? '(none)' : x.s('status');
        by[k] = (by[k] ?? 0) + 1;
      }
      final rows = [for (final e in by.entries) [e.key, '${e.value}']];
      rows.sort((a, b) => a[0].compareTo(b[0]));
      return ReportTable(name, ['Status', 'Count'], rows, notes: [r.label]);
    case 'Orders by pay status':
      final rs = [for (final x in await Store.list(tOrder)) if (r.has(x.s('orderDate'))) x];
      final by = <String, List<Rec>>{};
      for (final x in rs) {
        by.putIfAbsent(x.s('payStatus').isEmpty ? '(none)' : x.s('payStatus'), () => []).add(x);
      }
      final rows = [for (final e in by.entries) [e.key, '${e.value.length}', _n(e.value.fold<double>(0, (a, x) => a + (double.tryParse(x.s('total')) ?? 0)))]];
      rows.sort((a, b) => a[0].compareTo(b[0]));
      return ReportTable(name, ['Pay status', 'Count', 'Total'], rows, notes: [r.label]);
    case 'Overdue orders':
      final rows = [for (final x in await Store.sorted(tOrder)) if (r.has(x.s('orderDate')) && (orderAlert(x) == 3)) [x.s('no'), x.s('customerName'), d(x, 'orderDate'), x.s('amount'), x.s('shipping'), x.s('discount'), x.s('total')]];
      return ReportTable(name, ['No', 'Customer', 'Order date', 'Amount', 'Shipping', 'Discount', 'Total'], rows, notes: ['Records whose date has passed and which are not finished.']);
    case 'Returns and refunds':
      final rows = [for (final x in await Store.sorted(tRet)) if (r.has(x.s('retDate'))) [x.s('no'), x.s('orderName'), d(x, 'retDate'), x.s('reason'), x.s('refund'), x.s('status')]];
      return ReportTable(name, ['No', 'Order', 'Ret date', 'Reason', 'Refund', 'Status'], rows, notes: []);
    case 'Returns and refunds by status':
      final rs = [for (final x in await Store.list(tRet)) if (r.has(x.s('retDate'))) x];
      final by = <String, int>{};
      for (final x in rs) {
        final k = x.s('status').isEmpty ? '(none)' : x.s('status');
        by[k] = (by[k] ?? 0) + 1;
      }
      final rows = [for (final e in by.entries) [e.key, '${e.value}']];
      rows.sort((a, b) => a[0].compareTo(b[0]));
      return ReportTable(name, ['Status', 'Count'], rows, notes: [r.label]);
    case 'Overdue returns and refunds':
      final rows = [for (final x in await Store.sorted(tRet)) if (r.has(x.s('retDate')) && (retAlert(x) == 3)) [x.s('no'), x.s('orderName'), d(x, 'retDate'), x.s('reason'), x.s('refund'), x.s('status')]];
      return ReportTable(name, ['No', 'Order', 'Ret date', 'Reason', 'Refund', 'Status'], rows, notes: ['Records whose date has passed and which are not finished.']);
    case 'Shipping rates':
      final rows = [for (final x in await Store.sorted(tRate)) if (true) [x.s('courier'), x.s('zone'), x.s('ratePerKg'), x.s('minCharge')]];
      return ReportTable(name, ['Courier', 'Zone', 'Rate per kg', 'Minimum charge'], rows, notes: []);
    case 'Payments and settlements':
      final rows = [for (final x in await Store.sorted(tSettlement)) if (r.has(x.s('settledOn'))) [x.s('gateway'), x.s('period'), x.s('amount'), x.s('fees'), x.s('net'), d(x, 'settledOn')]];
      return ReportTable(name, ['Gateway', 'Period', 'Amount', 'Fees', 'Net', 'Settled on'], rows, notes: []);
    case 'Payments and settlements by status':
      final rs = [for (final x in await Store.list(tSettlement)) if (r.has(x.s('settledOn'))) x];
      final by = <String, int>{};
      for (final x in rs) {
        final k = x.s('status').isEmpty ? '(none)' : x.s('status');
        by[k] = (by[k] ?? 0) + 1;
      }
      final rows = [for (final e in by.entries) [e.key, '${e.value}']];
      rows.sort((a, b) => a[0].compareTo(b[0]));
      return ReportTable(name, ['Status', 'Count'], rows, notes: [r.label]);
    case 'Payments and settlements by gateway':
      final rs = [for (final x in await Store.list(tSettlement)) if (r.has(x.s('settledOn'))) x];
      final by = <String, List<Rec>>{};
      for (final x in rs) {
        by.putIfAbsent(x.s('gateway').isEmpty ? '(none)' : x.s('gateway'), () => []).add(x);
      }
      final rows = [for (final e in by.entries) [e.key, '${e.value.length}', _n(e.value.fold<double>(0, (a, x) => a + (double.tryParse(x.s('net')) ?? 0)))]];
      rows.sort((a, b) => a[0].compareTo(b[0]));
      return ReportTable(name, ['Gateway', 'Count', 'Net'], rows, notes: [r.label]);
    case 'Coupons and offers':
      final rows = [for (final x in await Store.sorted(tCoupon)) if (r.has(x.s('validTill'))) [x.s('code'), x.s('discountPct'), d(x, 'validTill'), x.s('usageLimit'), x.s('used'), x.s('status')]];
      return ReportTable(name, ['Code', 'Discount %', 'Valid till', 'Usage limit', 'Used', 'Status'], rows, notes: []);
  }
  return ReportTable(name, ['Report'], const [], notes: ['Unknown report']);
}
