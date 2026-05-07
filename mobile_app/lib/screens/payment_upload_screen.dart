import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/inventory_provider.dart';
import '../providers/payment_provider.dart';

class _OrderCartItem {
  final int productId;
  final String productName;
  final double availableStock;
  double quantity;
  final Map<String, dynamic> product;

  _OrderCartItem({
    required this.productId,
    required this.productName,
    required this.availableStock,
    required this.quantity,
    required this.product,
  });
}

Widget _infoRow(IconData icon, String text, bool isDark) {
  return Row(
    children: [
      Icon(icon, size: 20, color: const Color(0xFF3B82F6)),
      const SizedBox(width: 12),
      Expanded(
        child: Text(
          text,
          style: TextStyle(
            fontSize: 13,
            color: isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569),
          ),
        ),
      ),
    ],
  );
}

class PaymentUploadScreen extends StatefulWidget {
  final bool showHistory;

  const PaymentUploadScreen({super.key, this.showHistory = false});

  @override
  State<PaymentUploadScreen> createState() => _PaymentUploadScreenState();
}

class _PaymentUploadScreenState extends State<PaymentUploadScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _customerNameController = TextEditingController();
  final TextEditingController _quantityController =
      TextEditingController(text: '1');
  final TextEditingController _notesController = TextEditingController();
  final TextEditingController _productSearchController =
      TextEditingController();

  final List<Map<String, dynamic>> _orderHistory = [];
  final List<_OrderCartItem> _cartItems = [];

  int? _selectedProductId;
  bool _isProcessing = false;
  bool _showHistory = false;
  bool _showPaymentSheet = false;
  String _paymentReference = '';

  @override
  void initState() {
    super.initState();
    _showHistory = widget.showHistory;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _loadInventory();
      await _loadOrderHistory();
    });
  }

  @override
  void dispose() {
    _customerNameController.dispose();
    _quantityController.dispose();
    _notesController.dispose();
    _productSearchController.dispose();
    super.dispose();
  }

  void _showSnackBar(String message, Color color) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: color),
    );
  }

  double _toDouble(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0;
  }

  String _formatStock(double value) {
    if (value == value.roundToDouble()) {
      return value.toInt().toString();
    }
    return value.toStringAsFixed(2);
  }

  dynamic _selectedProduct(List<dynamic> products) {
    if (products.isEmpty) return null;

    if (_selectedProductId != null) {
      for (final product in products) {
        if (product['id'] == _selectedProductId) {
          return product;
        }
      }
    }

    return products.first;
  }

  List<dynamic> _sortedProducts(List<dynamic> products) {
    final sorted = [...products];
    sorted.sort((a, b) {
      final nameA = a['name']?.toString().toLowerCase() ?? '';
      final nameB = b['name']?.toString().toLowerCase() ?? '';
      return nameA.compareTo(nameB);
    });
    return sorted;
  }

  List<dynamic> _filteredProducts(List<dynamic> products) {
    final query = _productSearchController.text.trim().toLowerCase();
    if (query.isEmpty) {
      return _sortedProducts(products);
    }
    return _sortedProducts(products).where((product) {
      final name = product['name']?.toString().toLowerCase() ?? '';
      final sku = product['sku']?.toString().toLowerCase() ?? '';
      return name.contains(query) || sku.contains(query);
    }).toList();
  }

  Future<void> _loadInventory() async {
    try {
      final inventoryProvider =
          Provider.of<InventoryProvider>(context, listen: false);
      await inventoryProvider.fetchInventory();

      if (!mounted) return;

      if (inventoryProvider.products.isNotEmpty && _selectedProductId == null) {
        final sorted = _sortedProducts(inventoryProvider.products);
        setState(() {
          _selectedProductId = sorted.first['id'] as int?;
        });
      }
    } catch (e) {
      _showSnackBar('Gagal memuat produk: $e', Colors.orange);
    }
  }

  Future<void> _loadOrderHistory() async {
    try {
      final paymentProvider =
          Provider.of<PaymentProvider>(context, listen: false);
      await paymentProvider.fetchPaymentHistory();

      if (!mounted) return;

      setState(() {
        _orderHistory
          ..clear()
          ..addAll(
              paymentProvider.paymentHistory.map<Map<String, dynamic>>((order) {
            final items = (order['items'] as List?) ?? const [];
            final totalItems = items.fold<double>(0, (sum, item) {
              if (item is Map) {
                return sum + _toDouble(item['quantity']);
              }
              return sum;
            });

            return {
              'items': items,
              'customer_name': order['customer_name'],
              'notes': order['notes'],
              'total_items': totalItems,
              'total_value': order['amount'] ?? 0,
              'created_at':
                  DateTime.tryParse(order['created_at']?.toString() ?? ''),
              'payment_reference': order['reference_number']?.toString() ?? '',
            };
          }));
      });
    } catch (e) {
      _showSnackBar('Gagal memuat riwayat order: $e', Colors.orange);
    }
  }

  double _cartTotalQuantity() {
    return _cartItems.fold(0, (sum, item) => sum + item.quantity);
  }

  double _cartTotalValue() {
    return _cartItems.fold(0, (sum, item) {
      final price = _toDouble(item.product['price']);
      return sum + (price * item.quantity);
    });
  }

  void _addSelectedProductToCart(List<dynamic> products) {
    if (!_formKey.currentState!.validate()) return;

    final product = _selectedProduct(products);
    if (product == null) {
      _showSnackBar('Pilih produk terlebih dahulu', Colors.red);
      return;
    }

    final quantity = double.tryParse(
          _quantityController.text.trim().replaceAll(',', '.'),
        ) ??
        0;
    if (quantity <= 0) {
      _showSnackBar('Jumlah pembelian harus lebih dari 0', Colors.red);
      return;
    }

    final productId = product['id'] as int;
    final currentStock = _toDouble(product['current_stock']);
    final existingIndex =
        _cartItems.indexWhere((item) => item.productId == productId);
    final existingQuantity =
        existingIndex >= 0 ? _cartItems[existingIndex].quantity : 0;

    if (existingQuantity + quantity > currentStock) {
      _showSnackBar(
        'Jumlah di keranjang melebihi stok tersedia (${_formatStock(currentStock)})',
        Colors.red,
      );
      return;
    }

    setState(() {
      if (existingIndex >= 0) {
        _cartItems[existingIndex].quantity += quantity;
      } else {
        _cartItems.add(
          _OrderCartItem(
            productId: productId,
            productName: product['name']?.toString() ?? 'Produk',
            availableStock: currentStock,
            quantity: quantity,
            product: Map<String, dynamic>.from(product as Map),
          ),
        );
      }
      _quantityController.text = '1';
    });

    _showSnackBar('Produk ditambahkan ke keranjang', Colors.green);
  }

  void _removeCartItem(int index) {
    setState(() {
      _cartItems.removeAt(index);
    });
  }

  void _updateCartQuantity(int index, double delta) {
    setState(() {
      final item = _cartItems[index];
      final newQuantity = item.quantity + delta;
      if (newQuantity <= 0) {
        _cartItems.removeAt(index);
        return;
      }
      if (newQuantity > item.availableStock) {
        _showSnackBar(
          'Jumlah melebihi stok tersedia untuk ${item.productName}',
          Colors.red,
        );
        return;
      }
      item.quantity = newQuantity;
    });
  }

  Future<void> _showMockDanaPaymentMenu() async {
    if (_cartItems.isEmpty) {
      _showSnackBar('Keranjang masih kosong', Colors.red);
      return;
    }

    final paymentProvider =
        Provider.of<PaymentProvider>(context, listen: false);
    final orderItems = <int, double>{
      for (final item in _cartItems) item.productId: item.quantity,
    };

    setState(() => _isProcessing = true);

    Map<String, dynamic>? orderResult;
    try {
      orderResult = await paymentProvider.createOrder(
        items: orderItems,
        customerName: _customerNameController.text.trim(),
        notes: _notesController.text.trim(),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isProcessing = false);
      _showSnackBar('Gagal membuat order pembayaran: $e', Colors.red);
      return;
    }

    final paymentReference =
        orderResult['order']?['reference_number']?.toString() ??
            'DANA-${DateTime.now().millisecondsSinceEpoch}';
    if (!mounted) return;
    setState(() {
      _paymentReference = paymentReference;
      _showPaymentSheet = true;
      _isProcessing = false;
    });

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        final isDark = Theme.of(sheetContext).brightness == Brightness.dark;
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return Container(
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF0F172A) : Colors.white,
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(24)),
              ),
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 48,
                        height: 5,
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF334155)
                              : const Color(0xFFE2E8F0),
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFF0EA5E9).withOpacity(0.12),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Icon(Icons.qr_code_2,
                              color: Color(0xFF0EA5E9), size: 28),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'DANA QRIS Checkout',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: isDark
                                      ? Colors.white
                                      : const Color(0xFF0F172A),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Total: Rp ${_cartTotalValue().toStringAsFixed(0)}',
                                style: TextStyle(
                                  fontSize: 14,
                                  color: isDark
                                      ? const Color(0xFFCBD5E1)
                                      : const Color(0xFF64748B),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF111827)
                            : const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: isDark
                              ? const Color(0xFF1E293B)
                              : const Color(0xFFE2E8F0),
                        ),
                      ),
                      child: Container(
                        width: 200,
                        height: 200,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(18),
                          child: orderResult?['payment_options']?['qris']
                                      ?['qris_code'] !=
                                  null
                              ? Image.memory(
                                  const Base64Decoder().convert(
                                    orderResult!['payment_options']['qris']
                                        ['qris_code'] as String,
                                  ),
                                  fit: BoxFit.cover,
                                )
                              : Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const Icon(Icons.qr_code_rounded,
                                        size: 96, color: Color(0xFF0F172A)),
                                    const SizedBox(height: 8),
                                    Text(
                                      'QRIS / DANA',
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.grey.shade800,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      _paymentReference,
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: Colors.grey.shade600,
                                      ),
                                    ),
                                  ],
                                ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Tunjukkan QR ini ke customer untuk pembayaran via DANA/QRIS.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        color: isDark
                            ? const Color(0xFFCBD5E1)
                            : const Color(0xFF64748B),
                      ),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton.icon(
                      onPressed: () {
                        Navigator.pop(sheetContext);
                        _finalizePaidOrder(orderResult);
                      },
                      icon: const Icon(Icons.verified, size: 18),
                      label: const Text('Saya Sudah Bayar'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF3B82F6),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: () => Navigator.pop(sheetContext),
                      child: const Text('Batal'),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    if (mounted) {
      setState(() {
        _showPaymentSheet = false;
      });
    }
  }

  Future<void> _finalizePaidOrder(Map<String, dynamic>? orderResult) async {
    if (!mounted) return;
    setState(() => _isProcessing = true);

    try {
      final createdOrder = orderResult?['order'] as Map<String, dynamic>?;
      if (createdOrder == null) {
        throw Exception('Order result tidak valid');
      }

      setState(() {
        _orderHistory.insert(0, {
          'items': _cartItems
              .map((item) => {
                    'product_name': item.productName,
                    'quantity': item.quantity,
                  })
              .toList(),
          'customer_name': _customerNameController.text.trim(),
          'notes': _notesController.text.trim(),
          'total_items': _cartTotalQuantity(),
          'total_value': _cartTotalValue(),
          'created_at': DateTime.now(),
          'payment_reference':
              createdOrder['reference_number']?.toString() ?? _paymentReference,
        });
        _cartItems.clear();
        _quantityController.text = '1';
        _customerNameController.clear();
        _notesController.clear();
      });

      await _loadOrderHistory();

      _showSnackBar('Order berhasil dibuat, pembayaran diproses via DANA/QRIS',
          Colors.green);
    } catch (e) {
      _showSnackBar('Gagal menyelesaikan order: $e', Colors.red);
    } finally {
      if (mounted) {
        setState(() => _isProcessing = false);
      }
    }
  }

  Widget _buildHistoryView(bool isDark) {
    if (_orderHistory.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.receipt_long_outlined,
              size: 64,
              color: isDark ? const Color(0xFF475569) : const Color(0xFF94A3B8),
            ),
            const SizedBox(height: 12),
            Text(
              'Belum ada order',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color:
                    isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
              ),
            ),
          ],
        ),
      );
    }

    final sortedHistory = [..._orderHistory]..sort((a, b) {
        final dateA = a['created_at'] as DateTime?;
        final dateB = b['created_at'] as DateTime?;
        return (dateB ?? DateTime.fromMillisecondsSinceEpoch(0))
            .compareTo(dateA ?? DateTime.fromMillisecondsSinceEpoch(0));
      });

    return ListView.separated(
      padding: const EdgeInsets.all(20),
      itemCount: sortedHistory.length,
      separatorBuilder: (context, index) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final order = sortedHistory[index];
        final createdAt = order['created_at'] as DateTime?;

        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E293B) : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF3B82F6).withOpacity(0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.shopping_cart_checkout,
                      color: Color(0xFF3B82F6),
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Order ${order['payment_reference']?.toString() ?? ''}',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color:
                                isDark ? Colors.white : const Color(0xFF0F172A),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${_formatStock(_toDouble(order['total_items']))} item • Rp ${_toDouble(order['total_value']).toStringAsFixed(0)}',
                          style: TextStyle(
                            fontSize: 12,
                            color: isDark
                                ? const Color(0xFF94A3B8)
                                : const Color(0xFF64748B),
                          ),
                        ),
                        Text(
                          createdAt == null
                              ? 'Baru saja'
                              : '${createdAt.day}/${createdAt.month}/${createdAt.year} ${createdAt.hour.toString().padLeft(2, '0')}:${createdAt.minute.toString().padLeft(2, '0')}',
                          style: TextStyle(
                            fontSize: 12,
                            color: isDark
                                ? const Color(0xFF94A3B8)
                                : const Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if ((order['items'] as List?)?.isNotEmpty ?? false) ...[
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: (order['items'] as List).map<Widget>((item) {
                    final map = Map<String, dynamic>.from(item as Map);
                    return Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF1E293B)
                            : const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '${map['product_name']} x ${_formatStock(_toDouble(map['quantity']))}',
                        style: TextStyle(
                          fontSize: 12,
                          color:
                              isDark ? Colors.white : const Color(0xFF0F172A),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
              ],
              if ((order['customer_name']?.toString() ?? '').isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  'Customer: ${order['customer_name']}',
                  style: TextStyle(
                    fontSize: 13,
                    color: isDark
                        ? const Color(0xFFCBD5E1)
                        : const Color(0xFF475569),
                  ),
                ),
              ],
              if ((order['notes']?.toString() ?? '').isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  order['notes'].toString(),
                  style: TextStyle(
                    fontSize: 13,
                    color: isDark
                        ? const Color(0xFF94A3B8)
                        : const Color(0xFF64748B),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (_showHistory) {
      return Scaffold(
        appBar: AppBar(
          elevation: 0,
          backgroundColor: isDark ? const Color(0xFF141824) : Colors.white,
          surfaceTintColor: Colors.transparent,
          leading: IconButton(
            icon: Icon(
              Icons.arrow_back,
              color: isDark ? Colors.white : const Color(0xFF0F172A),
            ),
            onPressed: () {
              setState(() {
                _showHistory = false;
              });
            },
          ),
          title: Text(
            'Riwayat Order',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.white : const Color(0xFF0F172A),
            ),
          ),
        ),
        body: _buildHistoryView(isDark),
      );
    }

    return Consumer<InventoryProvider>(
      builder: (context, inventoryProvider, child) {
        final products = inventoryProvider.products;
        final visibleProducts = _filteredProducts(products);
        final selectedProduct = _selectedProduct(visibleProducts);

        return SingleChildScrollView(
          padding: const EdgeInsets.all(20.0),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF141824) : Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isDark
                          ? const Color(0xFF1E293B)
                          : const Color(0xFFE2E8F0),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: const Color(0xFF3B82F6).withOpacity(0.1),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(
                              Icons.shopping_cart_checkout,
                              color: Color(0xFF3B82F6),
                              size: 24,
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Order & Kurangi Stok',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 20,
                                    color: isDark
                                        ? Colors.white
                                        : const Color(0xFF0F172A),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Pilih produk, input jumlah pembelian, lalu stok berkurang otomatis',
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: isDark
                                        ? const Color(0xFF94A3B8)
                                        : const Color(0xFF64748B),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            onPressed: () {
                              setState(() {
                                _showHistory = true;
                              });
                            },
                            icon: const Icon(
                              Icons.history,
                              color: Color(0xFF3B82F6),
                              size: 24,
                            ),
                            tooltip: 'Lihat Riwayat Order',
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF1E293B)
                              : const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          children: [
                            _infoRow(Icons.inventory_2_outlined,
                                'Pilih produk dari inventori', isDark),
                            const SizedBox(height: 12),
                            _infoRow(Icons.numbers,
                                'Masukkan jumlah yang dibeli customer', isDark),
                            const SizedBox(height: 12),
                            _infoRow(Icons.remove_circle_outline,
                                'Stok akan otomatis berkurang', isDark),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                TextField(
                  controller: _productSearchController,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: 'Cari Produk',
                    hintText: 'Nama atau SKU',
                    filled: true,
                    fillColor: isDark
                        ? const Color(0xFF1E293B)
                        : const Color(0xFFF8FAFC),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    prefixIcon: const Icon(Icons.search),
                  ),
                ),
                const SizedBox(height: 16),
                if (inventoryProvider.isLoading)
                  const Center(
                    child: Padding(
                      padding: EdgeInsets.all(32),
                      child: CircularProgressIndicator(),
                    ),
                  )
                else if (products.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF141824) : Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: isDark
                            ? const Color(0xFF1E293B)
                            : const Color(0xFFE2E8F0),
                      ),
                    ),
                    child: Column(
                      children: [
                        Icon(
                          Icons.inventory_2_outlined,
                          size: 64,
                          color: isDark
                              ? const Color(0xFF475569)
                              : const Color(0xFF94A3B8),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Belum ada produk di inventori',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color:
                                isDark ? Colors.white : const Color(0xFF0F172A),
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: _loadInventory,
                          child: const Text('Muat ulang'),
                        ),
                      ],
                    ),
                  )
                else ...[
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF141824) : Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: isDark
                            ? const Color(0xFF1E293B)
                            : const Color(0xFFE2E8F0),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        DropdownButtonFormField<int>(
                          initialValue: selectedProduct == null
                              ? null
                              : selectedProduct['id'] as int,
                          decoration: InputDecoration(
                            labelText: 'Pilih Produk',
                            filled: true,
                            fillColor: isDark
                                ? const Color(0xFF1E293B)
                                : const Color(0xFFF8FAFC),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(
                                color: isDark
                                    ? const Color(0xFF334155)
                                    : const Color(0xFFE2E8F0),
                              ),
                            ),
                          ),
                          items: visibleProducts
                              .map<DropdownMenuItem<int>>((product) {
                            final stock = _formatStock(
                                _toDouble(product['current_stock']));
                            return DropdownMenuItem<int>(
                              value: product['id'] as int,
                              child: Text(
                                '${product['name']} • Stok: $stock',
                                overflow: TextOverflow.ellipsis,
                              ),
                            );
                          }).toList(),
                          onChanged: (value) {
                            setState(() {
                              _selectedProductId = value;
                            });
                          },
                          validator: (value) {
                            if (value == null) {
                              return 'Produk harus dipilih';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: const Color(0xFF3B82F6).withOpacity(0.08),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color:
                                      const Color(0xFF3B82F6).withOpacity(0.12),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: const Icon(
                                  Icons.inventory_2,
                                  color: Color(0xFF3B82F6),
                                  size: 20,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Stok Saat Ini',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: isDark
                                            ? const Color(0xFFCBD5E1)
                                            : const Color(0xFF64748B),
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      selectedProduct == null
                                          ? '-'
                                          : _formatStock(_toDouble(
                                              selectedProduct[
                                                  'current_stock'])),
                                      style: TextStyle(
                                        fontSize: 22,
                                        fontWeight: FontWeight.w700,
                                        color: isDark
                                            ? Colors.white
                                            : const Color(0xFF0F172A),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: _quantityController,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: InputDecoration(
                            labelText: 'Jumlah yang Dibeli',
                            hintText: 'Contoh: 2',
                            filled: true,
                            fillColor: isDark
                                ? const Color(0xFF1E293B)
                                : const Color(0xFFF8FAFC),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          validator: (value) {
                            final quantity = double.tryParse(
                                  value?.trim().replaceAll(',', '.') ?? '',
                                ) ??
                                0;
                            if (quantity <= 0) {
                              return 'Jumlah harus lebih dari 0';
                            }
                            if (selectedProduct != null &&
                                quantity >
                                    _toDouble(
                                        selectedProduct['current_stock'])) {
                              return 'Jumlah melebihi stok tersedia';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: _customerNameController,
                          decoration: InputDecoration(
                            labelText: 'Nama Customer',
                            hintText: 'Opsional',
                            filled: true,
                            fillColor: isDark
                                ? const Color(0xFF1E293B)
                                : const Color(0xFFF8FAFC),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: _notesController,
                          maxLines: 3,
                          decoration: InputDecoration(
                            labelText: 'Catatan',
                            hintText: 'Contoh: pesanan untuk toko cabang',
                            filled: true,
                            fillColor: isDark
                                ? const Color(0xFF1E293B)
                                : const Color(0xFFF8FAFC),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: isDark
                                ? const Color(0xFF0F172A)
                                : const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: isDark
                                  ? const Color(0xFF1E293B)
                                  : const Color(0xFFE2E8F0),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'Keranjang (${_cartItems.length})',
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      color: isDark
                                          ? Colors.white
                                          : const Color(0xFF0F172A),
                                    ),
                                  ),
                                  Text(
                                    'Total item: ${_formatStock(_cartTotalQuantity())}',
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: isDark
                                          ? const Color(0xFFCBD5E1)
                                          : const Color(0xFF64748B),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              if (_cartItems.isEmpty)
                                Text(
                                  'Belum ada produk di keranjang',
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: isDark
                                        ? const Color(0xFF94A3B8)
                                        : const Color(0xFF64748B),
                                  ),
                                )
                              else
                                ...List.generate(_cartItems.length, (index) {
                                  final item = _cartItems[index];
                                  return Container(
                                    margin: const EdgeInsets.only(bottom: 10),
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: isDark
                                          ? const Color(0xFF111827)
                                          : Colors.white,
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: isDark
                                            ? const Color(0xFF1E293B)
                                            : const Color(0xFFE2E8F0),
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                item.productName,
                                                style: TextStyle(
                                                  fontWeight: FontWeight.w700,
                                                  color: isDark
                                                      ? Colors.white
                                                      : const Color(0xFF0F172A),
                                                ),
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                'Stok tersedia: ${_formatStock(item.availableStock)}',
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  color: isDark
                                                      ? const Color(0xFF94A3B8)
                                                      : const Color(0xFF64748B),
                                                ),
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                'Rp ${_toDouble(item.product['price']).toStringAsFixed(0)} x ${_formatStock(item.quantity)}',
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  color: isDark
                                                      ? const Color(0xFFCBD5E1)
                                                      : const Color(0xFF475569),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        Row(
                                          children: [
                                            IconButton(
                                              onPressed: () =>
                                                  _updateCartQuantity(
                                                      index, -1),
                                              icon: const Icon(
                                                  Icons.remove_circle_outline),
                                            ),
                                            Text(
                                              _formatStock(item.quantity),
                                              style: TextStyle(
                                                fontWeight: FontWeight.w700,
                                                color: isDark
                                                    ? Colors.white
                                                    : const Color(0xFF0F172A),
                                              ),
                                            ),
                                            IconButton(
                                              onPressed: () =>
                                                  _updateCartQuantity(index, 1),
                                              icon: const Icon(
                                                  Icons.add_circle_outline),
                                            ),
                                            IconButton(
                                              onPressed: () =>
                                                  _removeCartItem(index),
                                              icon: const Icon(
                                                  Icons.delete_outline),
                                              color: const Color(0xFFEF4444),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  );
                                }),
                              const SizedBox(height: 6),
                              Text(
                                'Total nominal: Rp ${_cartTotalValue().toStringAsFixed(0)}',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: isDark
                                      ? Colors.white
                                      : const Color(0xFF0F172A),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _isProcessing
                          ? null
                          : () => _addSelectedProductToCart(visibleProducts),
                      icon: _isProcessing
                          ? const SizedBox(
                              height: 22,
                              width: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                                valueColor:
                                    AlwaysStoppedAnimation<Color>(Colors.white),
                              ),
                            )
                          : const Icon(Icons.add_shopping_cart, size: 22),
                      label: Text(
                        _isProcessing ? 'Menambah...' : 'Tambah ke Keranjang',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.3,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF3B82F6),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 18),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        elevation: 0,
                        disabledBackgroundColor:
                            const Color(0xFF3B82F6).withOpacity(0.5),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: _isProcessing || _cartItems.isEmpty
                          ? null
                          : _showMockDanaPaymentMenu,
                      icon: const Icon(Icons.qr_code_2),
                      label: const Text('Lanjut ke Pembayaran DANA (Mock)'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 18),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
