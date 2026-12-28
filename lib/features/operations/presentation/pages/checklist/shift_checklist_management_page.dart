// ignore_for_file: deprecated_member_use
import 'package:material_ui/material_ui.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:asset_pulse_pro/core/constants/app_colors.dart';
import 'package:asset_pulse_pro/core/services/hierarchy_service.dart';
import 'package:asset_pulse_pro/core/widgets/pulse_loading.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'dart:ui' as ui;
import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/rendering.dart';
import 'package:file_picker/file_picker.dart';
import 'shift_checklist_config_page.dart';
import 'shift_checklist_presets.dart';

class ShiftChecklistManagementPage extends StatefulWidget {
  final String plantId;
  final String unitId;
  final bool isAdmin;
  final String userRole;
  final VoidCallback onBack;

  const ShiftChecklistManagementPage({
    super.key,
    required this.plantId,
    required this.unitId,
    required this.isAdmin,
    required this.userRole,
    required this.onBack,
  });

  @override
  State<ShiftChecklistManagementPage> createState() =>
      _ShiftChecklistManagementPageState();
}

class _ShiftChecklistManagementPageState
    extends State<ShiftChecklistManagementPage> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final ShiftChecklistPresetService _presetService =
      ShiftChecklistPresetService();
  final TextEditingController _searchController = TextEditingController();
  bool _isBusy = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _deleteChecklist(String id) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Theme.of(context).colorScheme.surface,
        title: const Text('Delete Checklist?'),
        content: const Text(
          'Are you sure you want to permanently delete this checklist configuration?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await _firestore.collection('custom_checklists').doc(id).delete();
    }
  }

  void _showHelpSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.78,
        maxChildSize: 0.94,
        minChildSize: 0.45,
        expand: false,
        builder: (_, controller) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.help_outline,
                      color: AppColors.primaryLight,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Shift Checklist Guide',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          'How to configure, import & share checklists across plants',
                          style: TextStyle(fontSize: 12, color: Colors.grey),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              const Divider(height: 22),
              Expanded(
                child: ListView(
                  controller: controller,
                  children: [
                    _helpCard(
                      icon: Icons.schedule,
                      color: Colors.cyanAccent,
                      title: 'Global Shift Timings',
                      body:
                          '• A-Shift (AS): 07:00 – 15:00\n• B-Shift (BS): 15:00 – 23:00\n• C-Shift (CS): 23:00 – 07:00\nShift dates between 00:00 and 06:59 automatically belong to the previous calendar day.',
                    ),
                    _helpCard(
                      icon: Icons.tune,
                      color: Colors.amberAccent,
                      title: 'Supported Field Types',
                      body:
                          '• Numeric: Shows live HEALTHY / WARNING / CRITICAL badges using Normal Range, Warn Min/Max, and Crit Min/Max.\n• Toggle: Tap chips (e.g. Running / Stopped, Star-Delta / VFD). Highlight abnormal options in amber (Check) or red (Alert).\n• Stepper (Qty): Quick − / + counters for tools & first aid counts.\n• Personnel: Dropdown linked to the Plant Personnel collection (SS, Shift Engineer, CR Engineer, Mech, Inst Tech).\n• Text: Notes, observations & final shift remarks.',
                    ),
                    _helpCard(
                      icon: Icons.visibility_outlined,
                      color: Colors.purpleAccent,
                      title: 'Conditional Visibility (e.g. VFD)',
                      body:
                          'Any field can be shown only when another field matches a specific value (e.g. show VFD Current, Frequency, RPM, Drive Temp & Fan Status only when Mode = VFD). Hidden fields are automatically skipped during validation and saving.',
                    ),
                    _helpCard(
                      icon: Icons.file_upload_outlined,
                      color: Colors.greenAccent,
                      title: 'JSON Import & Multi-Plant Reuse',
                      body:
                          'Use Export JSON to back up a unit\'s checklists, or Import JSON to load a complete checklist pack for another plant/unit.\n\nRe-importing with Overwrite enabled updates existing checklists with the same name without creating duplicates.\n\nSample files are stored in the project folder:\nChecklist Import Sample/',
                    ),
                    _helpCard(
                      icon: Icons.groups_outlined,
                      color: Colors.blueAccent,
                      title: 'Plant Personnel Directory',
                      body:
                          'Add non-registered staff once under Database Management → Plant Personnel (SS / CR / Mech / Inst). They automatically appear in checklist personnel dropdowns.',
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _helpCard({
    required IconData icon,
    required Color color,
    required String title,
    required String body,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.22)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13.5,
                    color: color,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  body,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Colors.white70,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _showQRCodeDialog(Map<String, dynamic> checklist) {
    final qrData = checklist['name'];
    final qrRepaintKey = GlobalKey();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Theme.of(context).colorScheme.surface,
        title: const Text('Equipment QR Code'),
        content: SizedBox(
          width: 250,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const Text(
                'Print & affix this QR directly onto the physical equipment.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 24),
              RepaintBoundary(
                key: qrRepaintKey,
                child: Container(
                  padding: const EdgeInsets.all(16),
                  color: Colors.white,
                  child: SizedBox(
                    width: 200,
                    height: 200,
                    child: QrImageView(
                      data: qrData,
                      version: QrVersions.auto,
                      size: 200.0,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                checklist['name'],
                style:
                    const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                textAlign: TextAlign.center,
              ),
              Text(
                'Plant: ${checklist['plantId']} • Unit: ${checklist['unitId']}',
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).textTheme.bodySmall?.color,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
            ),
            icon: const Icon(Icons.download, size: 16),
            label: const Text('Save QR'),
            onPressed: () => _downloadQRCode(qrRepaintKey, checklist['name']),
          ),
        ],
      ),
    );
  }

  Future<void> _downloadQRCode(
      GlobalKey repaintKey, String checklistName) async {
    try {
      final boundary = repaintKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) return;

      ui.Image image = await boundary.toImage(pixelRatio: 3.0);
      ByteData? byteData =
          await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) throw 'Failed to capture image';
      Uint8List pngBytes = byteData.buffer.asUint8List();

      final uri = await FilePicker.saveFile(
        dialogTitle: 'Save QR Code',
        fileName: '${checklistName.replaceAll(' ', '_')}_qr.png',
        bytes: pngBytes,
      );
      String? path = uri != null
          ? (uri.hasScheme && uri.scheme == 'file' ? uri.toFilePath() : uri.path)
          : null;

      if (path == null) {
        final dir = Directory('/storage/emulated/0/Download');
        if (await dir.exists()) {
          final filePath =
              '${dir.path}/${checklistName.replaceAll(' ', '_')}_qr.png';
          await File(filePath).writeAsBytes(pngBytes);
          path = filePath;
        }
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              path != null
                  ? 'QR Code downloaded to: $path'
                  : 'QR saved locally successfully!',
            ),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error downloading QR code: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  /// Export all checklists of current plant & unit to a JSON file
  Future<void> _exportChecklistsJson() async {
    try {
      final jsonStr = await _presetService.exportUnitChecklistsAsJson(
        plantId: widget.plantId,
        unitId: widget.unitId,
      );
      final bytes = Uint8List.fromList(utf8.encode(jsonStr));

      final uri = await FilePicker.saveFile(
        dialogTitle: 'Export Unit Checklists JSON',
        fileName: '${widget.plantId}_${widget.unitId}_checklists.json',
        bytes: bytes,
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              uri != null ? 'Exported checklists JSON!' : 'Export saved.',
            ),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error exporting: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  /// Import checklists from a JSON file (with overwrite choice)
  Future<void> _importChecklistsJson() async {
    try {
      final result = await FilePicker.pickFiles(type: FileType.any);
      if (result.isEmpty) return;

      final file = result.first;
      final fileBytes = await file.readAsBytes();
      final content = utf8.decode(fileBytes);

      if (!mounted) return;
      final overwrite = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: Theme.of(context).colorScheme.surface,
          title: const Text('Import Checklists JSON'),
          content: Text(
            'Import checklists from "${file.name}" into ${widget.plantId} • ${widget.unitId}.\n\nIf a checklist with the same name already exists, should it be updated?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            OutlinedButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Skip Existing'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Update / Overwrite'),
            ),
          ],
        ),
      );
      if (overwrite == null) return;

      setState(() => _isBusy = true);
      final count = await _presetService.importChecklistsFromJson(
        content,
        plantId: widget.plantId,
        unitId: widget.unitId,
        businessId: HierarchyService().currentBusinessId,
        overwrite: overwrite,
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              count > 0
                  ? 'Imported $count checklist${count == 1 ? '' : 's'} into ${widget.plantId} • ${widget.unitId}!'
                  : 'No new checklists imported (existing items skipped).',
            ),
            backgroundColor: count > 0 ? Colors.green : Colors.orange,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error importing JSON: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ─── Header (Lux Checklist Style) ──────────────────────────────
          Row(
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: widget.onBack,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Manage Shift Checklists',
                      style:
                          TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                    Text(
                      'Scope: ${widget.plantId}  •  ${widget.unitId}',
                      style: TextStyle(fontSize: 12, color: AppColors.primary),
                    ),
                  ],
                ),
              ),
              IconButton.filled(
                style: IconButton.styleFrom(backgroundColor: AppColors.primary),
                icon: const Icon(Icons.help_outline, color: Colors.white),
                tooltip: 'Checklist Setup Guide',
                onPressed: _showHelpSheet,
              ),
            ],
          ),
          const SizedBox(height: 14),

          // ─── Action Buttons (Lux Style: Add + Import JSON + Export) ────
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8)),
                  ),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text(
                    'Add Checklist',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                  onPressed: _isBusy
                      ? null
                      : () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => ShiftChecklistConfigPage(
                                plantId: widget.plantId,
                                unitId: widget.unitId,
                              ),
                            ),
                          ).then((value) {
                            if (value == true && mounted) {
                              setState(() {});
                            }
                          });
                        },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.blueAccent.withValues(alpha: 0.15),
                    foregroundColor: Colors.blueAccent,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8)),
                  ),
                  icon: _isBusy
                      ? const SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.blueAccent,
                          ),
                        )
                      : const Icon(Icons.file_upload, size: 18),
                  label: const Text(
                    'Import JSON',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                  onPressed: _isBusy ? null : _importChecklistsJson,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // ─── Search + Export JSON Row ──────────────────────────────────
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchController,
                  decoration: InputDecoration(
                    hintText: 'Search configured checklists...',
                    prefixIcon: const Icon(Icons.search, size: 20),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10)),
                    contentPadding: const EdgeInsets.symmetric(vertical: 0),
                    isDense: true,
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  side: BorderSide(
                      color: Colors.greenAccent.withValues(alpha: 0.45)),
                  padding:
                      const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
                icon: const Icon(Icons.download,
                    size: 16, color: Colors.greenAccent),
                label: const Text(
                  'Export',
                  style: TextStyle(fontSize: 12, color: Colors.greenAccent),
                ),
                onPressed: _exportChecklistsJson,
              ),
            ],
          ),
          const Divider(height: 24),

          // ─── Streamed Checklist List ───────────────────────────────────
          StreamBuilder<QuerySnapshot>(
            stream: _firestore
                .collection('custom_checklists')
                .where('plantId', isEqualTo: widget.plantId)
                .where('unitId', isEqualTo: widget.unitId)
                .snapshots(),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: PulseLoading());
              }

              final query = _searchController.text.trim().toLowerCase();
              final docs = (snapshot.hasData ? snapshot.data!.docs : [])
                  .where((doc) {
                if (query.isEmpty) return true;
                final data = doc.data() as Map<String, dynamic>;
                final name = (data['name'] ?? '').toString().toLowerCase();
                final cat = (data['category'] ?? '').toString().toLowerCase();
                final type = (data['checklistTypeKey'] ?? '')
                    .toString()
                    .toLowerCase();
                return name.contains(query) ||
                    cat.contains(query) ||
                    type.contains(query);
              }).toList()
                ..sort((a, b) {
                  final da = a.data() as Map<String, dynamic>;
                  final db = b.data() as Map<String, dynamic>;
                  final ao = (da['sortOrder'] as num?)?.toInt() ?? 9999;
                  final bo = (db['sortOrder'] as num?)?.toInt() ?? 9999;
                  if (ao != bo) return ao.compareTo(bo);
                  return (da['name'] ?? '')
                      .toString()
                      .toLowerCase()
                      .compareTo((db['name'] ?? '').toString().toLowerCase());
                });

              if (docs.isEmpty) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 36),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.checklist_rtl_outlined,
                            size: 48, color: Colors.grey.shade600),
                        const SizedBox(height: 12),
                        const Text(
                          'No Checklists Configured',
                          style: TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 16),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Tap "Add Checklist" to create one manually,\nor "Import JSON" to load a checklist pack.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.grey, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                );
              }

              return ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: docs.length,
                itemBuilder: (context, index) {
                  final checklist = docs[index].data() as Map<String, dynamic>;
                  final isGeofenced = checklist['isLocationRequired'] == true;
                  final fieldCount =
                      (checklist['fields'] as List? ?? []).length;
                  final typeKey = checklist['checklistTypeKey'] ??
                      checklist['type'] ??
                      'custom';

                  final typeMatch = kChecklistTypes.firstWhere(
                    (t) => t['value'] == typeKey,
                    orElse: () => {'label': typeKey, 'color': 0xFF6B7280},
                  );
                  final typeColor =
                      Color(typeMatch['color'] as int? ?? 0xFF6B7280);

                  return Card(
                    margin: const EdgeInsets.only(bottom: 12),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              CircleAvatar(
                                radius: 16,
                                backgroundColor:
                                    typeColor.withValues(alpha: 0.18),
                                child: Icon(Icons.fact_check,
                                    size: 16, color: typeColor),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      checklist['name'] ?? 'Untitled Checklist',
                                      style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 14),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      typeMatch['label'] as String? ?? typeKey,
                                      style: TextStyle(
                                          fontSize: 11,
                                          color: typeColor,
                                          fontWeight: FontWeight.w600),
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: isGeofenced
                                      ? Colors.green.withValues(alpha: 0.15)
                                      : Colors.grey.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: isGeofenced
                                        ? Colors.green.withValues(alpha: 0.3)
                                        : Colors.grey.withValues(alpha: 0.3),
                                  ),
                                ),
                                child: Text(
                                  isGeofenced ? 'GPS Active' : 'No Geofence',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: isGeofenced
                                        ? Colors.greenAccent
                                        : Colors.grey,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const Divider(height: 16),
                          Row(
                            children: [
                              Icon(Icons.list_alt,
                                  size: 13, color: Colors.grey.shade500),
                              const SizedBox(width: 4),
                              Text(
                                '$fieldCount field${fieldCount == 1 ? '' : 's'} configured',
                                style: const TextStyle(
                                    fontSize: 11, color: Colors.grey),
                              ),
                              if (isGeofenced) ...[
                                const SizedBox(width: 12),
                                Icon(Icons.gps_fixed,
                                    size: 13, color: Colors.grey.shade500),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    'Lat: ${(checklist['latitude'] as num?)?.toStringAsFixed(4) ?? 'N/A'}, Lng: ${(checklist['longitude'] as num?)?.toStringAsFixed(4) ?? 'N/A'}',
                                    style: const TextStyle(
                                        fontSize: 11, color: Colors.grey),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  side: BorderSide(
                                      color: Colors.blueAccent
                                          .withValues(alpha: 0.5)),
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 4),
                                  shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(8)),
                                ),
                                icon: const Icon(Icons.qr_code_2,
                                    color: Colors.blueAccent, size: 15),
                                label: const Text('QR',
                                    style: TextStyle(
                                        fontSize: 11,
                                        color: Colors.blueAccent)),
                                onPressed: () => _showQRCodeDialog(checklist),
                              ),
                              if (widget.isAdmin) ...[
                                const SizedBox(width: 8),
                                OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    side: BorderSide(
                                        color: Colors.green
                                            .withValues(alpha: 0.5)),
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 10, vertical: 4),
                                    shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(8)),
                                  ),
                                  icon: const Icon(Icons.edit_outlined,
                                      color: Colors.greenAccent, size: 15),
                                  label: const Text('Edit',
                                      style: TextStyle(
                                          fontSize: 11,
                                          color: Colors.greenAccent)),
                                  onPressed: () {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) =>
                                            ShiftChecklistConfigPage(
                                          plantId: widget.plantId,
                                          unitId: widget.unitId,
                                          existingChecklist: checklist,
                                        ),
                                      ),
                                    ).then((value) {
                                      if (value == true && mounted) {
                                        setState(() {});
                                      }
                                    });
                                  },
                                ),
                                const SizedBox(width: 8),
                                OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    side: BorderSide(
                                        color: Colors.redAccent
                                            .withValues(alpha: 0.5)),
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 10, vertical: 4),
                                    shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(8)),
                                  ),
                                  icon: const Icon(Icons.delete_outline,
                                      color: Colors.redAccent, size: 15),
                                  label: const Text('Delete',
                                      style: TextStyle(
                                          fontSize: 11,
                                          color: Colors.redAccent)),
                                  onPressed: () =>
                                      _deleteChecklist(checklist['id']),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ],
      ),
    );
  }
}
