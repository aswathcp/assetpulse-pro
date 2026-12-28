import 'package:material_ui/material_ui.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/services/auth_service.dart';
import '../../../../core/services/firestore_service.dart';
import '../../../../core/services/hierarchy_service.dart';
import '../../../../core/utils/permission_helper.dart';
import '../../../../core/widgets/glass_container.dart';
import '../../../../core/widgets/animated_gradient_background.dart';
import '../../../../core/widgets/pulse_loading.dart';
import '../../../home/presentation/widgets/custom_app_bar.dart';
import 'log_fault_page.dart';
import 'gen_work_log_page.dart';
import 'add_fault_log_page.dart';
import 'add_gen_work_log_page.dart';

class LogManagementDashboard extends StatefulWidget {
  const LogManagementDashboard({super.key});

  @override
  State<LogManagementDashboard> createState() => _LogManagementDashboardState();
}

class _LogManagementDashboardState extends State<LogManagementDashboard> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  // Scope state
  List<String> _plants = [];
  List<String> _units = [];
  String? _selectedPlant;
  String? _selectedUnit;
  bool _isPlantLocked = false;
  bool _isUnitLocked = false;
  bool _isLoadingScope = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(() {
      if (mounted) setState(() {});
    });
    _loadScope();
  }

  @override
  void dispose() {
    _tabController.dispose();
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
    if (profile == null) {
      if (mounted) setState(() => _isLoadingScope = false);
      return;
    }

    final userBusinessId = profile['businessId'] as String? ?? 'VISL';
    await HierarchyService().init(businessId: userBusinessId);

    final userScope = PermissionHelper.resolveUserScope(profile);
    _isPlantLocked = userScope.isPlantLocked;
    _isUnitLocked = userScope.isUnitLocked;

    _plants = userScope.getAvailablePlants();
    _selectedPlant = userScope.getInitialPlant(_plants);
    if (_selectedPlant != null) {
      _units = userScope.getAvailableUnits(_selectedPlant!);
      _selectedUnit = userScope.getInitialUnit(_units);
    }

    if (mounted) setState(() => _isLoadingScope = false);
  }

  void _updateUnitList() {
    if (_selectedPlant == null) {
      _units = [];
      _selectedUnit = null;
    } else {
      _units = HierarchyService().getUnitsForPlant(_selectedPlant!);
      if (_units.isEmpty) _units = ['PID1', 'MCD'];
      if (!_units.contains(_selectedUnit)) {
        _selectedUnit = _units.isNotEmpty ? _units.first : null;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBodyBehindAppBar: false,
      appBar: const CustomAppBar(title: 'Log Management'),
      body: AnimatedGradientBackground(
        child: Column(
          children: [
            // 1. SCOPE & ROLE BAR (Role-based unlocking & auto-selection)
            _buildScopeBar(),

            // 2. TAB SELECTOR BAR
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
              child: Container(
                height: 44,
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: Theme.of(context).cardColor.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: Theme.of(context).dividerColor.withValues(alpha: 0.2)),
                ),
                child: TabBar(
                  controller: _tabController,
                  indicator: BoxDecoration(
                    color: AppColors.primaryLight,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.primaryLight.withValues(alpha: 0.3),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  labelColor: Colors.white,
                  unselectedLabelColor: Theme.of(context).colorScheme.onSurfaceVariant,
                  labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  dividerColor: Colors.transparent,
                  tabs: const [
                    Tab(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.report_problem_outlined, size: 16),
                          SizedBox(width: 6),
                          Text('Fault Logs'),
                        ],
                      ),
                    ),
                    Tab(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.engineering_outlined, size: 16),
                          SizedBox(width: 6),
                          Text('General Work'),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // 3. TAB CONTENT VIEWS
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  _buildFaultLogTab(),
                  _buildGenLogTab(),
                ],
              ),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          if (_tabController.index == 0) {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => AddFaultLogPage(
                  masterEquipmentId: '',
                  masterEquipmentName: '',
                  plantId: _selectedPlant,
                  unitId: _selectedUnit,
                ),
              ),
            );
          } else {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => AddGenWorkLogPage(
                  plantId: _selectedPlant,
                  unitId: _selectedUnit,
                ),
              ),
            );
          }
        },
        backgroundColor: AppColors.primaryLight,
        icon: AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          child: Icon(
            _tabController.index == 0 ? Icons.report_problem_rounded : Icons.engineering_rounded,
            key: ValueKey(_tabController.index),
            color: Colors.white,
            size: 20,
          ),
        ),
        label: AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          child: Text(
            _tabController.index == 0 ? 'Log Fault (AI)' : 'Log Work (AI)',
            key: ValueKey('label_${_tabController.index}'),
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
          ),
        ),
      ),
    );
  }

  Widget _buildScopeBar() {
    if (_isLoadingScope) {
      return const Padding(
        padding: EdgeInsets.all(12),
        child: Center(child: PulseLoading(size: 28)),
      );
    }
    if (_plants.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: GlassContainer(
        borderRadius: 16,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  key: ValueKey('log_plant_${_selectedPlant ?? ''}'),
                  initialValue: _plants.contains(_selectedPlant) ? _selectedPlant : (_plants.isNotEmpty ? _plants.first : null),
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Select Plant', border: InputBorder.none),
                  items: _plants.map((e) => DropdownMenuItem(value: e, child: Text(e, style: const TextStyle(fontWeight: FontWeight.bold), overflow: TextOverflow.ellipsis))).toList(),
                  onChanged: _isPlantLocked
                      ? null
                      : (val) {
                          if (val != null) {
                            setState(() {
                              _selectedPlant = val;
                              _updateUnitList();
                            });
                          }
                        },
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: DropdownButtonFormField<String>(
                  key: ValueKey('log_unit_${_selectedPlant ?? ''}_${_selectedUnit ?? ''}'),
                  initialValue: _units.contains(_selectedUnit) ? _selectedUnit : (_units.isNotEmpty ? _units.first : null),
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Select Unit', border: InputBorder.none),
                  items: _units.map((e) => DropdownMenuItem(value: e, child: Text(e, style: const TextStyle(fontWeight: FontWeight.bold), overflow: TextOverflow.ellipsis))).toList(),
                  onChanged: _isUnitLocked
                      ? null
                      : (val) {
                          if (val != null) {
                            setState(() => _selectedUnit = val);
                          }
                        },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }



  Widget _buildFaultLogTab() {
    return LogFaultPage(
      showAppBar: false,
      plantId: _selectedPlant,
      unitId: _selectedUnit,
    );
  }

  Widget _buildGenLogTab() {
    return GenWorkLogPage(
      showAppBar: false,
      plantId: _selectedPlant,
      unitId: _selectedUnit,
    );
  }
}
