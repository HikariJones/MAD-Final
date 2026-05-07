import 'dart:io';
import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ApiService {
  // Override at build time for a physical device:
  // flutter run --dart-define=BASE_URL=http://192.168.x.x:8000
  static const String baseUrl = String.fromEnvironment(
    'BASE_URL',
    defaultValue: 'http://127.0.0.1:8081',
  );

  late Dio _dio;

  ApiService() {
    _dio = Dio(BaseOptions(
      baseUrl: baseUrl,
      connectTimeout:
          const Duration(seconds: 30), // Increased for password hashing
      receiveTimeout:
          const Duration(seconds: 120), // Long wait for OCR processing
      maxRedirects: 0, // ✅ DISABLE auto-redirects to prevent retry loops
      validateStatus: (status) {
        // ✅ Don't throw on any status code - we'll handle it manually
        return true;
      },
    ));

    _dio.interceptors.add(InterceptorsWrapper(
      onRequest: (options, handler) async {
        final prefs = await SharedPreferences.getInstance();
        final token = prefs.getString('auth_token');
        if (token != null) {
          print('[API] Adding auth token to request: ${options.path}');
          options.headers['Authorization'] = 'Bearer $token';
        } else {
          print('[API] No auth token found for request: ${options.path}');
        }
        return handler.next(options);
      },
      onError: (error, handler) async {
        print('[API] Request error on ${error.requestOptions.path}');
        print('[API] Error type: ${error.type}');
        print('[API] Error message: ${error.message}');
        // ✅ Return error immediately - DO NOT RETRY
        return handler.next(error);
      },
    ));
  }

  // Authentication
  Future<Map<String, dynamic>> login(String username, String password) async {
    try {
      print('[API] Attempting login for user: $username');

      // OAuth2PasswordRequestForm expects form data, not JSON
      final response = await _dio.post(
        '/api/auth/token',
        data: FormData.fromMap({
          'username': username,
          'password': password,
        }),
        options: Options(
          contentType: Headers.formUrlEncodedContentType,
        ),
      );

      // ✅ Check status code manually (since validateStatus returns true for all)
      if (response.statusCode != 200) {
        print('[API ERROR] Login failed with status ${response.statusCode}');
        throw Exception(
            'Login failed: ${response.data?['detail'] ?? response.statusMessage}');
      }

      print('[API] Login successful, token received');
      return response.data;
    } on DioException catch (e) {
      print('[API ERROR] Login failed - DioException: ${e.type}');
      print('[API ERROR] Status: ${e.response?.statusCode}');
      print('[API ERROR] Data: ${e.response?.data}');
      throw Exception(
          'Login failed: ${e.response?.data?['detail'] ?? e.message}');
    } catch (e) {
      print('[API ERROR] Login failed - Unexpected: $e');
      throw Exception('Login failed: $e');
    }
  }

  Future<Map<String, dynamic>> register(Map<String, String> userData) async {
    try {
      final response = await _dio.post('/api/auth/register', data: userData);
      return response.data;
    } catch (e) {
      throw Exception('Registration failed: $e');
    }
  }

  // Payment APIs
  Future<Map<String, dynamic>> uploadPaymentScreenshot(File imageFile) async {
    try {
      FormData formData = FormData.fromMap({
        'file': await MultipartFile.fromFile(imageFile.path),
      });

      final response =
          await _dio.post('/api/payments/validate-screenshot', data: formData);
      return response.data;
    } catch (e) {
      throw Exception('Failed to upload screenshot: $e');
    }
  }

  Future<List<dynamic>> getPendingPayments() async {
    try {
      final response = await _dio.get('/api/payments/pending');
      return response.data;
    } catch (e) {
      throw Exception('Failed to get pending payments: $e');
    }
  }

  Future<List<dynamic>> getTrends() async {
    try {
      final response = await _dio.get('/api/payments/trends');
      return response.data;
    } catch (e) {
      throw Exception('Failed to get trends: $e');
    }
  }

  Future<Map<String, dynamic>> getSalesTrends({
    String? start, // YYYY-MM
    String? end, // YYYY-MM
    int? productId,
  }) async {
    try {
      final response = await _dio.get(
        '/api/inventory/sales-trends',
        queryParameters: {
          if (start != null) 'start': start,
          if (end != null) 'end': end,
          if (productId != null) 'product_id': productId,
        },
      );
      final data = response.data;
      if (data is Map<String, dynamic>) {
        return data;
      }
      if (data is Map) {
        return Map<String, dynamic>.from(data);
      }
      if (data is String) {
        final decoded = jsonDecode(data);
        if (decoded is Map<String, dynamic>) {
          return decoded;
        }
        if (decoded is Map) {
          return Map<String, dynamic>.from(decoded);
        }
      }
      throw Exception(
          'Unexpected sales trends response type: ${data.runtimeType}');
    } catch (e) {
      throw Exception('Failed to get sales trends: $e');
    }
  }

  Future<Map<String, dynamic>> getPayment(int paymentId) async {
    try {
      final response = await _dio.get('/api/payments/$paymentId');
      return response.data;
    } catch (e) {
      throw Exception('Failed to get payment: $e');
    }
  }

  Future<Map<String, dynamic>> getTodayStats() async {
    try {
      final response = await _dio.get('/api/payments/stats/today');
      return response.data;
    } catch (e) {
      throw Exception('Failed to get stats: $e');
    }
  }

  Future<Map<String, dynamic>> createOrder({
    required Map<int, double> items,
    required String customerName,
    required String notes,
  }) async {
    try {
      final orderItems = items.entries.map((e) {
        return {'product_id': e.key, 'quantity': e.value};
      }).toList();

      print('[API] Creating order with items: $orderItems');
      final response = await _dio.post('/api/payments/create-order', data: {
        'items': orderItems,
        'customer_name': customerName,
        'notes': notes,
      });

      // ✅ Check status code manually
      print('[API] Create order response status: ${response.statusCode}');
      print(
          '[API] Create order response data type: ${response.data.runtimeType}');
      print('[API] Create order response headers: ${response.headers}');
      print('[API] Create order response data: ${response.data}');

      if (response.statusCode != 200) {
        print(
            '[API ERROR] Create order failed with status ${response.statusCode}');
        print('[API ERROR] Response data: ${response.data}');
        throw Exception(
            'Create order failed with status ${response.statusCode}: ${response.data}');
      }

      // ✅ Ensure response.data is a Map, not a String
      if (response.data == null) {
        throw Exception('Response data is null from server');
      }

      if (response.data is String) {
        print('[API ERROR] Response is String, not JSON Map!');
        print('[API ERROR] String content: ${response.data}');
        throw Exception(
            'Invalid response format from server (received String): ${response.data}');
      }

      if (response.data is! Map) {
        print('[API ERROR] Response is ${response.data.runtimeType}, not Map!');
        throw Exception(
            'Invalid response format from server (received ${response.data.runtimeType})');
      }

      return response.data as Map<String, dynamic>;
    } on DioException catch (e) {
      print('[API ERROR] Dio exception during create order: ${e.type}');
      print('[API ERROR] Status: ${e.response?.statusCode}');
      print('[API ERROR] Response data: ${e.response?.data}');
      print('[API ERROR] Message: ${e.message}');
      throw Exception('Failed to create order (Dio error): ${e.message}');
    } catch (e) {
      print('[API ERROR] Create order failed: $e');
      print('[API ERROR] Error type: ${e.runtimeType}');
      throw Exception('Failed to create order: $e');
    }
  }

  Future<List<dynamic>> getPaymentHistory() async {
    try {
      final response = await _dio.get('/api/payments/history');
      final data = response.data;
      if (data is Map && data['items'] is List) {
        return List<dynamic>.from(data['items'] as List);
      }
      if (data is List) {
        return data;
      }
      return [];
    } catch (e) {
      throw Exception('Failed to get payment history: $e');
    }
  }

  Future<Map<String, dynamic>> chatWithBusinessAssistant(
    String message, {
    List<Map<String, String>> history = const [],
  }) async {
    try {
      final response = await _dio.post(
        '/api/assistant/chat',
        data: {
          'message': message,
          'history': history,
        },
      );

      final data = response.data;
      if (data is Map<String, dynamic>) {
        return data;
      }
      if (data is Map) {
        return Map<String, dynamic>.from(data);
      }

      throw Exception(
          'Unexpected assistant response type: ${data.runtimeType}');
    } on DioException catch (e) {
      final responseData = e.response?.data;
      String errorMessage = 'Failed to chat with business assistant';

      if (responseData is Map && responseData['detail'] != null) {
        errorMessage = responseData['detail'].toString();
      } else if (responseData != null) {
        errorMessage = responseData.toString();
      } else if (e.message != null && e.message!.isNotEmpty) {
        errorMessage = e.message!;
      }

      throw Exception(errorMessage);
    } catch (e) {
      throw Exception('Failed to chat with business assistant: $e');
    }
  }

  // Inventory APIs
  Future<List<dynamic>> getInventory() async {
    try {
      final response = await _dio.get('/api/inventory/products');
      return response.data;
    } catch (e) {
      throw Exception('Failed to get inventory: $e');
    }
  }

  Future<Map<String, dynamic>> getLowStockItems() async {
    try {
      final response = await _dio.get('/api/inventory/low-stock');
      return response.data;
    } catch (e) {
      throw Exception('Failed to get low stock items: $e');
    }
  }

  Future<Map<String, dynamic>> getForecast(int productId) async {
    try {
      final response = await _dio.get('/api/inventory/forecast/$productId');
      return response.data;
    } catch (e) {
      throw Exception('Failed to get forecast: $e');
    }
  }

  Future<Map<String, dynamic>> processInvoiceImage(File imageFile) async {
    try {
      FormData formData = FormData.fromMap({
        'file': await MultipartFile.fromFile(imageFile.path),
      });

      final response =
          await _dio.post('/api/inventory/process-invoice', data: formData);
      return response.data;
    } catch (e) {
      throw Exception('Failed to process invoice: $e');
    }
  }

  // NEW: Book Report OCR to Excel
  Future<Map<String, dynamic>> convertBookToExcel(File imageFile) async {
    try {
      print('[API] Starting OCR conversion for: ${imageFile.path}');
      final fileStat = await imageFile.stat();
      final idempotencyKey =
          'ocr-${imageFile.path}-${fileStat.size}-${fileStat.modified.millisecondsSinceEpoch}';

      FormData formData = FormData.fromMap({
        'file': await MultipartFile.fromFile(imageFile.path),
      });

      print(
          '[API] Sending SINGLE POST request to /api/ocr/book-to-excel (NO RETRIES)');
      final response = await _dio.post(
        '/api/ocr/book-to-excel',
        data: formData,
        options: Options(headers: {'Idempotency-Key': idempotencyKey}),
      );

      print('[API] OCR response received: ${response.statusCode}');

      // ✅ Check status code manually
      if (response.statusCode! < 200 || response.statusCode! >= 300) {
        print('[API ERROR] OCR failed with status ${response.statusCode}');
        final errorMsg = response.data is Map
            ? response.data['detail'] ?? response.data.toString()
            : response.data.toString();
        throw Exception('OCR Error: $errorMsg');
      }

      return response.data;
    } on DioException catch (e) {
      print('[API ERROR] DioException: ${e.type}');
      print('[API ERROR] Status code: ${e.response?.statusCode}');
      print('[API ERROR] Response data: ${e.response?.data}');
      print('[API ERROR] Message: ${e.message}');

      // Extract meaningful error message
      String errorMsg = 'Gagal konversi';
      if (e.response?.data != null) {
        if (e.response!.data is Map && e.response!.data['detail'] != null) {
          errorMsg = e.response!.data['detail'];
        } else {
          errorMsg = e.response!.data.toString();
        }
      } else if (e.message != null) {
        errorMsg = e.message!;
      }

      throw Exception(errorMsg);
    } catch (e) {
      print('[API ERROR] Unexpected error: $e');
      throw Exception('Failed to convert book to excel: $e');
    }
  }

  // Gemini-based image to CSV extraction (replaces Pix2Table)
  Future<Map<String, dynamic>> processImageToCsv(File imageFile) async {
    try {
      print('[API] Starting image-to-CSV conversion: ${imageFile.path}');

      final formData = FormData.fromMap({
        'file': await MultipartFile.fromFile(
          imageFile.path,
          filename: imageFile.path.split('/').last,
        ),
      });

      print('[API] Uploading image to backend OCR endpoint...');
      final response = await _dio.post(
        '/api/ocr/image-to-csv',
        data: formData,
      );

      print('[API] Image-to-CSV response received: ${response.statusCode}');

      if (response.statusCode == null ||
          response.statusCode! < 200 ||
          response.statusCode! >= 300) {
        final errorMsg = response.data is Map
            ? response.data['detail'] ??
                response.data['message'] ??
                response.data.toString()
            : response.data.toString();
        throw Exception('Image extraction error: $errorMsg');
      }

      if (response.data is Map<String, dynamic>) {
        return response.data as Map<String, dynamic>;
      }

      if (response.data is Map) {
        return Map<String, dynamic>.from(response.data as Map);
      }

      if (response.data is String) {
        final decoded = jsonDecode(response.data as String);
        if (decoded is Map<String, dynamic>) {
          return decoded;
        }
        if (decoded is Map) {
          return Map<String, dynamic>.from(decoded);
        }
      }

      throw Exception('Unexpected response type: ${response.data.runtimeType}');
    } on DioException catch (e) {
      print('[API ERROR] DioException: ${e.type}');
      print('[API ERROR] Status code: ${e.response?.statusCode}');
      print('[API ERROR] Response data: ${e.response?.data}');
      print('[API ERROR] Message: ${e.message}');

      String errorMsg = 'Failed to process image';
      if (e.response?.data != null) {
        if (e.response!.data is Map && e.response!.data['detail'] != null) {
          errorMsg = e.response!.data['detail'];
        } else if (e.response!.data is Map &&
            e.response!.data['message'] != null) {
          errorMsg = e.response!.data['message'];
        } else {
          errorMsg = e.response!.data.toString();
        }
      } else if (e.message != null && e.message!.isNotEmpty) {
        errorMsg = e.message!;
      }

      throw Exception(errorMsg);
    } catch (e) {
      print('[API ERROR] Unexpected error: $e');
      throw Exception('Failed to process image: $e');
    }
  }

  // Download Excel file
  Future<String> downloadExcel(String fileId, String savePath) async {
    try {
      await _dio.download(
        '/api/ocr/download-excel/$fileId',
        savePath,
        onReceiveProgress: (received, total) {
          if (total != -1) {
            print('${(received / total * 100).toStringAsFixed(0)}%');
          }
        },
      );
      return savePath;
    } catch (e) {
      throw Exception('Failed to download excel: $e');
    }
  }

  // CRUD Operations for Inventory
  Future<Map<String, dynamic>> addProduct({
    required String name,
    String? sku,
    double? price,
    int? quantity,
    int? minQuantity,
  }) async {
    try {
      final response = await _dio.post('/api/inventory/products', data: {
        'name': name,
        if (sku != null) 'sku': sku,
        if (price != null) 'price': price,
        if (quantity != null)
          'current_stock': quantity, // Backend uses current_stock
        if (minQuantity != null)
          'min_stock': minQuantity, // Backend uses min_stock
      });
      return response.data;
    } catch (e) {
      throw Exception('Failed to add product: $e');
    }
  }

  Future<Map<String, dynamic>> updateProduct({
    required int productId,
    required String name,
    String? sku,
    double? price,
    int? minQuantity,
  }) async {
    try {
      final response =
          await _dio.put('/api/inventory/products/$productId', data: {
        'name': name,
        if (sku != null) 'sku': sku,
        if (price != null) 'price': price,
        if (minQuantity != null)
          'min_stock': minQuantity, // Backend uses min_stock
      });
      return response.data;
    } catch (e) {
      throw Exception('Failed to update product: $e');
    }
  }

  Future<Map<String, dynamic>> updateProductQuantity({
    required int productId,
    required int quantity,
  }) async {
    try {
      final response = await _dio
          .patch('/api/inventory/products/$productId/quantity', data: {
        'quantity': quantity,
      });
      return response.data;
    } catch (e) {
      throw Exception('Failed to update product quantity: $e');
    }
  }

  Future<Map<String, dynamic>> adjustStock({
    required int productId,
    required double quantity,
    required String movementType,
    String? notes,
  }) async {
    try {
      final response = await _dio.post('/api/inventory/adjust-stock', data: {
        'product_id': productId,
        'quantity': quantity,
        'movement_type': movementType,
        if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
      });
      return response.data;
    } catch (e) {
      throw Exception('Failed to adjust stock: $e');
    }
  }

  Future<void> deleteProduct(int productId) async {
    try {
      await _dio.delete('/api/inventory/products/$productId');
    } catch (e) {
      throw Exception('Failed to delete product: $e');
    }
  }

  Future<void> deleteAllProducts() async {
    try {
      await _dio.delete('/api/inventory/products');
    } catch (e) {
      throw Exception('Failed to delete all products: $e');
    }
  }

  // CSV Import Methods
  Future<List<int>> downloadCSVTemplate() async {
    try {
      final response = await _dio.get(
        '/api/inventory/csv-template',
        options: Options(responseType: ResponseType.bytes),
      );
      return response.data;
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
      FormData formData = FormData.fromMap({
        'file': await MultipartFile.fromFile(csvFile.path),
        'column_mapping': jsonEncode(columnMapping),
        'skip_duplicates': skipDuplicates,
      });

      final response = await _dio.post(
        '/api/inventory/import-csv',
        data: formData,
      );

      if (response.statusCode != 200) {
        throw Exception(
            'Import failed: ${response.data?['detail'] ?? response.statusMessage}');
      }

      return response.data;
    } catch (e) {
      throw Exception('Failed to import CSV: $e');
    }
  }
}
