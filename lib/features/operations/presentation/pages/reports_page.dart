import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:excel/excel.dart' hide Border;
import 'package:flutter_animate/flutter_animate.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_file/open_file.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/services/auth_service.dart';
import '../../../../core/services/firestore_service.dart';
import '../../../../core/services/hierarchy_service.dart';
import '../../../../core/utils/file_download_helper.dart';
import '../../../../core/utils/permission_helper.dart';
import '../../../../core/widgets/animated_gradient_background.dart';
import '../../../../core/widgets/glass_container.dart';
import '../../../../core/widgets/pulse_loading.dart';
import '../../../assets/data/models/asset_model.dart';
import '../../../assets/data/models/fault_log_model.dart';
import '../../../home/presentation/widgets/custom_app_bar.dart';
import '../../../log_data/data/models/general_work_log_model.dart';

class ReportsPage extends StatefulWidget {
  const ReportsPage({super.key});

  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirestoreService _firestoreService = FirestoreService();

  List<String> _plants = [];
  List<String> _units = [];
  String? _selectedPlant;
  String? _selectedUnit;
  bool _isPlantLocked = false;
  bool _isUnitLocked = false;
  bool _isLoadingScope = true;
  String? _busyReportId;

  DateTimeRange? _dateRange;

  @override
  void initState() {
    super.initState();
    _loadScope();
  }

  Future<void> _loadScope() async {
    setState(() => _isLoadingScope = true);
    final user = AuthService().currentUser;
    if (user == null) {
      if (mounted) setState(() => _isLoadingScope = false);
      return;
    }
    final profile = await _firestoreService.getUserProfile(user.uid);
    if (profile != null) {
      await HierarchyService().init(businessId: profile['businessId'] as String? ?? 'VISL');
      final scope = PermissionHelper.resolveUserScope(profile);
      _isPlantLocked = scope.isPlantLocked;
      _isUnitLocked = scope.isUnitLocked;
      _plants = scope.getAvailablePlants();
      _selectedPlant = scope.getInitialPlant(_plants);
      if (_selectedPlant != null) {
        _units = scope.getAvailableUnits(_selectedPlant!);
        _selectedUnit = scope.getInitialUnit(_units);
        if (_selectedUnit != null && !_units.contains(_selectedUnit)) {
          _selectedUnit = _units.isNotEmpty ? _units.first : null;
        }
      }
    }
    if (mounted) setState(() => _isLoadingScope = false);
  }

  void _updateUnitList() {
    if (_selectedPlant == null) {
      _units = [];
      _selectedUnit = null;
    } else {
      _units = HierarchyService().getUnitsForPlant(_selectedPlant!);
      if (!_units.contains(_selectedUnit)) {
        _selectedUnit = _units.isNotEmpty ? _units.first : null;
      }
    }
  }

  String get _scopeTag => '${_selectedPlant ?? 'ALL'}_${_selectedUnit ?? 'ALL'}';
  String get _dateTag => _dateRange == null
      ? 'All_Dates'
      : '${DateFormat('yyyyMMdd').format(_dateRange!.start)}_${DateFormat('yyyyMMdd').format(_dateRange!.end)}';

  bool _inDateRange(DateTime dt) {
    if (_dateRange == null) return true;
    final day = DateTime(dt.year, dt.month, dt.day);
    final start = DateTime(_dateRange!.start.year, _dateRange!.start.month, _dateRange!.start.day);
    final end = DateTime(_dateRange!.end.year, _dateRange!.end.month, _dateRange!.end.day);
    return !day.isBefore(start) && !day.isAfter(end);
  }

  bool _matchesScope(String? plantId, String? unitId, String docId) {
    final p = (_selectedPlant ?? '').toUpperCase();
    final u = (_selectedUnit ?? '').toUpperCase();
    final prefix = (p.isNotEmpty && u.isNotEmpty) ? '$p-$u-' : '';
    if (p.isNotEmpty && p != 'ALL') {
      final matchesP = (plantId ?? '').toUpperCase() == p || (prefix.isNotEmpty && docId.toUpperCase().startsWith(prefix));
      if (!matchesP) return false;
    }
    if (u.isNotEmpty && u != 'ALL') {
      final matchesU = (unitId ?? '').toUpperCase() == u || (prefix.isNotEmpty && docId.toUpperCase().startsWith(prefix));
      if (!matchesU) return false;
    }
    return true;
  }

  void _showFeedback(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? AppColors.error : AppColors.success,
        duration: const Duration(seconds: 4),
      ),
    );
  }

  void _showExportSuccessDialog(String? path, String fileName) {
    if (!mounted) return;
    if (path == null || path.isEmpty) {
      _showFeedback('$fileName downloaded.');
      return;
    }

    final isPublic = path.contains('/storage/emulated/0/Download/Assetpulse-pro');
    final locationMsg = isPublic
        ? 'Saved to Internal Storage:\nDownload/Assetpulse-pro/$fileName'
        : 'Saved to:\n$path';

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(ctx).colorScheme.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.file_download_done, color: Colors.greenAccent, size: 24),
            SizedBox(width: 10),
            Expanded(child: Text('Report Exported', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold))),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(locationMsg, style: const TextStyle(fontSize: 12, color: Colors.white70, height: 1.4)),
            const SizedBox(height: 12),
            const Text('Would you like to open or share this report?', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close', style: TextStyle(color: Colors.grey)),
          ),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
            icon: const Icon(Icons.share, size: 15),
            label: const Text('Share', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold)),
            onPressed: () async {
              Navigator.pop(ctx);
              await SharePlus.instance.share(
                ShareParams(files: [XFile(path)], text: 'AssetPulse Pro Report: $fileName'),
              );
            },
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            icon: const Icon(Icons.open_in_new, size: 15),
            label: const Text('Open', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold)),
            onPressed: () async {
              final messenger = ScaffoldMessenger.of(context);
              Navigator.pop(ctx);
              final res = await OpenFile.open(path);
              if (res.type != ResultType.done) {
                messenger.showSnackBar(
                  SnackBar(content: Text('Could not open file: ${res.message}')),
                );
              }
            },
          ),
        ],
      ),
    );
  }

  Future<void> _runExport(String id, Future<void> Function() task) async {
    setState(() => _busyReportId = id);
    try {
      await task();
    } catch (e) {
      _showFeedback('Export failed: $e', isError: true);
    } finally {
      if (mounted) setState(() => _busyReportId = null);
    }
  }

  // ==================== 1. FAULT LOGS ====================
  Future<List<FaultLogModel>> _fetchFaultLogs() async {
    final snap = await _db.collection('fault_logs').get();
    return snap.docs
        .map((d) => FaultLogModel.fromMap(d.data(), d.id))
        .where((l) => _matchesScope(l.plantId, l.unitId, l.id) && _inDateRange(l.effectiveShiftDate))
        .toList()
      ..sort((a, b) => b.effectiveShiftDate.compareTo(a.effectiveShiftDate));
  }

  Future<void> _exportFaultLogsExcel() async {
    final logs = await _fetchFaultLogs();
    if (logs.isEmpty) {
      _showFeedback('No fault logs found for the selected scope & dates.', isError: true);
      return;
    }
    final excel = Excel.createExcel();
    final def = excel.getDefaultSheet();
    if (def != null) excel.rename(def, 'Fault_Logs');
    final sheet = excel['Fault_Logs'];
    sheet.appendRow([
      'ID', 'Shift Date', 'Shift', 'Plant', 'Unit', 'Equipment', 'Sub-Asset',
      'Category', 'Priority', 'Status', 'Pending Reason', 'Downtime (min)',
      'Fault / Cause', 'ODC Summary', 'Action Taken', 'Engineers', 'Technicians',
    ].map(TextCellValue.new).toList());

    for (final l in logs) {
      sheet.appendRow([
        l.id,
        l.shiftDate ?? WorkShiftHelper.formatShiftDate(l.effectiveShiftDate),
        l.shift.name.toUpperCase(),
        l.plantId ?? '',
        l.unitId ?? '',
        l.equipmentName?.isNotEmpty == true ? l.equipmentName! : l.masterEquipmentId,
        l.assetId ?? '',
        l.category.name.toUpperCase(),
        l.priority.name.toUpperCase(),
        l.status.name.toUpperCase(),
        l.status == FaultStatus.pending && l.pendingReason != PendingReason.none ? l.pendingReason.label : '',
        (l.effectiveDowntimeMinutes ?? '').toString(),
        l.cause,
        l.odc,
        l.actionTaken,
        l.assignedEngineers.join(', '),
        l.assignedTechnicians.join(', '),
      ].map(TextCellValue.new).toList());
    }
    final bytes = excel.save();
    if (bytes != null) {
      final fileName = 'AssetPulse_FaultLogs_${_scopeTag}_$_dateTag.xlsx';
      final path = await downloadFile(bytes, fileName);
      _showExportSuccessDialog(path, fileName);
    }
  }

  Future<void> _exportFaultLogsPdf() async {
    final logs = await _fetchFaultLogs();
    if (logs.isEmpty) {
      _showFeedback('No fault logs found for the selected scope & dates.', isError: true);
      return;
    }
    final totalDt = logs.map((l) => l.effectiveDowntimeMinutes ?? 0).fold<int>(0, (a, b) => a + b);
    final openCount = logs.where((l) => l.status == FaultStatus.pending).length;

    final doc = pw.Document();
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4.landscape,
        build: (_) => [
          pw.Text('AssetPulse Pro - Fault Logs Report', style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 4),
          pw.Text('Scope: ${_selectedPlant ?? 'ALL'} / ${_selectedUnit ?? 'ALL'}   |   Total: ${logs.length}   |   Open: $openCount   |   Total Downtime: $totalDt min'),
          pw.SizedBox(height: 12),
          pw.TableHelper.fromTextArray(
            headerStyle: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: PdfColors.white),
            headerDecoration: const pw.BoxDecoration(color: PdfColors.blueGrey900),
            cellStyle: const pw.TextStyle(fontSize: 7.5),
            headers: ['Date', 'Shift', 'Equipment', 'Discipline', 'Priority', 'Status', 'Delay', 'DT(m)', 'Cause / Problem', 'Action Taken'],
            data: logs.take(300).map((l) => [
              l.shiftDate ?? WorkShiftHelper.formatShiftDate(l.effectiveShiftDate),
              l.shift.name.toUpperCase(),
              l.equipmentName?.isNotEmpty == true ? l.equipmentName! : l.masterEquipmentId,
              l.category.name.toUpperCase(),
              l.priority.name.toUpperCase(),
              l.status.name.toUpperCase(),
              l.status == FaultStatus.pending && l.pendingReason != PendingReason.none ? l.pendingReason.label : '-',
              '${l.effectiveDowntimeMinutes ?? 0}',
              l.cause,
              l.actionTaken,
            ]).toList(),
          ),
        ],
      ),
    );
    final bytes = await doc.save();
    final fileName = 'AssetPulse_FaultLogs_${_scopeTag}_$_dateTag.pdf';
    final path = await downloadFile(bytes, fileName);
    _showExportSuccessDialog(path, fileName);
  }

  // ==================== 2. GENERAL WORK LOGS ====================
  Future<List<GeneralWorkLogModel>> _fetchGenLogs() async {
    final snap = await _db.collection('general_work_logs').get();
    return snap.docs
        .map((d) => GeneralWorkLogModel.fromMap(d.data(), d.id))
        .where((l) => _matchesScope(l.plantId, l.unitId, l.id) && _inDateRange(l.date))
        .toList()
      ..sort((a, b) => b.date.compareTo(a.date));
  }

  Future<void> _exportGenLogsExcel() async {
    final logs = await _fetchGenLogs();
    if (logs.isEmpty) {
      _showFeedback('No general work logs found for the selected scope & dates.', isError: true);
      return;
    }
    final excel = Excel.createExcel();
    final def = excel.getDefaultSheet();
    if (def != null) excel.rename(def, 'General_Work_Logs');
    final sheet = excel['General_Work_Logs'];
    sheet.appendRow([
      'Date', 'Shift', 'Plant', 'Unit', 'Equipment / Area', 'Category',
      'Tasks Completed', 'Pending Follow-Up', 'Status', 'Engineers', 'Workmen',
    ].map(TextCellValue.new).toList());

    for (final l in logs) {
      final dateStr = DateFormat('yyyy-MM-dd').format(l.date);
      for (final b in l.equipmentWorks) {
        sheet.appendRow([
          dateStr,
          l.shift.name.toUpperCase(),
          l.plantId ?? '',
          l.unitId ?? '',
          b.equipmentName,
          b.category,
          b.tasks.join(' | '),
          b.pendingFollowUp ?? '',
          b.status.toUpperCase(),
          l.engineerNames.join(', '),
          l.workmenNames.join(', '),
        ].map(TextCellValue.new).toList());
      }
    }
    final bytes = excel.save();
    if (bytes != null) {
      final fileName = 'AssetPulse_ShiftWork_${_scopeTag}_$_dateTag.xlsx';
      final path = await downloadFile(bytes, fileName);
      _showExportSuccessDialog(path, fileName);
    }
  }

  Future<void> _exportGenLogsPdf() async {
    final logs = await _fetchGenLogs();
    if (logs.isEmpty) {
      _showFeedback('No general work logs found for the selected scope & dates.', isError: true);
      return;
    }
    final doc = pw.Document();
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4.landscape,
        build: (_) => [
          pw.Text('AssetPulse Pro - General Work / Shift Handover Report', style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 4),
          pw.Text('Scope: ${_selectedPlant ?? 'ALL'} / ${_selectedUnit ?? 'ALL'}   |   Logs: ${logs.length}'),
          pw.SizedBox(height: 12),
          pw.TableHelper.fromTextArray(
            headerStyle: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: PdfColors.white),
            headerDecoration: const pw.BoxDecoration(color: PdfColors.teal800),
            cellStyle: const pw.TextStyle(fontSize: 7.5),
            headers: ['Date', 'Shift', 'Equipment / Area', 'Category', 'Tasks', 'Pending Follow-Up', 'Team'],
            data: logs.expand((l) => l.equipmentWorks.map((b) => [
              DateFormat('yyyy-MM-dd').format(l.date),
              l.shift.name.toUpperCase(),
              b.equipmentName,
              b.category,
              b.tasks.map((t) => '- $t').join('\n'),
              b.pendingFollowUp ?? '-',
              l.engineerNames.join(', '),
            ])).take(300).toList(),
          ),
        ],
      ),
    );
    final bytes = await doc.save();
    final fileName = 'AssetPulse_ShiftWork_${_scopeTag}_$_dateTag.pdf';
    final path = await downloadFile(bytes, fileName);
    _showExportSuccessDialog(path, fileName);
  }

  // ==================== 3. ASSET REGISTER ====================
  Future<List<AssetModel>> _fetchAssets() async {
    final snap = await _db.collection('assets').get();
    return snap.docs
        .map((d) => AssetModel.fromMap(d.data(), d.id))
        .where((a) => _matchesScope(null, null, a.id))
        .toList()
      ..sort((a, b) => a.tagNo.compareTo(b.tagNo));
  }

  Future<void> _exportAssetsExcel() async {
    final assets = await _fetchAssets();
    if (assets.isEmpty) {
      _showFeedback('No assets found for the selected scope.', isError: true);
      return;
    }
    final excel = Excel.createExcel();
    final def = excel.getDefaultSheet();
    if (def != null) excel.rename(def, 'Asset_Register');
    final sheet = excel['Asset_Register'];
    sheet.appendRow([
      'Tag No', 'Name', 'Type', 'Status', 'Parent Equipment', 'Make', 'Model', 'Serial No', 'Critical', 'Summary',
    ].map(TextCellValue.new).toList());
    for (final a in assets) {
      sheet.appendRow([
        a.tagNo, a.displayName, a.type.name.toUpperCase(), a.status.name.toUpperCase(),
        a.masterEquipmentId, a.make, a.model, a.serialNo, a.isCritical ? 'YES' : 'NO', a.technicalSummary,
      ].map(TextCellValue.new).toList());
    }
    final bytes = excel.save();
    if (bytes != null) {
      final fileName = 'AssetPulse_Assets_$_scopeTag.xlsx';
      final path = await downloadFile(bytes, fileName);
      _showExportSuccessDialog(path, fileName);
    }
  }

  Future<void> _exportAssetsPdf() async {
    final assets = await _fetchAssets();
    if (assets.isEmpty) {
      _showFeedback('No assets found for the selected scope.', isError: true);
      return;
    }
    final doc = pw.Document();
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4.landscape,
        build: (_) => [
          pw.Text('AssetPulse Pro - Asset Register', style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 4),
          pw.Text('Scope: ${_selectedPlant ?? 'ALL'} / ${_selectedUnit ?? 'ALL'}   |   Total Assets: ${assets.length}'),
          pw.SizedBox(height: 12),
          pw.TableHelper.fromTextArray(
            headerStyle: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: PdfColors.white),
            headerDecoration: const pw.BoxDecoration(color: PdfColors.indigo800),
            cellStyle: const pw.TextStyle(fontSize: 7.5),
            headers: ['Tag No', 'Name', 'Type', 'Status', 'Parent Equipment', 'Make / Model', 'Critical'],
            data: assets.take(400).map((a) => [
              a.tagNo, a.displayName, a.type.name.toUpperCase(), a.status.name.toUpperCase(),
              a.masterEquipmentId, '${a.make} ${a.model}'.trim(), a.isCritical ? 'YES' : 'NO',
            ]).toList(),
          ),
        ],
      ),
    );
    final bytes = await doc.save();
    final fileName = 'AssetPulse_Assets_$_scopeTag.pdf';
    final path = await downloadFile(bytes, fileName);
    _showExportSuccessDialog(path, fileName);
  }

  // ==================== 4. MASTER HIERARCHY & CATALOGS ====================
  Future<void> _exportHierarchyExcel() async {
    final excel = Excel.createExcel();
    final def = excel.getDefaultSheet();
    final collections = <String, String>{
      'locations': 'Physical Areas',
      'panel_rooms': 'Panel Rooms',
      'panels': 'Panels',
      'feeders': 'Feeders',
      'transformers': 'Transformers',
      'master_equipments': 'Master Equipment',
    };
    bool renamed = false;

    for (final entry in collections.entries) {
      final snap = await _db.collection(entry.key).get();
      final docs = snap.docs
          .where((d) => _matchesScope(d.data()['plantId']?.toString(), d.data()['unitId']?.toString(), d.id))
          .toList();
      if (!renamed && def != null) {
        excel.rename(def, entry.value);
        renamed = true;
      }
      final sheet = excel[entry.value];
      sheet.appendRow(['id', 'name', 'type', 'locationId', 'panelRoomId', 'panelId', 'feederId', 'description'].map(TextCellValue.new).toList());
      for (final d in docs) {
        final m = d.data();
        sheet.appendRow([
          d.id,
          (m['name'] ?? '').toString(),
          (m['type'] ?? m['windingType'] ?? '').toString(),
          (m['locationId'] ?? '').toString(),
          (m['panelRoomId'] ?? '').toString(),
          (m['panelId'] ?? '').toString(),
          (m['feederId'] ?? m['primarySourceFeederId'] ?? '').toString(),
          (m['description'] ?? '').toString(),
        ].map(TextCellValue.new).toList());
      }
    }

    final bytes = excel.save();
    if (bytes != null) {
      final fileName = 'AssetPulse_Hierarchy_$_scopeTag.xlsx';
      final path = await downloadFile(bytes, fileName);
      _showExportSuccessDialog(path, fileName);
    }
  }

  Future<void> _exportCatalogExcel() async {
    final excel = Excel.createExcel();
    final def = excel.getDefaultSheet();
    if (def != null) excel.rename(def, 'Fault_Types');
    final ftSheet = excel['Fault_Types'];
    ftSheet.appendRow(['Code', 'Name', 'Discipline', 'Equipment', 'Severity', 'SLA (h)', 'Action'].map(TextCellValue.new).toList());
    final fts = await _db.collection('fault_types').get();
    for (final d in fts.docs) {
      final m = d.data();
      ftSheet.appendRow([
        (m['faultCode'] ?? m['Fault_Code'] ?? d.id).toString(),
        (m['name'] ?? m['Fault_Name'] ?? '').toString(),
        (m['discipline'] ?? m['Discipline'] ?? m['category'] ?? '').toString(),
        (m['targetEquipment'] ?? m['Target_Equipment'] ?? '').toString(),
        (m['severity'] ?? m['Default_Severity'] ?? '').toString(),
        (m['targetSlaHours'] ?? m['Target_SLA_Hours'] ?? '').toString(),
        (m['correctiveAction'] ?? m['Corrective_Action'] ?? '').toString(),
      ].map(TextCellValue.new).toList());
    }

    final odcSheet = excel['ODC_Causes'];
    odcSheet.appendRow(['ID', 'Discipline', 'Category', 'Object Part', 'Damage Mode', 'Root Cause', 'ISO Code', 'Severity', 'Action'].map(TextCellValue.new).toList());
    final odcs = await _db.collection('odc').get();
    for (final d in odcs.docs) {
      final m = d.data();
      odcSheet.appendRow([
        (m['odcId'] ?? m['ODC_ID'] ?? d.id).toString(),
        (m['discipline'] ?? m['Discipline'] ?? '').toString(),
        (m['equipmentCategory'] ?? m['Equipment_Category'] ?? '').toString(),
        (m['objectPart'] ?? m['Object_Part'] ?? '').toString(),
        (m['damageMode'] ?? m['Damage_Mode'] ?? m['damage'] ?? '').toString(),
        (m['rootCause'] ?? m['Root_Cause'] ?? m['cause'] ?? '').toString(),
        (m['isoCode'] ?? m['ISO_14224_Code'] ?? '').toString(),
        (m['severity'] ?? m['Severity'] ?? '').toString(),
        (m['recommendedAction'] ?? m['Recommended_Action'] ?? '').toString(),
      ].map(TextCellValue.new).toList());
    }

    final bytes = excel.save();
    if (bytes != null) {
      final fileName = 'AssetPulse_FaultTypes_ODC_Catalog.xlsx';
      final path = await downloadFile(bytes, fileName);
      _showExportSuccessDialog(path, fileName);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rangeLabel = _dateRange == null
        ? 'All Dates'
        : '${DateFormat('dd MMM yyyy').format(_dateRange!.start)} – ${DateFormat('dd MMM yyyy').format(_dateRange!.end)}';

    return Scaffold(
      extendBodyBehindAppBar: false,
      appBar: const CustomAppBar(title: 'Reports & Exports'),
      body: AnimatedGradientBackground(
        child: _isLoadingScope
            ? const Center(child: PulseLoading(size: 40))
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
                children: [
                  // Scope & Date Filter Bar
                  GlassContainer(
                    borderRadius: 16,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: DropdownButtonFormField<String>(
                                  key: ValueKey('rpt_p_${_selectedPlant ?? ''}'),
                                  initialValue: _plants.contains(_selectedPlant) ? _selectedPlant : null,
                                  isExpanded: true,
                                  decoration: const InputDecoration(labelText: 'Plant', border: InputBorder.none, isDense: true),
                                  items: _plants.map((e) => DropdownMenuItem(value: e, child: Text(e, style: const TextStyle(fontWeight: FontWeight.bold)))).toList(),
                                  onChanged: _isPlantLocked
                                      ? null
                                      : (val) => setState(() {
                                            _selectedPlant = val;
                                            _updateUnitList();
                                          }),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: DropdownButtonFormField<String>(
                                  key: ValueKey('rpt_u_${_selectedPlant ?? ''}_${_selectedUnit ?? ''}'),
                                  initialValue: _units.contains(_selectedUnit) ? _selectedUnit : null,
                                  isExpanded: true,
                                  decoration: const InputDecoration(labelText: 'Unit', border: InputBorder.none, isDense: true),
                                  items: _units.map((e) => DropdownMenuItem(value: e, child: Text(e, style: const TextStyle(fontWeight: FontWeight.bold)))).toList(),
                                  onChanged: _isUnitLocked ? null : (val) => setState(() => _selectedUnit = val),
                                ),
                              ),
                            ],
                          ),
                          const Divider(height: 12),
                          Row(
                            children: [
                              const Icon(Icons.date_range_rounded, size: 17, color: AppColors.accent),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  rangeLabel,
                                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                                ),
                              ),
                              if (_dateRange != null)
                                IconButton(
                                  icon: const Icon(Icons.clear, size: 16),
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () => setState(() => _dateRange = null),
                                ),
                              TextButton(
                                onPressed: () async {
                                  final picked = await showDateRangePicker(
                                    context: context,
                                    firstDate: DateTime(2020),
                                    lastDate: DateTime.now().add(const Duration(days: 1)),
                                    initialDateRange: _dateRange,
                                  );
                                  if (picked != null) setState(() => _dateRange = picked);
                                },
                                child: const Text('Select Dates'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ).animate().fadeIn(duration: 240.ms).slideY(begin: 0.04, end: 0),

                  const SizedBox(height: 14),
                  _buildReportCard(
                    id: 'faults',
                    title: 'Fault Logs Report',
                    subtitle: 'Breakdowns, shift date, priority, pending reasons, ODC, downtime & MTTR',
                    icon: Icons.report_problem_rounded,
                    color: Colors.redAccent,
                    onExcel: () => _runExport('faults_xls', _exportFaultLogsExcel),
                    onPdf: () => _runExport('faults_pdf', _exportFaultLogsPdf),
                  ),
                  _buildReportCard(
                    id: 'gen',
                    title: 'General Work / Shift Handover Report',
                    subtitle: 'Multi-equipment tasks, pending follow-ups, engineers & workmen',
                    icon: Icons.engineering_rounded,
                    color: Colors.tealAccent,
                    onExcel: () => _runExport('gen_xls', _exportGenLogsExcel),
                    onPdf: () => _runExport('gen_pdf', _exportGenLogsPdf),
                  ),
                  _buildReportCard(
                    id: 'assets',
                    title: 'Asset Register Report',
                    subtitle: 'Motors, Gearboxes, Pumps, Brakes & Actuators with technical specs',
                    icon: Icons.precision_manufacturing_rounded,
                    color: Colors.indigoAccent,
                    onExcel: () => _runExport('assets_xls', _exportAssetsExcel),
                    onPdf: () => _runExport('assets_pdf', _exportAssetsPdf),
                  ),
                  _buildReportCard(
                    id: 'hierarchy',
                    title: 'Master Hierarchy Export',
                    subtitle: '6-sheet workbook: Areas, Rooms, Panels, Feeders, Transformers & Equipment',
                    icon: Icons.account_tree_rounded,
                    color: Colors.cyanAccent,
                    onExcel: () => _runExport('hierarchy_xls', _exportHierarchyExcel),
                  ),
                  _buildReportCard(
                    id: 'catalog',
                    title: 'Fault Types & ODC Catalog',
                    subtitle: 'ISO 14224 codes, severity, SLA targets and recommended actions',
                    icon: Icons.menu_book_rounded,
                    color: Colors.amberAccent,
                    onExcel: () => _runExport('catalog_xls', _exportCatalogExcel),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _buildReportCard({
    required String id,
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
    required VoidCallback onExcel,
    VoidCallback? onPdf,
  }) {
    final busyXls = _busyReportId == '${id}_xls';
    final busyPdf = _busyReportId == '${id}_pdf';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      child: GlassContainer(
        borderRadius: 16,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(icon, color: color, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 2),
                        Text(subtitle, style: const TextStyle(fontSize: 11.5, color: Colors.grey)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: _busyReportId != null ? null : onExcel,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green.shade700,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      icon: busyXls ? const PulseLoading(size: 16, color: Colors.white) : const Icon(Icons.table_chart_rounded, size: 17),
                      label: const Text('Excel (.xlsx)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                    ),
                  ),
                  if (onPdf != null) ...[
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: _busyReportId != null ? null : onPdf,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.red.shade700,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        icon: busyPdf ? const PulseLoading(size: 16, color: Colors.white) : const Icon(Icons.picture_as_pdf_rounded, size: 17),
                        label: const Text('PDF (.pdf)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    ).animate().fadeIn(duration: 240.ms).slideY(begin: 0.04, end: 0);
  }
}
