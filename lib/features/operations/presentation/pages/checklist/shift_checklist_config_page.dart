// ignore_for_file: deprecated_member_use
import 'package:material_ui/material_ui.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:asset_pulse_pro/core/constants/app_colors.dart';
import 'package:asset_pulse_pro/core/services/hierarchy_service.dart';
import 'package:asset_pulse_pro/core/services/location_verification_service.dart';
import 'package:asset_pulse_pro/features/admin/presentation/pages/plant_personnel_page.dart';
import 'package:uuid/uuid.dart';

/// Supported checklist types covering all industrial unit operations.
const List<Map<String, dynamic>> kChecklistTypes = [
  {
    'value': 'battery_charger',
    'label': 'Battery Room & DG Charger',
    'subtitle': 'Battery banks, DG chargers, DC voltage, current & H2 %LEL',
    'icon': 'battery_charging_full',
    'color': 0xFF16A34A,
  },
  {
    'value': 'motor_status',
    'label': 'Motor & Pump Running Status',
    'subtitle': 'CTP, RWP, Fire Hydrant, Blowers, VFD & bearing temps',
    'icon': 'settings_input_component',
    'color': 0xFFB91C1C,
  },
  {
    'value': 'diesel_stock',
    'label': 'Diesel Stock & Fuel Levels',
    'subtitle': 'Main storage tanks, DG day tanks & fuel levels',
    'icon': 'local_gas_station',
    'color': 0xFFEA580C,
  },
  {
    'value': 'power_plant',
    'label': 'Power Plant Monitoring',
    'subtitle': 'MW generation, export, grid frequency & gas flow',
    'icon': 'bolt',
    'color': 0xFFF59E0B,
  },
  {
    'value': 'personnel',
    'label': 'Personnel & Shift Manpower',
    'subtitle': 'SS, Shift Engineers, Electricians, CR, Mech & Inst',
    'icon': 'groups',
    'color': 0xFF2563EB,
  },
  {
    'value': 'transformer',
    'label': 'Transformer Checklist',
    'subtitle': 'WTI, OTI, oil level, silica gel & oil leakage',
    'icon': 'electric_bolt',
    'color': 0xFFD97706,
  },
  {
    'value': 'pcc_mcc',
    'label': 'PCC / MCC & Switchgear',
    'subtitle': 'Incomers, bus coupler, neutral grounding & panel AC',
    'icon': 'developer_board',
    'color': 0xFF0284C7,
  },
  {
    'value': 'vfd',
    'label': 'VFD / Inverter Drive',
    'subtitle': 'Frequency, current, RPM, drive temp & cooling fan',
    'icon': 'speed',
    'color': 0xFF7C3AED,
  },
  {
    'value': 'tools_safety',
    'label': 'Tools, Safety Gear & First Aid',
    'subtitle': 'Safety gloves, discharge rod, testers & first aid stock',
    'icon': 'medical_services',
    'color': 0xFF059669,
  },
  {
    'value': 'custom',
    'label': 'Custom (Build Your Own)',
    'subtitle': 'Design any checklist tailored to your plant',
    'icon': 'tune',
    'color': 0xFF6B7280,
  },
];

List<Map<String, dynamic>> _starterFieldsForType(String type) {
  switch (type) {
    case 'motor_status':
      return [
        {'name': 'Pump-1 Running', 'type': 'toggle', 'options': ['Running', 'Stopped'], 'group': 'Pump-1'},
        {'name': 'Pump-1 Starter', 'type': 'toggle', 'options': ['Star-Delta', 'VFD'], 'group': 'Pump-1'},
        {'name': 'Pump-1 Start Selection', 'type': 'toggle', 'options': ['Auto', 'Manual', 'Off'], 'warnOptions': ['Manual', 'Off'], 'group': 'Pump-1'},
        {'name': 'Pump-1 Current (A)', 'type': 'numeric', 'normalRange': 'Normal: 0–150 A', 'warningMax': 150.0, 'criticalMax': 180.0, 'group': 'Pump-1', 'showWhenField': 'Pump-1 Running', 'showWhenEquals': 'Running'},
        {'name': 'Pump-1 VFD RPM', 'type': 'numeric', 'normalRange': 'Normal: 700–1490 RPM (Sync 1500)', 'warningMin': 650.0, 'warningMax': 1495.0, 'criticalMax': 1510.0, 'group': 'Pump-1', 'showWhenAll': [{'field': 'Pump-1 Running', 'equals': 'Running'}, {'field': 'Pump-1 Starter', 'equals': 'VFD'}]},
        {'name': 'Pump-1 VFD Fan Status', 'type': 'toggle', 'options': ['Running', 'Stopped'], 'warnOptions': ['Stopped'], 'group': 'Pump-1', 'showWhenAll': [{'field': 'Pump-1 Running', 'equals': 'Running'}, {'field': 'Pump-1 Starter', 'equals': 'VFD'}]},
      ];
    case 'battery_charger':
      return [
        {'name': 'Charger Mode', 'type': 'toggle', 'options': ['Float', 'Boost'], 'group': 'Charger'},
        {'name': 'DC Voltage (V)', 'type': 'numeric', 'normalRange': 'Normal: 22–26 V', 'nominalValue': 24.0, 'warningMin': 22.0, 'warningMax': 26.0, 'criticalMin': 20.0, 'criticalMax': 28.0, 'group': 'Charger'},
        {'name': 'DC Current (A)', 'type': 'numeric', 'group': 'Charger'},
        {'name': 'H2 %LEL', 'type': 'numeric', 'normalRange': 'Normal: < 10 %LEL', 'warningMax': 10.0, 'criticalMax': 20.0, 'group': 'Safety'},
        {'name': 'Exhaust Fan', 'type': 'toggle', 'options': ['On', 'Off'], 'criticalOptions': ['Off'], 'group': 'Safety'},
      ];
    case 'transformer':
      return [
        {'name': 'Oil Temperature (°C)', 'type': 'numeric', 'normalRange': 'Normal: < 75°C', 'warningMax': 75.0, 'criticalMax': 85.0, 'group': 'Temperatures'},
        {'name': 'Winding Temperature (°C)', 'type': 'numeric', 'normalRange': 'Normal: < 85°C', 'warningMax': 85.0, 'criticalMax': 95.0, 'group': 'Temperatures'},
        {'name': 'Oil Level (%)', 'type': 'numeric', 'normalRange': 'Normal: 40–85%', 'warningMin': 40.0, 'criticalMin': 25.0, 'group': 'Condition'},
        {'name': 'Silica Gel Color', 'type': 'toggle', 'options': ['Blue', 'Pink', 'White'], 'warnOptions': ['Pink'], 'criticalOptions': ['White'], 'group': 'Condition'},
        {'name': 'Oil Leakage', 'type': 'toggle', 'options': ['None', 'Minor', 'Major'], 'warnOptions': ['Minor'], 'criticalOptions': ['Major'], 'group': 'Condition'},
      ];
    case 'diesel_stock':
      return [
        {'name': 'Main Tank (Litre)', 'type': 'numeric', 'group': 'Fuel Stock'},
        {'name': 'DG Day Tank (cm)', 'type': 'numeric', 'group': 'Fuel Stock'},
      ];
    case 'power_plant':
      return [
        {'name': 'Generation (MW)', 'type': 'numeric', 'group': 'Power'},
        {'name': 'Export (MW)', 'type': 'numeric', 'group': 'Power'},
        {'name': 'Grid Frequency (Hz)', 'type': 'numeric', 'normalRange': 'Normal: 49.5–50.5 Hz', 'nominalValue': 50.0, 'warningMin': 49.5, 'warningMax': 50.5, 'criticalMin': 49.0, 'criticalMax': 51.0, 'group': 'Power'},
      ];
    case 'personnel':
      return [
        {'name': 'Shift Superintendent (SS)', 'type': 'personnel', 'role': PlantPersonnelRoles.shiftSuperintendent, 'group': 'Shift Team'},
        {'name': 'Electrical Engineer', 'type': 'personnel', 'role': PlantPersonnelRoles.electricalEngineer, 'group': 'Shift Team'},
        {'name': 'Electrician', 'type': 'personnel', 'role': PlantPersonnelRoles.electrician, 'group': 'Shift Team'},
      ];
    case 'tools_safety':
      return [
        {'name': 'HV Gloves Qty', 'type': 'stepper', 'group': 'Safety Tools'},
        {'name': 'Earth Discharge Rod', 'type': 'toggle', 'options': ['OK', 'Damaged', 'Missing'], 'criticalOptions': ['Damaged', 'Missing'], 'group': 'Safety Tools'},
      ];
    default:
      return [];
  }
}

class ShiftChecklistConfigPage extends StatefulWidget {
  final String plantId;
  final String unitId;
  final Map<String, dynamic>? existingChecklist;

  const ShiftChecklistConfigPage({
    super.key,
    required this.plantId,
    required this.unitId,
    this.existingChecklist,
  });

  @override
  State<ShiftChecklistConfigPage> createState() =>
      _ShiftChecklistConfigPageState();
}

class _ShiftChecklistConfigPageState extends State<ShiftChecklistConfigPage> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _categoryController = TextEditingController();
  final _sortOrderController = TextEditingController();
  final _latController = TextEditingController();
  final _lngController = TextEditingController();

  String _selectedType = 'motor_status';
  bool _isLocationRequired = false;
  bool _isSaving = false;
  bool _isFetchingGps = false;
  List<Map<String, dynamic>> _fields = [];

  bool get _isEditing => widget.existingChecklist != null;

  @override
  void initState() {
    super.initState();
    if (_isEditing) {
      final c = widget.existingChecklist!;
      _nameController.text = (c['name'] ?? '').toString();
      _descriptionController.text = (c['description'] ?? '').toString();
      _categoryController.text = (c['category'] ?? '').toString();
      _sortOrderController.text =
          (c['sortOrder'] as num?)?.toInt().toString() ?? '';
      _selectedType =
          (c['checklistTypeKey'] ?? c['type'] ?? 'custom').toString();
      _isLocationRequired = c['isLocationRequired'] == true;
      _latController.text = (c['latitude'] as num?)?.toString() ?? '0.0';
      _lngController.text = (c['longitude'] as num?)?.toString() ?? '0.0';
      final rawFields = c['fields'] as List? ?? [];
      _fields =
          rawFields.map((f) => Map<String, dynamic>.from(f as Map)).toList();
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    _categoryController.dispose();
    _sortOrderController.dispose();
    _latController.dispose();
    _lngController.dispose();
    super.dispose();
  }

  List<String> get _existingGroups {
    final seen = <String>{};
    final out = <String>[];
    for (final f in _fields) {
      final g = (f['group'] ?? '').toString().trim();
      if (g.isNotEmpty && seen.add(g)) out.add(g);
    }
    return out;
  }

  List<Map<String, dynamic>> get _toggleFields {
    return _fields
        .where((f) => (f['type'] ?? '') == 'toggle' && (f['name'] ?? '').toString().isNotEmpty)
        .toList();
  }

  Future<void> _fetchCurrentGps() async {
    setState(() => _isFetchingGps = true);
    try {
      final pos = await LocationVerificationService().getCurrentLocation();
      if (pos == null) throw 'Unable to acquire location coordinates';
      if (!mounted) return;
      setState(() {
        _latController.text = pos.latitude.toStringAsFixed(6);
        _lngController.text = pos.longitude.toStringAsFixed(6);
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('GPS error: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isFetchingGps = false);
    }
  }

  Future<void> _openFieldEditor({int? index}) async {
    final initial = index != null ? Map<String, dynamic>.from(_fields[index]) : null;
    final parentCandidates = _toggleFields
        .where((f) => index == null || f['name'] != _fields[index]['name'])
        .toList();

    final result = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _FieldEditorSheet(
        initialField: initial,
        existingGroups: _existingGroups,
        parentToggleFields: parentCandidates,
      ),
    );

    if (result != null && mounted) {
      setState(() {
        if (index != null) {
          _fields[index] = result;
        } else {
          _fields.add(result);
        }
      });
    }
  }

  void _loadStarterTemplate() {
    final starter = _starterFieldsForType(_selectedType);
    if (starter.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No starter template for this type — tap Add Field.'),
        ),
      );
      return;
    }
    setState(() {
      _fields.addAll(starter.map((f) => Map<String, dynamic>.from(f)));
    });
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_fields.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please add at least one field before saving.'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      final id = widget.existingChecklist?['id'] ?? const Uuid().v4();
      final sortOrder = int.tryParse(_sortOrderController.text.trim());
      final docData = <String, dynamic>{
        'id': id,
        'name': _nameController.text.trim(),
        'description': _descriptionController.text.trim(),
        'category': _categoryController.text.trim(),
        'sortOrder': ?sortOrder,
        'checklistTypeKey': _selectedType,
        'plantId': widget.plantId,
        'unitId': widget.unitId,
        'businessId': HierarchyService().currentBusinessId,
        'isLocationRequired': _isLocationRequired,
        'latitude': double.tryParse(_latController.text.trim()) ?? 0.0,
        'longitude': double.tryParse(_lngController.text.trim()) ?? 0.0,
        'fields': _fields,
        'updatedAt': DateTime.now().toIso8601String(),
      };

      await FirebaseFirestore.instance
          .collection('custom_checklists')
          .doc(id)
          .set(docData, SetOptions(merge: true));

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Checklist saved successfully!'),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error saving: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  IconData _iconForFieldType(String type) {
    switch (type) {
      case 'numeric':
        return Icons.speed_outlined;
      case 'toggle':
        return Icons.toggle_on_outlined;
      case 'stepper':
        return Icons.exposure_plus_1;
      case 'personnel':
        return Icons.badge_outlined;
      default:
        return Icons.text_fields;
    }
  }

  Color _colorForFieldType(String type) {
    switch (type) {
      case 'numeric':
        return Colors.cyanAccent;
      case 'toggle':
        return Colors.amberAccent;
      case 'stepper':
        return Colors.greenAccent;
      case 'personnel':
        return Colors.blueAccent;
      default:
        return Colors.white70;
    }
  }

  String _summarizeField(Map<String, dynamic> f) {
    final type = (f['type'] ?? 'text').toString();
    final parts = <String>[];
    final group = (f['group'] ?? '').toString().trim();
    if (group.isNotEmpty) parts.add('Group: $group');

    if (type == 'numeric') {
      final range = (f['normalRange'] ?? '').toString().trim();
      if (range.isNotEmpty) parts.add(range);
      if (f['warningMin'] != null || f['warningMax'] != null) {
        parts.add('Warn: ${f['warningMin'] ?? '–'}..${f['warningMax'] ?? '–'}');
      }
      if (f['criticalMin'] != null || f['criticalMax'] != null) {
        parts.add('Crit: ${f['criticalMin'] ?? '–'}..${f['criticalMax'] ?? '–'}');
      }
    } else if (type == 'toggle') {
      final opts = (f['options'] as List? ?? []).join(' / ');
      if (opts.isNotEmpty) parts.add(opts);
      final warn = (f['warnOptions'] as List? ?? []);
      final crit = (f['criticalOptions'] as List? ?? []);
      if (warn.isNotEmpty) parts.add('Check: ${warn.join(', ')}');
      if (crit.isNotEmpty) parts.add('Alert: ${crit.join(', ')}');
    } else if (type == 'personnel') {
      final role = (f['role'] ?? '').toString().trim();
      if (role.isNotEmpty) parts.add('Role: $role');
    }

    final showWhenAll = f['showWhenAll'] as List?;
    if (showWhenAll != null && showWhenAll.isNotEmpty) {
      final condStr = showWhenAll
          .whereType<Map>()
          .map((c) => '${c['field'] ?? ''} = ${c['equals'] ?? ''}')
          .join(' & ');
      parts.add('If $condStr');
    } else {
      final showWhen = (f['showWhenField'] ?? '').toString().trim();
      if (showWhen.isNotEmpty) {
        parts.add('If $showWhen = ${f['showWhenEquals'] ?? ''}');
      }
    }

    return parts.isEmpty ? type.toUpperCase() : parts.join(' • ');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _isEditing ? 'Edit Checklist' : 'Add Shift Checklist',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: _isSaving
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Scope Pill
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: AppColors.primary.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                  color:
                                      AppColors.primary.withValues(alpha: 0.3)),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.factory_outlined,
                                    size: 16, color: AppColors.primaryLight),
                                const SizedBox(width: 8),
                                Text(
                                  'Plant: ${widget.plantId}  •  Unit: ${widget.unitId}',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.primaryLight,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),

                          // ─── Card 1: Basic Details ──────────────────────
                          _sectionCard(
                            title: '1. Checklist Details',
                            icon: Icons.edit_note_rounded,
                            children: [
                              DropdownButtonFormField<String>(
                                value: kChecklistTypes
                                        .any((t) => t['value'] == _selectedType)
                                    ? _selectedType
                                    : 'custom',
                                isExpanded: true,
                                dropdownColor: const Color(0xFF1E293B),
                                decoration: _inputDecoration(
                                  'Checklist Type',
                                  Icons.category_outlined,
                                ),
                                items: kChecklistTypes.map((t) {
                                  final color =
                                      Color(t['color'] as int? ?? 0xFF6B7280);
                                  return DropdownMenuItem<String>(
                                    value: t['value'] as String,
                                    child: Row(
                                      children: [
                                        Container(
                                          width: 10,
                                          height: 10,
                                          decoration: BoxDecoration(
                                            color: color,
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            t['label'] as String,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                }).toList(),
                                onChanged: (val) {
                                  if (val == null) return;
                                  setState(() {
                                    _selectedType = val;
                                    if (_nameController.text.trim().isEmpty) {
                                      final info = kChecklistTypes.firstWhere(
                                        (t) => t['value'] == val,
                                        orElse: () => {'label': ''},
                                      );
                                      _nameController.text =
                                          (info['label'] ?? '').toString();
                                    }
                                  });
                                },
                              ),
                              const SizedBox(height: 12),
                              TextFormField(
                                controller: _nameController,
                                decoration: _inputDecoration(
                                  'Checklist Name',
                                  Icons.label_outline,
                                  hint: 'e.g. Return Water Pumps (RWP)',
                                ),
                                validator: (v) =>
                                    v == null || v.trim().isEmpty
                                        ? 'Name is required'
                                        : null,
                              ),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Expanded(
                                    flex: 2,
                                    child: TextFormField(
                                      controller: _categoryController,
                                      decoration: _inputDecoration(
                                        'Category (Optional)',
                                        Icons.folder_outlined,
                                        hint: 'e.g. Motor & Pumps',
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: TextFormField(
                                      controller: _sortOrderController,
                                      keyboardType: TextInputType.number,
                                      decoration: _inputDecoration(
                                        'Order #',
                                        Icons.sort,
                                        hint: '1',
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              TextFormField(
                                controller: _descriptionController,
                                maxLines: 2,
                                decoration: _inputDecoration(
                                  'Description (Optional)',
                                  Icons.notes_outlined,
                                  hint: 'Short instructions shown at the top of the form',
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),

                          // ─── Card 2: Optional GPS Geofence ──────────────
                          _sectionCard(
                            title: '2. GPS Geofence (Optional)',
                            icon: Icons.gps_fixed,
                            children: [
                              SwitchListTile(
                                contentPadding: EdgeInsets.zero,
                                title: const Text(
                                  'Require physical GPS verification',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                subtitle: const Text(
                                  'Operator must be at the equipment coordinates to submit.',
                                  style: TextStyle(fontSize: 11.5),
                                ),
                                value: _isLocationRequired,
                                onChanged: (val) =>
                                    setState(() => _isLocationRequired = val),
                              ),
                              if (_isLocationRequired) ...[
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    Expanded(
                                      child: TextFormField(
                                        controller: _latController,
                                        keyboardType: const TextInputType
                                            .numberWithOptions(
                                          decimal: true,
                                          signed: true,
                                        ),
                                        decoration: _inputDecoration(
                                          'Latitude',
                                          Icons.explore_outlined,
                                        ),
                                        validator: (v) => _isLocationRequired &&
                                                (v == null ||
                                                    double.tryParse(v.trim()) ==
                                                        null)
                                            ? 'Invalid'
                                            : null,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: TextFormField(
                                        controller: _lngController,
                                        keyboardType: const TextInputType
                                            .numberWithOptions(
                                          decimal: true,
                                          signed: true,
                                        ),
                                        decoration: _inputDecoration(
                                          'Longitude',
                                          Icons.explore_outlined,
                                        ),
                                        validator: (v) => _isLocationRequired &&
                                                (v == null ||
                                                    double.tryParse(v.trim()) ==
                                                        null)
                                            ? 'Invalid'
                                            : null,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                OutlinedButton.icon(
                                  onPressed:
                                      _isFetchingGps ? null : _fetchCurrentGps,
                                  icon: _isFetchingGps
                                      ? const SizedBox(
                                          width: 14,
                                          height: 14,
                                          child: CircularProgressIndicator(
                                              strokeWidth: 2),
                                        )
                                      : const Icon(Icons.my_location, size: 16),
                                  label: const Text('Use Current GPS Location'),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 14),

                          // ─── Card 3: Fields Builder ─────────────────────
                          _sectionCard(
                            title: '3. Checklist Fields (${_fields.length})',
                            icon: Icons.checklist_rounded,
                            trailing: TextButton.icon(
                              onPressed: _loadStarterTemplate,
                              icon: const Icon(Icons.auto_fix_high, size: 15),
                              label: const Text('Add Starter',
                                  style: TextStyle(fontSize: 12)),
                            ),
                            children: [
                              if (_fields.isEmpty)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      vertical: 24, horizontal: 16),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.03),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color:
                                          Colors.white.withValues(alpha: 0.08),
                                    ),
                                  ),
                                  child: const Column(
                                    children: [
                                      Icon(Icons.playlist_add,
                                          size: 32, color: Colors.white38),
                                      SizedBox(height: 8),
                                      Text(
                                        'No fields added yet',
                                        style: TextStyle(
                                            fontWeight: FontWeight.w600,
                                            color: Colors.white70),
                                      ),
                                      SizedBox(height: 4),
                                      Text(
                                        'Tap "+ Add Field" below to configure parameters, limits, alerts, VFD conditions, or personnel selectors.',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                            fontSize: 11.5, color: Colors.grey),
                                      ),
                                    ],
                                  ),
                                )
                              else
                                ListView.builder(
                                  shrinkWrap: true,
                                  physics: const NeverScrollableScrollPhysics(),
                                  itemCount: _fields.length,
                                  itemBuilder: (context, idx) {
                                    final f = _fields[idx];
                                    final type =
                                        (f['type'] ?? 'text').toString();
                                    final color = _colorForFieldType(type);
                                    return Container(
                                      margin: const EdgeInsets.only(bottom: 8),
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 10, vertical: 8),
                                      decoration: BoxDecoration(
                                        color: Colors.white
                                            .withValues(alpha: 0.04),
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                          color: Colors.white
                                              .withValues(alpha: 0.1),
                                        ),
                                      ),
                                      child: Row(
                                        children: [
                                          Container(
                                            width: 32,
                                            height: 32,
                                            decoration: BoxDecoration(
                                              color:
                                                  color.withValues(alpha: 0.14),
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                            child: Icon(
                                              _iconForFieldType(type),
                                              size: 16,
                                              color: color,
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: InkWell(
                                              onTap: () =>
                                                  _openFieldEditor(index: idx),
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    (f['name'] ?? '').toString(),
                                                    style: const TextStyle(
                                                      fontSize: 13.5,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 2),
                                                  Text(
                                                    _summarizeField(f),
                                                    style: const TextStyle(
                                                      fontSize: 11,
                                                      color: Colors.grey,
                                                    ),
                                                    maxLines: 2,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                          Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              InkWell(
                                                onTap: idx > 0
                                                    ? () => setState(() {
                                                          final item = _fields
                                                              .removeAt(idx);
                                                          _fields.insert(
                                                              idx - 1, item);
                                                        })
                                                    : null,
                                                child: Icon(
                                                  Icons.keyboard_arrow_up,
                                                  size: 18,
                                                  color: idx > 0
                                                      ? Colors.white70
                                                      : Colors.white24,
                                                ),
                                              ),
                                              InkWell(
                                                onTap: idx < _fields.length - 1
                                                    ? () => setState(() {
                                                          final item = _fields
                                                              .removeAt(idx);
                                                          _fields.insert(
                                                              idx + 1, item);
                                                        })
                                                    : null,
                                                child: Icon(
                                                  Icons.keyboard_arrow_down,
                                                  size: 18,
                                                  color:
                                                      idx < _fields.length - 1
                                                          ? Colors.white70
                                                          : Colors.white24,
                                                ),
                                              ),
                                            ],
                                          ),
                                          IconButton(
                                            visualDensity:
                                                VisualDensity.compact,
                                            tooltip: 'Edit field',
                                            icon: const Icon(
                                                Icons.edit_outlined,
                                                size: 17,
                                                color: Colors.blueAccent),
                                            onPressed: () =>
                                                _openFieldEditor(index: idx),
                                          ),
                                          IconButton(
                                            visualDensity:
                                                VisualDensity.compact,
                                            tooltip: 'Delete field',
                                            icon: const Icon(
                                                Icons.delete_outline,
                                                size: 17,
                                                color: Colors.redAccent),
                                            onPressed: () => setState(
                                                () => _fields.removeAt(idx)),
                                          ),
                                        ],
                                      ),
                                    );
                                  },
                                ),
                              const SizedBox(height: 10),
                              SizedBox(
                                width: double.infinity,
                                child: OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    side: BorderSide(
                                      color: AppColors.primaryLight
                                          .withValues(alpha: 0.6),
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                        vertical: 12),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ),
                                  icon: const Icon(Icons.add, size: 18),
                                  label: const Text(
                                    'Add Field',
                                    style:
                                        TextStyle(fontWeight: FontWeight.bold),
                                  ),
                                  onPressed: () => _openFieldEditor(),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                // Sticky Bottom Save Bar
                Container(
                  color: const Color(0xFF0F172A),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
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
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        icon: const Icon(Icons.save_outlined, size: 19),
                        label: Text(
                          _isEditing ? 'Update Checklist' : 'Save Checklist',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        onPressed: _isSaving ? null : _save,
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _sectionCard({
    required String title,
    required IconData icon,
    required List<Widget> children,
    Widget? trailing,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: AppColors.primaryLight),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
          const Divider(height: 18),
          ...children,
        ],
      ),
    );
  }

  InputDecoration _inputDecoration(String label, IconData icon,
      {String? hint}) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: Icon(icon, size: 19),
      isDense: true,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
    );
  }
}

/// Clean modal bottom sheet for adding or editing any checklist field
/// (numeric with limits, toggle with warn/critical options, stepper,
/// personnel with role, text, group, and conditional visibility).
class _FieldEditorSheet extends StatefulWidget {
  final Map<String, dynamic>? initialField;
  final List<String> existingGroups;
  final List<Map<String, dynamic>> parentToggleFields;

  const _FieldEditorSheet({
    this.initialField,
    required this.existingGroups,
    required this.parentToggleFields,
  });

  @override
  State<_FieldEditorSheet> createState() => _FieldEditorSheetState();
}

class _FieldEditorSheetState extends State<_FieldEditorSheet> {
  final _nameCtrl = TextEditingController();
  final _groupCtrl = TextEditingController();
  final _optionsCtrl = TextEditingController();
  final _normalRangeCtrl = TextEditingController();
  final _nominalCtrl = TextEditingController();
  final _warnMinCtrl = TextEditingController();
  final _warnMaxCtrl = TextEditingController();
  final _critMinCtrl = TextEditingController();
  final _critMaxCtrl = TextEditingController();
  final _supplyVoltageCtrl = TextEditingController();
  final _nominalImpedanceCtrl = TextEditingController();

  String _type = 'numeric';
  String _selectedRole = PlantPersonnelRoles.electricalEngineer;
  final Set<String> _warnOptions = {};
  final Set<String> _critOptions = {};
  bool _enableCondition = false;
  final List<Map<String, String>> _conditions = [];

  @override
  void initState() {
    super.initState();
    final f = widget.initialField;
    if (f != null) {
      _nameCtrl.text = (f['name'] ?? '').toString();
      _groupCtrl.text = (f['group'] ?? '').toString();
      _type = (f['type'] ?? 'numeric').toString();
      _optionsCtrl.text =
          (f['options'] as List? ?? []).map((e) => e.toString()).join(', ');
      _normalRangeCtrl.text = (f['normalRange'] ?? '').toString();
      _nominalCtrl.text = f['nominalValue']?.toString() ?? '';
      _warnMinCtrl.text = f['warningMin']?.toString() ?? '';
      _warnMaxCtrl.text = f['warningMax']?.toString() ?? '';
      _critMinCtrl.text = f['criticalMin']?.toString() ?? '';
      _critMaxCtrl.text = f['criticalMax']?.toString() ?? '';
      _supplyVoltageCtrl.text = f['supplyVoltage']?.toString() ?? '';
      _nominalImpedanceCtrl.text = f['nominalImpedance']?.toString() ?? '';
      _warnOptions.addAll(
          (f['warnOptions'] as List? ?? []).map((e) => e.toString()));
      _critOptions.addAll(
          (f['criticalOptions'] as List? ?? []).map((e) => e.toString()));
      final role = (f['role'] ?? '').toString();
      if (PlantPersonnelRoles.all.contains(role)) {
        _selectedRole = role;
      }
      final rawAll = f['showWhenAll'] as List?;
      if (rawAll != null && rawAll.isNotEmpty) {
        _enableCondition = true;
        for (final c in rawAll) {
          if (c is Map) {
            _conditions.add({
              'field': (c['field'] ?? '').toString(),
              'equals': (c['equals'] ?? '').toString(),
            });
          }
        }
      } else {
        final swField = (f['showWhenField'] ?? '').toString().trim();
        if (swField.isNotEmpty) {
          _enableCondition = true;
          _conditions.add({
            'field': swField,
            'equals': (f['showWhenEquals'] ?? '').toString(),
          });
        }
      }
    } else {
      _optionsCtrl.text = 'Running, Stopped';
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _groupCtrl.dispose();
    _optionsCtrl.dispose();
    _normalRangeCtrl.dispose();
    _nominalCtrl.dispose();
    _warnMinCtrl.dispose();
    _warnMaxCtrl.dispose();
    _critMinCtrl.dispose();
    _critMaxCtrl.dispose();
    _supplyVoltageCtrl.dispose();
    _nominalImpedanceCtrl.dispose();
    super.dispose();
  }

  List<String> get _parsedOptions => _optionsCtrl.text
      .split(',')
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toList();

  void _save() {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Field name is required.')),
      );
      return;
    }

    final field = <String, dynamic>{
      'name': name,
      'type': _type,
    };

    final group = _groupCtrl.text.trim();
    if (group.isNotEmpty) field['group'] = group;

    if (_type == 'numeric') {
      final range = _normalRangeCtrl.text.trim();
      if (range.isNotEmpty) field['normalRange'] = range;
      final nom = double.tryParse(_nominalCtrl.text.trim());
      final wMin = double.tryParse(_warnMinCtrl.text.trim());
      final wMax = double.tryParse(_warnMaxCtrl.text.trim());
      final cMin = double.tryParse(_critMinCtrl.text.trim());
      final cMax = double.tryParse(_critMaxCtrl.text.trim());
      final vSup = double.tryParse(_supplyVoltageCtrl.text.trim());
      final zNom = double.tryParse(_nominalImpedanceCtrl.text.trim());
      if (nom != null) field['nominalValue'] = nom;
      if (wMin != null) field['warningMin'] = wMin;
      if (wMax != null) field['warningMax'] = wMax;
      if (cMin != null) field['criticalMin'] = cMin;
      if (cMax != null) field['criticalMax'] = cMax;
      if (vSup != null && vSup > 0) field['supplyVoltage'] = vSup;
      if (zNom != null && zNom > 0) field['nominalImpedance'] = zNom;
    } else if (_type == 'toggle') {
      final opts = _parsedOptions;
      if (opts.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Enter at least one toggle option.')),
        );
        return;
      }
      field['options'] = opts;
      final warn = _warnOptions.where((o) => opts.contains(o)).toList();
      final crit = _critOptions.where((o) => opts.contains(o)).toList();
      if (warn.isNotEmpty) field['warnOptions'] = warn;
      if (crit.isNotEmpty) field['criticalOptions'] = crit;
    } else if (_type == 'personnel') {
      field['role'] = _selectedRole;
    }

    if (_enableCondition) {
      final validConds = _conditions
          .where((c) =>
              (c['field'] ?? '').trim().isNotEmpty &&
              (c['equals'] ?? '').trim().isNotEmpty)
          .map((c) => {
                'field': c['field']!.trim(),
                'equals': c['equals']!.trim(),
              })
          .toList();
      if (validConds.length == 1) {
        field['showWhenField'] = validConds.first['field'];
        field['showWhenEquals'] = validConds.first['equals'];
      } else if (validConds.length > 1) {
        field['showWhenAll'] = validConds;
      }
    }

    Navigator.pop(context, field);
  }

  @override
  Widget build(BuildContext context) {

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: DraggableScrollableSheet(
        initialChildSize: 0.82,
        maxChildSize: 0.95,
        minChildSize: 0.5,
        expand: false,
        builder: (_, scrollCtrl) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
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
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.initialField == null ? 'Add Field' : 'Edit Field',
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const Divider(height: 14),
              Expanded(
                child: ListView(
                  controller: scrollCtrl,
                  children: [
                    TextField(
                      controller: _nameCtrl,
                      decoration: InputDecoration(
                        labelText: 'Field Label / Name',
                        hintText: 'e.g. RWP-1 VFD Current (A)',
                        isDense: true,
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _groupCtrl,
                      decoration: InputDecoration(
                        labelText: 'Group / Section (Optional)',
                        hintText: 'e.g. RWP-1, Temperatures, Safety',
                        isDense: true,
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                    if (widget.existingGroups.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: widget.existingGroups.map((g) {
                          return ActionChip(
                            visualDensity: VisualDensity.compact,
                            label: Text(g, style: const TextStyle(fontSize: 11)),
                            onPressed: () =>
                                setState(() => _groupCtrl.text = g),
                          );
                        }).toList(),
                      ),
                    ],
                    const SizedBox(height: 14),
                    const Text(
                      'Field Type',
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Colors.grey),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        for (final entry in const [
                          ('numeric', 'Numeric'),
                          ('toggle', 'Toggle'),
                          ('stepper', 'Stepper (Qty)'),
                          ('personnel', 'Personnel'),
                          ('text', 'Text'),
                        ])
                          ChoiceChip(
                            label: Text(entry.$2,
                                style: const TextStyle(fontSize: 12)),
                            selected: _type == entry.$1,
                            selectedColor: AppColors.primary,
                            onSelected: (sel) {
                              if (sel) setState(() => _type = entry.$1);
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Type-specific settings
                    if (_type == 'numeric') ...[
                      // Optional Space Heater / Ohmic Load Calculator (I = V / Z)
                      Container(
                        padding: const EdgeInsets.all(10),
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(
                          color: Colors.cyanAccent.withValues(alpha: 0.05),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: Colors.cyanAccent.withValues(alpha: 0.2),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Text(
                              'Heater / Load Auto-Limits (Optional: I = V / Z)',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: Colors.cyanAccent,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: _supplyVoltageCtrl,
                                    keyboardType:
                                        const TextInputType.numberWithOptions(
                                            decimal: true),
                                    decoration: InputDecoration(
                                      labelText: 'Supply V',
                                      hintText: '230',
                                      isDense: true,
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: TextField(
                                    controller: _nominalImpedanceCtrl,
                                    keyboardType:
                                        const TextInputType.numberWithOptions(
                                            decimal: true),
                                    decoration: InputDecoration(
                                      labelText: 'Impedance (Ω)',
                                      hintText: '174',
                                      isDense: true,
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.cyan.shade800,
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 10, vertical: 10),
                                  ),
                                  onPressed: () {
                                    final v = double.tryParse(
                                        _supplyVoltageCtrl.text.trim());
                                    final z = double.tryParse(
                                        _nominalImpedanceCtrl.text.trim());
                                    if (v == null || v <= 0 || z == null || z <= 0) {
                                      return;
                                    }
                                    final iNom = v / z;
                                    setState(() {
                                      _nominalCtrl.text = iNom.toStringAsFixed(2);
                                      _warnMinCtrl.text =
                                          (iNom * 0.85).toStringAsFixed(2);
                                      _warnMaxCtrl.text =
                                          (iNom * 1.15).toStringAsFixed(2);
                                      _critMinCtrl.text =
                                          (iNom * 0.70).toStringAsFixed(2);
                                      _critMaxCtrl.text =
                                          (iNom * 1.30).toStringAsFixed(2);
                                      _normalRangeCtrl.text =
                                          '${v.toStringAsFixed(0)}V / ${z.toStringAsFixed(0)}Ω ≈ ${iNom.toStringAsFixed(2)} A (±15%)';
                                    });
                                  },
                                  child: const Text('Calc',
                                      style: TextStyle(fontSize: 12)),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      TextField(
                        controller: _normalRangeCtrl,
                        decoration: InputDecoration(
                          labelText: 'Normal Range Label (Shown to user)',
                          hintText: 'e.g. Normal: 0–150 A',
                          isDense: true,
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _nominalCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: InputDecoration(
                          labelText: 'Nominal Value (Optional)',
                          isDense: true,
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'Warning Limits (Amber)',
                        style:
                            TextStyle(fontSize: 11.5, color: Colors.orangeAccent),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _warnMinCtrl,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                      decimal: true),
                              decoration: InputDecoration(
                                labelText: 'Warn Min',
                                isDense: true,
                                border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(10)),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: _warnMaxCtrl,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                      decimal: true),
                              decoration: InputDecoration(
                                labelText: 'Warn Max',
                                isDense: true,
                                border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(10)),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'Critical Limits (Red)',
                        style:
                            TextStyle(fontSize: 11.5, color: Colors.redAccent),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _critMinCtrl,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                      decimal: true),
                              decoration: InputDecoration(
                                labelText: 'Crit Min',
                                isDense: true,
                                border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(10)),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: _critMaxCtrl,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                      decimal: true),
                              decoration: InputDecoration(
                                labelText: 'Crit Max',
                                isDense: true,
                                border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(10)),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ] else if (_type == 'toggle') ...[
                      TextField(
                        controller: _optionsCtrl,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          labelText: 'Options (comma separated)',
                          hintText: 'e.g. Auto, Manual, Off',
                          isDense: true,
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                      if (_parsedOptions.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        const Text(
                          'Warning / Check Options (Amber)',
                          style: TextStyle(
                              fontSize: 11.5, color: Colors.orangeAccent),
                        ),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: _parsedOptions.map((opt) {
                            final sel = _warnOptions.contains(opt);
                            return FilterChip(
                              label: Text(opt,
                                  style: const TextStyle(fontSize: 11.5)),
                              selected: sel,
                              selectedColor:
                                  Colors.orange.withValues(alpha: 0.3),
                              onSelected: (v) => setState(() {
                                if (v) {
                                  _warnOptions.add(opt);
                                  _critOptions.remove(opt);
                                } else {
                                  _warnOptions.remove(opt);
                                }
                              }),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          'Critical / Alert Options (Red)',
                          style: TextStyle(
                              fontSize: 11.5, color: Colors.redAccent),
                        ),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: _parsedOptions.map((opt) {
                            final sel = _critOptions.contains(opt);
                            return FilterChip(
                              label: Text(opt,
                                  style: const TextStyle(fontSize: 11.5)),
                              selected: sel,
                              selectedColor: Colors.red.withValues(alpha: 0.3),
                              onSelected: (v) => setState(() {
                                if (v) {
                                  _critOptions.add(opt);
                                  _warnOptions.remove(opt);
                                } else {
                                  _critOptions.remove(opt);
                                }
                              }),
                            );
                          }).toList(),
                        ),
                      ],
                    ] else if (_type == 'personnel') ...[
                      DropdownButtonFormField<String>(
                        value: _selectedRole,
                        isExpanded: true,
                        dropdownColor: const Color(0xFF1E293B),
                        decoration: InputDecoration(
                          labelText: 'Personnel Role',
                          isDense: true,
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                        items: PlantPersonnelRoles.all
                            .map((r) =>
                                DropdownMenuItem(value: r, child: Text(r)))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => _selectedRole = v);
                        },
                      ),
                    ],

                    // Conditional Visibility (Supports 1 or multiple AND rules)
                    if (widget.parentToggleFields.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text(
                          'Conditional Visibility (e.g. Running & VFD)',
                          style: TextStyle(
                              fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                        subtitle: const Text(
                          'Show this field only when ALL selected rules match.',
                          style: TextStyle(fontSize: 11),
                        ),
                        value: _enableCondition,
                        onChanged: (val) => setState(() {
                          _enableCondition = val;
                          if (val && _conditions.isEmpty) {
                            _conditions.add({'field': '', 'equals': ''});
                          }
                        }),
                      ),
                      if (_enableCondition) ...[
                        ..._conditions.asMap().entries.map((entry) {
                          final idx = entry.key;
                          final cond = entry.value;
                          final pFieldName = cond['field'] ?? '';
                          final pOptions = pFieldName.isEmpty
                              ? <String>[]
                              : (widget.parentToggleFields
                                      .firstWhere(
                                        (f) => f['name'] == pFieldName,
                                        orElse: () => <String, dynamic>{},
                                      )['options'] as List? ??
                                  [])
                                  .map((e) => e.toString())
                                  .toList();
                          return Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.04),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.1),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: DropdownButtonFormField<String>(
                                        value: widget.parentToggleFields.any(
                                                (f) => f['name'] == pFieldName)
                                            ? pFieldName
                                            : null,
                                        isExpanded: true,
                                        dropdownColor: const Color(0xFF1E293B),
                                        decoration: InputDecoration(
                                          labelText: idx == 0
                                              ? 'Show when field...'
                                              : 'AND field...',
                                          isDense: true,
                                          border: OutlineInputBorder(
                                              borderRadius:
                                                  BorderRadius.circular(8)),
                                        ),
                                        items: widget.parentToggleFields
                                            .map((f) => DropdownMenuItem<String>(
                                                  value: f['name'].toString(),
                                                  child: Text(
                                                    f['name'].toString(),
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                  ),
                                                ))
                                            .toList(),
                                        onChanged: (v) => setState(() {
                                          cond['field'] = v ?? '';
                                          cond['equals'] = '';
                                        }),
                                      ),
                                    ),
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      icon: const Icon(Icons.close,
                                          size: 18, color: Colors.redAccent),
                                      onPressed: () => setState(
                                          () => _conditions.removeAt(idx)),
                                    ),
                                  ],
                                ),
                                if (pOptions.isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  Wrap(
                                    spacing: 6,
                                    children: pOptions.map((opt) {
                                      final sel = cond['equals'] == opt;
                                      return ChoiceChip(
                                        visualDensity: VisualDensity.compact,
                                        label: Text(opt,
                                            style:
                                                const TextStyle(fontSize: 11)),
                                        selected: sel,
                                        selectedColor: AppColors.primary,
                                        onSelected: (s) {
                                          if (s) {
                                            setState(
                                                () => cond['equals'] = opt);
                                          }
                                        },
                                      );
                                    }).toList(),
                                  ),
                                ],
                              ],
                            ),
                          );
                        }),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed: () => setState(() =>
                                _conditions.add({'field': '', 'equals': ''})),
                            icon: const Icon(Icons.add, size: 16),
                            label: const Text('Add AND Condition',
                                style: TextStyle(fontSize: 12)),
                          ),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
                icon: const Icon(Icons.check, size: 18),
                label: Text(
                  widget.initialField == null ? 'Add Field' : 'Update Field',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                onPressed: _save,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
