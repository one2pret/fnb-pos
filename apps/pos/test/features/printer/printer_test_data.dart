import 'package:fnb_pos/features/order/cart_cubit.dart';
import 'package:fnb_pos/features/receipt/receipt.dart';
import 'package:fnb_pos/features/sales/sales_repository.dart';

/// Struk dengan varian, diskon, service, dan PB1 untuk tes cetak.
ReceiptData receiptForTest() => ReceiptData(
      outletName: 'Warung Uji',
      receiptNo: 'TEST01-20261229-0001',
      at: DateTime(2026, 12, 29, 10),
      orderType: OrderType.dineIn,
      items: const [ReceiptItem(name: 'Es Teh (Jumbo)', qty: 2, unitPrice: 5000, gross: 10000)],
      subtotal: 10000,
      discount: 1000,
      discountLabel: 'Diskon 10%',
      serviceCharge: 450,
      tax: 945,
      taxBps: 1000,
      pricesIncludeTax: false,
      rounding: 5,
      grandTotal: 10400,
      method: PaymentMethod.cash,
      tendered: 20000,
      change: 9600,
    );
