import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import '../../core/receipt_parser.dart';
import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../core/ui_kit.dart';
import '../../data/models/models.dart';
import '../providers/providers.dart';

// Manual form (max 3 steps on one screen) + OCR pre-fill.
// OCR: capture/upload -> ML Kit -> parse -> confirm form -> save.
class AddTxnScreen extends ConsumerStatefulWidget {
  final Txn? edit;
  final bool scanFirst;
  final double? initialAmount;
  final String? initialMerchant;
  final String? initialCategoryId;
  final String? initialType;
  final String? initialSource;
  const AddTxnScreen({
    super.key,
    this.edit,
    this.scanFirst = false,
    this.initialAmount,
    this.initialMerchant,
    this.initialCategoryId,
    this.initialType,
    this.initialSource,
  });
  @override
  ConsumerState<AddTxnScreen> createState() => _AddState();
}

class _AddState extends ConsumerState<AddTxnScreen> {
  String type = 'expense';
  final amount = TextEditingController(),
      merchant = TextEditingController(),
      note = TextEditingController();
  String? catId;
  DateTime date = DateTime.now();
  bool busy = false, scanning = false;
  String source = 'Manual';

  @override
  void initState() {
    super.initState();
    final e = widget.edit;
    if (e != null) {
      type = e.type;
      amount.text = rupiahInputText(e.amount);
      merchant.text = e.merchant ?? '';
      note.text = e.note ?? '';
      catId = e.categoryId;
      source = e.source ?? 'Manual';
      date = DateTime.tryParse(e.date ?? '') ?? DateTime.now();
    } else {
      final initialAmount = widget.initialAmount;
      if (initialAmount != null && initialAmount > 0) {
        amount.text = initialAmount == initialAmount.roundToDouble()
            ? initialAmount.toStringAsFixed(0)
            : initialAmount.toString();
      }
      merchant.text = widget.initialMerchant ?? '';
      catId = widget.initialCategoryId;
      type = widget.initialType ?? type;
      source = widget.initialSource ?? source;
    }
    if (widget.scanFirst) Future.microtask(_scan);
  }

  @override
  void dispose() {
    amount.dispose();
    merchant.dispose();
    note.dispose();
    super.dispose();
  }

  Future<void> _scan() async {
    final imgSource = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (ctx) {
        final scheme = Theme.of(ctx).colorScheme;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              ListTile(
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18)),
                leading: PlayfulIcon(
                    icon: Icons.camera_alt_rounded, color: scheme.primary),
                title: const Text('Kamera'),
                subtitle: const Text('Ambil foto struk atau screenshot'),
                onTap: () => Navigator.pop(ctx, ImageSource.camera),
              ),
              const SizedBox(height: 4),
              ListTile(
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18)),
                leading: PlayfulIcon(
                    icon: Icons.photo_library_rounded, color: scheme.secondary),
                title: const Text('Galeri'),
                subtitle: const Text('Pilih gambar struk / mutasi m-banking'),
                onTap: () => Navigator.pop(ctx, ImageSource.gallery),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: scheme.secondary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.info_outline_rounded,
                        size: 18, color: scheme.secondary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'OCR paling akurat untuk struk/nota cetak. Nota dengan '
                        'tulisan tangan belum bisa dibaca otomatis — isi '
                        'nominalnya manual ya.',
                        style: Theme.of(ctx).textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
              ),
            ]),
          ),
        );
      },
    );
    if (imgSource == null) return;

    final img = await ImagePicker().pickImage(source: imgSource);
    if (img == null) return;
    setState(() => scanning = true);
    try {
      final rec = TextRecognizer(script: TextRecognitionScript.latin);
      final res = await rec.processImage(InputImage.fromFilePath(img.path));
      await rec.close();
      final p = parseReceipt(res.text); // <5s on-device target
      if (p.total != null) amount.text = rupiahInputText(p.total!);
      if (p.merchant != null) merchant.text = p.merchant!;
      if (p.date != null) {
        date = DateTime.tryParse(p.date!) ?? date;
      }
      if (p.type != null) type = p.type!;
      final readable = res.text.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').length >=
              6 &&
          (p.total != null || p.merchant != null);
      if (readable) source = 'Receipt';
      if (mounted) {
        setState(() {});
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(readable
              ? 'OCR selesai — cek lagi nilainya ya.'
              : 'Teks tidak terbaca. Kalau notanya tulisan tangan, isi '
                  'nominalnya manual ya.'),
        ));
      }
    } catch (e) {
      if (mounted) {
        showFriendlyError(context, e);
      }
    } finally {
      if (mounted) setState(() => scanning = false);
    }
  }

  Future<void> _save() async {
    final parsedAmount = parseRupiahInput(amount.text);
    if (parsedAmount == null || parsedAmount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text(
              'Masukkan nominal yang valid, contoh: 25.000 atau 1 triliun')));
      return;
    }
    if (parsedAmount > maxRupiahInput) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Nominal terlalu besar. Maksimal Rp1.000.000.000.000.000.')));
      return;
    }
    setState(() => busy = true);
    try {
      final body = {
        'type': type,
        'amount': parsedAmount,
        'category_id': catId,
        'date': date.toIso8601String().substring(0, 10),
        'merchant': merchant.text.isEmpty ? null : merchant.text,
        'note': note.text.isEmpty ? null : note.text,
        'source': source,
      };
      final api = ref.read(apiProvider);
      if (widget.edit != null) {
        await api.updateTxn(widget.edit!.id, body);
      } else {
        await api.addTxn(body);
      }
      refreshAll(ref);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        showFriendlyError(context, e);
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _delete() async {
    final t = widget.edit;
    if (t == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Hapus transaksi?'),
        content: const Text(
            'Transaksi ini akan dihapus permanen dan tidak bisa dikembalikan.'),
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
    setState(() => busy = true);
    try {
      await ref.read(apiProvider).deleteTxn(t.id);
      refreshAll(ref);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Transaksi berhasil dihapus.')));
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) showFriendlyError(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      initialDate: date,
    );
    if (d != null) setState(() => date = d);
  }

  @override
  Widget build(BuildContext context) {
    final cats = ref.watch(categoriesProvider);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(
        title:
            Text(widget.edit != null ? 'Edit transaksi' : 'Tambah transaksi'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: IconButton(
              tooltip: 'Scan struk',
              style: IconButton.styleFrom(
                backgroundColor: scheme.primary.withValues(alpha: 0.12),
                foregroundColor: scheme.primary,
              ),
              icon: const Icon(Icons.document_scanner_outlined),
              onPressed: _scan,
            ),
          ),
          if (widget.edit != null)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: IconButton(
                tooltip: 'Hapus transaksi',
                style: IconButton.styleFrom(
                  backgroundColor: scheme.error.withValues(alpha: 0.12),
                  foregroundColor: scheme.error,
                ),
                icon: const Icon(Icons.delete_outline_rounded),
                onPressed: busy ? null : _delete,
              ),
            ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (scanning) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: const LinearProgressIndicator(minHeight: 6),
              ),
              const SizedBox(height: 10),
              Text('Membaca struk...', style: theme.textTheme.bodySmall),
              const SizedBox(height: 16),
            ],
            SoftCard(
              padding: const EdgeInsets.all(6),
              child: SegmentedButton<String>(
                segments: const [
                  ButtonSegment(
                    value: 'expense',
                    label: Text('Pengeluaran'),
                    icon: Icon(Icons.shopping_bag_outlined),
                  ),
                  ButtonSegment(
                    value: 'income',
                    label: Text('Pemasukan'),
                    icon: Icon(Icons.attach_money_rounded),
                  ),
                ],
                selected: {type},
                showSelectedIcon: false,
                onSelectionChanged: (s) => setState(() => type = s.first),
              ),
            ),
            const SizedBox(height: 18),
            SoftCard(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Detail transaksi', style: theme.textTheme.titleLarge),
                  const SizedBox(height: 16),
                  TextField(
                    controller: amount,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Nominal',
                      hintText: 'Contoh: 25.000 atau 1 triliun',
                      prefixText: 'Rp ',
                      prefixIcon: Icon(Icons.payments_outlined),
                    ),
                  ),
                  const SizedBox(height: 14),
                  cats.when(
                    data: (c) => DropdownButtonFormField<String>(
                      initialValue: catId,
                      decoration: const InputDecoration(
                        labelText: 'Kategori',
                        prefixIcon: Icon(Icons.category_outlined),
                      ),
                      items: c
                          .map((e) => DropdownMenuItem(
                              value: e.id, child: Text(e.name)))
                          .toList(),
                      onChanged: (v) => setState(() => catId = v),
                    ),
                    loading: () => const SizedBox(
                        height: 56,
                        child: Center(child: LinearProgressIndicator())),
                    error: (e, _) {
                      final message = friendlyError(e);
                      return message.isEmpty
                          ? const SizedBox()
                          : Text(message,
                              style: TextStyle(color: scheme.error),
                              textAlign: TextAlign.center);
                    },
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: merchant,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      labelText: 'Merchant',
                      hintText: 'Contoh: Kopi Kenangan',
                      prefixIcon: Icon(Icons.storefront_outlined),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: note,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Catatan',
                      hintText: 'Opsional...',
                      prefixIcon: Icon(Icons.notes_rounded),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            SoftCard(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  PlayfulIcon(
                      icon: Icons.calendar_month_rounded,
                      color: scheme.secondary),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Tanggal', style: theme.textTheme.bodySmall),
                        const SizedBox(height: 2),
                        Text(
                          date.toIso8601String().substring(0, 10),
                          style: theme.textTheme.titleMedium,
                        ),
                      ],
                    ),
                  ),
                  TextButton(onPressed: _pickDate, child: const Text('Ubah')),
                ],
              ),
            ),
            const SizedBox(height: 24),
            GradientPillButton(
              label: busy
                  ? 'Menyimpan...'
                  : (widget.edit != null
                      ? 'Simpan perubahan'
                      : 'Simpan transaksi'),
              icon: Icons.check_rounded,
              busy: busy,
              onPressed: busy ? null : _save,
            ),
            const SizedBox(height: 8),
            Center(
              child: Text('Sumber: $source', style: theme.textTheme.bodySmall),
            ),
          ],
        ),
      ),
    );
  }
}
