import 'package:material_ui/material_ui.dart';

import '../printer/receipt_printer.dart';
import '../sales/sales_repository.dart';
import 'receipt.dart';
import 'receipt_layout.dart';

/// Pratinjau struk 58 mm, baris demi baris sama dengan yang nanti dicetak.
class ReceiptPage extends StatefulWidget {
  const ReceiptPage({super.key, required this.sales, required this.receiptNo, this.copy = false, this.voidReason});

  final SalesRepository sales;
  final String receiptNo;

  /// Dibuka dari riwayat: ditandai SALINAN supaya tidak disangka transaksi baru.
  final bool copy;
  final String? voidReason;

  @override
  State<ReceiptPage> createState() => _ReceiptPageState();
}

class _ReceiptPageState extends State<ReceiptPage> {
  late final Future<ReceiptData?> _receipt = widget.sales.receipt(widget.receiptNo);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.copy ? 'Salinan struk' : 'Struk')),
      body: FutureBuilder<ReceiptData?>(
        future: _receipt,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final receipt = snapshot.data;
          if (receipt == null) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Struk order ini tidak tersimpan di perangkat.',
                  key: Key('receipt-missing'),
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Center(
              child: Column(
                children: [
                  ReceiptPaper(lines: layoutReceipt(receipt, copy: widget.copy, voidReason: widget.voidReason)),
                  const SizedBox(height: 16),
                  if (ReceiptPrinterScope.maybeOf(context) case final printer? when printer.supported) ...[
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 360),
                      child: PrintReceiptButton(
                        label: widget.copy ? 'Cetak salinan' : 'Cetak struk',
                        onPrint: () =>
                            printer.printReceipt(receipt, copy: widget.copy, voidReason: widget.voidReason),
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text('Pratinjau kertas 58 mm.', textAlign: TextAlign.center),
                  ] else
                    const Text('Pratinjau kertas 58 mm. Printer belum disambungkan.', textAlign: TextAlign.center),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Selembar kertas struk. Memakai font berlebar tetap yang dibawa aplikasi: di web tidak ada
/// font monospace bawaan, dan tanpa itu kolom angka tidak lurus.
class ReceiptPaper extends StatelessWidget {
  const ReceiptPaper({super.key, required this.lines});

  final List<ReceiptLine> lines;

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(fontFamily: 'RobotoMono', fontSize: 15, height: 1.35, color: Colors.black);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 360),
      child: Material(
        key: const Key('receipt-paper'),
        color: Colors.white,
        elevation: 2,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
          // Mengecil bersama-sama di layar sempit; satu baris tidak pernah turun.
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final l in lines)
                  Text(
                    l.text.padRight(receiptColumns58mm),
                    softWrap: false,
                    style: l.bold ? style.copyWith(fontWeight: FontWeight.w700) : style,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
