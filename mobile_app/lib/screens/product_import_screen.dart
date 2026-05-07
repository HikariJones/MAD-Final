import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:file_picker/file_picker.dart';
import '../providers/inventory_provider.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

class ProductImportScreen extends StatefulWidget {
  const ProductImportScreen({super.key});

  @override
  State<ProductImportScreen> createState() => _ProductImportScreenState();
}

class _ProductImportScreenState extends State<ProductImportScreen> {
  File? _selectedFile;
  List<String> _csvHeaders = [];
  List<List<String>> _csvData = [];
  Map<String, String> _columnMapping = {};
  bool _isLoading = false;
  bool _skipDuplicates = true;
  int _currentStep = 0; // 0: Upload, 1: Preview, 2: Map Columns, 3: Import

  final Map<String, String> _requiredFields = {
    'name': 'Nama Produk',
    'price': 'Harga',
  };

  final Map<String, String> _optionalFields = {
    'category': 'Kategori',
    'unit': 'Unit',
    'sku': 'SKU',
    'current_stock': 'Stok Saat Ini',
    'min_stock': 'Stok Minimum',
  };

  Future<void> _pickFile() async {
    try {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['csv'],
      );

      if (result != null && result.files.single.path != null) {
        setState(() {
          _selectedFile = File(result.files.single.path!);
          _currentStep = 1;
        });

        // Parse CSV
        _parseCSV();
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
      );
    }
  }

  void _parseCSV() {
    try {
      final content = _selectedFile!.readAsStringSync();
      final lines = content.split('\n');

      if (lines.isEmpty) throw Exception('CSV file is empty');

      // Parse headers
      _csvHeaders = lines[0].split(',').map((h) => h.trim()).toList();

      // Parse data rows
      _csvData = [];
      for (int i = 1; i < lines.length && i < 5; i++) {
        // Show only first 5 rows for preview
        if (lines[i].trim().isEmpty) continue;
        _csvData.add(lines[i].split(',').map((d) => d.trim()).toList());
      }

      // Auto-map columns if possible
      _autoMapColumns();

      setState(() {});
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error parsing CSV: $e'),
          backgroundColor: Colors.red,
        ),
      );
      setState(() {
        _currentStep = 0;
      });
    }
  }

  void _autoMapColumns() {
    _columnMapping.clear();

    // Try to auto-map based on column names (case-insensitive)
    final lowerHeaders = _csvHeaders.map((h) => h.toLowerCase()).toList();

    // Required fields
    if (lowerHeaders.contains('nama produk') || lowerHeaders.contains('name')) {
      _columnMapping['name'] = _csvHeaders[
          lowerHeaders.indexWhere((h) => h.contains('nama') || h == 'name')];
    }
    if (lowerHeaders.contains('harga') || lowerHeaders.contains('price')) {
      _columnMapping['price'] = _csvHeaders[
          lowerHeaders.indexWhere((h) => h.contains('harga') || h == 'price')];
    }

    // Optional fields
    if (lowerHeaders.contains('kategori') ||
        lowerHeaders.contains('category')) {
      _columnMapping['category'] = _csvHeaders[lowerHeaders
          .indexWhere((h) => h.contains('kategori') || h == 'category')];
    }
    if (lowerHeaders.contains('unit') || lowerHeaders.contains('satuan')) {
      _columnMapping['unit'] = _csvHeaders[lowerHeaders
          .indexWhere((h) => h.contains('unit') || h.contains('satuan'))];
    }

    // Stock fields
    if (lowerHeaders.contains('stok saat ini') ||
        lowerHeaders.contains('stok') ||
        lowerHeaders.contains('stock') ||
        lowerHeaders.contains('current stock') ||
        lowerHeaders.contains('quantity')) {
      final idx = lowerHeaders.indexWhere((h) =>
          h.contains('stok saat ini') ||
          (h == 'stok' && !h.contains('minimum')) ||
          h.contains('current stock') ||
          (h == 'stock' && !h.contains('minimum')) ||
          h == 'quantity');
      if (idx >= 0) {
        _columnMapping['current_stock'] = _csvHeaders[idx];
      }
    }

    // Minimum stock
    if (lowerHeaders.contains('stok minimum') ||
        lowerHeaders.contains('min stock') ||
        lowerHeaders.contains('minimum stock')) {
      _columnMapping['min_stock'] = _csvHeaders[lowerHeaders.indexWhere((h) =>
          h.contains('stok minimum') ||
          h.contains('min stock') ||
          h.contains('minimum stock'))];
    }

    // SKU
    if (lowerHeaders.contains('sku')) {
      _columnMapping['sku'] =
          _csvHeaders[lowerHeaders.indexWhere((h) => h.contains('sku'))];
    }
  }

  bool _isRequiredFieldsMapped() {
    return _requiredFields.keys
        .every((field) => _columnMapping.containsKey(field));
  }

  Future<void> _importProducts() async {
    if (!_isRequiredFieldsMapped()) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Silakan mapping semua field yang diperlukan'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      final inventoryProvider =
          Provider.of<InventoryProvider>(context, listen: false);

      final result = await inventoryProvider.importProductsFromCSV(
        _selectedFile!,
        _columnMapping,
        skipDuplicates: _skipDuplicates,
      );

      if (mounted) {
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Import Berhasil'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Produk berhasil diimport: ${result['imported']}'),
                if (result['skipped'] > 0)
                  Text('Produk dilewat: ${result['skipped']}'),
                if (result['error_count'] > 0)
                  Text('Kesalahan: ${result['error_count']}'),
                if ((result['errors'] as List?)?.isNotEmpty ?? false) ...[
                  const SizedBox(height: 16),
                  const Text('Detail Kesalahan:',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  ...((result['errors'] as List?) ?? [])
                      .take(5)
                      .map((e) => Text('• $e'))
                ]
              ],
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.pop(context);
                  Navigator.pop(context);
                },
                child: const Text('Selesai'),
              ),
            ],
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Import gagal: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _downloadTemplate() async {
    try {
      setState(() => _isLoading = true);

      final inventoryProvider =
          Provider.of<InventoryProvider>(context, listen: false);
      final csvBytes = await inventoryProvider.getCSVTemplate();

      String savePath;

      if (Platform.isWindows) {
        final userProfile = Platform.environment['USERPROFILE'];
        if (userProfile == null || userProfile.isEmpty) {
          throw Exception('USERPROFILE not found');
        }

        final downloadsDir = Directory(path.join(userProfile, 'Downloads'));
        if (!downloadsDir.existsSync()) {
          downloadsDir.createSync(recursive: true);
        }

        savePath = path.join(downloadsDir.path, 'template_produk.csv');
      } else if (Platform.isAndroid) {
        const directory = '/storage/emulated/0/Download';
        savePath = '$directory/template_produk.csv';
      } else {
        final directory = await getApplicationDocumentsDirectory();
        savePath = path.join(directory.path, 'template_produk.csv');
      }

      final file = File(savePath);
      await file.writeAsBytes(csvBytes);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Template diunduh ke: $savePath'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Import Produk Massal'),
        centerTitle: true,
        elevation: 0,
        backgroundColor: isDark ? const Color(0xFF1f3a5f) : Colors.white,
        foregroundColor: isDark ? Colors.white : const Color(0xFF0f1c2e),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Step Indicator
            _buildStepIndicator(),
            const SizedBox(height: 32),

            // Content based on current step
            if (_currentStep == 0) _buildUploadStep(),
            if (_currentStep == 1) _buildPreviewStep(),
            if (_currentStep == 2) _buildMappingStep(),
            if (_currentStep == 3) _buildImportStep(),
          ],
        ),
      ),
    );
  }

  Widget _buildStepIndicator() {
    return Row(
      children: [
        _buildStepCircle(0, '1', 'Upload'),
        _buildStepLine(0),
        _buildStepCircle(1, '2', 'Preview'),
        _buildStepLine(1),
        _buildStepCircle(2, '3', 'Map'),
        _buildStepLine(2),
        _buildStepCircle(3, '4', 'Import'),
      ],
    );
  }

  Widget _buildStepCircle(int step, String number, String label) {
    final isActive = step <= _currentStep;
    final isDone = step < _currentStep;

    return Column(
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: isDone
                ? const Color(0xFF10b981)
                : isActive
                    ? const Color(0xFF4a90e2)
                    : const Color(0xFFE0E7F3),
          ),
          child: Center(
            child: isDone
                ? const Icon(Icons.check, color: Colors.white, size: 20)
                : Text(
                    number,
                    style: TextStyle(
                      color: isActive ? Colors.white : const Color(0xFF6b7280),
                      fontWeight: FontWeight.bold,
                    ),
                  ),
          ),
        ),
        const SizedBox(height: 8),
        Text(label, style: const TextStyle(fontSize: 10)),
      ],
    );
  }

  Widget _buildStepLine(int step) {
    final isActive = step < _currentStep;
    return Expanded(
      child: Container(
        height: 2,
        color: isActive ? const Color(0xFF10b981) : const Color(0xFFE0E7F3),
        margin: const EdgeInsets.symmetric(horizontal: 8),
      ),
    );
  }

  Widget _buildUploadStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Pilih File CSV Anda',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 12),
        Text(
          'Upload file CSV dengan data produk Anda. Anda dapat menggunakan template yang disediakan untuk memastikan format yang benar.',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: const Color(0xFF6b7280),
              ),
        ),
        const SizedBox(height: 32),

        // Download Template Button
        OutlinedButton.icon(
          onPressed: _downloadTemplate,
          icon: const Icon(Icons.download_rounded),
          label: const Text('Download Template'),
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 12),
          ),
        ),
        const SizedBox(height: 16),

        // Upload Button
        ElevatedButton.icon(
          onPressed: _isLoading ? null : _pickFile,
          icon: const Icon(Icons.upload_file_rounded),
          label: const Text('Pilih File CSV'),
          style: ElevatedButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 16),
            backgroundColor: const Color(0xFF4a90e2),
            foregroundColor: Colors.white,
          ),
        ),
        const SizedBox(height: 24),

        // Info Box
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFFF4F7FB),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: const Color(0xFFE0E7F3),
              width: 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: const [
              Text(
                '📋 Format CSV yang didukung:',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
              ),
              SizedBox(height: 8),
              Text(
                '• Kolom wajib: Nama Produk, Harga\n'
                '• Kolom opsional: Kategori, Unit, SKU, Stok, Stok Min\n'
                '• Format: UTF-8, delimiter koma (,)',
                style: TextStyle(fontSize: 12),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPreviewStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Preview Data',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 12),
        Text(
          'Periksa data Anda. Kami akan menampilkan 5 baris pertama untuk preview.',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: const Color(0xFF6b7280),
              ),
        ),
        const SizedBox(height: 24),

        // CSV Preview Table
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            columns: _csvHeaders
                .map((header) => DataColumn(label: Text(header)))
                .toList(),
            rows: _csvData
                .map((row) => DataRow(
                    cells: row.map((cell) => DataCell(Text(cell))).toList()))
                .toList(),
          ),
        ),
        const SizedBox(height: 32),

        // Navigation Buttons
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => setState(() => _currentStep = 0),
                child: const Text('Kembali'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: ElevatedButton(
                onPressed: () => setState(() => _currentStep = 2),
                child: const Text('Lanjut'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildMappingStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Map Kolom CSV',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 12),
        Text(
          'Pasangkan kolom file CSV Anda dengan field sistem kami.',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: const Color(0xFF6b7280),
              ),
        ),
        const SizedBox(height: 24),

        // Required Fields
        Text(
          'Field Wajib *',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 12),
        ..._requiredFields.entries.map(
            (entry) => _buildMappingDropdown(entry.key, entry.value, true)),

        const SizedBox(height: 24),

        // Optional Fields
        Text(
          'Field Opsional',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 12),
        ..._optionalFields.entries.map(
            (entry) => _buildMappingDropdown(entry.key, entry.value, false)),

        const SizedBox(height: 24),

        // Options
        CheckboxListTile(
          title: const Text('Lewati produk yang sudah ada'),
          subtitle: const Text('Produk dengan nama sama tidak akan diimport'),
          value: _skipDuplicates,
          onChanged: (value) => setState(() => _skipDuplicates = value ?? true),
        ),

        const SizedBox(height: 32),

        // Navigation Buttons
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => setState(() => _currentStep = 1),
                child: const Text('Kembali'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: ElevatedButton(
                onPressed: _isRequiredFieldsMapped()
                    ? () => setState(() => _currentStep = 3)
                    : null,
                child: const Text('Lanjut'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildMappingDropdown(
    String fieldKey,
    String fieldLabel,
    bool isRequired,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$fieldLabel${isRequired ? ' *' : ''}',
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            value: _columnMapping[fieldKey],
            isExpanded: true,
            decoration: InputDecoration(
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              hintText: 'Pilih kolom...',
            ),
            items: [
              if (!isRequired)
                const DropdownMenuItem(
                  value: null,
                  child: Text('- Tidak digunakan -'),
                ),
              ..._csvHeaders
                  .map((header) => DropdownMenuItem(
                        value: header,
                        child: Text(header),
                      ))
                  .toList(),
            ],
            onChanged: (value) {
              setState(() {
                if (value == null) {
                  _columnMapping.remove(fieldKey);
                } else {
                  _columnMapping[fieldKey] = value;
                }
              });
            },
          ),
        ],
      ),
    );
  }

  Widget _buildImportStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Siap untuk Import',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 12),
        Text(
          'Tinjau pengaturan dan klik tombol Import untuk memulai proses.',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: const Color(0xFF6b7280),
              ),
        ),
        const SizedBox(height: 24),

        // Summary
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFFF4F7FB),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: const Color(0xFFE0E7F3),
              width: 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Ringkasan Import:',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 12),
              _buildSummaryRow('File:', _selectedFile!.path.split('/').last),
              _buildSummaryRow('Kolom CSV:', '${_csvHeaders.length} kolom'),
              _buildSummaryRow('Baris Data:', '${_csvData.length}+ baris'),
              _buildSummaryRow(
                  'Lewati Duplikat:', _skipDuplicates ? 'Ya' : 'Tidak'),
            ],
          ),
        ),
        const SizedBox(height: 32),

        // Import Button
        ElevatedButton.icon(
          onPressed: _isLoading ? null : _importProducts,
          icon: _isLoading
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.check_circle_outline_rounded),
          label: Text(_isLoading ? 'Sedang Import...' : 'Import Sekarang'),
          style: ElevatedButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 16),
            backgroundColor: const Color(0xFF10b981),
            foregroundColor: Colors.white,
          ),
        ),
        const SizedBox(height: 12),

        // Back Button
        OutlinedButton(
          onPressed: _isLoading ? null : () => setState(() => _currentStep = 2),
          child: const Text('Kembali'),
        ),
      ],
    );
  }

  Widget _buildSummaryRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Color(0xFF6b7280))),
          Text(
            value,
            style: const TextStyle(fontWeight: FontWeight.w600),
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}
