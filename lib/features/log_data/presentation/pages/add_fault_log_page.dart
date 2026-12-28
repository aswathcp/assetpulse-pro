import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../../../../core/services/firestore_service.dart';
import '../../../../core/services/ai_fault_log_service.dart';
import '../../../../core/services/ai_provider_service.dart';
import '../../../../core/widgets/gemini_settings_dialog.dart';
import '../../../../core/widgets/glass_container.dart';
import '../../../../core/widgets/animated_gradient_background.dart';
import '../../../../core/widgets/pulse_loading.dart';
import '../../../../core/widgets/searchable_selection_field.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_roles.dart';
import '../../../home/presentation/widgets/custom_app_bar.dart';
import '../../../assets/data/models/fault_log_model.dart';
import '../../../assets/data/models/master_equipment_model.dart';
import '../../../assets/data/models/asset_model.dart';
import '../../../admin/data/models/workman_model.dart';
import '../../../../core/services/hierarchy_service.dart';
import '../../../../core/utils/permission_helper.dart';

class AddFaultLogPage extends StatefulWidget {
  final String? masterEquipmentId;
  final String? masterEquipmentName;
  final String? assetId; // Optional asset context
  final String? plantId; // Active Plant Scope
  final String? unitId;  // Active Unit Scope

  const AddFaultLogPage({
    super.key,
    this.masterEquipmentId,
    this.masterEquipmentName,
    this.assetId,
    this.plantId,
    this.unitId,
  });

  @override
  State<AddFaultLogPage> createState() => _AddFaultLogPageState();
}

class _AddFaultLogPageState extends State<AddFaultLogPage> {
  final _formKey = GlobalKey<FormState>();
  bool _isSaving = false;
  bool _isLoading = true;

  // Scope State (Plant & Unit)
  UserScope? _userScope;
  String? _activePlant;
  String? _activeUnit;
  List<String> _plants = [];
  List<String> _units = [];
  bool _isPlantLocked = false;
  bool _isUnitLocked = false;

  // AI Assistant State
  bool _showAiCard = true;
  bool _isAiParsing = false;
  bool _hasGeminiApiKey = false;
  String _aiProviderBadge = 'OFFLINE SMART NLP';
  final _aiPromptController = TextEditingController();
  ParsedFaultLogDraft? _lastAiDraft;
  String? _aiFeedbackMessage;

  // Primary Fields
  FaultCategory _selectedCategory = FaultCategory.electrical;
  FaultPriority _selectedPriority = FaultPriority.medium;
  FaultStatus _selectedStatus = FaultStatus.pending;
  PendingReason _selectedPendingReason = PendingReason.none;
  WorkShift _selectedShift = WorkShift.as;
  DateTime _selectedShiftDate = DateTime.now();
  DateTime? _occurredAt;
  DateTime? _restoredAt;

  final _causeController = TextEditingController();
  final _odcController = TextEditingController();
  final _actionController = TextEditingController();
  final _downtimeController = TextEditingController();

  // Equipment & Sub-Asset State
  String? _selectedEquipmentId;
  List<MasterEquipmentModel> _allEquipments = [];

  String? _selectedAssetId;
  List<AssetModel> _equipmentSubAssets = [];
  bool _isLoadingSubAssets = false;

  // Catalogs
  List<Map<String, dynamic>> _allFaultTypes = [];
  List<Map<String, dynamic>> _allOdcCauses = [];
  String? _selectedFaultTypeId;
  String? _selectedOdcId;

  // Personnel State
  List<Map<String, dynamic>> _availableUsers = [];
  final List<String> _selectedEngineerIds = [];
  final List<String> _selectedEngineerNames = [];
  List<WorkmanModel> _registeredWorkmen = [];
  final List<String> _selectedOtherPersonnelIds = [];
  final List<String> _selectedOtherPersonnelNames = [];

  // ODC State
  bool _isOdcApplicable = false;
  bool _isOdcClosed = false;

  // Tri-Axial ODC State (ISO 14224: Component Part, Defect Mode, Root Cause)
  String? _selectedOdcObject;
  String? _selectedOdcDamage;
  String? _selectedOdcCause;
  List<String> _selectedOdcDamages = [];
  List<String> _selectedOdcCauses = [];

  void _updateOdcSummaryText() {
    final effectiveDamages = _selectedOdcDamages.isNotEmpty
        ? _selectedOdcDamages.join(', ')
        : (_selectedOdcDamage ?? '');
    final effectiveCauses = _selectedOdcCauses.isNotEmpty
        ? _selectedOdcCauses.join(', ')
        : (_selectedOdcCause ?? '');

    final parts = [
      if (_selectedOdcObject != null && _selectedOdcObject!.isNotEmpty) 'Object: $_selectedOdcObject',
      if (effectiveDamages.isNotEmpty) 'Damage: $effectiveDamages',
      if (effectiveCauses.isNotEmpty) 'Cause: $effectiveCauses',
    ];
    if (parts.isNotEmpty) {
      _odcController.text = parts.join(' | ');
    }
  }

  @override
  void initState() {
    super.initState();
    _selectedEquipmentId = (widget.masterEquipmentId != null && widget.masterEquipmentId!.isNotEmpty)
        ? widget.masterEquipmentId
        : null;
    _selectedAssetId = (widget.assetId != null && widget.assetId!.isNotEmpty) ? widget.assetId : null;
    _activePlant = widget.plantId;
    _activeUnit = widget.unitId;
    _selectedShift = WorkShiftHelper.resolveCurrentShift();
    _selectedShiftDate = WorkShiftHelper.resolveShiftDate();
    _loadAllInitialData();
  }

  @override
  void dispose() {
    _aiPromptController.dispose();
    _causeController.dispose();
    _odcController.dispose();
    _actionController.dispose();
    _downtimeController.dispose();
    super.dispose();
  }

  Future<void> _loadAllInitialData() async {
    setState(() => _isLoading = true);
    try {
      await _loadScope();
      await _checkApiKey();
      await Future.wait([
        if (_selectedEquipmentId == null) _fetchEquipments(),
        _fetchUsers(),
        _fetchWorkmen(),
        _fetchCatalogs(),
      ]);
      if (_selectedEquipmentId != null) {
        await _fetchSubAssets(_selectedEquipmentId!);
      }
    } catch (e) {
      debugPrint('Error loading initial data for fault logging: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _checkApiKey() async {
    final providerService = AiProviderService();
    final provider = await providerService.getSelectedProvider();
    final configured = await providerService.hasConfiguredAi();
    if (mounted) {
      setState(() {
        _hasGeminiApiKey = configured;
        _aiProviderBadge = configured ? '${provider.name.toUpperCase()} CLOUD AI' : 'OFFLINE SMART NLP';
      });
    }
  }

  Future<void> _loadScope() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    final profile = await FirestoreService().getUserProfile(user.uid);
    if (profile == null) return;

    final userBusinessId = profile['businessId'] as String? ?? 'VISL';
    await HierarchyService().init(businessId: userBusinessId);

    final userScope = PermissionHelper.resolveUserScope(profile);
    _userScope = userScope;

    final allPlants = HierarchyService().getPlants();
    _plants = userScope.getAvailablePlants(allPlants);
    _isPlantLocked = userScope.isPlantLocked;
    _isUnitLocked = userScope.isUnitLocked;

    _activePlant = userScope.getInitialPlant(widget.plantId, _plants);
    _updateUnitList();

    // Auto-select logged-in user as attending engineer if none selected yet
    if (_selectedEngineerIds.isEmpty) {
      final myName = (profile['displayName'] ?? profile['name'] ?? user.displayName ?? 'Engineer').toString();
      _selectedEngineerIds.add(user.uid);
      _selectedEngineerNames.add(myName);
    }
  }

  void _updateUnitList() {
    if (_activePlant == null) {
      _units = [];
      _activeUnit = null;
    } else {
      final allUnits = HierarchyService().getUnitsForPlant(_activePlant!);
      if (_userScope != null) {
        _units = _userScope!.getAvailableUnits(_activePlant, allUnits);
        _activeUnit = _userScope!.getInitialUnit(_activePlant, widget.unitId, _units);
      } else {
        _units = allUnits.isNotEmpty ? allUnits : ['PID1', 'MCD'];
        if (!_units.contains(_activeUnit)) {
          _activeUnit = _units.isNotEmpty ? _units.first : null;
        }
      }
    }
  }

  void _onPlantChanged(String? newPlant) {
    if (newPlant == null || newPlant == _activePlant) return;
    setState(() {
      _activePlant = newPlant;
      _updateUnitList();
      _selectedEquipmentId = null;
      _selectedAssetId = null;
    });
    _fetchEquipments();
  }

  void _onUnitChanged(String? newUnit) {
    if (newUnit == null || newUnit == _activeUnit) return;
    setState(() {
      _activeUnit = newUnit;
      _selectedEquipmentId = null;
      _selectedAssetId = null;
    });
    _fetchEquipments();
  }


  Future<void> _fetchEquipments() async {
    Query query = FirebaseFirestore.instance.collection('master_equipments');
    if (_activePlant != null && _activePlant!.isNotEmpty && _activePlant != 'ALL' && _activePlant != 'GLOBAL') {
      query = query.where('plantId', isEqualTo: _activePlant);
    }
    if (_activeUnit != null && _activeUnit!.isNotEmpty && _activeUnit != 'ALL' && _activeUnit != 'GLOBAL') {
      query = query.where('unitId', isEqualTo: _activeUnit);
    }

    var snapshot = await query.get();
    // Fallback: If no equipments found for this unit/plant, fetch all so technician is never blocked
    if (snapshot.docs.isEmpty) {
      snapshot = await FirebaseFirestore.instance.collection('master_equipments').get();
    }

    if (mounted) {
      setState(() {
        _allEquipments = snapshot.docs
            .map((doc) => MasterEquipmentModel.fromMap(doc.data() as Map<String, dynamic>, doc.id))
            .toList();
      });
    }
  }

  Future<void> _fetchSubAssets(String equipmentId) async {
    setState(() => _isLoadingSubAssets = true);
    try {
      final snap = await FirebaseFirestore.instance
          .collection('assets')
          .where('masterEquipmentId', isEqualTo: equipmentId)
          .get();

      List<AssetModel> subAssets = snap.docs.map((d) => AssetModel.fromMap(d.data(), d.id)).toList();

      if (mounted) {
        setState(() {
          _equipmentSubAssets = subAssets;
          if (_selectedAssetId != null && !_equipmentSubAssets.any((a) => a.id == _selectedAssetId)) {
            _selectedAssetId = null;
          }
        });
      }
    } catch (e) {
      debugPrint('Error fetching sub-assets: $e');
    } finally {
      if (mounted) setState(() => _isLoadingSubAssets = false);
    }
  }

  Future<void> _fetchCatalogs() async {
    try {
      final ftSnap = await FirebaseFirestore.instance.collection('fault_types').get();
      var odcSnap = await FirebaseFirestore.instance.collection('odc').get();
      if (odcSnap.docs.isEmpty) {
        odcSnap = await FirebaseFirestore.instance.collection('odc_causes').get();
      }
      if (mounted) {
        setState(() {
          _allFaultTypes = ftSnap.docs.map((d) => {'id': d.id, ...d.data()}).toList();
          _allOdcCauses = odcSnap.docs.map((d) => {'id': d.id, ...d.data()}).toList();
        });
      }
    } catch (e) {
      debugPrint('Error fetching fault types and ODC causes: $e');
    }
  }

  Future<void> _fetchUsers() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      final profile = await FirestoreService().getUserProfile(user.uid);
      final String? businessId = profile?['businessId'];
      final String? plantId = profile?['plantId'];
      final String? unitId = profile?['unitId'];
      final String role = profile?['role'] ?? AppRoles.guest;
      final bool isAdmin = profile?['isAdmin'] == true;

      List<Map<String, dynamic>> users = [];
      if (role == AppRoles.developer || (isAdmin && plantId == null)) {
        users = await FirestoreService().getAllUsers();
      } else if (role == AppRoles.businessAdmin && businessId != null) {
        users = await FirestoreService().getAllUsers(businessId: businessId);
      } else if ((isAdmin || role == AppRoles.plantAdmin) && plantId != null) {
        users = await FirestoreService().getAllUsers(plantId: plantId);
      } else if (plantId != null && unitId != null) {
        users = await FirestoreService().getAllUsers(plantId: plantId, unitId: unitId);
      }

      if (mounted) {
        setState(() {
          _availableUsers = users;
        });
      }
    }
  }

  Future<void> _fetchWorkmen() async {
    FirestoreService().getWorkmenStream(activeOnly: true).listen((workmen) {
      if (mounted) setState(() => _registeredWorkmen = workmen);
    });
  }

  // --- AI LOGIC ---

  Future<void> _runAiAutoFill() async {
    final text = _aiPromptController.text.trim();
    if (text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please speak or type a brief maintenance observation first.'),
          backgroundColor: AppColors.warning,
        ),
      );
      return;
    }

    setState(() {
      _isAiParsing = true;
      _aiFeedbackMessage = null;
    });

    try {
      final draft = await AiFaultLogService().parseMaintenanceLog(
        rawPrompt: text,
        availableEquipments: _allEquipments,
        availableSubAssets: _equipmentSubAssets,
        availableFaultTypes: _allFaultTypes,
        availableOdcCauses: _allOdcCauses,
      );

      // Await sub-assets for the matched equipment so the Sub-Asset dropdown is populated & matched
      String? resolvedSubAssetId = draft.subAssetId;
      if (draft.equipmentId != null) {
        _selectedEquipmentId = draft.equipmentId;
        await _fetchSubAssets(draft.equipmentId!);
        if (resolvedSubAssetId == null && _equipmentSubAssets.isNotEmpty) {
          final normalizedLower = AiFaultLogService.normalizeIndustrialText(text).toLowerCase();
          resolvedSubAssetId = AiFaultLogService.matchBestSubAsset(
            normalizedLower,
            _equipmentSubAssets,
          )?.id;
        }
      }

      if (!mounted) return;
      setState(() {
        _lastAiDraft = draft;
        _isAiParsing = false;

        // Auto-populate form
        _causeController.text = draft.problemDescription;
        _actionController.text = draft.actionTaken;
        _selectedCategory = draft.category;
        _selectedPriority = draft.priority;
        _selectedShift = draft.shift;
        _selectedStatus = draft.status;

        if (draft.equipmentId != null) {
          _selectedEquipmentId = draft.equipmentId;
        }

        if (resolvedSubAssetId != null && _equipmentSubAssets.any((a) => a.id == resolvedSubAssetId)) {
          _selectedAssetId = resolvedSubAssetId;
        }

        if (draft.faultTypeId != null) {
          final filteredFts = _getFilteredFaultTypes();
          if (filteredFts.any((f) => f['id'].toString() == draft.faultTypeId)) {
            _selectedFaultTypeId = draft.faultTypeId;
          }
        }

        if (draft.isOdcApplicable || draft.odcObject != null || draft.odcCause != null || draft.odcDamages.isNotEmpty) {
          _isOdcApplicable = true;
          _isOdcClosed = draft.isOdcClosed;
          if (draft.odcObject != null && draft.odcObject!.isNotEmpty) {
            _selectedOdcObject = draft.odcObject;
          }
          if (draft.odcDamages.isNotEmpty) {
            _selectedOdcDamages = List.from(draft.odcDamages);
            _selectedOdcDamage = _selectedOdcDamages.first;
          } else if (draft.odcDamage != null && draft.odcDamage!.isNotEmpty) {
            _selectedOdcDamages = [draft.odcDamage!];
            _selectedOdcDamage = draft.odcDamage;
          }
          if (draft.odcCauses.isNotEmpty) {
            _selectedOdcCauses = List.from(draft.odcCauses);
            _selectedOdcCause = _selectedOdcCauses.first;
          } else if (draft.odcCause != null && draft.odcCause!.isNotEmpty) {
            _selectedOdcCauses = [draft.odcCause!];
            _selectedOdcCause = draft.odcCause;
          }
          _updateOdcSummaryText();
        }

        if (draft.downtimeMinutes != null && draft.downtimeMinutes! > 0) {
          _downtimeController.text = draft.downtimeMinutes.toString();
        }

        _aiFeedbackMessage = 'AI Formulated: ${draft.aiSummary}';
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.check_circle_outline, color: Colors.white, size: 19),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    draft.usedModel != null
                        ? 'AI (${draft.usedModel}) Auto-Filled & Classified fields!'
                        : 'Offline Smart NLP Engine Auto-Filled fields!',
                    style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w500),
                  ),
                ),
              ],
            ),
            backgroundColor: Colors.green.shade800,
            behavior: SnackBarBehavior.fixed,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    } catch (e) {
      setState(() => _isAiParsing = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('AI parse error: $e'), backgroundColor: AppColors.error),
        );
      }
    }
  }

  void _showApiKeyDialog() {
    showGeminiSettingsDialog(context, onUpdated: _checkApiKey);
  }



  // --- SAVE ACTION ---

  Future<void> _save() async {
    if (_selectedEquipmentId == null || _selectedEquipmentId!.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select target equipment.'), backgroundColor: AppColors.error),
      );
      return;
    }
    if (_selectedStatus == FaultStatus.closed &&
        _isOdcApplicable &&
        !_isOdcClosed) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Cannot resolve fault while ODC is still unresolved! Please resolve or close ODC first.'),
          backgroundColor: AppColors.warning,
        ),
      );
      return;
    }

    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSaving = true);
    try {
      final userId = FirebaseAuth.instance.currentUser?.uid ?? 'unknown';
      final matchedEq = _allEquipments.where((e) => e.id == _selectedEquipmentId).firstOrNull;
      
      // Determine effective scope: Use active user scope, fall back to equipment scope, then defaults
      final effectivePlant = (_activePlant != null && _activePlant!.isNotEmpty && _activePlant != 'ALL')
          ? _activePlant!
          : (matchedEq?.plantId ?? 'PLANT');
      final effectiveUnit = (_activeUnit != null && _activeUnit!.isNotEmpty && _activeUnit != 'ALL')
          ? _activeUnit!
          : (matchedEq?.unitId ?? 'UNIT');

      // Requirement: ID should start with plant-unit-faultid so no duplicate ID saves
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final rawLogId = 'FL-$timestamp';
      final logUniqueId = HierarchyService.prefixId(rawLogId, effectivePlant, effectiveUnit);

      final combinedDamage = _selectedOdcDamages.isNotEmpty
          ? _selectedOdcDamages.join(', ')
          : _selectedOdcDamage;
      final combinedCause = _selectedOdcCauses.isNotEmpty
          ? _selectedOdcCauses.join(', ')
          : _selectedOdcCause;

      final shiftDateStr = WorkShiftHelper.formatShiftDate(_selectedShiftDate);
      final currentUser = FirebaseAuth.instance.currentUser;
      final reportedByName = currentUser?.displayName?.trim().isNotEmpty == true
          ? currentUser!.displayName!.trim()
          : (currentUser?.email?.split('@').first ?? 'Engineer');

      final log = FaultLogModel(
        id: logUniqueId,
        masterEquipmentId: _selectedEquipmentId!,
        equipmentName: matchedEq?.name,
        equipmentType: matchedEq?.type,
        locationId: matchedEq?.locationId,
        panelRoomId: matchedEq?.panelRoomId,
        panelId: matchedEq?.panelId,
        feederId: matchedEq?.feederId,
        assetId: _selectedAssetId ?? widget.assetId,
        plantId: effectivePlant,
        unitId: effectiveUnit,
        reportedByUserId: userId,
        reportedByName: reportedByName,
        reportedAt: DateTime.now(),
        shiftDate: shiftDateStr,
        yearMonth: WorkShiftHelper.formatYearMonth(_selectedShiftDate),
        occurredAt: _occurredAt,
        restoredAt: _restoredAt,
        category: _selectedCategory,
        priority: _selectedPriority,
        faultTypeId: _selectedFaultTypeId,
        cause: _causeController.text.trim(),
        odcId: _isOdcApplicable ? _selectedOdcId : null,
        odc: _isOdcApplicable
            ? (_odcController.text.isNotEmpty
                ? _odcController.text.trim()
                : [_selectedOdcObject, combinedDamage, combinedCause]
                    .where((e) => e != null && e.isNotEmpty)
                    .join(' • '))
            : '',
        odcObject: _isOdcApplicable ? _selectedOdcObject : null,
        odcDamage: _isOdcApplicable ? combinedDamage : null,
        odcCause: _isOdcApplicable ? combinedCause : null,
        odcDamages: _isOdcApplicable ? _selectedOdcDamages : [],
        odcCauses: _isOdcApplicable ? _selectedOdcCauses : [],
        actionTaken: _actionController.text.trim(),
        status: _selectedStatus,
        pendingReason: _selectedStatus == FaultStatus.pending ? _selectedPendingReason : PendingReason.none,
        shift: _selectedShift,
        assignedEngineerIds: List<String>.from(_selectedEngineerIds),
        assignedEngineers: List<String>.from(_selectedEngineerNames),
        assignedTechnicianIds: List<String>.from(_selectedOtherPersonnelIds),
        assignedTechnicians: List<String>.from(_selectedOtherPersonnelNames),
        isOdcApplicable: _isOdcApplicable,
        isOdcClosed: _isOdcClosed,
        downtimeMinutes: int.tryParse(_downtimeController.text.trim()),
      );

      await FirestoreService().saveFaultLog(log);

      if (mounted) {
        final messenger = ScaffoldMessenger.of(context);
        Navigator.pop(context, true);
        messenger.showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.check_circle_outline, color: Colors.white, size: 19),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Fault log saved! ($effectivePlant/$effectiveUnit • $logUniqueId)',
                    style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w500),
                  ),
                ),
              ],
            ),
            backgroundColor: Colors.green.shade800,
            behavior: SnackBarBehavior.fixed,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Error saving fault log: $e',
              style: const TextStyle(color: Colors.white, fontSize: 12.5),
            ),
            backgroundColor: Colors.red.shade700,
            behavior: SnackBarBehavior.fixed,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  List<Map<String, dynamic>> _getFilteredFaultTypes() {
    final curCat = _selectedCategory.name.toLowerCase().trim();
    // Strictly live Firestore data - no hardcoded fallbacks!
    return _allFaultTypes.where((ft) {
      final cat = (ft['category'] ?? ft['discipline'] ?? '').toString().toLowerCase().trim();
      if (cat.isEmpty || cat == 'all' || cat == 'generic') return true;
      if (cat == curCat) return true;
      if (curCat == 'instrumentation' && (cat == 'automation' || cat == 'inst')) return true;
      if (curCat == 'electrical' && cat == 'electrical') return true;
      if (curCat == 'mechanical' && cat == 'mechanical') return true;
      return false;
    }).toList();
  }

  // --- Dynamic ODC Extraction from live Firestore odc_causes collection ---

  List<Map<String, dynamic>> _getFilteredOdcList() {
    final curCat = _selectedCategory.name.toLowerCase().trim();
    return _allOdcCauses.where((odc) {
      final cat = (odc['discipline'] ?? odc['category'] ?? '').toString().toLowerCase().trim();
      if (cat.isEmpty || cat == 'all' || cat == 'generic') return true;
      if (cat == curCat) return true;
      if (curCat == 'instrumentation' && (cat == 'automation' || cat == 'inst')) return true;
      if (curCat == 'electrical' && cat == 'electrical') return true;
      if (curCat == 'mechanical' && cat == 'mechanical') return true;
      return false;
    }).toList();
  }

  List<String> _getAvailableOdcObjects() {
    final list = _getFilteredOdcList();
    final objects = <String>{};
    for (var item in list) {
      final obj = (item['objectPart'] ?? item['Object_Part'] ?? item['object'])?.toString().trim();
      if (obj != null && obj.isNotEmpty) objects.add(obj);
    }
    return objects.toList()..sort();
  }

  List<String> _getAvailableOdcDamages() {
    final list = _getFilteredOdcList();
    final damages = <String>{};
    for (var item in list) {
      final obj = (item['objectPart'] ?? item['Object_Part'] ?? item['object'])?.toString().trim();
      if (_selectedOdcObject == null || _selectedOdcObject!.isEmpty || obj == _selectedOdcObject) {
        final dmg = (item['damage'] ?? item['Damage_Mode'] ?? item['damageMode'])?.toString().trim();
        if (dmg != null && dmg.isNotEmpty) damages.add(dmg);
      }
    }
    return damages.toList()..sort();
  }

  List<String> _getAvailableOdcCauses() {
    final list = _getFilteredOdcList();
    final causes = <String>{};
    for (var item in list) {
      final dmg = (item['damage'] ?? item['Damage_Mode'] ?? item['damageMode'])?.toString().trim();
      if (_selectedOdcDamage == null || _selectedOdcDamage!.isEmpty || dmg == _selectedOdcDamage) {
        final cau = (item['cause'] ?? item['Root_Cause'] ?? item['rootCause'] ?? item['name'])?.toString().trim();
        if (cau != null && cau.isNotEmpty) causes.add(cau);
      }
    }
    return causes.toList()..sort();
  }

  // --- BUILD METHOD ---

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      extendBodyBehindAppBar: false,
      appBar: CustomAppBar(
        title: (widget.masterEquipmentId == null || widget.masterEquipmentId!.isEmpty)
            ? 'New Fault Notification'
            : 'Log Equipment Fault',
      ),
      body: AnimatedGradientBackground(
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 250),
          child: _isLoading
              ? _buildSkeletonForm(isDark)
              : SingleChildScrollView(
                  key: const ValueKey('loaded_form'),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // --- 0. ACTIVE SCOPE (PLANT & UNIT) ---
                        _buildScopeCard(theme, isDark),
                        const SizedBox(height: 14),

                        // --- 1. AI SMART ASSISTANT CARD ---
                        _buildAiAssistantCard(theme, isDark),
                        const SizedBox(height: 16),

                        // --- 2. TARGET EQUIPMENT & ASSET ---
                        _buildEquipmentSection(theme),
                        const SizedBox(height: 14),

                        // --- 3. SHIFT, PRIORITY & CATEGORY (CORE FOR NOTIFICATION MONITORING) ---
                        _buildShiftPriorityCategorySection(theme),
                        const SizedBox(height: 14),

                        // --- 4. PROBLEM DESCRIPTION & FAILURE MODE ---
                        _buildProblemClassificationSection(theme),
                        const SizedBox(height: 14),

                        // --- 5. ACTION TAKEN & ATTENDED PERSONNEL ---
                        _buildActionAndPersonnelSection(theme),
                        const SizedBox(height: 14),

                        // --- 6. ODC (ORIGIN-DEFECT-CAUSE) ANALYSIS ---
                        _buildOdcSection(theme),
                        const SizedBox(height: 14),

                        // --- 7. RESOLUTION STATUS & DOWNTIME ---
                        _buildStatusDowntimeSection(theme),
                        const SizedBox(height: 24),

                        // --- 8. SUBMIT ACTION BUTTON ---
                        ElevatedButton(
                          onPressed: _isSaving ? null : _save,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: theme.colorScheme.primary,
                            foregroundColor: theme.colorScheme.onPrimary,
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            elevation: 4,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          ),
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 220),
                            child: _isSaving
                                ? const PulseLoading(key: ValueKey('saving'), size: 22, color: Colors.white)
                                : const Row(
                                    key: ValueKey('save_idle'),
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(Icons.save_rounded, size: 20),
                                      SizedBox(width: 8),
                                      Text('Save Fault Log', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                                    ],
                                  ),
                          ),
                        ),
                        const SizedBox(height: 24),
                      ],
                    ),
                  ),
                ),
        ),
      ),
    );
  }

  // --- 1. AI ASSISTANT CARD ---

  Widget _buildAiAssistantCard(ThemeData theme, bool isDark) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? [
                  const Color(0xFF1E1B4B).withValues(alpha: 0.8),
                  const Color(0xFF312E81).withValues(alpha: 0.5),
                  const Color(0xFF0F172A).withValues(alpha: 0.9),
                ]
              : [
                  const Color(0xFFEEF2FF),
                  const Color(0xFFE0E7FF),
                  Colors.white,
                ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: const Color(0xFF818CF8).withValues(alpha: isDark ? 0.4 : 0.6),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF6366F1).withValues(alpha: isDark ? 0.2 : 0.08),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header Row
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
                    ),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.auto_awesome, color: Colors.white, size: 18),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 6,
                        runSpacing: 2,
                        children: [
                          const Text(
                            'AI Smart Assistant',
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                          ),
                          InkWell(
                            onTap: _showApiKeyDialog,
                            borderRadius: BorderRadius.circular(4),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: _hasGeminiApiKey
                                    ? Colors.green.withValues(alpha: 0.2)
                                    : Colors.amber.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(
                                  color: _hasGeminiApiKey
                                      ? Colors.green.withValues(alpha: 0.4)
                                      : Colors.amber.withValues(alpha: 0.4),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    _hasGeminiApiKey ? Icons.cloud_done_rounded : Icons.offline_bolt_rounded,
                                    size: 10,
                                    color: _hasGeminiApiKey ? Colors.greenAccent : Colors.amberAccent,
                                  ),
                                  const SizedBox(width: 3),
                                  Text(
                                    _aiProviderBadge,
                                    style: TextStyle(
                                      fontSize: 8,
                                      fontWeight: FontWeight.bold,
                                      color: _hasGeminiApiKey ? Colors.greenAccent : Colors.amberAccent,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Speak or type observation to auto-fill',
                        style: TextStyle(fontSize: 10.5, color: theme.colorScheme.onSurfaceVariant),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                  icon: const Icon(Icons.settings_outlined, size: 18),
                  tooltip: 'AI Settings',
                  onPressed: _showApiKeyDialog,
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                  icon: Icon(_showAiCard ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down, size: 20),
                  onPressed: () => setState(() => _showAiCard = !_showAiCard),
                ),
              ],
            ),

            if (_showAiCard) ...[
              const SizedBox(height: 12),
              // Dictation / Prompt Input Field
              TextField(
                controller: _aiPromptController,
                maxLines: 3,
                style: const TextStyle(fontSize: 13),
                decoration: InputDecoration(
                  hintText: 'Tap keyboard mic 🎙️ or type freely... e.g. "Shift B Crusher 1 motor tripped on overload due to loose lug, retorqued bolts, downtime 30 mins, closed"',
                  hintStyle: TextStyle(fontSize: 12, color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.7)),
                  filled: true,
                  fillColor: theme.colorScheme.surface.withValues(alpha: isDark ? 0.6 : 0.8),
                  contentPadding: const EdgeInsets.all(12),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: const Color(0xFF818CF8).withValues(alpha: 0.3)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: const Color(0xFF818CF8).withValues(alpha: 0.3)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Color(0xFF6366F1), width: 1.5),
                  ),
                  suffixIcon: _aiPromptController.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear, size: 18),
                          onPressed: () => setState(() => _aiPromptController.clear()),
                        )
                      : null,
                ),
                onChanged: (_) => setState(() {}),
              ),

              const SizedBox(height: 8),

              // Suggestion Quick Pills
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _buildQuickChip('⚡ Motor Overload Trip', 'Motor stopped suddenly on thermal overload trip, checked terminal box and reset.'),
                    const SizedBox(width: 6),
                    _buildQuickChip('⚙️ Bearing Vibration', 'Heavy rattling noise and high vibration on drive-end bearing, greased with Mobilgrease.'),
                    const SizedBox(width: 6),
                    _buildQuickChip('🔌 Cable Flashover', 'Breaker tripped on earth fault, found burnt cable termination lug, replaced lug.'),
                    const SizedBox(width: 6),
                    _buildQuickChip('💧 Seal Leak', 'Centrifugal pump mechanical seal leaking slurry, replaced gland packing.'),
                  ],
                ),
              ),

              const SizedBox(height: 12),

              // Action Auto-Fill Button
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _isAiParsing ? null : _runAiAutoFill,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF6366F1),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    elevation: 2,
                  ),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    child: _isAiParsing
                        ? const Row(
                            key: ValueKey('ai_parsing'),
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              PulseLoading(size: 18, color: Colors.white),
                              SizedBox(width: 10),
                              Text('AI is classifying & formulating fields...', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                            ],
                          )
                        : const Row(
                            key: ValueKey('ai_idle'),
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.auto_awesome, size: 18, color: Colors.amberAccent),
                              SizedBox(width: 8),
                              Text('Auto-Fill Fields with AI', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
                            ],
                          ),
                  ),
                ),
              ),

              if (_aiFeedbackMessage != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.green.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.green.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.check_circle_outline, color: Colors.greenAccent, size: 16),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _aiFeedbackMessage!,
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Colors.greenAccent),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ).animate().fadeIn(duration: 300.ms).slideY(begin: 0.1, end: 0),
              ],

              if (_lastAiDraft != null) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    if (_lastAiDraft!.equipmentName != null)
                      _buildAiTagChip(Icons.precision_manufacturing, _lastAiDraft!.equipmentName!, Colors.tealAccent),
                    _buildAiTagChip(Icons.flash_on, _lastAiDraft!.category.name.toUpperCase(), Colors.amberAccent),
                    _buildAiTagChip(Icons.notification_important, _lastAiDraft!.priority.name.toUpperCase(), Colors.orangeAccent),
                    if (_lastAiDraft!.downtimeMinutes != null)
                      _buildAiTagChip(Icons.timer, '${_lastAiDraft!.downtimeMinutes}m DT', Colors.lightBlueAccent),
                    _buildAiTagChip(Icons.check_circle, _lastAiDraft!.status.name.toUpperCase(), Colors.greenAccent),
                  ],
                ).animate().fadeIn(duration: 300.ms),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildAiTagChip(IconData icon, String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: color),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickChip(String label, String prompt) {
    return ActionChip(
      label: Text(label, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600)),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      onPressed: () {
        setState(() {
          _aiPromptController.text = prompt;
        });
      },
    );
  }

  // --- 2. TARGET EQUIPMENT & SUB-ASSET ---

  Widget _buildEquipmentSection(ThemeData theme) {
    return GlassContainer(
      borderRadius: 16,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildSectionHeader(
              title: '1. Plant Target Asset',
              icon: Icons.precision_manufacturing_rounded,
              theme: theme,
              color: Colors.tealAccent,
            ),
            const SizedBox(height: 14),

            // Master Equipment Picker
            if (widget.masterEquipmentId != null && widget.masterEquipmentId!.isNotEmpty)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.build_circle, color: AppColors.accent, size: 22),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.masterEquipmentName ?? widget.masterEquipmentId!,
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                          ),
                          Text(
                            'Tag: ${widget.masterEquipmentId}',
                            style: TextStyle(fontSize: 11, color: theme.colorScheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              )
            else
              SearchableSelectionField<String>(
                label: 'Master Equipment *',
                hintText: 'Search Equipment (e.g. Jaw Crusher 1)...',
                selectedValue: _selectedEquipmentId,
                items: _allEquipments
                    .map((e) => SearchableItem<String>(
                          value: e.id,
                          label: '${e.name} (${e.id})',
                          subtitle: e.type,
                        ))
                    .toList(),
                onChanged: (id) {
                  setState(() {
                    _selectedEquipmentId = id;
                  });
                  if (id != null) _fetchSubAssets(id);
                },
                validator: (val) => val == null || val.isEmpty ? 'Please select equipment' : null,
              ),

            // Sub-Asset Tag (Only shown if available or already tagged)
            if (_isLoadingSubAssets) ...[
              const SizedBox(height: 10),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: Row(
                  key: const ValueKey('loading_sub_assets'),
                  children: [
                    const PulseLoading(size: 16),
                    const SizedBox(width: 10),
                    Text(
                      'Loading sub-assets / components...',
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).brightness == Brightness.dark ? Colors.white60 : Colors.black54,
                      ),
                    ),
                  ],
                ),
              ),
            ] else if (_equipmentSubAssets.isNotEmpty || widget.assetId != null) ...[
              const SizedBox(height: 12),
              _buildDropdown<String?>(
                label: 'Specific Sub-Asset / Component (Optional)',
                value: _selectedAssetId,
                items: [null, ..._equipmentSubAssets.map((a) => a.id)],
                onChanged: (v) => setState(() => _selectedAssetId = v),
                itemLabel: (v) {
                  if (v == null) return 'General Equipment (No Specific Sub-Asset)';
                  final ast = _equipmentSubAssets.firstWhere(
                    (a) => a.id == v,
                    orElse: () => AssetModel.fromMap({'tagNo': v, 'type': 'motor'}, v),
                  );
                  return '${ast.tagNo} (${ast.type.name.toUpperCase()})';
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  // --- 3. SHIFT, PRIORITY & CATEGORY (CRITICAL FOR NOTIFICATION MONITORING) ---

  Widget _buildShiftPriorityCategorySection(ThemeData theme) {
    return GlassContainer(
      borderRadius: 16,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildSectionHeader(
              title: '2. Triage & Notification Severity',
              icon: Icons.notification_important_rounded,
              theme: theme,
              color: Colors.amberAccent,
            ),
            const SizedBox(height: 14),

            // Priority Selector
            const Text('Priority / Severity *', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            Row(
              children: FaultPriority.values.map((prio) {
                final isSelected = _selectedPriority == prio;
                Color prioColor;
                switch (prio) {
                  case FaultPriority.critical:
                    prioColor = Colors.red;
                    break;
                  case FaultPriority.high:
                    prioColor = Colors.orange;
                    break;
                  case FaultPriority.medium:
                    prioColor = Colors.blue;
                    break;
                  case FaultPriority.low:
                    prioColor = Colors.green;
                    break;
                }

                return Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _selectedPriority = prio),
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                        color: isSelected ? prioColor.withValues(alpha: 0.25) : theme.colorScheme.surface.withValues(alpha: 0.4),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isSelected ? prioColor : theme.colorScheme.outlineVariant.withValues(alpha: 0.25),
                          width: isSelected ? 1.8 : 1.0,
                        ),
                      ),
                      child: Center(
                        child: Text(
                          prio.name.toUpperCase(),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                            color: isSelected ? prioColor : theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),

            const SizedBox(height: 14),

            // Shift Date Picker (auto-selected from clock, editable for after-shift logging)
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: _selectedShiftDate,
                  firstDate: DateTime(2020),
                  lastDate: DateTime.now().add(const Duration(days: 1)),
                );
                if (picked != null && mounted) {
                  setState(() => _selectedShiftDate = picked);
                }
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surface.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.3),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.calendar_today_rounded, size: 17, color: AppColors.primary),
                    const SizedBox(width: 10),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Shift Date (editable for late logs)',
                          style: TextStyle(fontSize: 10, color: Theme.of(context).colorScheme.onSurfaceVariant),
                        ),
                        Text(
                          WorkShiftHelper.formatShiftDate(_selectedShiftDate),
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    const Spacer(),
                    const Icon(Icons.edit_calendar_rounded, size: 16, color: Colors.grey),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 12),

            // Shift & Category Row
            Row(
              children: [
                Expanded(
                  child: _buildDropdown<WorkShift>(
                    label: 'Operational Shift *',
                    value: _selectedShift,
                    items: WorkShift.values,
                    onChanged: (v) => setState(() => _selectedShift = v!),
                    itemLabel: (v) {
                      switch (v) {
                        case WorkShift.as:
                          return 'Shift A (Morning)';
                        case WorkShift.bs:
                          return 'Shift B (Evening)';
                        case WorkShift.cs:
                          return 'Shift C (Night)';
                        case WorkShift.gs:
                          return 'General Shift';
                      }
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _buildDropdown<FaultCategory>(
                    label: 'Discipline *',
                    value: _selectedCategory,
                    items: FaultCategory.values,
                    onChanged: (v) {
                      setState(() {
                        _selectedCategory = v!;
                        _selectedFaultTypeId = null;
                      });
                    },
                    itemLabel: (v) => v.name.toUpperCase(),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // --- 4. PROBLEM DESCRIPTION & FAILURE MODE ---

  Widget _buildProblemClassificationSection(ThemeData theme) {
    final filteredFaultTypes = _getFilteredFaultTypes();

    return GlassContainer(
      borderRadius: 16,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildSectionHeader(
              title: '3. Problem Statement & Failure Mode',
              icon: Icons.troubleshoot_rounded,
              theme: theme,
              color: Colors.redAccent,
            ),
            const SizedBox(height: 14),

            if (_allFaultTypes.isEmpty)
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.amber.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.amber.withValues(alpha: 0.35)),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.info_outline, size: 18, color: Colors.amber),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'No fault catalog found in database. Enter details manually below or import the Fault Types Catalog in Admin > Database Management.',
                        style: TextStyle(fontSize: 11.5, color: Colors.amber),
                      ),
                    ),
                  ],
                ),
              ),

            // Fault Classification Catalog via SearchableSelectionField
            SearchableSelectionField<String>(
              label: 'Catalog Fault Classification (Optional)',
              hintText: 'Search Fault Type (e.g. Overload Trip, Earth Fault)...',
              selectedValue: _selectedFaultTypeId,
              items: [
                const SearchableItem<String>(
                  value: '',
                  label: 'Custom / Uncataloged Fault',
                  subtitle: 'Describe failure symptom manually below',
                ),
                ...filteredFaultTypes.map((ft) => SearchableItem<String>(
                      value: ft['id'].toString(),
                      label: (ft['name'] ?? ft['faultTypeName'] ?? ft['id']).toString(),
                      subtitle: (ft['category'] ?? ft['discipline'] ?? _selectedCategory.name).toString().toUpperCase(),
                    )),
              ],
              onChanged: (v) {
                setState(() {
                  _selectedFaultTypeId = (v != null && v.isNotEmpty) ? v : null;
                  if (_selectedFaultTypeId != null) {
                    final found = filteredFaultTypes.firstWhere(
                      (f) => f['id'].toString() == _selectedFaultTypeId,
                      orElse: () => {},
                    );
                    if (found['name'] != null && _causeController.text.isEmpty) {
                      _causeController.text = found['name'].toString();
                    }
                  }
                });
              },
            ),
            const SizedBox(height: 12),

            // Problem Description / Root Cause Field
            _buildGlassField(
              controller: _causeController,
              label: 'Observed Problem / Symptom *',
              icon: Icons.error_outline_rounded,
              maxLines: 3,
              validator: (val) => val == null || val.trim().isEmpty ? 'Please describe the problem' : null,
            ),
          ],
        ),
      ),
    );
  }

  // --- 5. ACTION TAKEN & PERSONNEL ---

  Widget _buildActionAndPersonnelSection(ThemeData theme) {
    return GlassContainer(
      borderRadius: 16,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildSectionHeader(
              title: '4. Remedial Action & Attended Personnel',
              icon: Icons.handyman_rounded,
              theme: theme,
              color: Colors.blueAccent,
            ),
            const SizedBox(height: 14),

            _buildGlassField(
              controller: _actionController,
              label: 'Action Taken / Remedial Work Done *',
              icon: Icons.build_rounded,
              maxLines: 3,
              validator: (val) => val == null || val.trim().isEmpty ? 'Please describe action taken or pending action' : null,
            ),

            const SizedBox(height: 12),

            // A. Attending Engineers (Registered Users - logged-in user auto-selected)
            _buildPersonnelSelector(
              title: 'Attending Engineers (Registered Users)',
              count: _selectedEngineerNames.length,
              icon: Icons.engineering_rounded,
              onTap: _openEngineerSelectionModal,
            ),
            if (_selectedEngineerNames.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: _selectedEngineerNames.map((name) {
                  return Chip(
                    avatar: const Icon(Icons.person, size: 14, color: Color(0xFF2563EB)),
                    label: Text(name, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    deleteIcon: const Icon(Icons.close, size: 14),
                    onDeleted: () {
                      setState(() {
                        final idx = _selectedEngineerNames.indexOf(name);
                        if (idx != -1) {
                          _selectedEngineerNames.removeAt(idx);
                          if (idx < _selectedEngineerIds.length) {
                            _selectedEngineerIds.removeAt(idx);
                          }
                        }
                      });
                    },
                  );
                }).toList(),
              ),
            ],

            const SizedBox(height: 12),

            // B. Other Personnel / Workmen / Technicians (Database + Additional People)
            _buildPersonnelSelector(
              title: 'Other Personnel / Workmen / Technicians',
              count: _selectedOtherPersonnelNames.length,
              icon: Icons.handyman_rounded,
              onTap: _openOtherPersonnelSelectionModal,
            ),
            if (_selectedOtherPersonnelNames.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: _selectedOtherPersonnelNames.map((name) {
                  return Chip(
                    avatar: const Icon(Icons.build_circle_outlined, size: 14, color: Colors.orange),
                    label: Text(name, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    deleteIcon: const Icon(Icons.close, size: 14),
                    onDeleted: () {
                      setState(() {
                        final idx = _selectedOtherPersonnelNames.indexOf(name);
                        if (idx != -1) {
                          _selectedOtherPersonnelNames.removeAt(idx);
                          if (idx < _selectedOtherPersonnelIds.length) {
                            _selectedOtherPersonnelIds.removeAt(idx);
                          }
                        }
                      });
                    },
                  );
                }).toList(),
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _openEngineerSelectionModal() {
    final theme = Theme.of(context);
    String searchFilter = '';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            final filteredUsers = _availableUsers.where((u) {
              if (searchFilter.isNotEmpty) {
                final query = searchFilter.toLowerCase();
                final name = (u['name'] ?? u['displayName'] ?? '').toString().toLowerCase();
                final role = (u['role'] ?? '').toString().toLowerCase();
                final dept = (u['department'] ?? '').toString().toLowerCase();
                return name.contains(query) || role.contains(query) || dept.contains(query);
              }
              return true;
            }).toList();

            return Material(
              color: theme.colorScheme.surface,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
              clipBehavior: Clip.antiAlias,
              child: SizedBox(
                height: MediaQuery.of(context).size.height * 0.75,
                child: Column(
                children: [
                  Center(
                    child: Container(
                      margin: const EdgeInsets.symmetric(vertical: 10),
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.grey.withValues(alpha: 0.4),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    child: Row(
                      children: [
                        const Icon(Icons.engineering_rounded, color: Color(0xFF2563EB)),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text('Select Attending Engineers', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                        ),
                        TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('Done', style: TextStyle(fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    child: TextField(
                      decoration: const InputDecoration(
                        hintText: 'Search engineer name, department, role...',
                        prefixIcon: Icon(Icons.search, size: 20),
                        isDense: true,
                        border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(10))),
                      ),
                      onChanged: (v) => setModalState(() => searchFilter = v.trim()),
                    ),
                  ),
                  const Divider(height: 1),
                  Expanded(
                    child: ListView.builder(
                      itemCount: filteredUsers.length,
                      itemBuilder: (context, idx) {
                        final u = filteredUsers[idx];
                        final uid = (u['uid'] ?? u['id'] ?? '').toString();
                        final name = (u['displayName'] ?? u['name'] ?? 'Unknown User').toString();
                        final role = (u['role'] ?? 'Engineer').toString();
                        final dept = (u['department'] ?? '').toString();
                        final isChecked = uid.isNotEmpty
                            ? _selectedEngineerIds.contains(uid)
                            : _selectedEngineerNames.contains(name);

                        return CheckboxListTile(
                          value: isChecked,
                          title: Text(name, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                          subtitle: Text('$role • $dept', style: const TextStyle(fontSize: 11)),
                          onChanged: (val) {
                            setModalState(() {
                              if (val == true) {
                                if (!isChecked) {
                                  _selectedEngineerIds.add(uid);
                                  _selectedEngineerNames.add(name);
                                }
                              } else {
                                final i = uid.isNotEmpty
                                    ? _selectedEngineerIds.indexOf(uid)
                                    : _selectedEngineerNames.indexOf(name);
                                if (i != -1) {
                                  _selectedEngineerIds.removeAt(i);
                                  if (i < _selectedEngineerNames.length) {
                                    _selectedEngineerNames.removeAt(i);
                                  }
                                }
                              }
                            });
                            setState(() {});
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
              ),
            );
          },
        );
      },
    );
  }

  void _openOtherPersonnelSelectionModal() {
    final theme = Theme.of(context);
    final customController = TextEditingController();
    String searchFilter = '';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            final filteredWorkmen = _registeredWorkmen.where((w) {
              if (searchFilter.isNotEmpty) {
                final query = searchFilter.toLowerCase();
                return w.name.toLowerCase().contains(query) ||
                    w.trade.toLowerCase().contains(query) ||
                    w.contractor.toLowerCase().contains(query);
              }
              return true;
            }).toList();

            return Material(
              color: theme.colorScheme.surface,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
              clipBehavior: Clip.antiAlias,
              child: SizedBox(
                height: MediaQuery.of(context).size.height * 0.78,
                child: Column(
                children: [
                  Center(
                    child: Container(
                      margin: const EdgeInsets.symmetric(vertical: 10),
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.grey.withValues(alpha: 0.4),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    child: Row(
                      children: [
                        const Icon(Icons.handyman_rounded, color: Colors.orange),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text('Other Personnel & Workmen', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                        ),
                        TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('Done', style: TextStyle(fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: customController,
                            decoration: const InputDecoration(
                              hintText: 'Add additional person name...',
                              prefixIcon: Icon(Icons.person_add_alt_1, size: 18),
                              isDense: true,
                              border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(10))),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton(
                          onPressed: () {
                            final name = customController.text.trim();
                            if (name.isEmpty) return;
                            if (!_selectedOtherPersonnelNames.contains(name)) {
                              setModalState(() {
                                _selectedOtherPersonnelIds.add('custom_${DateTime.now().millisecondsSinceEpoch}');
                                _selectedOtherPersonnelNames.add(name);
                              });
                              setState(() {});
                            }
                            customController.clear();
                          },
                          child: const Text('Add'),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    child: TextField(
                      decoration: const InputDecoration(
                        hintText: 'Search registered workmen, trade, contractor...',
                        prefixIcon: Icon(Icons.search, size: 20),
                        isDense: true,
                        border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(10))),
                      ),
                      onChanged: (v) => setModalState(() => searchFilter = v.trim()),
                    ),
                  ),
                  const Divider(height: 1),
                  Expanded(
                    child: filteredWorkmen.isEmpty
                        ? const Center(
                            child: Text(
                              'No registered workmen found.\nUse the box above to add additional people.',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 12, color: Colors.grey),
                            ),
                          )
                        : ListView.builder(
                            itemCount: filteredWorkmen.length,
                            itemBuilder: (context, idx) {
                              final w = filteredWorkmen[idx];
                              final isChecked = _selectedOtherPersonnelIds.contains(w.id);

                              return CheckboxListTile(
                                value: isChecked,
                                title: Text(w.name, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                                subtitle: Text('${w.trade} • ${w.contractor}', style: const TextStyle(fontSize: 11)),
                                onChanged: (val) {
                                  setModalState(() {
                                    if (val == true) {
                                      if (!isChecked) {
                                        _selectedOtherPersonnelIds.add(w.id);
                                        _selectedOtherPersonnelNames.add(w.name);
                                      }
                                    } else {
                                      final i = _selectedOtherPersonnelIds.indexOf(w.id);
                                      if (i != -1) {
                                        _selectedOtherPersonnelIds.removeAt(i);
                                        if (i < _selectedOtherPersonnelNames.length) {
                                          _selectedOtherPersonnelNames.removeAt(i);
                                        }
                                      }
                                    }
                                  });
                                  setState(() {});
                                },
                              );
                            },
                          ),
                  ),
                ],
              ),
              ),
            );
          },
        );
      },
    ).then((_) => customController.dispose());
  }

  // --- 6. ODC (ORIGIN-DEFECT-CAUSE) ANALYSIS ---

  Widget _buildOdcSection(ThemeData theme) {
    return GlassContainer(
      borderRadius: 16,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                _buildSectionHeader(
                  title: '5. ODC Root-Cause Analysis',
                  icon: Icons.find_in_page_rounded,
                  theme: theme,
                  color: Colors.purpleAccent,
                ),
                const Spacer(),
                Switch.adaptive(
                  value: _isOdcApplicable,
                  activeTrackColor: theme.colorScheme.primary,
                  onChanged: (val) => setState(() => _isOdcApplicable = val),
                ),
              ],
            ),
            if (!_isOdcApplicable)
              Text(
                'Enable if ISO 14224 / SAP PM Root-Cause Failure Mode analysis (Object Part, Damage, Cause) is required for Pareto audit.',
                style: TextStyle(fontSize: 11, color: theme.colorScheme.onSurfaceVariant),
              )
            else ...[
              if (_allOdcCauses.isEmpty)
                Container(
                  margin: const EdgeInsets.only(top: 8, bottom: 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.amber.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.amber.withValues(alpha: 0.35)),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.info_outline, size: 18, color: Colors.amber),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'No ODC catalog found in database. Enter details manually below or import ODC Master Catalog in Admin > Database Management.',
                          style: TextStyle(fontSize: 11.5, color: Colors.amber),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 12),

              // 1. ODC Object Part (Component)
              SearchableSelectionField<String>(
                label: 'ODC Component / Object Part *',
                hintText: 'Select or Search Component (e.g. DE Bearing, Impeller)...',
                selectedValue: _selectedOdcObject,
                items: _getAvailableOdcObjects()
                    .map((obj) => SearchableItem<String>(
                          value: obj,
                          label: obj,
                          subtitle: 'Component Part • ${_selectedCategory.name.toUpperCase()}',
                        ))
                    .toList(),
                onChanged: (val) {
                  setState(() {
                    _selectedOdcObject = val;
                    _updateOdcSummaryText();
                  });
                },
              ),

              const SizedBox(height: 12),

              // 2. ODC Defect / Damage Mode(s) (Multi-Select)
              _buildMultiSelectTrigger(
                theme: theme,
                title: 'ODC Defect / Damage Mode(s) *',
                subtitle: _selectedOdcObject != null ? 'Damage typical to $_selectedOdcObject' : 'Failure Symptom(s)',
                icon: Icons.warning_amber_rounded,
                selectedItems: _selectedOdcDamages,
                onTap: () {
                  _openMultiSelectSheet(
                    title: 'Select Defect / Damage Modes',
                    hint: 'Search failure modes (e.g. Earth Fault, Overheating)...',
                    availableItems: _getAvailableOdcDamages(),
                    currentSelected: _selectedOdcDamages,
                    onConfirm: (selected) {
                      setState(() {
                        _selectedOdcDamages = selected;
                        _selectedOdcDamage = selected.isNotEmpty ? selected.first : null;
                        _updateOdcSummaryText();
                      });
                    },
                  );
                },
                onRemove: (item) {
                  setState(() {
                    _selectedOdcDamages.remove(item);
                    _selectedOdcDamage = _selectedOdcDamages.isNotEmpty ? _selectedOdcDamages.first : null;
                    _updateOdcSummaryText();
                  });
                },
              ),

              const SizedBox(height: 12),

              // 3. ODC Root Cause(s) / Mechanism(s) (Multi-Select)
              _buildMultiSelectTrigger(
                theme: theme,
                title: 'ODC Failure Mechanism / Root Cause(s) *',
                subtitle: _selectedOdcDamages.isNotEmpty
                    ? 'Root causes related to ${_selectedOdcDamages.join(", ")}'
                    : 'Failure Mechanism(s)',
                icon: Icons.psychology_alt_rounded,
                selectedItems: _selectedOdcCauses,
                onTap: () {
                  _openMultiSelectSheet(
                    title: 'Select Root Causes',
                    hint: 'Search root causes (e.g. Insulation Breakdown, Winding Short)...',
                    availableItems: _getAvailableOdcCauses(),
                    currentSelected: _selectedOdcCauses,
                    onConfirm: (selected) {
                      setState(() {
                        _selectedOdcCauses = selected;
                        _selectedOdcCause = selected.isNotEmpty ? selected.first : null;
                        _updateOdcSummaryText();
                      });
                    },
                  );
                },
                onRemove: (item) {
                  setState(() {
                    _selectedOdcCauses.remove(item);
                    _selectedOdcCause = _selectedOdcCauses.isNotEmpty ? _selectedOdcCauses.first : null;
                    _updateOdcSummaryText();
                  });
                },
              ),


              const SizedBox(height: 12),

              _buildGlassField(
                controller: _odcController,
                label: 'Specific Defect / Observation (ODC Details)',
                icon: Icons.analytics_outlined,
                maxLines: 2,
              ),

              const SizedBox(height: 10),

              Row(
                children: [
                  Checkbox(
                    value: _isOdcClosed,
                    activeColor: Colors.green,
                    onChanged: (val) => setState(() => _isOdcClosed = val ?? false),
                  ),
                  const Text('ODC Root Cause Resolved / Closed', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  // --- 7. RESOLUTION STATUS & DOWNTIME ---

  Widget _buildStatusDowntimeSection(ThemeData theme) {
    return GlassContainer(
      borderRadius: 16,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildSectionHeader(
              title: '6. Notification Status & Downtime Impact',
              icon: Icons.timelapse_rounded,
              theme: theme,
              color: Colors.greenAccent,
            ),
            const SizedBox(height: 14),

            // Simplified 2 Industrial Statuses (PENDING, CLOSED) - Action Required vs Rectified
            Row(
              children: [
                _buildStatusOption(
                  theme: theme,
                  status: FaultStatus.pending,
                  label: 'PENDING',
                  color: Colors.amber,
                  icon: Icons.pending_actions_rounded,
                ),
                const SizedBox(width: 12),
                _buildStatusOption(
                  theme: theme,
                  status: FaultStatus.closed,
                  label: 'CLOSED',
                  color: Colors.green,
                  icon: Icons.check_circle_rounded,
                ),
              ],
            ),

            if (_selectedStatus == FaultStatus.pending) ...[
              const SizedBox(height: 12),
              Text(
                'Pending Reason (Optional)',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: PendingReason.values
                    .where((r) => r != PendingReason.none)
                    .map((reason) {
                  final selected = _selectedPendingReason == reason;
                  return ChoiceChip(
                    label: Text(
                      reason.label,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                        color: selected ? Colors.white : theme.colorScheme.onSurface,
                      ),
                    ),
                    selected: selected,
                    selectedColor: Colors.orange.shade700,
                    visualDensity: VisualDensity.compact,
                    onSelected: (val) => setState(() {
                      _selectedPendingReason = val ? reason : PendingReason.none;
                    }),
                  );
                }).toList(),
              ),
            ],

            const SizedBox(height: 14),

            // Optional Occurred / Restored Time Pickers (auto-calculates downtime)
            Row(
              children: [
                Expanded(
                  child: _buildEventTimeTile(
                    theme: theme,
                    label: 'Occurred At (Opt)',
                    value: _occurredAt,
                    onPick: (dt) {
                      setState(() {
                        _occurredAt = dt;
                        if (_occurredAt != null && _restoredAt != null && _restoredAt!.isAfter(_occurredAt!)) {
                          _downtimeController.text = _restoredAt!.difference(_occurredAt!).inMinutes.toString();
                        }
                      });
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildEventTimeTile(
                    theme: theme,
                    label: 'Restored At (Opt)',
                    value: _restoredAt,
                    onPick: (dt) {
                      setState(() {
                        _restoredAt = dt;
                        if (_occurredAt != null && _restoredAt != null && _restoredAt!.isAfter(_occurredAt!)) {
                          _downtimeController.text = _restoredAt!.difference(_occurredAt!).inMinutes.toString();
                        }
                      });
                    },
                  ),
                ),
              ],
            ),

            const SizedBox(height: 12),

            // Downtime Minutes with +/- quick buttons
            Row(
              children: [
                Expanded(
                  child: _buildGlassField(
                    controller: _downtimeController,
                    label: 'Downtime Duration (Minutes)',
                    icon: Icons.timer_outlined,
                    isNumber: true,
                  ),
                ),
                const SizedBox(width: 8),
                _buildQuickTimeBtn('+15m', 15),
                const SizedBox(width: 4),
                _buildQuickTimeBtn('+30m', 30),
                const SizedBox(width: 4),
                _buildQuickTimeBtn('+1h', 60),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEventTimeTile({
    required ThemeData theme,
    required String label,
    required DateTime? value,
    required ValueChanged<DateTime?> onPick,
  }) {
    final text = value == null
        ? 'Tap to set'
        : '${value.day.toString().padLeft(2, '0')}/${value.month.toString().padLeft(2, '0')} ${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () async {
        final baseDate = value ?? _selectedShiftDate;
        final pickedDate = await showDatePicker(
          context: context,
          initialDate: baseDate,
          firstDate: DateTime(2020),
          lastDate: DateTime.now().add(const Duration(days: 1)),
        );
        if (pickedDate == null || !mounted) return;
        final pickedTime = await showTimePicker(
          context: context,
          initialTime: TimeOfDay.fromDateTime(value ?? DateTime.now()),
        );
        if (pickedTime == null || !mounted) return;
        onPick(DateTime(
          pickedDate.year,
          pickedDate.month,
          pickedDate.day,
          pickedTime.hour,
          pickedTime.minute,
        ));
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.25)),
        ),
        child: Row(
          children: [
            const Icon(Icons.schedule_rounded, size: 15, color: AppColors.accent),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: TextStyle(fontSize: 9.5, color: theme.colorScheme.onSurfaceVariant)),
                  Text(text, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600), overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
            if (value != null)
              GestureDetector(
                onTap: () => onPick(null),
                child: const Icon(Icons.close, size: 14, color: Colors.grey),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickTimeBtn(String label, int minutesToAdd) {
    return ElevatedButton(
      style: ElevatedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        minimumSize: Size.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      onPressed: () {
        final cur = int.tryParse(_downtimeController.text.trim()) ?? 0;
        setState(() {
          _downtimeController.text = (cur + minutesToAdd).toString();
        });
      },
      child: Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
    );
  }

  Widget _buildStatusOption({
    required ThemeData theme,
    required FaultStatus status,
    required String label,
    required Color color,
    required IconData icon,
  }) {
    final isSelected = _selectedStatus == status;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _selectedStatus = status),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: isSelected ? color.withValues(alpha: 0.22) : theme.colorScheme.surface.withValues(alpha: 0.35),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isSelected ? color : theme.colorScheme.outlineVariant.withValues(alpha: 0.25),
              width: isSelected ? 2.0 : 1.0,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 15, color: isSelected ? color : theme.colorScheme.onSurfaceVariant),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                  color: isSelected ? color : theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // --- SECTION HEADERS & WIDGET HELPERS ---

  Widget _buildSectionHeader({
    required String title,
    required IconData icon,
    required ThemeData theme,
    required Color color,
  }) {
    return Row(
      children: [
        Icon(icon, size: 20, color: color),
        const SizedBox(width: 8),
        Text(
          title,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
        ),
      ],
    );
  }

  Widget _buildPersonnelSelector({
    required String title,
    required int count,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        height: 55,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.3)),
        ),
        child: Row(
          children: [
            Icon(icon, color: theme.colorScheme.primary, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(fontSize: 11, color: theme.colorScheme.onSurfaceVariant),
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    count == 0 ? 'Select attending staff...' : '$count Personnel Assigned',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 12.5,
                      color: count == 0 ? theme.colorScheme.onSurfaceVariant : theme.colorScheme.onSurface,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            Icon(Icons.arrow_drop_down, color: theme.colorScheme.primary),
          ],
        ),
      ),
    );
  }

  Widget _buildGlassField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    int maxLines = 1,
    bool isNumber = false,
    String? Function(String?)? validator,
  }) {
    final theme = Theme.of(context);
    return TextFormField(
      controller: controller,
      maxLines: maxLines,
      keyboardType: isNumber ? TextInputType.number : TextInputType.multiline,
      style: TextStyle(color: theme.colorScheme.onSurface, fontSize: 13.5),
      validator: validator,
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(color: theme.colorScheme.onSurfaceVariant, fontSize: 12.5),
        prefixIcon: Icon(icon, color: theme.colorScheme.primary, size: 19),
        filled: true,
        fillColor: theme.colorScheme.surface.withValues(alpha: 0.5),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.3)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.3)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: theme.colorScheme.primary, width: 1.5),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        errorStyle: TextStyle(color: theme.colorScheme.error, fontSize: 11),
      ),
    );
  }

  Widget _buildDropdown<T>({
    required String label,
    required T value,
    required List<T> items,
    required void Function(T?) onChanged,
    required String Function(T) itemLabel,
  }) {
    final theme = Theme.of(context);
    return DropdownButtonFormField<T>(
      initialValue: value,
      isExpanded: true,
      items: items
          .map((e) => DropdownMenuItem<T>(
                value: e,
                child: Text(
                  itemLabel(e),
                  style: const TextStyle(fontSize: 12.5),
                  overflow: TextOverflow.ellipsis,
                ),
              ))
          .toList(),
      onChanged: onChanged,
      dropdownColor: theme.colorScheme.surface,
      style: TextStyle(color: theme.colorScheme.onSurface),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(color: theme.colorScheme.onSurfaceVariant, fontSize: 12.5),
        filled: true,
        fillColor: theme.colorScheme.surface.withValues(alpha: 0.5),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.3)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.3)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: theme.colorScheme.primary, width: 1.5),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      ),
    );
  }

  Widget _buildSkeletonForm(bool isDark) {
    final shimmerColor = isDark ? Colors.white.withValues(alpha: 0.05) : Colors.black.withValues(alpha: 0.03);
    final highlightColor = isDark ? Colors.white.withValues(alpha: 0.12) : Colors.black.withValues(alpha: 0.08);

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildSkeletonCard(height: 120, shimmerColor: shimmerColor, highlightColor: highlightColor),
          const SizedBox(height: 14),
          _buildSkeletonCard(height: 80, shimmerColor: shimmerColor, highlightColor: highlightColor),
          const SizedBox(height: 14),
          _buildSkeletonCard(height: 90, shimmerColor: shimmerColor, highlightColor: highlightColor),
          const SizedBox(height: 14),
          _buildSkeletonCard(height: 140, shimmerColor: shimmerColor, highlightColor: highlightColor),
        ],
      ),
    );
  }

  Widget _buildSkeletonCard({required double height, required Color shimmerColor, required Color highlightColor}) {
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: shimmerColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: highlightColor.withValues(alpha: 0.2)),
      ),
    ).animate(onPlay: (c) => c.repeat()).shimmer(
          duration: 1000.ms,
          color: highlightColor,
          angle: 0.8,
        );
  }

  // --- 0. SCOPE CARD ---

  Widget _buildScopeCard(ThemeData theme, bool isDark) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? [const Color(0xFF064E3B).withValues(alpha: 0.6), const Color(0xFF065F46).withValues(alpha: 0.4)]
              : [const Color(0xFFECFDF5), const Color(0xFFD1FAE5)],
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: Colors.green.withValues(alpha: isDark ? 0.3 : 0.5),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.green.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.location_on_rounded, color: Colors.greenAccent, size: 18),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Active Scope',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Colors.green),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      // Plant Selector or Locked Display
                      _isPlantLocked
                          ? _buildScopeChip(
                              Icons.factory_rounded,
                              _activePlant ?? 'ALL',
                              Colors.teal,
                              locked: true,
                            )
                          : DropdownButton<String>(
                              value: _activePlant,
                              isDense: true,
                              underline: const SizedBox(),
                              items: _plants.map((p) => DropdownMenuItem(value: p, child: Text(p, style: const TextStyle(fontSize: 12)))).toList(),
                              onChanged: _onPlantChanged,
                              hint: const Text('Plant', style: TextStyle(fontSize: 12)),
                            ),
                      const SizedBox(width: 6),
                      const Icon(Icons.arrow_forward_ios_rounded, size: 10, color: Colors.grey),
                      const SizedBox(width: 6),
                      // Unit Selector or Locked Display
                      _isUnitLocked
                          ? _buildScopeChip(
                              Icons.precision_manufacturing_rounded,
                              _activeUnit ?? 'ALL',
                              Colors.indigo,
                              locked: true,
                            )
                          : DropdownButton<String>(
                              value: _activeUnit,
                              isDense: true,
                              underline: const SizedBox(),
                              items: _units.map((u) => DropdownMenuItem(value: u, child: Text(u, style: const TextStyle(fontSize: 12)))).toList(),
                              onChanged: _onUnitChanged,
                              hint: const Text('Unit', style: TextStyle(fontSize: 12)),
                            ),
                    ],
                  ),
                ],
              ),
            ),
            const Icon(Icons.info_outline_rounded, size: 14, color: Colors.green),
          ],
        ),
      ),
    );
  }

  Widget _buildScopeChip(IconData icon, String label, Color color, {bool locked = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (locked) Icon(Icons.lock_rounded, size: 10, color: color),
          if (locked) const SizedBox(width: 3),
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: color),
          ),
        ],
      ),
    );
  }

  // --- ODC MULTI-SELECT HELPERS ---

  Widget _buildMultiSelectTrigger({
    required ThemeData theme,
    required String title,
    required String subtitle,
    required IconData icon,
    required List<String> selectedItems,
    required VoidCallback onTap,
    required void Function(String) onRemove,
  }) {
    final hasItems = selectedItems.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: theme.colorScheme.surface.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: hasItems
                    ? theme.colorScheme.primary.withValues(alpha: 0.5)
                    : theme.colorScheme.outlineVariant.withValues(alpha: 0.3),
              ),
            ),
            child: Row(
              children: [
                Icon(icon, size: 19, color: theme.colorScheme.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: theme.colorScheme.onSurfaceVariant,
                          fontWeight: hasItems ? FontWeight.w600 : FontWeight.normal,
                        ),
                      ),
                      if (!hasItems)
                        Text(
                          subtitle,
                          style: TextStyle(fontSize: 11, color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.6)),
                        ),
                    ],
                  ),
                ),
                Row(
                  children: [
                    if (hasItems)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primary.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '${selectedItems.length} selected',
                          style: TextStyle(fontSize: 10, color: theme.colorScheme.primary, fontWeight: FontWeight.bold),
                        ),
                      ),
                    const SizedBox(width: 6),
                    Icon(Icons.add_circle_outline_rounded, size: 18, color: theme.colorScheme.primary),
                  ],
                ),
              ],
            ),
          ),
        ),
        if (hasItems) ...[
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: selectedItems.map((item) => Chip(
              label: Text(item, style: const TextStyle(fontSize: 11)),
              padding: const EdgeInsets.symmetric(horizontal: 4),
              deleteIcon: const Icon(Icons.close, size: 14),
              onDeleted: () => onRemove(item),
            )).toList(),
          ),
        ],
      ],
    );
  }

  void _openMultiSelectSheet({
    required String title,
    required String hint,
    required List<String> availableItems,
    required List<String> currentSelected,
    required void Function(List<String>) onConfirm,
  }) {
    final theme = Theme.of(context);
    final tempSelected = List<String>.from(currentSelected);
    String searchFilter = '';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          final filtered = availableItems.where((item) {
            if (searchFilter.isNotEmpty) {
              return item.toLowerCase().contains(searchFilter.toLowerCase());
            }
            return true;
          }).toList();

          return Material(
            color: theme.colorScheme.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
            clipBehavior: Clip.antiAlias,
            child: SizedBox(
              height: MediaQuery.of(context).size.height * 0.7,
              child: Column(
              children: [
                Center(
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 10),
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  child: Row(
                    children: [
                      const Icon(Icons.checklist_rounded, color: Colors.purpleAccent),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          title,
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                        ),
                      ),
                      TextButton(
                        onPressed: () {
                          onConfirm(tempSelected);
                          Navigator.pop(context);
                        },
                        child: const Text('Done', style: TextStyle(fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  child: TextField(
                    decoration: InputDecoration(
                      hintText: hint,
                      prefixIcon: const Icon(Icons.search, size: 20),
                      isDense: true,
                      border: const OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(10))),
                    ),
                    onChanged: (v) => setModalState(() => searchFilter = v.trim()),
                  ),
                ),
                if (tempSelected.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: tempSelected.map((s) => Chip(
                        label: Text(s, style: const TextStyle(fontSize: 11)),
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        deleteIcon: const Icon(Icons.close, size: 13),
                        onDeleted: () => setModalState(() => tempSelected.remove(s)),
                      )).toList(),
                    ),
                  ),
                const Divider(height: 1),
                Expanded(
                  child: filtered.isEmpty
                      ? Center(
                          child: Text(
                            availableItems.isEmpty
                                ? 'No catalog items found. Import ODC Master Catalog first.'
                                : 'No results for "$searchFilter"',
                            style: TextStyle(color: theme.colorScheme.onSurfaceVariant, fontSize: 13),
                            textAlign: TextAlign.center,
                          ),
                        )
                      : ListView.builder(
                          itemCount: filtered.length,
                          itemBuilder: (context, idx) {
                            final item = filtered[idx];
                            final isChecked = tempSelected.contains(item);
                            return CheckboxListTile(
                              value: isChecked,
                              title: Text(item, style: const TextStyle(fontSize: 13)),
                              activeColor: Colors.purpleAccent,
                              onChanged: (val) {
                                setModalState(() {
                                  if (val == true) {
                                    tempSelected.add(item);
                                  } else {
                                    tempSelected.remove(item);
                                  }
                                });
                              },
                            );
                          },
                        ),
                ),
              ],
            ),
            ),
          );
        },
      ),
    );
  }
}

