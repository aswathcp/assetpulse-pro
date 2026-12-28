// ignore_for_file: deprecated_member_use
import 'package:material_ui/material_ui.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:geolocator/geolocator.dart';
import 'package:asset_pulse_pro/core/widgets/glass_container.dart';
import 'package:asset_pulse_pro/core/widgets/pulse_loading.dart';
import 'package:asset_pulse_pro/core/services/location_verification_service.dart';
import 'package:asset_pulse_pro/core/services/checklist_service.dart';
import 'package:asset_pulse_pro/core/services/hierarchy_service.dart';
import 'package:asset_pulse_pro/core/services/firestore_service.dart';
import 'package:asset_pulse_pro/features/assets/data/models/fault_log_model.dart';
import 'package:asset_pulse_pro/features/operations/data/models/checklist_model.dart';
import 'package:asset_pulse_pro/core/constants/app_colors.dart';
import 'package:uuid/uuid.dart';

class DynamicChecklistForm extends StatefulWidget {
  final Map<String, dynamic> checklist;
  final Position? startPosition;
  final bool? isVerified;
  final Map<String, dynamic>? existingSubmission;

  const DynamicChecklistForm({
    super.key,
    required this.checklist,
    this.startPosition,
    this.isVerified,
    this.existingSubmission,
  });

  @override
  State<DynamicChecklistForm> createState() => _DynamicChecklistFormState();
}

class _DynamicChecklistFormState extends State<DynamicChecklistForm> {
  final _formKey = GlobalKey<FormState>();
  bool _isSubmitting = false;
  bool _isLoadingHistory = true;

  // Controllers & Values
  final Map<String, TextEditingController> _controllers = {};
  final Map<String, String> _toggleValues = {};
  final Map<String, Map<String, dynamic>> _fieldByName = {};

  // Plant personnel lookup (role -> list of names)
  final Map<String, List<String>> _personnelByRole = {};
  List<String> _allPersonnelNames = [];
  final Set<String> _customPersonnelFields = {};
  bool _isLoadingPersonnel = false;

  // EV Charger Daily Consumption auto-calculation state
  double? _prevEvReading;
  DateTime? _prevEvTimestamp;
  String? _evAutoCalcNote;
  bool _evAutoCalcWarning = false;
  static const String _evReadingField = 'EV Charger Consumption (kWh)';
  static const String _evDailyField = 'Daily Consumption (kWh)';

  // Recent history (last 5 shifts) for auto-prefill, mini sparkline & variance
  final Map<String, List<double>> _trendByField = {};
  final Map<String, double> _lastNumericByField = {};

  // Exact diesel tank calibration specs from old app section6_diesel_stock_page.dart
  static const Map<String, _DieselTankSpec> _dieselTankSpecs = {
    'Main Tank (Litre)': _DieselTankSpec(baseName: 'Main Tank', capacityL: 41000.0, cmToLitre: null),
    'CAT DG1 (cm)': _DieselTankSpec(baseName: 'CAT DG1', capacityL: 825.0, cmToLitre: 7.23),
    'CAT DG2 (cm)': _DieselTankSpec(baseName: 'CAT DG2', capacityL: 825.0, cmToLitre: 7.3),
    'CAT DG3 (cm)': _DieselTankSpec(baseName: 'CAT DG3', capacityL: 825.0, cmToLitre: 7.3),
    'INTAC DG (cm)': _DieselTankSpec(baseName: 'INTAC DG', capacityL: 825.0, cmToLitre: 11.0),
  };

  TextEditingController _getController(String name, {String initialText = ''}) {
    return _controllers.putIfAbsent(
      name,
      () => TextEditingController(text: initialText),
    );
  }

  @override
  void initState() {
    super.initState();
    final existingFields = widget.existingSubmission != null
        ? (widget.existingSubmission!['fields'] as Map<String, dynamic>? ?? {})
        : {};
    final fields = widget.checklist['fields'] as List? ?? [];
    bool hasPersonnelField = false;

    for (final f in fields) {
      if (f is! Map) continue;
      final map = Map<String, dynamic>.from(f);
      final name = (map['name'] ?? '').toString();
      final type = (map['type'] ?? 'text').toString();
      if (name.isEmpty) continue;

      _fieldByName[name] = map;

      if (type == 'toggle') {
        final options = map['options'] as List? ?? [];
        _toggleValues[name] = existingFields[name]?.toString() ??
            (options.isNotEmpty ? options.first.toString() : '');
      } else if (type == 'stepper') {
        _getController(
          name,
          initialText: existingFields[name]?.toString() ?? '0',
        );
      } else {
        if (type == 'personnel') hasPersonnelField = true;
        _getController(
          name,
          initialText: existingFields[name]?.toString() ?? '',
        );
      }
    }

    if (hasPersonnelField) {
      _loadPlantPersonnel();
    }

    if (_fieldByName.containsKey(_evReadingField) &&
        _fieldByName.containsKey(_evDailyField)) {
      _controllers[_evReadingField]?.addListener(_recalculateEvDaily);
    }

    // Fetch last 5 submissions once (and wait so UI reveals prefilled with zero jump).
    _loadRecentSubmissions();
  }

  /// Clears values of any fields that are currently hidden (not applicable),
  /// e.g. VFD Current/RPM when switched from VFD to Star-Delta or Stopped.
  void _clearHiddenFields() {
    for (final entry in _fieldByName.entries) {
      final name = entry.key;
      final map = entry.value;
      if (_isFieldVisible(map)) continue;
      final type = (map['type'] ?? 'text').toString();
      if (type == 'stepper') {
        _controllers[name]?.text = '0';
      } else if (type != 'toggle') {
        _controllers[name]?.clear();
      }
    }
  }

  Future<void> _loadRecentSubmissions() async {
    try {
      final checklistName = (widget.checklist['name'] ?? '').toString();
      final plantId = (widget.checklist['plantId'] ?? '').toString().trim();
      final unitId = (widget.checklist['unitId'] ?? '').toString().trim();
      final currentId = widget.existingSubmission?['id']?.toString();

      Query q = FirebaseFirestore.instance
          .collection('checklist_submissions')
          .where('checklistType', isEqualTo: checklistName);
      if (plantId.isNotEmpty) q = q.where('plantId', isEqualTo: plantId);
      if (unitId.isNotEmpty) q = q.where('unitId', isEqualTo: unitId);

      final snap = await q.get();
      final docs = <MapEntry<DateTime, Map<String, dynamic>>>[];

      for (final doc in snap.docs) {
        if (currentId != null && doc.id == currentId) continue;
        final data = doc.data() as Map<String, dynamic>;
        final rawTs = data['timestampEnd'] ?? data['timestampStart'];
        final ts = rawTs is Timestamp
            ? rawTs.toDate()
            : DateTime.tryParse(rawTs?.toString() ?? '');
        if (ts == null) continue;
        docs.add(MapEntry(ts, data));
      }

      if (docs.isEmpty || !mounted) return;
      docs.sort((a, b) => b.key.compareTo(a.key)); // newest first
      final recent5 = docs.take(5).toList();
      final latestEntry = recent5.first;
      final latestFields =
          latestEntry.value['fields'] as Map<String, dynamic>? ?? {};

      // Build oldest -> newest trend lists for numeric & stepper fields
      final trends = <String, List<double>>{};
      for (final entry in recent5.reversed) {
        final fields = entry.value['fields'] as Map<String, dynamic>? ?? {};
        for (final f in _fieldByName.entries) {
          final fType = (f.value['type'] ?? '').toString();
          if (fType != 'numeric' && fType != 'stepper') continue;
          final raw = fields[f.key];
          final numVal = raw is num
              ? raw.toDouble()
              : double.tryParse(raw?.toString() ?? '');
          if (numVal != null) {
            trends.putIfAbsent(f.key, () => []).add(numVal);
          }
        }
      }

      final lastNums = <String, double>{};
      for (final e in trends.entries) {
        if (e.value.isNotEmpty) lastNums[e.key] = e.value.last;
      }

      // Previous EV reading & timestamp
      double? prevEv;
      DateTime? prevEvTs;
      if (_fieldByName.containsKey(_evReadingField)) {
        for (final entry in docs) {
          final fields = entry.value['fields'] as Map<String, dynamic>? ?? {};
          final raw = fields[_evReadingField];
          final val = raw is num
              ? raw.toDouble()
              : double.tryParse(raw?.toString() ?? '');
          if (val != null) {
            prevEv = val;
            prevEvTs = entry.key;
            break;
          }
        }
      }

      setState(() {
        _trendByField
          ..clear()
          ..addAll(trends);
        _lastNumericByField
          ..clear()
          ..addAll(lastNums);
        _prevEvReading = prevEv;
        _prevEvTimestamp = prevEvTs;

        // Auto-prefill last stored values on NEW submissions only
        if (widget.existingSubmission == null) {
          for (final entry in _fieldByName.entries) {
            final name = entry.key;
            final type = (entry.value['type'] ?? 'text').toString();
            final lower = name.toLowerCase();
            if (lower.contains('remark') || name == _evDailyField) continue;
            if (!latestFields.containsKey(name)) continue;
            final prevVal = latestFields[name];
            if (prevVal == null) continue;
            final prevStr = prevVal.toString().trim();
            if (prevStr.isEmpty) continue;

            if (type == 'toggle') {
              final opts = (entry.value['options'] as List? ?? [])
                  .map((e) => e.toString())
                  .toList();
              if (opts.contains(prevStr)) {
                _toggleValues[name] = prevStr;
              }
            } else if (type == 'stepper') {
              // Steppers initialize to '0' — always apply last saved count.
              final ctrl = _controllers[name];
              final parsed = int.tryParse(prevStr) ??
                  double.tryParse(prevStr)?.round();
              if (ctrl != null && parsed != null) {
                ctrl.text = '$parsed';
              }
            } else {
              final ctrl = _controllers[name];
              if (ctrl != null && ctrl.text.trim().isEmpty) {
                ctrl.text = prevStr;
              }
            }
          }
        }
        // Clear any stale prefilled values for fields that are currently hidden.
        _clearHiddenFields();
      });

      if (_prevEvReading != null) {
        _recalculateEvDaily();
      }
    } catch (_) {
      // Fail silently; users can still enter readings manually.
    } finally {
      if (mounted) {
        setState(() => _isLoadingHistory = false);
      }
    }
  }

  void _recalculateEvDaily() {
    final prev = _prevEvReading;
    if (prev == null) return;
    final currentTxt = _controllers[_evReadingField]?.text.trim() ?? '';
    final currentVal = double.tryParse(currentTxt);
    final dailyCtrl = _controllers[_evDailyField];

    int daysElapsed = 1;
    if (_prevEvTimestamp != null) {
      final nowDate = WorkShiftHelper.resolveShiftDate(DateTime.now());
      final prevDate = WorkShiftHelper.resolveShiftDate(_prevEvTimestamp!);
      final d = nowDate.difference(prevDate).inDays;
      if (d > 1) daysElapsed = d;
    }

    if (currentVal == null) {
      if (mounted) {
        final dateLabel = _prevEvTimestamp != null
            ? ' (${WorkShiftHelper.formatShiftDate(WorkShiftHelper.resolveShiftDate(_prevEvTimestamp!))})'
            : '';
        setState(() {
          _evAutoCalcWarning = false;
          _evAutoCalcNote =
              'Previous EV reading: ${prev.toStringAsFixed(2)} kWh$dateLabel';
        });
      }
      return;
    }

    final diff = currentVal - prev;
    if (diff < 0) {
      if (dailyCtrl != null) dailyCtrl.text = '';
      if (mounted) {
        setState(() {
          _evAutoCalcWarning = true;
          _evAutoCalcNote =
              'Current (${currentVal.toStringAsFixed(2)}) < previous (${prev.toStringAsFixed(2)} kWh). Check meter reading.';
        });
      }
    } else if (daysElapsed > 1) {
      final avgDaily = diff / daysElapsed;
      if (dailyCtrl != null) dailyCtrl.text = avgDaily.toStringAsFixed(2);
      if (mounted) {
        setState(() {
          _evAutoCalcWarning = false;
          _evAutoCalcNote =
              'Avg over $daysElapsed days: (${currentVal.toStringAsFixed(2)} - ${prev.toStringAsFixed(2)}) / $daysElapsed = ${avgDaily.toStringAsFixed(2)} kWh/day';
        });
      }
    } else {
      if (dailyCtrl != null) dailyCtrl.text = diff.toStringAsFixed(2);
      if (mounted) {
        setState(() {
          _evAutoCalcWarning = false;
          _evAutoCalcNote =
              'Auto-calc: ${currentVal.toStringAsFixed(2)} - ${prev.toStringAsFixed(2)} = ${diff.toStringAsFixed(2)} kWh';
        });
      }
    }
  }

  Future<void> _loadPlantPersonnel() async {
    setState(() => _isLoadingPersonnel = true);
    try {
      final plantId = (widget.checklist['plantId'] ?? '').toString().trim();
      final unitId = (widget.checklist['unitId'] ?? '').toString().trim();

      final snap = await FirebaseFirestore.instance
          .collection('plant_personnel')
          .get();

      final byRole = <String, Set<String>>{};
      final allNames = <String>{};

      for (final doc in snap.docs) {
        final data = doc.data();
        if (data['isActive'] == false) continue;

        final docPlant = (data['plantId'] ?? '').toString().trim();
        final docUnit = (data['unitId'] ?? '').toString().trim();
        if (plantId.isNotEmpty && docPlant.isNotEmpty && docPlant != plantId) {
          continue;
        }
        if (unitId.isNotEmpty && docUnit.isNotEmpty && docUnit != unitId) {
          continue;
        }

        final personName = (data['name'] ?? '').toString().trim();
        var role = (data['role'] ?? '').toString().trim();
        if (role == 'Shift Engineer') {
          role = 'Electrical Engineer';
        } else if (role == 'BF1 Control Room Engineer' ||
            role == 'BF2 Control Room Engineer') {
          role = 'Control Room Engineer';
        }
        if (personName.isEmpty) continue;

        allNames.add(personName);
        if (role.isNotEmpty) {
          byRole.putIfAbsent(role, () => <String>{}).add(personName);
        }
      }

      if (!mounted) return;
      setState(() {
        _personnelByRole
          ..clear()
          ..addAll(byRole.map((k, v) {
            final sorted = v.toList()..sort();
            return MapEntry(k, sorted);
          }));
        _allPersonnelNames = allNames.toList()..sort();
      });
    } catch (_) {
      // Fail gracefully; users can still type names manually.
    } finally {
      if (mounted) setState(() => _isLoadingPersonnel = false);
    }
  }

  /// Checks shift restriction (`onlyShifts`) and conditional visibility
  /// (`showWhenField` / `showWhenEquals` and/or `showWhenAll`),
  /// recursively verifying parent field visibility as well.
  bool _isFieldVisible(Map<String, dynamic> f, [Set<String>? visited]) {
    final onlyShifts = (f['onlyShifts'] as List?)
        ?.map((e) => e.toString().trim().toUpperCase())
        .where((e) => e.isNotEmpty)
        .toList();
    if (onlyShifts != null && onlyShifts.isNotEmpty) {
      final activeShift = (widget.existingSubmission?['shift']?.toString().trim().isNotEmpty == true
              ? widget.existingSubmission!['shift'].toString().trim()
              : WorkShiftHelper.resolveCurrentShift(DateTime.now()).name)
          .toUpperCase();
      if (!onlyShifts.contains(activeShift)) return false;
    }

    final seen = visited ?? <String>{};
    final currentName = (f['name'] ?? '').toString();
    if (currentName.isNotEmpty && !seen.add(currentName)) return true;

    bool checkCondition(String parentName, String expected) {
      if (parentName.isEmpty) return true;
      final parentField = _fieldByName[parentName];
      if (parentField != null && !_isFieldVisible(parentField, Set.of(seen))) {
        return false;
      }
      final actual = _toggleValues[parentName] ??
          _controllers[parentName]?.text.trim() ??
          '';
      return actual == expected;
    }

    final conditions = f['showWhenAll'] as List?;
    if (conditions != null && conditions.isNotEmpty) {
      for (final cond in conditions) {
        if (cond is! Map) continue;
        final pName = (cond['field'] ?? '').toString().trim();
        final exp = (cond['equals'] ?? '').toString();
        if (!checkCondition(pName, exp)) return false;
      }
      return true;
    }

    final parentName = (f['showWhenField'] ?? '').toString().trim();
    if (parentName.isEmpty) return true;
    final expected = (f['showWhenEquals'] ?? '').toString();
    return checkCondition(parentName, expected);
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  bool _isFieldOptional(String name) {
    final lower = name.toLowerCase();
    return lower.contains('remark') ||
        lower.contains('note') ||
        lower.contains('reason') ||
        lower.contains('fault code') ||
        lower.contains('details') ||
        lower.contains('instructions') ||
        lower.contains('optional');
  }

  Future<void> _submitChecklist() async {
    if (!_formKey.currentState!.validate()) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please fill all required fields before submitting.'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      final firestoreService = FirestoreService();
      final hierarchyService = HierarchyService();
      final checklistService = ChecklistService();
      final locationService = LocationVerificationService();

      final authUser = firestoreService.currentUser;
      if (authUser == null) throw 'Not authenticated';

      final userProfile = await firestoreService.getUserProfile(authUser.uid);

      Position? endPosition;
      final hasLocationCoords = widget.checklist['isLocationRequired'] == true &&
          widget.checklist['latitude'] != null &&
          (widget.checklist['latitude'] as num).toDouble() != 0.0;

      if (hasLocationCoords) {
        try {
          endPosition = await locationService.getCurrentLocation();
        } catch (_) {}
      }

      final submissionFields = <String, dynamic>{};
      final fields = widget.checklist['fields'] as List? ?? [];
      for (final f in fields) {
        if (f is! Map) continue;
        final map = Map<String, dynamic>.from(f);
        final name = (map['name'] ?? '').toString();
        final type = (map['type'] ?? 'text').toString();
        if (name.isEmpty) continue;
        if (!_isFieldVisible(map)) continue;

        if (type == 'toggle') {
          submissionFields[name] = _toggleValues[name] ?? '';
        } else if (type == 'numeric') {
          final txt = _getController(name).text.trim();
          final parsed = double.tryParse(txt);
          submissionFields[name] = parsed ?? txt;

          // Persist derived Litres & Percentage for diesel stock tanks
          final dieselSpec = _dieselTankSpecs[name];
          if (dieselSpec != null && parsed != null) {
            final litres = dieselSpec.toLitres(parsed);
            final pct = dieselSpec.toPercent(litres);
            if (dieselSpec.cmToLitre != null) {
              submissionFields['${dieselSpec.baseName} (L)'] =
                  double.parse(litres.toStringAsFixed(1));
            }
            submissionFields['${dieselSpec.baseName} (%)'] =
                double.parse(pct.toStringAsFixed(1));
          }
        } else if (type == 'stepper') {
          final txt = _getController(name).text.trim();
          submissionFields[name] = int.tryParse(txt) ?? 0;
        } else {
          submissionFields[name] = _getController(name).text.trim();
        }
      }

      String getSafeScope(String key) {
        final checklistVal = widget.checklist[key]?.toString().trim();
        if (checklistVal != null && checklistVal.isNotEmpty) {
          return checklistVal;
        }
        final profileVal = userProfile?[key]?.toString().trim();
        if (profileVal != null && profileVal.isNotEmpty) {
          return profileVal;
        }
        return '';
      }

      final currentShift =
          WorkShiftHelper.resolveCurrentShift(DateTime.now()).name.toUpperCase();

      final submission = ChecklistSubmissionModel(
        id: widget.existingSubmission?['id'] ?? const Uuid().v4(),
        checklistType: widget.checklist['name'] ?? '',
        locationTargetId:
            '${widget.checklist['unitId'] ?? ''} ${widget.checklist['name'] ?? ''}',
        startCoordinates: widget.startPosition != null
            ? {
                'lat': widget.startPosition!.latitude,
                'lng': widget.startPosition!.longitude
              }
            : null,
        endCoordinates: endPosition != null
            ? {'lat': endPosition.latitude, 'lng': endPosition.longitude}
            : null,
        timestampStart: widget.startPosition?.timestamp ??
            (widget.existingSubmission?['timestampStart'] != null
                ? (DateTime.tryParse(
                        widget.existingSubmission!['timestampStart'].toString()) ??
                    DateTime.now())
                : DateTime.now()),
        timestampEnd: DateTime.now(),
        submittedBy: authUser.uid,
        submittedByName: userProfile?['displayName'] ?? 'Unknown Operator',
        fields: submissionFields,
        isVerifiedLocation:
            (widget.checklist['isLocationRequired'] == true) && (widget.isVerified == true),
        businessId: hierarchyService.currentBusinessId,
        plantId: getSafeScope('plantId'),
        unitId: getSafeScope('unitId'),
        shift: currentShift,
        lastModifiedBy: widget.existingSubmission != null
            ? (userProfile?['displayName'] ?? 'Unknown')
            : null,
        lastModifiedAt: widget.existingSubmission != null
            ? DateTime.now().toIso8601String()
            : null,
      );

      await checklistService.submitChecklist(submission);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Checklist Submitted Successfully!',
                style: TextStyle(color: Colors.white)),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red));
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rawFields = widget.checklist['fields'] as List? ?? [];
    final fields = rawFields
        .whereType<Map>()
        .map((f) => Map<String, dynamic>.from(f))
        .toList();

    final isLocationRequired = widget.checklist['isLocationRequired'] == true &&
        widget.checklist['latitude'] != null &&
        (widget.checklist['latitude'] as num).toDouble() != 0.0;
    final isGpsVerified = widget.isVerified == true;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.checklist['name'] ?? 'Checklist'),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 250),
        child: _isSubmitting
            ? const Center(
                key: ValueKey('submitting'),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    PulseLoading(size: 52),
                    SizedBox(height: 12),
                    Text(
                      'Submitting checklist...',
                      style: TextStyle(color: Colors.white70, fontSize: 13),
                    ),
                  ],
                ),
              )
            : _isLoadingHistory
                ? const Center(
                    key: ValueKey('loading_history'),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        PulseLoading(size: 52),
                        SizedBox(height: 12),
                        Text(
                          'Loading last shift readings...',
                          style: TextStyle(color: Colors.white70, fontSize: 13),
                        ),
                      ],
                    ),
                  )
                : Column(
                    key: const ValueKey('form_content'),
                    children: [
                Expanded(
                  child: SingleChildScrollView(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Custom Header Card
                          GlassContainer(
                            width: double.infinity,
                            borderRadius: 16,
                            child: Padding(
                              padding: const EdgeInsets.all(18.0),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    widget.checklist['name'] ?? '',
                                    style: const TextStyle(
                                        fontSize: 20,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.white),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    widget.checklist['description'] ??
                                        'Record equipment parameters, status and operational readings.',
                                    style: const TextStyle(
                                        fontSize: 13, color: Colors.white70),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 20),

                          // Location geofencing badge
                          if (isLocationRequired) ...[
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: isGpsVerified
                                    ? Colors.green.withValues(alpha: 0.15)
                                    : Colors.orange.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: isGpsVerified
                                      ? Colors.green.withValues(alpha: 0.6)
                                      : Colors.orange.withValues(alpha: 0.6),
                                  width: 1,
                                ),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    isGpsVerified
                                        ? Icons.verified_user
                                        : Icons.gps_off,
                                    color: isGpsVerified
                                        ? Colors.greenAccent
                                        : Colors.orangeAccent,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    isGpsVerified
                                        ? 'Physical Presence Verified (${widget.checklist['unitId']})'
                                        : 'Geofence Bypassed — Location Not Verified',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: isGpsVerified
                                          ? Colors.white
                                          : Colors.orangeAccent,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 20),
                          ],

                          // Grouped, conditional fields inside clean cards
                          ..._buildGroupedSections(fields),

                          const SizedBox(height: 32),
                        ],
                      ),
                    ),
                  ),
                ),

                // Submit Button Banner
                _buildStatusBanner(),
              ],
            ),
      ),
    );
  }

  List<Widget> _buildGroupedSections(List<Map<String, dynamic>> fields) {
    final visibleFields = fields.where((f) => _isFieldVisible(f)).toList();
    final grouped = <String, List<Map<String, dynamic>>>{};
    final groupOrder = <String>[];

    for (final f in visibleFields) {
      final group = (f['group'] ?? 'Parameters').toString().trim();
      final key = group.isEmpty ? 'Parameters' : group;
      if (!grouped.containsKey(key)) {
        groupOrder.add(key);
        grouped[key] = [];
      }
      grouped[key]!.add(f);
    }

    if (groupOrder.length <= 1) {
      return visibleFields
          .map((f) => Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: _buildSingleField(f),
              ))
          .toList();
    }

    return groupOrder.map((groupName) {
      final groupFields = grouped[groupName]!;
      return Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: GlassContainer(
          width: double.infinity,
          borderRadius: 14,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 4,
                      height: 16,
                      decoration: BoxDecoration(
                        color: AppColors.primaryLight,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        groupName,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                          letterSpacing: 0.3,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ...groupFields.map((f) => Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: _buildSingleField(f),
                    )),
              ],
            ),
          ),
        ),
      );
    }).toList();
  }

  Widget _buildSingleField(Map<String, dynamic> f) {
    final name = (f['name'] ?? '').toString();
    final type = (f['type'] ?? 'text').toString();

    if (type == 'toggle') {
      final options =
          (f['options'] as List? ?? []).map((e) => e.toString()).toList();
      final warnOptions =
          (f['warnOptions'] as List? ?? []).map((e) => e.toString()).toSet();
      final criticalOptions = (f['criticalOptions'] as List? ?? [])
          .map((e) => e.toString())
          .toSet();
      final selectedVal = _toggleValues[name] ?? '';
      // Smart rule: CAT DG kept in Auto should ideally be kept in High Idle.
      final isDgIdleMismatch = RegExp(r'^CAT DG-(\d+) Idle$').hasMatch(name) &&
          selectedVal == 'Low Idle' &&
          _toggleValues[name.replaceFirst(' Idle', ' Mode')] == 'Auto';
      final isCrit = criticalOptions.contains(selectedVal);
      final isWarn =
          !isCrit && (warnOptions.contains(selectedVal) || isDgIdleMismatch);

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  name,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.bold,
                    color: Colors.white70,
                  ),
                ),
              ),
              if (isCrit || isWarn)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: (isCrit ? Colors.redAccent : Colors.orangeAccent)
                        .withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: (isCrit ? Colors.redAccent : Colors.orangeAccent)
                          .withValues(alpha: 0.5),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isCrit
                            ? Icons.error_outline
                            : Icons.warning_amber_rounded,
                        size: 12,
                        color: isCrit ? Colors.redAccent : Colors.orangeAccent,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        isCrit
                            ? 'ALERT'
                            : (isDgIdleMismatch ? 'SET HIGH IDLE' : 'CHECK'),
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.bold,
                          color:
                              isCrit ? Colors.redAccent : Colors.orangeAccent,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          _buildToggleSelector(
            name,
            options,
            warnOptions: warnOptions,
            criticalOptions: criticalOptions,
          ),
        ],
      );
    } else if (type == 'numeric') {
      final isEvDaily = name == _evDailyField &&
          _fieldByName.containsKey(_evReadingField);
      final fieldWidget = _HealthAwareNumericField(
        field: f,
        controller: _getController(name),
        isOptional: _isFieldOptional(name) || isEvDaily,
        readOnly: isEvDaily,
        dieselSpec: _dieselTankSpecs[name],
        trendValues: _trendByField[name] ?? const [],
        previousValue: _lastNumericByField[name],
      );
      if (isEvDaily && _evAutoCalcNote != null) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            fieldWidget,
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsets.only(left: 4),
              child: Text(
                _evAutoCalcNote!,
                style: TextStyle(
                  fontSize: 11,
                  color: _evAutoCalcWarning
                      ? Colors.orangeAccent
                      : Colors.cyanAccent,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        );
      }
      return fieldWidget;
    } else if (type == 'stepper') {
      return _buildStepperField(f);
    } else if (type == 'personnel') {
      return _buildPersonnelField(name, (f['role'] ?? '').toString());
    } else {
      return _buildTextField(name, Icons.text_snippet, isNumeric: false);
    }
  }

  Widget _buildStepperField(Map<String, dynamic> f) {
    final name = (f['name'] ?? '').toString();
    final minQty = (f['minQty'] as num?)?.toInt();
    final controller = _getController(name, initialText: '0');
    final current = int.tryParse(controller.text.trim()) ?? 0;
    final prevVal = _lastNumericByField[name]?.round();
    final delta = prevVal != null ? current - prevVal : null;
    final isLow = minQty != null && current < minQty;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: isLow
            ? Colors.red.withValues(alpha: 0.08)
            : Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isLow
              ? Colors.redAccent.withValues(alpha: 0.7)
              : Colors.white.withValues(alpha: 0.14),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: const TextStyle(color: Colors.white, fontSize: 13.5),
                ),
                if (minQty != null || prevVal != null) ...[
                  const SizedBox(height: 3),
                  Wrap(
                    spacing: 6,
                    runSpacing: 2,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (minQty != null)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 1),
                          decoration: BoxDecoration(
                            color: (isLow
                                    ? Colors.redAccent
                                    : Colors.greenAccent)
                                .withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(5),
                            border: Border.all(
                              color: (isLow
                                      ? Colors.redAccent
                                      : Colors.greenAccent)
                                  .withValues(alpha: 0.5),
                            ),
                          ),
                          child: Text(
                            isLow ? 'LOW (Min: $minQty)' : 'Normal: ≥ $minQty',
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.bold,
                              color: isLow
                                  ? Colors.redAccent
                                  : Colors.greenAccent,
                            ),
                          ),
                        ),
                      if (prevVal != null)
                        Text(
                          'Last: $prevVal',
                          style: const TextStyle(
                            fontSize: 10,
                            color: Colors.white54,
                          ),
                        ),
                      if (delta != null)
                        Text(
                          delta == 0
                              ? '±0'
                              : (delta > 0 ? '+$delta ▲' : '$delta ▼'),
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: delta == 0
                                ? Colors.white38
                                : (delta > 0
                                    ? Colors.greenAccent
                                    : Colors.orangeAccent),
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: current > 0
                ? () {
                    setState(() {
                      controller.text = '${current - 1}';
                    });
                  }
                : null,
            icon: const Icon(Icons.remove_circle_outline, size: 22),
            color: Colors.white70,
          ),
          SizedBox(
            width: 36,
            child: Text(
              '$current',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: () {
              setState(() {
                controller.text = '${current + 1}';
              });
            },
            icon: const Icon(Icons.add_circle_outline, size: 22),
            color: AppColors.primaryLight,
          ),
        ],
      ),
    );
  }

  Widget _buildPersonnelField(String name, String role) {
    final controller = _getController(name);
    final roleNames = _personnelByRole[role] ?? [];
    final pool = roleNames.isNotEmpty ? roleNames : _allPersonnelNames;
    final currentVal = controller.text.trim();
    final isOptional = _isFieldOptional(name);
    final useManualText =
        _customPersonnelFields.contains(name) || pool.isEmpty;

    if (useManualText) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          _buildTextField(name, Icons.badge_outlined, isNumeric: false),
          if (pool.isNotEmpty)
            TextButton.icon(
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              ),
              onPressed: () =>
                  setState(() => _customPersonnelFields.remove(name)),
              icon: const Icon(Icons.list, size: 14),
              label: const Text('Select from list',
                  style: TextStyle(fontSize: 11)),
            ),
        ],
      );
    }

    const otherSentinel = '__OTHER__';
    final dropdownValue =
        pool.contains(currentVal) ? currentVal : (currentVal.isEmpty ? null : otherSentinel);

    return DropdownButtonFormField<String>(
      value: dropdownValue == otherSentinel ? null : dropdownValue,
      isExpanded: true,
      dropdownColor: const Color(0xFF1E293B),
      style: const TextStyle(color: Colors.white, fontSize: 14),
      decoration: InputDecoration(
        labelText: isOptional ? '$name (Optional)' : name,
        labelStyle: const TextStyle(color: Colors.white70, fontSize: 13),
        prefixIcon:
            const Icon(Icons.badge_outlined, color: Colors.white54, size: 20),
        suffixIcon: _isLoadingPersonnel
            ? const Padding(
                padding: EdgeInsets.all(12),
                child: SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            : null,
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.05),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.1)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.15)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide:
              const BorderSide(color: AppColors.primaryLight, width: 2),
        ),
      ),
      items: [
        ...pool.map((person) => DropdownMenuItem<String>(
              value: person,
              child: Text(person, overflow: TextOverflow.ellipsis),
            )),
        const DropdownMenuItem<String>(
          value: otherSentinel,
          child: Text(
            'Type Other...',
            style: TextStyle(
              color: AppColors.primaryLight,
              fontStyle: FontStyle.italic,
            ),
          ),
        ),
      ],
      onChanged: (val) {
        if (val == otherSentinel) {
          setState(() {
            _customPersonnelFields.add(name);
            controller.clear();
          });
        } else {
          setState(() => controller.text = val ?? '');
        }
      },
      validator: (v) {
        if (isOptional) return null;
        return controller.text.trim().isEmpty ? 'Required' : null;
      },
    );
  }

  Widget _buildTextField(String name, IconData icon,
      {required bool isNumeric}) {
    final isOptional = _isFieldOptional(name);
    final isMultiline = !isNumeric && isOptional;
    return TextFormField(
      controller: _getController(name),
      style: const TextStyle(color: Colors.white, fontSize: 14),
      keyboardType: isNumeric
          ? const TextInputType.numberWithOptions(decimal: true)
          : (isMultiline ? TextInputType.multiline : TextInputType.text),
      maxLines: isMultiline ? 3 : 1,
      decoration: InputDecoration(
        labelText: isOptional ? '$name (Optional)' : name,
        labelStyle: const TextStyle(color: Colors.white70, fontSize: 13),
        prefixIcon: Icon(icon, color: Colors.white54, size: 20),
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.05),
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide:
                BorderSide(color: Colors.white.withValues(alpha: 0.1))),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide:
                BorderSide(color: Colors.white.withValues(alpha: 0.15))),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide:
                const BorderSide(color: AppColors.primaryLight, width: 2)),
      ),
      validator: (v) {
        if (isOptional) return null;
        return v == null || v.trim().isEmpty ? 'Required' : null;
      },
    );
  }

  Widget _buildToggleSelector(
    String fieldName,
    List<String> options, {
    Set<String> warnOptions = const {},
    Set<String> criticalOptions = const {},
  }) {
    final selectedValue = _toggleValues[fieldName] ?? '';

    Color selectedBg(String opt) {
      if (criticalOptions.contains(opt)) return Colors.red.shade700;
      if (warnOptions.contains(opt)) return Colors.orange.shade800;
      return const Color(0xFF136980);
    }

    Color selectedBorder(String opt) {
      if (criticalOptions.contains(opt)) return Colors.redAccent;
      if (warnOptions.contains(opt)) return Colors.orangeAccent;
      return AppColors.primaryLight;
    }

    if (options.length > 3) {
      return Wrap(
        spacing: 8,
        runSpacing: 8,
        children: options.map((opt) {
          final isSelected = selectedValue == opt;
          return GestureDetector(
            onTap: () {
              setState(() {
                _toggleValues[fieldName] = opt;
                _clearHiddenFields();
              });
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: isSelected
                    ? selectedBg(opt)
                    : Colors.white.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: isSelected
                      ? selectedBorder(opt)
                      : Colors.white.withValues(alpha: 0.15),
                  width: isSelected ? 1.5 : 1,
                ),
              ),
              child: Text(
                opt,
                style: TextStyle(
                  color: isSelected ? Colors.white : Colors.white70,
                  fontWeight:
                      isSelected ? FontWeight.bold : FontWeight.normal,
                  fontSize: 12.5,
                ),
              ),
            ),
          );
        }).toList(),
      );
    }

    return GlassContainer(
      width: double.infinity,
      borderRadius: 10,
      child: Padding(
        padding: const EdgeInsets.all(4.0),
        child: Row(
          children: options.map((opt) {
            final isSelected = selectedValue == opt;
            return Expanded(
              child: GestureDetector(
                onTap: () {
                  setState(() {
                    _toggleValues[fieldName] = opt;
                    _clearHiddenFields();
                  });
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    color: isSelected ? selectedBg(opt) : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                    border: isSelected &&
                            (criticalOptions.contains(opt) ||
                                warnOptions.contains(opt))
                        ? Border.all(color: selectedBorder(opt), width: 1)
                        : null,
                  ),
                  child: Text(
                    opt,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: isSelected ? Colors.white : Colors.white60,
                      fontWeight:
                          isSelected ? FontWeight.bold : FontWeight.normal,
                      fontSize: 13,
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }



  Widget _buildStatusBanner() {
    return Container(
      color: const Color(0xFF0F172A),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: SafeArea(
        top: false,
        child: SizedBox(
          width: double.infinity,
          height: 46,
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
              elevation: 2,
            ),
            icon: const Icon(Icons.check_circle_outline, size: 20),
            label: const Text('SUBMIT CHECKLIST',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
            onPressed: _isSubmitting ? null : _submitChecklist,
          ),
        ),
      ),
    );
  }
}

class _DieselTankSpec {
  final String baseName;
  final double capacityL;
  final double? cmToLitre;

  const _DieselTankSpec({
    required this.baseName,
    required this.capacityL,
    required this.cmToLitre,
  });

  double get maxInput =>
      cmToLitre != null ? (capacityL / cmToLitre!) : capacityL;

  double toLitres(double input) =>
      cmToLitre != null ? (input * cmToLitre!) : input;

  double toPercent(double litres) =>
      capacityL > 0 ? ((litres / capacityL) * 100.0) : 0.0;
}

/// Lightweight, self-contained numeric input with live health assessment
/// (HEALTHY [green] / WARNING [amber] / CRITICAL [red]), optional read-only
/// auto-calc mode, diesel tank L/% conversion + max cap, and a compact
/// 5-shift sparkline with variance from the last shift.
class _HealthAwareNumericField extends StatefulWidget {
  final Map<String, dynamic> field;
  final TextEditingController controller;
  final bool isOptional;
  final bool readOnly;
  final _DieselTankSpec? dieselSpec;
  final List<double> trendValues;
  final double? previousValue;

  const _HealthAwareNumericField({
    required this.field,
    required this.controller,
    required this.isOptional,
    this.readOnly = false,
    this.dieselSpec,
    this.trendValues = const [],
    this.previousValue,
  });

  @override
  State<_HealthAwareNumericField> createState() => _HealthAwareNumericFieldState();
}

class _HealthAwareNumericFieldState extends State<_HealthAwareNumericField> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onTextChanged);
  }

  @override
  void didUpdateWidget(covariant _HealthAwareNumericField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onTextChanged);
      widget.controller.addListener(_onTextChanged);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onTextChanged);
    super.dispose();
  }

  void _onTextChanged() {
    if (mounted) setState(() {});
  }

  String _extractUnit(String name) {
    final start = name.lastIndexOf('(');
    final end = name.lastIndexOf(')');
    if (start != -1 && end != -1 && end > start) {
      return name.substring(start + 1, end).trim();
    }
    final lower = name.toLowerCase();
    if (lower.contains('%lel')) return '%LEL';
    if (lower.contains('temp')) return '°C';
    if (lower.contains('current')) return 'A';
    if (lower.contains('voltage')) return 'V';
    if (lower.contains('rpm')) return 'RPM';
    if (lower.contains('level') && lower.contains('%')) return '%';
    return '';
  }

  @override
  Widget build(BuildContext context) {
    final name = (widget.field['name'] ?? '').toString();
    final unit = _extractUnit(name);

    final nominal = (widget.field['nominalValue'] as num?)?.toDouble();
    final wMin = (widget.field['warningMin'] as num?)?.toDouble();
    final wMax = (widget.field['warningMax'] as num?)?.toDouble();
    final cMin = (widget.field['criticalMin'] as num?)?.toDouble();
    final cMax = (widget.field['criticalMax'] as num?)?.toDouble();

    final hasThresholds =
        nominal != null || wMin != null || wMax != null || cMin != null || cMax != null;

    final text = widget.controller.text.trim();
    final val = double.tryParse(text);

    Color? statusColor;
    String statusLabel = '';
    IconData? statusIcon;

    if (val != null && hasThresholds) {
      bool isCrit = false;
      bool isWarn = false;

      if ((cMin != null && val < cMin) || (cMax != null && val > cMax)) {
        isCrit = true;
      } else if ((wMin != null && val < wMin) || (wMax != null && val > wMax)) {
        isWarn = true;
      }

      if (isCrit) {
        statusColor = Colors.redAccent;
        statusLabel = 'CRITICAL';
        statusIcon = Icons.error_outline;
      } else if (isWarn) {
        statusColor = Colors.orangeAccent;
        statusLabel = 'WARNING';
        statusIcon = Icons.warning_amber_rounded;
      } else {
        statusColor = Colors.greenAccent;
        statusLabel = 'HEALTHY';
        statusIcon = Icons.check_circle_outline;
      }
    }

    // Build limits summary text
    final normalRange = (widget.field['normalRange'] ?? '').toString().trim();
    final List<String> limitsDetails = [];
    if (normalRange.isNotEmpty) {
      limitsDetails.add(normalRange);
    } else if (nominal != null) {
      limitsDetails.add('Nominal: $nominal${unit.isNotEmpty ? ' $unit' : ''}');
    }
    if (wMin != null || wMax != null) {
      final range = '${wMin ?? '—'} to ${wMax ?? '—'}';
      limitsDetails.add('Warn: $range${unit.isNotEmpty ? ' $unit' : ''}');
    }
    if (cMin != null || cMax != null) {
      final range = '${cMin ?? '—'} to ${cMax ?? '—'}';
      limitsDetails.add('Crit: $range${unit.isNotEmpty ? ' $unit' : ''}');
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextFormField(
          controller: widget.controller,
          readOnly: widget.readOnly,
          style: TextStyle(
            color: widget.readOnly ? Colors.cyanAccent : Colors.white,
            fontSize: 14,
            fontWeight: widget.readOnly ? FontWeight.w600 : FontWeight.normal,
          ),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: widget.readOnly
                ? '$name (Auto)'
                : (widget.isOptional ? '$name (Optional)' : name),
            labelStyle: const TextStyle(color: Colors.white70, fontSize: 13),
            prefixIcon: Icon(
              widget.readOnly ? Icons.lock_outline : Icons.electric_meter,
              color: widget.readOnly ? Colors.cyanAccent : Colors.white54,
              size: 19,
            ),
            suffixIcon: (statusLabel.isNotEmpty && statusColor != null)
                ? Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(statusIcon, color: statusColor, size: 16),
                        const SizedBox(width: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: statusColor.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: statusColor.withValues(alpha: 0.4)),
                          ),
                          child: Text(
                            statusLabel,
                            style: TextStyle(
                              color: statusColor,
                              fontWeight: FontWeight.bold,
                              fontSize: 10,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                : (unit.isNotEmpty
                    ? Padding(
                        padding: const EdgeInsets.only(right: 12),
                        child: Align(
                          alignment: Alignment.centerRight,
                          widthFactor: 1.0,
                          child: Text(
                            unit,
                            style: const TextStyle(color: Colors.white38, fontSize: 12),
                          ),
                        ),
                      )
                    : null),
            filled: true,
            fillColor: widget.readOnly
                ? Colors.cyan.withValues(alpha: 0.08)
                : Colors.white.withValues(alpha: 0.05),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.1)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(
                color: statusColor != null
                    ? statusColor.withValues(alpha: 0.5)
                    : Colors.white.withValues(alpha: 0.15),
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(
                color: statusColor ?? AppColors.primaryLight,
                width: 2,
              ),
            ),
          ),
          validator: (v) {
            if (widget.readOnly) return null;
            final trimmed = (v ?? '').trim();
            if (trimmed.isEmpty) {
              return widget.isOptional ? null : 'Required';
            }
            final parsed = double.tryParse(trimmed);
            if (parsed == null) return 'Enter a valid number';
            if (parsed < 0) return 'Cannot be negative';
            final ds = widget.dieselSpec;
            if (ds != null && parsed > ds.maxInput + 0.05) {
              final unitLabel = ds.cmToLitre != null ? 'cm' : 'L';
              return 'Max ${ds.maxInput.toStringAsFixed(1)} $unitLabel (${ds.capacityL.toStringAsFixed(0)} L)';
            }
            return null;
          },
        ),
        if (widget.dieselSpec != null && val != null && val >= 0) ...[
          const SizedBox(height: 4),
          Builder(
            builder: (_) {
              final ds = widget.dieselSpec!;
              final litres = ds.toLitres(val);
              final pct = ds.toPercent(litres);
              final isOver = val > ds.maxInput + 0.05;
              final barColor = isOver
                  ? Colors.redAccent
                  : (pct < 25
                      ? Colors.redAccent
                      : (pct < 50 ? Colors.orangeAccent : Colors.greenAccent));
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isOver
                          ? 'Exceeds max capacity (${ds.capacityL.toStringAsFixed(0)} L / ${ds.maxInput.toStringAsFixed(1)} ${ds.cmToLitre != null ? 'cm' : 'L'})'
                          : '${litres.toStringAsFixed(1)} L / ${ds.capacityL.toStringAsFixed(0)} L  •  ${pct.toStringAsFixed(1)}% full',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: barColor,
                      ),
                    ),
                    const SizedBox(height: 3),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: (pct / 100.0).clamp(0.0, 1.0),
                        minHeight: 5,
                        backgroundColor: Colors.white12,
                        color: barColor,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
        if (limitsDetails.isNotEmpty ||
            widget.trendValues.isNotEmpty ||
            widget.previousValue != null) ...[
          const SizedBox(height: 5),
          Padding(
            padding: const EdgeInsets.only(left: 4, right: 2),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                if (limitsDetails.isNotEmpty)
                  Text(
                    limitsDetails.join('  •  '),
                    style: TextStyle(
                      fontSize: 10.5,
                      color: statusColor ?? Colors.grey.shade400,
                      fontWeight:
                          statusColor != null ? FontWeight.w500 : FontWeight.normal,
                    ),
                  ),
                if (widget.trendValues.isNotEmpty || widget.previousValue != null)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.06),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: (statusColor ?? Colors.cyanAccent)
                            .withValues(alpha: 0.25),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (widget.trendValues.isNotEmpty) ...[
                          SizedBox(
                            width: 56,
                            height: 16,
                            child: CustomPaint(
                              painter: _MiniSparklinePainter(
                                values: widget.trendValues,
                                color: statusColor ?? Colors.cyanAccent,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                        ],
                        if (widget.previousValue != null) ...[
                          Text(
                            'Last: ${widget.previousValue!.toStringAsFixed(widget.previousValue!.abs() >= 10 ? 1 : 2)}',
                            style: const TextStyle(
                              fontSize: 10,
                              color: Colors.white70,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                        if (val != null && widget.previousValue != null) ...[
                          const SizedBox(width: 6),
                          Builder(
                            builder: (_) {
                              final delta = val - widget.previousValue!;
                              final sign = delta > 0 ? '+' : '';
                              final deltaColor = delta == 0
                                  ? Colors.white54
                                  : (delta > 0
                                      ? Colors.amberAccent
                                      : Colors.lightBlueAccent);
                              final arrow = delta == 0
                                  ? ''
                                  : (delta > 0 ? ' ▲' : ' ▼');
                              return Text(
                                delta == 0
                                    ? '±0'
                                    : '$sign${delta.toStringAsFixed(delta.abs() >= 10 ? 1 : 2)}$arrow',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: deltaColor,
                                ),
                              );
                            },
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _MiniSparklinePainter extends CustomPainter {
  final List<double> values;
  final Color color;

  const _MiniSparklinePainter({
    required this.values,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;

    // Subtle baseline
    final basePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.14)
      ..strokeWidth = 0.8;
    canvas.drawLine(
      Offset(0, size.height / 2),
      Offset(size.width, size.height / 2),
      basePaint,
    );

    if (values.length == 1) {
      canvas.drawCircle(
        Offset(size.width * 0.5, size.height / 2),
        2.5,
        Paint()..color = color,
      );
      return;
    }

    double minV = values.first;
    double maxV = values.first;
    for (final v in values) {
      if (v < minV) minV = v;
      if (v > maxV) maxV = v;
    }
    final span = (maxV - minV) == 0 ? 1.0 : (maxV - minV);
    final path = Path();
    final points = <Offset>[];
    for (int i = 0; i < values.length; i++) {
      final x = 2 + (i / (values.length - 1)) * (size.width - 4);
      final norm = (maxV - minV) == 0 ? 0.5 : (values[i] - minV) / span;
      final y = size.height - (norm * (size.height - 5) + 2.5);
      final pt = Offset(x, y);
      points.add(pt);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    final linePaint = Paint()
      ..color = color.withValues(alpha: 0.9)
      ..strokeWidth = 1.6
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(path, linePaint);

    // Draw subtle dots for earlier shifts and highlight latest point
    final dotPaint = Paint()..color = color.withValues(alpha: 0.65);
    for (int i = 0; i < points.length - 1; i++) {
      canvas.drawCircle(points[i], 1.5, dotPaint);
    }
    canvas.drawCircle(points.last, 2.6, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _MiniSparklinePainter oldDelegate) {
    return oldDelegate.values != values || oldDelegate.color != color;
  }
}
