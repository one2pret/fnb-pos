import 'package:fnb_core/fnb_core.dart';

import '../features/order/menu_repository.dart';
import '../features/pin_login/pin_login_repository.dart';

// Data contoh dari mockup "Alur Kasir". Diganti data PowerSync (tiket #7 dan #8).

const sampleOutletName = 'Kopi Senja · Dago';

/// Service 5%, PB1 10% (termasuk atas service), pembulatan Rp100.
const sampleOutletPricing = OutletPricing(
  taxBps: 1000,
  serviceChargeBps: 500,
  taxOnService: true,
  roundingUnit: 100,
);

const sampleCashiers = [
  Cashier(userId: 'demo-rina', name: 'Rina', roleLabel: 'Kasir'),
  Cashier(userId: 'demo-dimas', name: 'Dimas', roleLabel: 'Kasir'),
  Cashier(userId: 'demo-sari', name: 'Sari', roleLabel: 'Manager'),
];

const samplePins = {'demo-rina': '1234', 'demo-dimas': '5678', 'demo-sari': '0000'};

const _levelPedas = ModifierGroup(
  id: 'level-pedas',
  name: 'Level pedas',
  minSelect: 1,
  maxSelect: 1,
  options: [
    ModifierOption(id: 'tidak-pedas', name: 'Tidak pedas', price: 0),
    ModifierOption(id: 'sedang', name: 'Sedang', price: 0),
    ModifierOption(id: 'pedas', name: 'Pedas', price: 0),
    ModifierOption(id: 'extra-pedas', name: 'Extra pedas', price: 1000),
  ],
);

const _tambahanGeprek = ModifierGroup(
  id: 'tambahan',
  name: 'Tambahan',
  maxSelect: 2,
  options: [
    ModifierOption(id: 'telur', name: 'Telur', price: 4000),
    ModifierOption(id: 'keju', name: 'Extra Keju', price: 5000),
  ],
);

const sampleMenu = Menu(
  categories: [
    MenuCategory(id: 'makanan', name: 'Makanan'),
    MenuCategory(id: 'non-kopi', name: 'Non-kopi'),
    MenuCategory(id: 'kopi', name: 'Kopi'),
    MenuCategory(id: 'camilan', name: 'Camilan'),
  ],
  items: [
    MenuItem(id: 'nasi-goreng', categoryId: 'makanan', name: 'Nasi Goreng', price: 25000),
    MenuItem(
      id: 'ayam-geprek',
      categoryId: 'makanan',
      name: 'Ayam Geprek',
      price: 20000,
      modifierGroups: [_levelPedas, _tambahanGeprek],
    ),
    MenuItem(id: 'mie-ayam', categoryId: 'makanan', name: 'Mie Ayam', price: 15000),
    MenuItem(id: 'nasi-liwet', categoryId: 'makanan', name: 'Nasi Liwet', price: 28000),
    MenuItem(id: 'sop-buntut', categoryId: 'makanan', name: 'Sop Buntut', price: 45000),
    MenuItem(id: 'es-teh', categoryId: 'non-kopi', name: 'Es Teh Manis', price: 8000),
    MenuItem(id: 'jus-alpukat', categoryId: 'non-kopi', name: 'Jus Alpukat', price: 10000),
    MenuItem(id: 'kopi-susu', categoryId: 'kopi', name: 'Kopi Susu Senja', price: 18000),
    MenuItem(id: 'americano', categoryId: 'kopi', name: 'Americano', price: 22000),
    MenuItem(id: 'roti-bakar', categoryId: 'camilan', name: 'Roti Bakar', price: 10500),
    MenuItem(id: 'croissant', categoryId: 'camilan', name: 'Croissant', price: 20000, soldOut: true),
  ],
);
