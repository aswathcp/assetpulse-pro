import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:asset_pulse_pro/core/constants/app_colors.dart';
import 'package:asset_pulse_pro/core/services/auth_service.dart';
import 'package:asset_pulse_pro/core/services/firestore_service.dart';
import 'package:asset_pulse_pro/core/services/hierarchy_service.dart';
import 'package:asset_pulse_pro/core/utils/permission_helper.dart';
import 'package:asset_pulse_pro/core/widgets/glass_container.dart';
import 'package:asset_pulse_pro/core/widgets/pulse_loading.dart';

/// Standardized roles for non-registered shift/plant personnel used in checklists.
class PlantPersonnelRoles {
  static const String shiftSuperintendent = 'Shift Superintendent (SS)';
  static const String crEngineer = 'Control Room Engineer';
  static const String mechEngineer = 'Mechanical Engineer';
  static const String instTechnician = 'Instrumentation Technician';
  static const String electricalEngineer = 'Electrical Engineer';
  static const String electrician = 'Electrician';

  static const List<String> all = [
    shiftSuperintendent,
    electricalEngineer,
    electrician,
    crEngineer,
    mechEngineer,
    instTechnician,
  ];
}

class PlantPersonnelPage extends StatefulWidget {
  const PlantPersonnelPage({super.key});

  @override
  State<PlantPersonnelPage> createState() => _PlantPersonnelPageState();
}

class _PlantPersonnelPageState extends State<PlantPersonnelPage> {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final TextEditingController _searchController = TextEditingController();

  List<String> _plants = [];
  List<String> _units = [];
  String? _selectedPlant;
  String? _selectedUnit;
  String? _filterRole;
  bool _isPlantLocked = false;
  bool _isUnitLocked = false;
  bool _isLoadingScope = true;

  @override
  void initState() {
    super.initState();
    _loadScope();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadScope() async {
    setState(() => _isLoadingScope = true);
    final user = AuthService().currentUser;
    if (user == null) {
      if (mounted) setState(() => _isLoadingScope = false);
      return;
    }
    final profile = await FirestoreService().getUserProfile(user.uid);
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

  Future<void> _showAddEditDialog({String? docId, Map<String, dynamic>? existing}) async {
    final nameCtrl = TextEditingController(text: existing?['name']?.toString() ?? '');
    final empCtrl = TextEditingController(text: existing?['employeeId']?.toString() ?? '');
    String selectedRole = existing?['role']?.toString() ?? PlantPersonnelRoles.shiftSuperintendent;
    if (selectedRole == 'Shift Engineer') {
      selectedRole = PlantPersonnelRoles.electricalEngineer;
    } else if (selectedRole == 'BF1 Control Room Engineer' ||
        selectedRole == 'BF2 Control Room Engineer') {
      selectedRole = PlantPersonnelRoles.crEngineer;
    }
    if (!PlantPersonnelRoles.all.contains(selectedRole)) {
      selectedRole = PlantPersonnelRoles.shiftSuperintendent;
    }

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          scrollable: true,
          title: Text(docId == null ? 'Add Plant Personnel' : 'Edit Plant Personnel'),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Full Name *', border: OutlineInputBorder(), isDense: true),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: selectedRole,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Role / Category *', border: OutlineInputBorder(), isDense: true),
                  items: PlantPersonnelRoles.all
                      .map((r) => DropdownMenuItem(value: r, child: Text(r, overflow: TextOverflow.ellipsis)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDlg(() => selectedRole = v);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: empCtrl,
                  decoration: const InputDecoration(labelText: 'Employee Code (Optional)', border: OutlineInputBorder(), isDense: true),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () {
                if (nameCtrl.text.trim().isEmpty) return;
                Navigator.pop(ctx, true);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );

    if (saved == true) {
      final data = {
        'name': nameCtrl.text.trim(),
        'role': selectedRole,
        'employeeId': empCtrl.text.trim(),
        'plantId': _selectedPlant ?? 'ALL',
        'unitId': _selectedUnit ?? 'ALL',
        'updatedAt': FieldValue.serverTimestamp(),
      };
      if (docId == null) {
        await _db.collection('plant_personnel').add({
          ...data,
          'createdAt': FieldValue.serverTimestamp(),
        });
      } else {
        await _db.collection('plant_personnel').doc(docId).set(data, SetOptions(merge: true));
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(docId == null ? 'Personnel added!' : 'Personnel updated!'),
            backgroundColor: Colors.green.shade800,
          ),
        );
      }
    }

    nameCtrl.dispose();
    empCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoadingScope) {
      return const Scaffold(body: Center(child: PulseLoading(size: 44)));
    }

    Query query = _db.collection('plant_personnel');
    if (_selectedPlant != null && _selectedPlant!.isNotEmpty) {
      query = query.where('plantId', isEqualTo: _selectedPlant);
    }
    if (_selectedUnit != null && _selectedUnit!.isNotEmpty) {
      query = query.where('unitId', isEqualTo: _selectedUnit);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Plant Personnel Directory')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showAddEditDialog(),
        backgroundColor: AppColors.primary,
        icon: const Icon(Icons.person_add_alt_1, color: Colors.white),
        label: const Text('Add Personnel', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: GlassContainer(
              borderRadius: 14,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            key: ValueKey('pp_p_${_selectedPlant ?? ''}'),
                            initialValue: _plants.contains(_selectedPlant) ? _selectedPlant : null,
                            isExpanded: true,
                            decoration: const InputDecoration(labelText: 'Plant', border: InputBorder.none, isDense: true),
                            items: _plants.map((e) => DropdownMenuItem(value: e, child: Text(e, style: const TextStyle(fontWeight: FontWeight.bold)))).toList(),
                            onChanged: _isPlantLocked
                                ? null
                                : (v) => setState(() {
                                      _selectedPlant = v;
                                      _updateUnitList();
                                    }),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            key: ValueKey('pp_u_${_selectedPlant ?? ''}_${_selectedUnit ?? ''}'),
                            initialValue: _units.contains(_selectedUnit) ? _selectedUnit : null,
                            isExpanded: true,
                            decoration: const InputDecoration(labelText: 'Unit', border: InputBorder.none, isDense: true),
                            items: _units.map((e) => DropdownMenuItem(value: e, child: Text(e, style: const TextStyle(fontWeight: FontWeight.bold)))).toList(),
                            onChanged: _isUnitLocked ? null : (v) => setState(() => _selectedUnit = v),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _searchController,
                      decoration: const InputDecoration(
                        hintText: 'Search name, role, or employee ID...',
                        prefixIcon: Icon(Icons.search, size: 18),
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ],
                ),
              ),
            ),
          ),
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: const Text('All Roles', style: TextStyle(fontSize: 11.5)),
                    selected: _filterRole == null,
                    onSelected: (_) => setState(() => _filterRole = null),
                  ),
                ),
                ...PlantPersonnelRoles.all.map((role) => Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text(role, style: const TextStyle(fontSize: 11)),
                        selected: _filterRole == role,
                        onSelected: (sel) => setState(() => _filterRole = sel ? role : null),
                      ),
                    )),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: query.snapshots(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: PulseLoading(size: 36));
                }
                final q = _searchController.text.trim().toLowerCase();
                final docs = (snapshot.data?.docs ?? []).where((doc) {
                  final data = doc.data() as Map<String, dynamic>;
                  if (_filterRole != null && data['role'] != _filterRole) return false;
                  if (q.isEmpty) return true;
                  return (data['name'] ?? '').toString().toLowerCase().contains(q) ||
                      (data['role'] ?? '').toString().toLowerCase().contains(q) ||
                      (data['employeeId'] ?? '').toString().toLowerCase().contains(q);
                }).toList();

                if (docs.isEmpty) {
                  return const Center(
                    child: Text(
                      'No personnel added yet.\nTap "Add Personnel" to add SS, CR Engineers,\nMech Engineers & Inst Technicians.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.grey),
                    ),
                  );
                }

                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 90),
                  itemCount: docs.length,
                  itemBuilder: (context, index) {
                    final doc = docs[index];
                    final data = doc.data() as Map<String, dynamic>;
                    final name = data['name']?.toString() ?? 'Unknown';
                    final role = data['role']?.toString() ?? '';
                    final empId = data['employeeId']?.toString() ?? '';
                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: const CircleAvatar(child: Icon(Icons.person_outline)),
                        title: Text(name, style: const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text(
                          [
                            role,
                            if (empId.isNotEmpty) 'Emp: $empId',
                          ].join(' • '),
                          style: const TextStyle(fontSize: 12),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(Icons.edit, size: 18, color: AppColors.accent),
                              onPressed: () => _showAddEditDialog(docId: doc.id, existing: data),
                            ),
                            IconButton(
                              icon: const Icon(Icons.delete_outline, size: 18, color: Colors.redAccent),
                              onPressed: () => _db.collection('plant_personnel').doc(doc.id).delete(),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
