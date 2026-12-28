import 'package:material_ui/material_ui.dart';
import '../../../../core/constants/app_colors.dart';

enum DateFilterPreset { all, today, last7Days, thisMonth, custom }

class LogFilterOptions {
  final DateFilterPreset datePreset;
  final DateTimeRange? customDateRange;
  final String? status; // 'pending' or 'closed' / 'completed'
  final String? shift; // 'as', 'bs', 'cs', 'gs'
  final String? equipment; // Master Equipment / Area
  final String? subAsset; // Sub-Asset / Component
  final String? engineer;
  final String? technician;
  final String? category;
  final String? priority; // Fault logs only: 'critical', 'high', 'medium', 'low'
  final String? odcStatus; // Fault logs only: 'applicable', 'open', 'closed'
  final String? odcObject; // Fault logs only: ODC Component / Object Part
  final String? pendingReason; // Fault logs only: PendingReason enum name
  final bool onlyWithFollowUp; // General work logs only

  const LogFilterOptions({
    this.datePreset = DateFilterPreset.all,
    this.customDateRange,
    this.status,
    this.shift,
    this.equipment,
    this.subAsset,
    this.engineer,
    this.technician,
    this.category,
    this.priority,
    this.odcStatus,
    this.odcObject,
    this.pendingReason,
    this.onlyWithFollowUp = false,
  });

  int get activeCount {
    int count = 0;
    if (datePreset != DateFilterPreset.all) count++;
    if (status != null) count++;
    if (shift != null) count++;
    if (equipment != null) count++;
    if (subAsset != null) count++;
    if (engineer != null) count++;
    if (technician != null) count++;
    if (category != null) count++;
    if (priority != null) count++;
    if (odcStatus != null) count++;
    if (odcObject != null) count++;
    if (pendingReason != null) count++;
    if (onlyWithFollowUp) count++;
    return count;
  }

  bool get isEmpty => activeCount == 0;

  LogFilterOptions copyWith({
    DateFilterPreset? datePreset,
    DateTimeRange? customDateRange,
    bool clearDateRange = false,
    String? status,
    bool clearStatus = false,
    String? shift,
    bool clearShift = false,
    String? equipment,
    bool clearEquipment = false,
    String? subAsset,
    bool clearSubAsset = false,
    String? engineer,
    bool clearEngineer = false,
    String? technician,
    bool clearTechnician = false,
    String? category,
    bool clearCategory = false,
    String? priority,
    bool clearPriority = false,
    String? odcStatus,
    bool clearOdcStatus = false,
    String? odcObject,
    bool clearOdcObject = false,
    String? pendingReason,
    bool clearPendingReason = false,
    bool? onlyWithFollowUp,
  }) {
    return LogFilterOptions(
      datePreset: datePreset ?? this.datePreset,
      customDateRange: clearDateRange ? null : (customDateRange ?? this.customDateRange),
      status: clearStatus ? null : (status ?? this.status),
      shift: clearShift ? null : (shift ?? this.shift),
      equipment: clearEquipment ? null : (equipment ?? this.equipment),
      subAsset: clearSubAsset ? null : (subAsset ?? this.subAsset),
      engineer: clearEngineer ? null : (engineer ?? this.engineer),
      technician: clearTechnician ? null : (technician ?? this.technician),
      category: clearCategory ? null : (category ?? this.category),
      priority: clearPriority ? null : (priority ?? this.priority),
      odcStatus: clearOdcStatus ? null : (odcStatus ?? this.odcStatus),
      odcObject: clearOdcObject ? null : (odcObject ?? this.odcObject),
      pendingReason: clearPendingReason ? null : (pendingReason ?? this.pendingReason),
      onlyWithFollowUp: onlyWithFollowUp ?? this.onlyWithFollowUp,
    );
  }

  bool matchesDate(DateTime date) {
    final now = DateTime.now();
    final dayOnly = DateTime(date.year, date.month, date.day);
    final today = DateTime(now.year, now.month, now.day);

    switch (datePreset) {
      case DateFilterPreset.all:
        return true;
      case DateFilterPreset.today:
        return dayOnly == today;
      case DateFilterPreset.last7Days:
        final start = today.subtract(const Duration(days: 6));
        return !dayOnly.isBefore(start) && !dayOnly.isAfter(today);
      case DateFilterPreset.thisMonth:
        return date.year == now.year && date.month == now.month;
      case DateFilterPreset.custom:
        if (customDateRange == null) return true;
        final s = DateTime(customDateRange!.start.year, customDateRange!.start.month, customDateRange!.start.day);
        final e = DateTime(customDateRange!.end.year, customDateRange!.end.month, customDateRange!.end.day);
        return !dayOnly.isBefore(s) && !dayOnly.isAfter(e);
    }
  }

  String get dateLabel {
    switch (datePreset) {
      case DateFilterPreset.all:
        return 'All Dates';
      case DateFilterPreset.today:
        return 'Today';
      case DateFilterPreset.last7Days:
        return 'Last 7 Days';
      case DateFilterPreset.thisMonth:
        return 'This Month';
      case DateFilterPreset.custom:
        if (customDateRange == null) return 'Custom';
        final s = customDateRange!.start;
        final e = customDateRange!.end;
        return '${s.day}/${s.month} - ${e.day}/${e.month}';
    }
  }
}

/// Compact filter trigger button with active filter count badge.
class LogFilterButton extends StatelessWidget {
  final int activeCount;
  final VoidCallback onTap;

  const LogFilterButton({
    super.key,
    required this.activeCount,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hasActive = activeCount > 0;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: hasActive
                ? AppColors.primaryLight.withValues(alpha: 0.18)
                : (isDark ? Colors.white.withValues(alpha: 0.06) : Colors.white),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: hasActive
                  ? AppColors.primaryLight
                  : (isDark ? Colors.white12 : const Color(0xFFE2E8F0)),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.tune_rounded,
                size: 18,
                color: hasActive
                    ? AppColors.primaryLight
                    : Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Text(
                hasActive ? 'Filter ($activeCount)' : 'Filter',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: hasActive
                      ? AppColors.primaryLight
                      : Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Displays active filter chips with quick individual removal and Clear All.
class ActiveFilterChipsBar extends StatelessWidget {
  final LogFilterOptions filters;
  final ValueChanged<LogFilterOptions> onChanged;

  const ActiveFilterChipsBar({
    super.key,
    required this.filters,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    if (filters.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
      child: SizedBox(
        height: 32,
        child: ListView(
          scrollDirection: Axis.horizontal,
          children: [
            if (filters.datePreset != DateFilterPreset.all)
              _chip('Date: ${filters.dateLabel}', () {
                onChanged(filters.copyWith(datePreset: DateFilterPreset.all, clearDateRange: true));
              }),
            if (filters.status != null)
              _chip('Status: ${filters.status!.toUpperCase()}', () {
                onChanged(filters.copyWith(clearStatus: true));
              }),
            if (filters.shift != null)
              _chip('Shift: ${filters.shift!.toUpperCase()}', () {
                onChanged(filters.copyWith(clearShift: true));
              }),
            if (filters.priority != null)
              _chip('Priority: ${filters.priority!.toUpperCase()}', () {
                onChanged(filters.copyWith(clearPriority: true));
              }),
            if (filters.category != null)
              _chip('Category: ${filters.category}', () {
                onChanged(filters.copyWith(clearCategory: true));
              }),
            if (filters.equipment != null)
              _chip('Equip: ${filters.equipment}', () {
                onChanged(filters.copyWith(clearEquipment: true));
              }),
            if (filters.subAsset != null)
              _chip('Asset: ${filters.subAsset}', () {
                onChanged(filters.copyWith(clearSubAsset: true));
              }),
            if (filters.odcStatus != null)
              _chip('ODC: ${filters.odcStatus!.toUpperCase()}', () {
                onChanged(filters.copyWith(clearOdcStatus: true));
              }),
            if (filters.odcObject != null)
              _chip('Component: ${filters.odcObject}', () {
                onChanged(filters.copyWith(clearOdcObject: true));
              }),
            if (filters.pendingReason != null)
              _chip('Reason: ${filters.pendingReason}', () {
                onChanged(filters.copyWith(clearPendingReason: true));
              }),
            if (filters.onlyWithFollowUp)
              _chip('Has Follow-Up', () {
                onChanged(filters.copyWith(onlyWithFollowUp: false));
              }),
            if (filters.engineer != null)
              _chip('Eng: ${filters.engineer}', () {
                onChanged(filters.copyWith(clearEngineer: true));
              }),
            if (filters.technician != null)
              _chip('Staff: ${filters.technician}', () {
                onChanged(filters.copyWith(clearTechnician: true));
              }),
            TextButton.icon(
              onPressed: () => onChanged(const LogFilterOptions()),
              icon: const Icon(Icons.clear_all, size: 14),
              label: const Text('Clear All', style: TextStyle(fontSize: 11)),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: Size.zero,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _chip(String label, VoidCallback onRemove) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: InputChip(
        label: Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
        onDeleted: onRemove,
        deleteIcon: const Icon(Icons.close, size: 13),
        visualDensity: VisualDensity.compact,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        padding: const EdgeInsets.symmetric(horizontal: 4),
      ),
    );
  }
}

/// Opens a rich bottom sheet to filter logs by Date, Shift, Priority, Category,
/// Engineer, and Other Personnel / Workmen.
Future<LogFilterOptions?> showLogFilterSheet(
  BuildContext context, {
  required LogFilterOptions current,
  required List<String> availableEngineers,
  required List<String> availableTechnicians,
  required List<String> availableCategories,
  List<String> availableEquipments = const [],
  List<String> availableSubAssets = const [],
  List<String> availableOdcObjects = const [],
  bool showPriority = false,
  bool showOdcFilters = false,
  bool showFollowUpFilter = false,
  String closedLabel = 'Completed',
}) async {
  LogFilterOptions temp = current;
  final sortedEng = availableEngineers.toSet().toList()..sort();
  final sortedTech = availableTechnicians.toSet().toList()..sort();
  final sortedCat = availableCategories.toSet().toList()..sort();
  final sortedEquip = availableEquipments.toSet().toList()..sort();
  final sortedSub = availableSubAssets.toSet().toList()..sort();
  final sortedOdcObj = availableOdcObjects.toSet().toList()..sort();

  return showModalBottomSheet<LogFilterOptions>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setModalState) {
        final theme = Theme.of(ctx);
        return Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(ctx).size.height * 0.82,
          ),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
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
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
                child: Row(
                  children: [
                    const Icon(Icons.tune_rounded, color: AppColors.primaryLight),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Filter Logs',
                        style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                      ),
                    ),
                    TextButton(
                      onPressed: () => setModalState(() => temp = const LogFilterOptions()),
                      child: const Text('Reset'),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Status', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          ChoiceChip(
                            label: const Text('All Statuses', style: TextStyle(fontSize: 12)),
                            selected: temp.status == null,
                            onSelected: (_) => setModalState(() => temp = temp.copyWith(clearStatus: true)),
                          ),
                          ChoiceChip(
                            label: const Text('Pending', style: TextStyle(fontSize: 12)),
                            selected: temp.status == 'pending',
                            onSelected: (sel) => setModalState(
                              () => temp = sel ? temp.copyWith(status: 'pending') : temp.copyWith(clearStatus: true),
                            ),
                          ),
                          ChoiceChip(
                            label: Text(closedLabel, style: const TextStyle(fontSize: 12)),
                            selected: temp.status == 'closed',
                            onSelected: (sel) => setModalState(
                              () => temp = sel ? temp.copyWith(status: 'closed') : temp.copyWith(clearStatus: true),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      const Text('Date Range', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          _dateChip('All Dates', DateFilterPreset.all, temp, (v) => setModalState(() => temp = v)),
                          _dateChip('Today', DateFilterPreset.today, temp, (v) => setModalState(() => temp = v)),
                          _dateChip('Last 7 Days', DateFilterPreset.last7Days, temp, (v) => setModalState(() => temp = v)),
                          _dateChip('This Month', DateFilterPreset.thisMonth, temp, (v) => setModalState(() => temp = v)),
                          ChoiceChip(
                            label: Text(
                              temp.datePreset == DateFilterPreset.custom ? temp.dateLabel : 'Custom Range',
                              style: const TextStyle(fontSize: 12),
                            ),
                            selected: temp.datePreset == DateFilterPreset.custom,
                            onSelected: (_) async {
                              final picked = await showDateRangePicker(
                                context: ctx,
                                firstDate: DateTime(2023),
                                lastDate: DateTime.now().add(const Duration(days: 365)),
                                initialDateRange: temp.customDateRange,
                              );
                              if (picked != null) {
                                setModalState(() {
                                  temp = temp.copyWith(
                                    datePreset: DateFilterPreset.custom,
                                    customDateRange: picked,
                                  );
                                });
                              }
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      const Text('Shift', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          ChoiceChip(
                            label: const Text('All Shifts', style: TextStyle(fontSize: 12)),
                            selected: temp.shift == null,
                            onSelected: (_) => setModalState(() => temp = temp.copyWith(clearShift: true)),
                          ),
                          for (final s in ['as', 'bs', 'cs', 'gs'])
                            ChoiceChip(
                              label: Text(s.toUpperCase(), style: const TextStyle(fontSize: 12)),
                              selected: temp.shift == s,
                              onSelected: (sel) => setModalState(
                                () => temp = sel ? temp.copyWith(shift: s) : temp.copyWith(clearShift: true),
                              ),
                            ),
                        ],
                      ),

                      if (showPriority) ...[
                        const SizedBox(height: 16),
                        const Text('Priority', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            ChoiceChip(
                              label: const Text('All Priorities', style: TextStyle(fontSize: 12)),
                              selected: temp.priority == null,
                              onSelected: (_) => setModalState(() => temp = temp.copyWith(clearPriority: true)),
                            ),
                            for (final p in ['critical', 'high', 'medium', 'low'])
                              ChoiceChip(
                                label: Text(p.toUpperCase(), style: const TextStyle(fontSize: 12)),
                                selected: temp.priority == p,
                                onSelected: (sel) => setModalState(
                                  () => temp = sel ? temp.copyWith(priority: p) : temp.copyWith(clearPriority: true),
                                ),
                              ),
                          ],
                        ),
                      ],

                      if (sortedCat.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        _dropdownSection(
                          label: 'Category / Discipline',
                          allLabel: 'All Categories',
                          value: temp.category,
                          items: sortedCat,
                          onChanged: (v) => setModalState(
                            () => temp = v == null ? temp.copyWith(clearCategory: true) : temp.copyWith(category: v),
                          ),
                        ),
                      ],

                      if (sortedEquip.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        _dropdownSection(
                          label: 'Master Equipment / Area',
                          allLabel: 'All Equipments / Areas',
                          value: temp.equipment,
                          items: sortedEquip,
                          onChanged: (v) => setModalState(
                            () => temp = v == null ? temp.copyWith(clearEquipment: true) : temp.copyWith(equipment: v),
                          ),
                        ),
                      ],

                      if (sortedSub.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        _dropdownSection(
                          label: 'Sub-Asset / Component',
                          allLabel: 'All Sub-Assets',
                          value: temp.subAsset,
                          items: sortedSub,
                          onChanged: (v) => setModalState(
                            () => temp = v == null ? temp.copyWith(clearSubAsset: true) : temp.copyWith(subAsset: v),
                          ),
                        ),
                      ],

                      if (showOdcFilters) ...[
                        const SizedBox(height: 16),
                        const Text('ODC Root-Cause Status', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            ChoiceChip(
                              label: const Text('All', style: TextStyle(fontSize: 12)),
                              selected: temp.odcStatus == null,
                              onSelected: (_) => setModalState(() => temp = temp.copyWith(clearOdcStatus: true)),
                            ),
                            ChoiceChip(
                              label: const Text('ODC Applicable', style: TextStyle(fontSize: 12)),
                              selected: temp.odcStatus == 'applicable',
                              onSelected: (sel) => setModalState(
                                () => temp = sel ? temp.copyWith(odcStatus: 'applicable') : temp.copyWith(clearOdcStatus: true),
                              ),
                            ),
                            ChoiceChip(
                              label: const Text('ODC Open', style: TextStyle(fontSize: 12)),
                              selected: temp.odcStatus == 'open',
                              onSelected: (sel) => setModalState(
                                () => temp = sel ? temp.copyWith(odcStatus: 'open') : temp.copyWith(clearOdcStatus: true),
                              ),
                            ),
                            ChoiceChip(
                              label: const Text('ODC Closed', style: TextStyle(fontSize: 12)),
                              selected: temp.odcStatus == 'closed',
                              onSelected: (sel) => setModalState(
                                () => temp = sel ? temp.copyWith(odcStatus: 'closed') : temp.copyWith(clearOdcStatus: true),
                              ),
                            ),
                          ],
                        ),
                        if (sortedOdcObj.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          _dropdownSection(
                            label: 'ODC Component / Object Part',
                            allLabel: 'All Components',
                            value: temp.odcObject,
                            items: sortedOdcObj,
                            onChanged: (v) => setModalState(
                              () => temp = v == null ? temp.copyWith(clearOdcObject: true) : temp.copyWith(odcObject: v),
                            ),
                          ),
                        ],
                        const SizedBox(height: 16),
                        const Text('Pending Reason', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: const [
                            ('underRepair', 'Under Repair'),
                            ('waitingSpare', 'Waiting Spare'),
                            ('waitingPermit', 'Waiting Permit'),
                            ('waitingShutdown', 'Waiting Shutdown'),
                            ('awaitingSupport', 'Awaiting Support'),
                          ].map((entry) {
                            final selected = temp.pendingReason == entry.$1;
                            return ChoiceChip(
                              label: Text(entry.$2, style: const TextStyle(fontSize: 11.5)),
                              selected: selected,
                              visualDensity: VisualDensity.compact,
                              onSelected: (sel) => setModalState(
                                () => temp = sel
                                    ? temp.copyWith(pendingReason: entry.$1)
                                    : temp.copyWith(clearPendingReason: true),
                              ),
                            );
                          }).toList(),
                        ),
                      ],

                      if (showFollowUpFilter) ...[
                        const SizedBox(height: 12),
                        SwitchListTile.adaptive(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: const Text('Only Logs with Pending Follow-Up', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                          value: temp.onlyWithFollowUp,
                          onChanged: (v) => setModalState(() => temp = temp.copyWith(onlyWithFollowUp: v)),
                        ),
                      ],

                      const SizedBox(height: 16),
                      _dropdownSection(
                        label: 'Engineer',
                        allLabel: 'All Engineers',
                        value: temp.engineer,
                        items: sortedEng,
                        onChanged: (v) => setModalState(
                          () => temp = v == null ? temp.copyWith(clearEngineer: true) : temp.copyWith(engineer: v),
                        ),
                      ),

                      if (sortedTech.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        _dropdownSection(
                          label: 'Other Personnel / Workmen',
                          allLabel: 'All Personnel',
                          value: temp.technician,
                          items: sortedTech,
                          onChanged: (v) => setModalState(
                            () => temp = v == null ? temp.copyWith(clearTechnician: true) : temp.copyWith(technician: v),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () => Navigator.pop(ctx, temp),
                    icon: const Icon(Icons.check, size: 18),
                    label: Text(
                      temp.isEmpty ? 'Show All Logs' : 'Apply Filters (${temp.activeCount})',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primaryLight,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
}

Widget _dropdownSection({
  required String label,
  required String allLabel,
  required String? value,
  required List<String> items,
  required ValueChanged<String?> onChanged,
}) {
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
      const SizedBox(height: 8),
      DropdownButtonFormField<String>(
        initialValue: (value != null && items.contains(value)) ? value : '',
        isExpanded: true,
        decoration: const InputDecoration(
          border: OutlineInputBorder(),
          isDense: true,
          contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        ),
        items: [
          DropdownMenuItem(value: '', child: Text(allLabel, style: const TextStyle(fontSize: 13))),
          ...items.map((item) => DropdownMenuItem(
                value: item,
                child: Text(item, style: const TextStyle(fontSize: 13), overflow: TextOverflow.ellipsis),
              )),
        ],
        onChanged: (v) => onChanged((v == null || v.isEmpty) ? null : v),
      ),
    ],
  );
}

Widget _dateChip(
  String label,
  DateFilterPreset preset,
  LogFilterOptions temp,
  ValueChanged<LogFilterOptions> onUpdate,
) {
  return ChoiceChip(
    label: Text(label, style: const TextStyle(fontSize: 12)),
    selected: temp.datePreset == preset,
    onSelected: (_) => onUpdate(
      temp.copyWith(
        datePreset: preset,
        clearDateRange: preset != DateFilterPreset.custom,
      ),
    ),
  );
}
