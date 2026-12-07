import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../core/ui_kit.dart';
import '../../data/models/models.dart';
import '../providers/providers.dart';
import 'shell.dart';

// Budgets (expense + savings goals) with progress bars, add/edit/delete.
class BudgetScreen extends ConsumerStatefulWidget {
  const BudgetScreen({super.key});

  @override
  ConsumerState<BudgetScreen> createState() => _BudgetScreenState();
}

class _BudgetScreenState extends ConsumerState<BudgetScreen> {
  String _filter = 'all';

  @override
  Widget build(BuildContext context) {
    final budgets = ref.watch(budgetsProvider);
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Budgets'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: IconButton(
              tooltip: 'Tambah budget',
              style: IconButton.styleFrom(
                backgroundColor: scheme.primary.withValues(alpha: 0.12),
                foregroundColor: scheme.primary,
              ),
              icon: const Icon(Icons.add_rounded),
              onPressed: () => _budgetDialog(null),
            ),
          ),
        ],
      ),
      body: budgets.when(
        data: (list) {
          if (list.isEmpty) {
            return EmptyState(
              icon: Icons.savings_rounded,
              title: 'Belum ada budget',
              message:
                  'Bikin budget pengeluaran atau target tabungan biar keuanganmu lebih terkontrol.',
              action: FilledButton.icon(
                onPressed: () => _budgetDialog(null),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Tambah budget'),
              ),
            );
          }
          final filtered = list
              .where((b) => _filter == 'all' || b.budgetType == _filter)
              .toList();
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                child: SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(
                        value: 'all',
                        label: Text('Semua'),
                        icon: Icon(Icons.apps_rounded, size: 18),
                      ),
                      ButtonSegment(
                        value: 'expense',
                        label: Text('Pengeluaran'),
                        icon: Icon(Icons.shopping_bag_outlined, size: 18),
                      ),
                      ButtonSegment(
                        value: 'savings',
                        label: Text('Tabungan'),
                        icon: Icon(Icons.flag_rounded, size: 18),
                      ),
                    ],
                    selected: {_filter},
                    showSelectedIcon: false,
                    onSelectionChanged: (s) =>
                        setState(() => _filter = s.first),
                  ),
                ),
              ),
              Expanded(
                child: filtered.isEmpty
                    ? EmptyState(
                        icon: Icons.filter_alt_off_rounded,
                        title: 'Belum ada budget di sini',
                        message: _filter == 'savings'
                            ? 'Buat target tabungan seperti tabungan nikah atau ultah mama.'
                            : 'Buat budget pengeluaran untuk kategori yang ingin kamu jaga.',
                        action: FilledButton.icon(
                          onPressed: () => _budgetDialog(null),
                          icon: const Icon(Icons.add_rounded),
                          label: const Text('Tambah budget'),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
                        itemCount: filtered.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 14),
                        itemBuilder: (_, i) => _budgetCard(filtered[i]),
                      ),
              ),
            ],
          );
        },
        loading: () => loading(),
        error: (e, _) => errView(e, () => ref.invalidate(budgetsProvider)),
      ),
    );
  }

  Widget _budgetCard(Budget b) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final pct = (b.pct / 100).clamp(0.0, 1.0);
    final color = b.pct >= 100
        ? (b.isSavings ? scheme.secondary : scheme.error)
        : b.pct >= 80
            ? const Color(0xFFFFA24C)
            : (b.isSavings ? const Color(0xFF69C9A0) : scheme.secondary);
    final achieved = b.isSavings ? b.savedAmount : b.spent;
    final remaining = b.amount - achieved;
    return SoftCard(
      padding: const EdgeInsets.all(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => _budgetDialog(b),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                PlayfulIcon(
                    icon: b.isSavings
                        ? Icons.flag_rounded
                        : Icons.savings_rounded,
                    color: color,
                    size: 50),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        b.displayName,
                        style: theme.textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        b.isSavings
                            ? 'Target tabungan • ${b.endDate}'
                            : (b.period == 'monthly'
                                ? 'Budget bulanan'
                                : 'Budget mingguan'),
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.13),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '${b.pct.toStringAsFixed(0)}%',
                    style:
                        TextStyle(color: color, fontWeight: FontWeight.w800),
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: 'Opsi budget',
                  icon: Icon(Icons.more_vert_rounded,
                      color: scheme.onSurface.withValues(alpha: 0.5)),
                  onSelected: (value) {
                    if (value == 'edit') _budgetDialog(b);
                    if (value == 'deposit') _depositDialog(b);
                    if (value == 'delete') _confirmDelete(b);
                  },
                  itemBuilder: (_) => [
                    const PopupMenuItem(
                      value: 'edit',
                      child: Row(children: [
                        Icon(Icons.edit_rounded, size: 20),
                        SizedBox(width: 10),
                        Text('Edit'),
                      ]),
                    ),
                    if (b.isSavings)
                      const PopupMenuItem(
                        value: 'deposit',
                        child: Row(children: [
                          Icon(Icons.add_card_rounded, size: 20),
                          SizedBox(width: 10),
                          Text('Tambah setoran'),
                        ]),
                      ),
                    PopupMenuItem(
                      value: 'delete',
                      child: Row(children: [
                        Icon(Icons.delete_outline_rounded,
                            size: 20, color: scheme.error),
                        const SizedBox(width: 10),
                        Text('Hapus', style: TextStyle(color: scheme.error)),
                      ]),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Text(b.isSavings ? 'Terkumpul' : 'Terpakai',
                    style: theme.textTheme.bodySmall),
                const Spacer(),
                Text(
                  '${formatRupiah(achieved)} / ${formatRupiah(b.amount)}',
                  style: theme.textTheme.bodySmall
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: pct,
                minHeight: 10,
                color: color,
                backgroundColor: color.withValues(alpha: 0.12),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(
                  b.isSavings
                      ? (remaining <= 0
                          ? Icons.emoji_events_rounded
                          : Icons.savings_outlined)
                      : (remaining >= 0
                          ? Icons.check_circle_outline_rounded
                          : Icons.error_outline_rounded),
                  size: 15,
                  color: color,
                ),
                const SizedBox(width: 5),
                Text(
                  b.isSavings
                      ? (remaining <= 0
                          ? 'Target tercapai!'
                          : 'Kurang ${formatRupiah(remaining)}')
                      : (remaining >= 0
                          ? 'Sisa ${formatRupiah(remaining)}'
                          : 'Lewat ${formatRupiah(remaining.abs())}'),
                  style: theme.textTheme.bodySmall?.copyWith(color: color),
                ),
                const Spacer(),
                if (b.isSavings)
                  InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => _depositDialog(b),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      child: Text(
                        'Tambah setoran',
                        style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.primary,
                            fontWeight: FontWeight.w700),
                      ),
                    ),
                  )
                else
                  Text('Ketuk untuk edit', style: theme.textTheme.bodySmall),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _budgetDialog(Budget? b) {
    final cats = ref.read(categoriesProvider).value ?? [];
    String type = b?.budgetType ?? 'expense';
    String? catId = b?.categoryId;
    String period = b?.period ?? 'monthly';
    final amt = TextEditingController(
        text: b != null ? rupiahInputText(b.amount) : '');
    final saved = TextEditingController(
        text: b != null && b.isSavings ? rupiahInputText(b.savedAmount) : '');
    final title = TextEditingController(text: b?.title ?? '');
    DateTime target = DateTime.tryParse(b?.endDate ?? '') ??
        DateTime(DateTime.now().year, 12, 31);
    bool saving = false;

    showDialog(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (c, setS) => AlertDialog(
          scrollable: true,
          title: Text(b == null ? 'Tambah budget' : 'Edit budget'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(
                  value: 'expense',
                  label: Text('Pengeluaran'),
                  icon: Icon(Icons.shopping_bag_outlined, size: 18),
                ),
                ButtonSegment(
                  value: 'savings',
                  label: Text('Tabungan'),
                  icon: Icon(Icons.flag_rounded, size: 18),
                ),
              ],
              selected: {type},
              showSelectedIcon: false,
              onSelectionChanged: (s) => setS(() => type = s.first),
            ),
            const SizedBox(height: 14),
            if (type == 'expense')
              DropdownButtonFormField<String>(
                  initialValue: catId,
                  hint: const Text('Kategori'),
                  decoration: const InputDecoration(
                      labelText: 'Kategori',
                      prefixIcon: Icon(Icons.category_outlined)),
                  items: cats
                      .map((e) => DropdownMenuItem(
                          value: e.id, child: Text(e.name)))
                      .toList(),
                  onChanged: (v) => setS(() => catId = v))
            else
              TextField(
                  controller: title,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                      labelText: 'Nama tabungan',
                      hintText: 'Contoh: Tabungan Nikah',
                      prefixIcon: Icon(Icons.flag_outlined))),
            const SizedBox(height: 14),
            TextField(
                controller: amt,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                    labelText:
                        type == 'savings' ? 'Target nominal' : 'Nominal',
                    hintText: 'Contoh: 500.000',
                    prefixText: 'Rp ',
                    prefixIcon: const Icon(Icons.payments_outlined))),
            if (type == 'savings') ...[
              const SizedBox(height: 14),
              TextField(
                  controller: saved,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                      labelText: 'Sudah terkumpul (opsional)',
                      hintText: 'Contoh: 150.000',
                      prefixText: 'Rp ',
                      prefixIcon: Icon(Icons.savings_outlined))),
              const SizedBox(height: 14),
              InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () async {
                  final d = await showDatePicker(
                    context: c,
                    firstDate: DateTime(2000),
                    lastDate: DateTime(2100),
                    initialDate: target,
                  );
                  if (d != null) setS(() => target = d);
                },
                child: InputDecorator(
                  decoration: const InputDecoration(
                      labelText: 'Target tanggal',
                      prefixIcon: Icon(Icons.event_outlined)),
                  child: Text(target.toIso8601String().substring(0, 10)),
                ),
              ),
            ] else ...[
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                  initialValue: period,
                  decoration: const InputDecoration(
                      labelText: 'Periode',
                      prefixIcon: Icon(Icons.repeat_rounded)),
                  items: const ['monthly', 'weekly']
                      .map((e) => DropdownMenuItem(
                          value: e,
                          child: Text(
                              e == 'monthly' ? 'Bulanan' : 'Mingguan')))
                      .toList(),
                  onChanged: (v) => setS(() => period = v!)),
            ],
          ]),
          actions: [
            if (b != null)
              TextButton(
                  style: TextButton.styleFrom(
                      foregroundColor: Theme.of(c).colorScheme.error),
                  onPressed: () async {
                    Navigator.pop(c);
                    await _confirmDelete(b);
                  },
                  child: const Text('Hapus')),
            TextButton(
                onPressed: () => Navigator.pop(c),
                child: const Text('Batal')),
            FilledButton(
                onPressed: saving
                    ? null
                    : () async {
                        final parsedAmount = parseRupiahInput(amt.text);
                        if (parsedAmount == null || parsedAmount <= 0) {
                          ScaffoldMessenger.of(c).showSnackBar(const SnackBar(
                              content: Text(
                                  'Masukkan nominal yang valid, contoh: 500.000 atau 1 triliun')));
                          return;
                        }
                        if (parsedAmount > maxRupiahInput) {
                          ScaffoldMessenger.of(c).showSnackBar(const SnackBar(
                              content: Text(
                                  'Nominal terlalu besar. Maksimal Rp1.000.000.000.000.000.')));
                          return;
                        }
                        if (type == 'expense' && catId == null) {
                          ScaffoldMessenger.of(c).showSnackBar(const SnackBar(
                              content: Text('Pilih kategori budget dulu ya.')));
                          return;
                        }
                        if (type == 'savings' &&
                            title.text.trim().isEmpty) {
                          ScaffoldMessenger.of(c).showSnackBar(const SnackBar(
                              content: Text(
                                  'Isi nama tabungan, contoh: Tabungan Nikah.')));
                          return;
                        }
                        final savedAmount = type == 'savings'
                            ? (parseRupiahInput(saved.text) ?? 0)
                            : 0.0;
                        DateTime start;
                        DateTime end;
                        if (type == 'savings') {
                          start = DateTime.tryParse(b?.startDate ?? '') ??
                              DateTime.now();
                          end = target;
                        } else {
                          final now = DateTime.now();
                          start = DateTime(now.year, now.month, 1);
                          end = DateTime(now.year, now.month + 1, 0);
                        }
                        setS(() => saving = true);
                        try {
                          await ref.read(apiProvider).saveBudget({
                            'category_id': type == 'savings'
                                ? (catId ?? b?.categoryId)
                                : catId,
                            'amount': parsedAmount,
                            'period': period,
                            'start_date':
                                start.toIso8601String().substring(0, 10),
                            'end_date': end.toIso8601String().substring(0, 10),
                            'budget_type': type,
                            'title': type == 'savings'
                                ? title.text.trim()
                                : null,
                            'saved_amount': savedAmount,
                          }, b?.id);
                          refreshAll(ref);
                          if (c.mounted) Navigator.pop(c);
                        } catch (e) {
                          if (c.mounted) {
                            setS(() => saving = false);
                            showFriendlyError(c, e);
                          }
                        }
                      },
                child: saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Simpan')),
          ],
        ),
      ),
    );
  }

  void _depositDialog(Budget b) {
    final add = TextEditingController();
    bool saving = false;
    showDialog(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (c, setS) => AlertDialog(
          title: const Text('Tambah setoran'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(
              '${b.title ?? 'Tabungan'}\nTerkumpul: '
              '${formatRupiah(b.savedAmount)} / ${formatRupiah(b.amount)}',
              style: Theme.of(c).textTheme.bodySmall,
            ),
            const SizedBox(height: 14),
            TextField(
              controller: add,
              autofocus: true,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                  labelText: 'Nominal setoran',
                  hintText: 'Contoh: 100.000',
                  prefixText: 'Rp ',
                  prefixIcon: Icon(Icons.add_card_rounded)),
            ),
          ]),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(c),
                child: const Text('Batal')),
            FilledButton(
                onPressed: saving
                    ? null
                    : () async {
                        final parsed = parseRupiahInput(add.text);
                        if (parsed == null || parsed <= 0) {
                          ScaffoldMessenger.of(c).showSnackBar(const SnackBar(
                              content: Text(
                                  'Masukkan nominal setoran yang valid.')));
                          return;
                        }
                        if (b.savedAmount + parsed > maxRupiahInput) {
                          ScaffoldMessenger.of(c).showSnackBar(const SnackBar(
                              content: Text(
                                  'Total tabungan terlalu besar. Maksimal Rp1.000.000.000.000.000.')));
                          return;
                        }
                        setS(() => saving = true);
                        try {
                          await ref.read(apiProvider).saveBudget({
                            'category_id': b.categoryId,
                            'amount': b.amount,
                            'period': b.period,
                            'start_date': b.startDate,
                            'end_date': b.endDate,
                            'budget_type': 'savings',
                            'title': b.title,
                            'saved_amount': b.savedAmount + parsed,
                          }, b.id);
                          refreshAll(ref);
                          if (c.mounted) Navigator.pop(c);
                        } catch (e) {
                          if (c.mounted) {
                            setS(() => saving = false);
                            showFriendlyError(c, e);
                          }
                        }
                      },
                child: const Text('Simpan')),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDelete(Budget b) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Hapus budget?'),
        content: Text(
            'Budget "${b.displayName}" akan dihapus. Riwayat transaksi tidak terpengaruh.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Batal')),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: Theme.of(c).colorScheme.error,
                foregroundColor: Theme.of(c).colorScheme.onError),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(apiProvider).deleteBudget(b.id);
      refreshAll(ref);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Budget berhasil dihapus.')));
      }
    } catch (e) {
      if (mounted) showFriendlyError(context, e);
    }
  }
}
