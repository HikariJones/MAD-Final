import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:month_picker_dialog/month_picker_dialog.dart';
import 'package:graphic/graphic.dart';
import '../providers/inventory_provider.dart';

class ProductTrendScreen extends StatefulWidget {
  const ProductTrendScreen({super.key});

  @override
  State<ProductTrendScreen> createState() => _ProductTrendScreenState();
}

class _ProductTrendScreenState extends State<ProductTrendScreen> {
  bool _loading = true;
  int? _selectedProductId;
  DateTime? _startMonth;
  DateTime? _endMonth;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _endMonth = DateTime(now.year, now.month, 1);
    _startMonth = DateTime(now.year, now.month - 5, 1);
    _loadInitial();
  }

  Future<void> _loadInitial() async {
    final provider = Provider.of<InventoryProvider>(context, listen: false);
    setState(() => _loading = true);
    try {
      await provider.fetchInventory();
      await provider.fetchSalesTrends(
        start: _formatMonth(_startMonth),
        end: _formatMonth(_endMonth),
        productId: _selectedProductId,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal mengambil tren: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _applyFilters() async {
    setState(() => _loading = true);
    final provider = Provider.of<InventoryProvider>(context, listen: false);
    try {
      final start = _startMonth != null
          ? '${_startMonth!.year.toString().padLeft(4, '0')}-${_startMonth!.month.toString().padLeft(2, '0')}'
          : null;
      final end = _endMonth != null
          ? '${_endMonth!.year.toString().padLeft(4, '0')}-${_endMonth!.month.toString().padLeft(2, '0')}'
          : null;

      await provider.fetchSalesTrends(
        start: start,
        end: end,
        productId: _selectedProductId,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal mengambil tren: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  void _showMonthPicker(bool isStart) async {
    final now = DateTime.now();
    final initial = isStart
        ? (_startMonth ?? DateTime(now.year, now.month, 1))
        : (_endMonth ?? DateTime(now.year, now.month, 1));

    final picked = await showMonthPicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 1),
    );

    if (picked != null) {
      setState(() {
        if (isStart) {
          _startMonth = picked;
        } else {
          _endMonth = picked;
        }
      });
      await _applyFilters();
    }
  }

  String _formatMonth(DateTime? date) {
    if (date == null) return '';
    return '${date.year}-${date.month.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final provider = Provider.of<InventoryProvider>(context);
    final trends = provider.salesTrends;
    final trendsError = provider.salesTrendsError;
    final products = provider.products;
    final chartData = trends
        .map<Map<String, dynamic>>((t) => {
              'month': t['month'],
              'sold': (t['total_sold'] ?? 0).toDouble(),
            })
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Tren Penjualan'),
        elevation: 2,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Filter Section
                    Card(
                      elevation: 1,
                      child: Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Filter Data',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 12),
                            // Product Dropdown
                            DropdownButtonFormField<int?>(
                              value: _selectedProductId,
                              items: [
                                const DropdownMenuItem(
                                  value: null,
                                  child: Text('📊 Semua Produk'),
                                ),
                                ...products.map((p) => DropdownMenuItem(
                                      value: p['id'] as int,
                                      child: Text('📦 ${p['name'] ?? '-'}'),
                                    )),
                              ],
                              onChanged: (v) {
                                setState(() => _selectedProductId = v);
                                _applyFilters();
                              },
                              decoration: InputDecoration(
                                labelText: 'Pilih Produk',
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                prefixIcon: const Icon(Icons.inventory),
                              ),
                            ),
                            const SizedBox(height: 12),
                            // Date Range Pickers
                            Row(
                              children: [
                                Expanded(
                                  child: GestureDetector(
                                    onTap: () => _showMonthPicker(true),
                                    child: AbsorbPointer(
                                      child: TextFormField(
                                        decoration: InputDecoration(
                                          labelText: 'Mulai (Bulan)',
                                          hintText: 'Pilih bulan mulai',
                                          border: OutlineInputBorder(
                                            borderRadius:
                                                BorderRadius.circular(8),
                                          ),
                                          prefixIcon:
                                              const Icon(Icons.calendar_month),
                                          suffixIcon: _startMonth != null
                                              ? IconButton(
                                                  icon: const Icon(Icons.close),
                                                  onPressed: () {
                                                    setState(() =>
                                                        _startMonth = null);
                                                    _applyFilters();
                                                  },
                                                )
                                              : null,
                                        ),
                                        controller: TextEditingController(
                                          text: _formatMonth(_startMonth),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: GestureDetector(
                                    onTap: () => _showMonthPicker(false),
                                    child: AbsorbPointer(
                                      child: TextFormField(
                                        decoration: InputDecoration(
                                          labelText: 'Selesai (Bulan)',
                                          hintText: 'Pilih bulan selesai',
                                          border: OutlineInputBorder(
                                            borderRadius:
                                                BorderRadius.circular(8),
                                          ),
                                          prefixIcon:
                                              const Icon(Icons.calendar_month),
                                          suffixIcon: _endMonth != null
                                              ? IconButton(
                                                  icon: const Icon(Icons.close),
                                                  onPressed: () {
                                                    setState(
                                                        () => _endMonth = null);
                                                    _applyFilters();
                                                  },
                                                )
                                              : null,
                                        ),
                                        controller: TextEditingController(
                                          text: _formatMonth(_endMonth),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            // Filter Button
                            SizedBox(
                              width: double.infinity,
                              child: ElevatedButton.icon(
                                onPressed: _applyFilters,
                                icon: const Icon(Icons.tune),
                                label: const Text('Terapkan Filter'),
                                style: ElevatedButton.styleFrom(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 12),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    // Chart Section
                    if (trendsError != null)
                      Card(
                        color: isDark
                            ? const Color(0xFF7F1D1D)
                            : const Color(0xFFFEE2E2),
                        child: Padding(
                          padding: const EdgeInsets.all(16.0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '⚠️ Error',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: isDark
                                      ? const Color(0xFFFCA5A5)
                                      : const Color(0xFFB91C1C),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                trendsError!,
                                style: TextStyle(
                                  color: isDark
                                      ? const Color(0xFFFCA5A5)
                                      : const Color(0xFFB91C1C),
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    else if (trends.isEmpty)
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(32.0),
                          child: Center(
                            child: Column(
                              children: [
                                Icon(Icons.info_outline,
                                    size: 48,
                                    color: Theme.of(context)
                                        .textTheme
                                        .bodySmall
                                        ?.color),
                                const SizedBox(height: 8),
                                Text(
                                  'Belum ada data tren untuk filter ini',
                                  textAlign: TextAlign.center,
                                  style: Theme.of(context).textTheme.bodyMedium,
                                ),
                              ],
                            ),
                          ),
                        ),
                      )
                    else
                      Card(
                        elevation: 2,
                        child: Padding(
                          padding: const EdgeInsets.all(16.0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Period Info
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Periode Tren Penjualan',
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleSmall,
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        '${trends.first['month']} s/d ${trends.last['month']}',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodyMedium
                                            ?.copyWith(
                                              fontWeight: FontWeight.bold,
                                            ),
                                      ),
                                    ],
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.blue.withOpacity(0.1),
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    child: Text(
                                      '${trends.length} bulan',
                                      style: TextStyle(
                                        color: Colors.blue.shade700,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 16),
                              // Stats Summary
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceAround,
                                children: [
                                  _buildStatCard(
                                    'Total Terjual',
                                    (trends
                                        .fold<double>(
                                          0,
                                          (sum, t) =>
                                              sum +
                                              ((t['total_sold'] ?? 0) as num)
                                                  .toDouble(),
                                        )
                                        .toStringAsFixed(0)),
                                    '📊',
                                  ),
                                  _buildStatCard(
                                    'Rata-rata',
                                    (trends.fold<double>(
                                              0,
                                              (sum, t) =>
                                                  sum +
                                                  ((t['total_sold'] ?? 0)
                                                          as num)
                                                      .toDouble(),
                                            ) /
                                            trends.length)
                                        .toStringAsFixed(1),
                                    '📈',
                                  ),
                                  _buildStatCard(
                                    'Tertinggi',
                                    (trends
                                        .map((t) =>
                                            (t['total_sold'] ?? 0) as num)
                                        .fold<num>(
                                          0,
                                          (max, v) => v > max ? v : max,
                                        )
                                        .toDouble()
                                        .toStringAsFixed(0)),
                                    '🔝',
                                  ),
                                ],
                              ),
                              const SizedBox(height: 20),
                              // Graphic Chart with Radius Rect
                              SizedBox(
                                height: 300,
                                child: Chart(
                                  data: chartData,
                                  variables: {
                                    'month': Variable(
                                      accessor: (Map map) =>
                                          map['month'] as String,
                                    ),
                                    'sold': Variable(
                                      accessor: (Map map) => map['sold'] as num,
                                    ),
                                  },
                                  coord: RectCoord(),
                                  marks: [
                                    IntervalMark(
                                      color: ColorEncode(
                                        variable: 'sold',
                                        values: [
                                          Colors.blue.shade200,
                                          Colors.blue.shade700,
                                        ],
                                      ),
                                      shape: ShapeEncode(
                                        value: RectShape(
                                          borderRadius:
                                              const BorderRadius.vertical(
                                            top: Radius.circular(8),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                  axes: [
                                    Defaults.horizontalAxis,
                                    Defaults.verticalAxis,
                                  ],
                                ),
                              ),
                              const SizedBox(height: 16),
                              // Legend
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: Colors.grey.withOpacity(0.1),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 16,
                                      height: 16,
                                      decoration: BoxDecoration(
                                        color: Colors.blue.shade500,
                                        borderRadius: BorderRadius.circular(2),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        'Batang warna biru menunjukkan jumlah produk terjual per bulan',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildStatCard(String label, String value, String emoji) {
    return Expanded(
      child: Card(
        elevation: 1,
        child: Padding(
          padding: const EdgeInsets.all(12.0),
          child: Column(
            children: [
              Text(emoji, style: const TextStyle(fontSize: 28)),
              const SizedBox(height: 8),
              Text(
                value,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const SizedBox(height: 4),
              Text(
                label,
                style: Theme.of(context).textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
