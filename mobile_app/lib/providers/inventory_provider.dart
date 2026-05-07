import 'dart:io';
import 'package:flutter/material.dart';
import '../services/api_service.dart';

class InventoryProvider with ChangeNotifier {
  final ApiService _apiService = ApiService();
  List<dynamic> _products = [];
  Map<String, dynamic>? _lowStockItems;
  bool _isLoading = false;
  String? _salesTrendsError;

  List<dynamic> get products => _products;
  Map<String, dynamic>? get lowStockItems => _lowStockItems;
  List<dynamic> _trends = [];
  List<dynamic> get trends => _trends;
  List<dynamic> _salesTrends = [];
  List<dynamic> get salesTrends => _salesTrends;
  String? get salesTrendsError => _salesTrendsError;
  bool get isLoading => _isLoading;

  Future<void> fetchInventory() async {
    _isLoading = true;
    notifyListeners();

    try {
      _products = await _apiService.getInventory();
    } catch (e) {
      print('Error fetching inventory: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> fetchLowStockItems() async {
    try {
      _lowStockItems = await _apiService.getLowStockItems();
      notifyListeners();
    } catch (e) {
      print('Error fetching low stock: $e');
    }
  }

  Future<Map<String, dynamic>> processInvoice(File imageFile) async {
    try {
      final result = await _apiService.processInvoiceImage(imageFile);
      await fetchInventory();
      await fetchLowStockItems();
      return result;
    } catch (e) {
      throw Exception('Failed to process invoice: $e');
    }
  }

  Future<Map<String, dynamic>> getForecast(int productId) async {
    try {
      return await _apiService.getForecast(productId);
    } catch (e) {
      throw Exception('Failed to get forecast: $e');
    }
  }

  Future<void> addProduct({
    required String name,
    String? sku,
    double? price,
    int? quantity,
    int? minQuantity,
  }) async {
    try {
      await _apiService.addProduct(
        name: name,
        sku: sku,
        price: price,
        quantity: quantity,
        minQuantity: minQuantity,
      );
      await fetchInventory();
      await fetchLowStockItems();
    } catch (e) {
      throw Exception('Failed to add product: $e');
    }
  }

  Future<void> updateProduct({
    required int productId,
    required String name,
    String? sku,
    double? price,
    int? minQuantity,
  }) async {
    try {
      await _apiService.updateProduct(
        productId: productId,
        name: name,
        sku: sku,
        price: price,
        minQuantity: minQuantity,
      );
      await fetchInventory();
      await fetchLowStockItems();
    } catch (e) {
      throw Exception('Failed to update product: $e');
    }
  }

  Future<List<int>> getCSVTemplate() async {
    try {
      return await _apiService.downloadCSVTemplate();
    } catch (e) {
      throw Exception('Failed to download CSV template: $e');
    }
  }

  Future<Map<String, dynamic>> importProductsFromCSV(
    File csvFile,
    Map<String, String> columnMapping, {
    bool skipDuplicates = true,
  }) async {
    try {
      final result = await _apiService.importProductsFromCSV(
        csvFile,
        columnMapping,
        skipDuplicates: skipDuplicates,
      );
      // Refresh inventory after import
      await fetchInventory();
      await fetchLowStockItems();
      return result;
    } catch (e) {
      throw Exception('Failed to import CSV: $e');
    }
  }

  Future<void> fetchTrends() async {
    try {
      _trends = await _apiService.getTrends();
      notifyListeners();
    } catch (e) {
      print('Error fetching trends: $e');
    }
  }

  Future<void> fetchSalesTrends({
    String? start, // YYYY-MM
    String? end, // YYYY-MM
    int? productId,
  }) async {
    try {
      _salesTrendsError = null;
      final result = await _apiService.getSalesTrends(
        start: start,
        end: end,
        productId: productId,
      );
      // result expected: { start, end, product_id, trends: [{month, total_sold}] }
      _salesTrends = result['trends'] ?? [];
      notifyListeners();
    } catch (e) {
      _salesTrendsError = e.toString();
      _salesTrends = [];
      print('Error fetching sales trends: $e');
      notifyListeners();
    }
  }

  Future<void> updateProductQuantity({
    required int productId,
    required int quantity,
  }) async {
    try {
      await _apiService.updateProductQuantity(
        productId: productId,
        quantity: quantity,
      );
      await fetchInventory();
      await fetchLowStockItems();
    } catch (e) {
      throw Exception('Failed to update product quantity: $e');
    }
  }

  Future<Map<String, dynamic>> recordSale({
    required int productId,
    required double quantity,
    String? customerName,
    String? notes,
  }) async {
    try {
      final combinedNotes = <String>[
        if (customerName != null && customerName.trim().isNotEmpty)
          'Customer: ${customerName.trim()}',
        if (notes != null && notes.trim().isNotEmpty) notes.trim(),
      ].join(' | ');

      final result = await _apiService.adjustStock(
        productId: productId,
        quantity: -quantity,
        movementType: 'sale',
        notes: combinedNotes.isEmpty ? null : combinedNotes,
      );

      await fetchInventory();
      await fetchLowStockItems();
      return result;
    } catch (e) {
      throw Exception('Failed to record sale: $e');
    }
  }

  Future<void> deleteProduct(int productId) async {
    try {
      await _apiService.deleteProduct(productId);
      await fetchInventory();
      await fetchLowStockItems();
    } catch (e) {
      throw Exception('Failed to delete product: $e');
    }
  }

  Future<void> deleteAllProducts() async {
    try {
      await _apiService.deleteAllProducts();
      await fetchInventory();
      await fetchLowStockItems();
    } catch (e) {
      throw Exception('Failed to delete all products: $e');
    }
  }
}
