// ignore_for_file: constant_identifier_names

import 'package:cloud_firestore/cloud_firestore.dart';

enum FaultCategory { electrical, mechanical, instrumentation, operational, generic }
enum FaultStatus { pending, closed }
enum FaultPriority { critical, high, medium, low }
enum WorkShift { as, bs, cs, gs }

/// Optional delay reason when a fault remains open (`FaultStatus.pending`).
/// Permit / LOTO delays and Shutdown delays are tracked separately for clear analytics.
enum PendingReason {
  none,
  underRepair,
  waitingSpare,
  waitingPermit,
  waitingShutdown,
  awaitingSupport,
}

extension PendingReasonLabel on PendingReason {
  String get label {
    switch (this) {
      case PendingReason.none:
        return 'Unspecified';
      case PendingReason.underRepair:
        return 'Under Repair';
      case PendingReason.waitingSpare:
        return 'Waiting Spare';
      case PendingReason.waitingPermit:
        return 'Waiting Permit';
      case PendingReason.waitingShutdown:
        return 'Waiting Shutdown';
      case PendingReason.awaitingSupport:
        return 'Awaiting Support';
    }
  }
}

/// Global shift timing helpers with midnight-rollover handling for C-Shift (23:00–07:00).
class WorkShiftHelper {
  /// Returns the active shift based on clock time:
  /// - A-Shift (`as`): 07:00–14:59
  /// - B-Shift (`bs`): 15:00–22:59
  /// - C-Shift (`cs`): 23:00–06:59
  static WorkShift resolveCurrentShift([DateTime? now]) {
    final dt = now ?? DateTime.now();
    final hour = dt.hour;
    if (hour >= 7 && hour < 15) return WorkShift.as;
    if (hour >= 15 && hour < 23) return WorkShift.bs;
    return WorkShift.cs;
  }

  /// Returns the logical shift date (`YYYY-MM-DD`).
  /// Between 00:00 and 06:59, C-Shift belongs to the previous calendar day.
  static DateTime resolveShiftDate([DateTime? now]) {
    final dt = now ?? DateTime.now();
    if (dt.hour < 7) {
      final prev = dt.subtract(const Duration(days: 1));
      return DateTime(prev.year, prev.month, prev.day);
    }
    return DateTime(dt.year, dt.month, dt.day);
  }

  static String shiftLabel(WorkShift shift) {
    switch (shift) {
      case WorkShift.as:
        return 'A-Shift (07:00–15:00)';
      case WorkShift.bs:
        return 'B-Shift (15:00–23:00)';
      case WorkShift.cs:
        return 'C-Shift (23:00–07:00)';
      case WorkShift.gs:
        return 'General Shift (GS)';
    }
  }

  static String formatShiftDate(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static String formatYearMonth(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    return '$y-$m';
  }

  static DateTime? parseShiftDate(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    return DateTime.tryParse(raw.trim());
  }
}

class FaultLogModel {
  static const int currentSchemaVersion = 2;

  final String id;
  final int schemaVersion;

  // Relationships & Denormalized Hierarchy Snapshot (written once for fast O(1) analytics)
  final String masterEquipmentId;
  final String? equipmentName;
  final String? equipmentType;
  final String? assetId; // Optional, if a specific sub-asset failed
  final String? locationId;
  final String? panelRoomId;
  final String? panelId;
  final String? feederId;

  // Identity / Audit
  final String reportedByUserId; // Who logged the fault
  final String? reportedByName;
  final DateTime reportedAt; // Read-only audit timestamp of when the log was saved

  // Separate Shift Attribution (editable for after-shift logging & shift exports)
  final String? shiftDate; // YYYY-MM-DD
  final String? yearMonth; // YYYY-MM (for fast monthly aggregations)
  final WorkShift shift;

  // Event Lifecycle Timestamps (optional; used to auto-calculate downtime)
  final DateTime? occurredAt;
  final DateTime? restoredAt;

  // Specifics
  final FaultCategory category;
  final FaultPriority priority;
  final String? faultTypeId; // Reference to fault_types catalog ID
  final String cause; // E.g., "Bearing Seizure"
  final String? odcId; // Reference to odc catalog ID
  final String odc; // Display summary of ODC
  final String actionTaken; // "Replaced DE Bearing"

  // Tracking Logistics (IDs + Names for stable analytics)
  final List<String> assignedEngineerIds;
  final List<String> assignedEngineers; // Display names (kept for backward compatibility)
  final List<String> assignedTechnicianIds;
  final List<String> assignedTechnicians; // Display names (kept for backward compatibility)

  // ODC Logic
  final bool isOdcApplicable;
  final bool isOdcClosed;
  final String? odcObject; // Component / Object Part (e.g., "DE Bearing", "Stator Winding")
  final String? odcDamage; // Damage / Defect Mode (e.g., "High Vibration", "Insulation Breakdown")
  final String? odcCause; // Root Cause / Failure Mechanism (e.g., "Grease Starvation", "Overload")
  final List<String> odcDamages; // Multi-select support for Defect Modes
  final List<String> odcCauses; // Multi-select support for Root Causes

  // Plant & Unit Scope
  final String? plantId;
  final String? unitId;

  // Simplified Resolution Tracking (2 statuses + 1 optional delay reason)
  final FaultStatus status;
  final PendingReason pendingReason;
  final int? downtimeMinutes;
  final String? rectifiedBy; // External/Contractor Name if not in assigned lists

  FaultLogModel({
    required this.id,
    this.schemaVersion = currentSchemaVersion,
    required this.masterEquipmentId,
    this.equipmentName,
    this.equipmentType,
    this.assetId,
    this.locationId,
    this.panelRoomId,
    this.panelId,
    this.feederId,
    this.plantId,
    this.unitId,
    required this.reportedByUserId,
    this.reportedByName,
    required this.reportedAt,
    this.shiftDate,
    this.yearMonth,
    this.occurredAt,
    this.restoredAt,
    this.category = FaultCategory.generic,
    this.priority = FaultPriority.medium,
    this.faultTypeId,
    required this.cause,
    this.odcId,
    required this.odc,
    this.actionTaken = '',
    this.shift = WorkShift.as,
    this.assignedEngineerIds = const [],
    this.assignedEngineers = const [],
    this.assignedTechnicianIds = const [],
    this.assignedTechnicians = const [],
    this.isOdcApplicable = false,
    this.isOdcClosed = false,
    this.odcObject,
    this.odcDamage,
    this.odcCause,
    this.odcDamages = const [],
    this.odcCauses = const [],
    this.status = FaultStatus.pending,
    this.pendingReason = PendingReason.none,
    this.downtimeMinutes,
    this.rectifiedBy,
  });

  /// Returns auto-computed downtime (`restoredAt - occurredAt`) when both timestamps exist,
  /// otherwise falls back to manually entered `downtimeMinutes`.
  int? get effectiveDowntimeMinutes {
    if (occurredAt != null && restoredAt != null && restoredAt!.isAfter(occurredAt!)) {
      return restoredAt!.difference(occurredAt!).inMinutes;
    }
    return downtimeMinutes;
  }

  /// Logical shift date parsed safely, falling back to `reportedAt`'s shift date for legacy logs.
  DateTime get effectiveShiftDate =>
      WorkShiftHelper.parseShiftDate(shiftDate) ?? WorkShiftHelper.resolveShiftDate(reportedAt);

  factory FaultLogModel.fromMap(Map<String, dynamic> map, String id) {
    final rawDamages = map['odcDamages'] != null ? List<String>.from(map['odcDamages']) : <String>[];
    final rawCauses = map['odcCauses'] != null ? List<String>.from(map['odcCauses']) : <String>[];
    final singleDamage = map['odcDamage']?.toString();
    final singleCause = map['odcCause']?.toString();

    if (rawDamages.isEmpty && singleDamage != null && singleDamage.isNotEmpty) {
      rawDamages.addAll(singleDamage.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty));
    }
    if (rawCauses.isEmpty && singleCause != null && singleCause.isNotEmpty) {
      rawCauses.addAll(singleCause.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty));
    }

    DateTime? parseTs(dynamic val) {
      if (val is Timestamp) return val.toDate();
      if (val is DateTime) return val;
      if (val is String && val.trim().isNotEmpty) return DateTime.tryParse(val.trim());
      return null;
    }

    final reportedAt = parseTs(map['reportedAt']) ?? DateTime.now();
    final shiftDateStr = map['shiftDate']?.toString() ??
        WorkShiftHelper.formatShiftDate(WorkShiftHelper.resolveShiftDate(reportedAt));

    return FaultLogModel(
      id: id,
      schemaVersion: (map['schemaVersion'] is num) ? (map['schemaVersion'] as num).toInt() : 1,
      masterEquipmentId: map['masterEquipmentId'] ?? '',
      equipmentName: map['equipmentName']?.toString(),
      equipmentType: map['equipmentType']?.toString(),
      assetId: map['assetId'],
      locationId: map['locationId']?.toString(),
      panelRoomId: map['panelRoomId']?.toString(),
      panelId: map['panelId']?.toString(),
      feederId: map['feederId']?.toString(),
      plantId: map['plantId']?.toString(),
      unitId: map['unitId']?.toString(),
      reportedByUserId: map['reportedByUserId'] ?? '',
      reportedByName: map['reportedByName']?.toString(),
      reportedAt: reportedAt,
      shiftDate: shiftDateStr,
      yearMonth: map['yearMonth']?.toString() ?? shiftDateStr.substring(0, 7),
      occurredAt: parseTs(map['occurredAt']),
      restoredAt: parseTs(map['restoredAt']),
      category: FaultCategory.values.firstWhere(
        (e) => e.name == (map['category'] ?? 'generic'),
        orElse: () => FaultCategory.generic,
      ),
      priority: FaultPriority.values.firstWhere(
        (e) => e.name == (map['priority'] ?? 'medium'),
        orElse: () => FaultPriority.medium,
      ),
      faultTypeId: map['faultTypeId'],
      cause: map['cause'] ?? '',
      odcId: map['odcId'],
      odc: map['odc'] ?? '',
      actionTaken: map['actionTaken'] ?? '',
      status: (map['status'] == 'closed' || map['status'] == 'resolved')
          ? FaultStatus.closed
          : FaultStatus.pending,
      pendingReason: PendingReason.values.firstWhere(
        (e) => e.name == (map['pendingReason'] ?? 'none'),
        orElse: () => PendingReason.none,
      ),
      shift: WorkShift.values.firstWhere(
        (e) => e.name == (map['shift'] ?? 'as'),
        orElse: () => WorkShift.as,
      ),
      assignedEngineerIds: List<String>.from(map['assignedEngineerIds'] ?? []),
      assignedEngineers: List<String>.from(map['assignedEngineers'] ?? []),
      assignedTechnicianIds: List<String>.from(map['assignedTechnicianIds'] ?? []),
      assignedTechnicians: List<String>.from(map['assignedTechnicians'] ?? []),
      isOdcApplicable: map['isOdcApplicable'] ?? false,
      isOdcClosed: map['isOdcClosed'] ?? false,
      odcObject: map['odcObject']?.toString(),
      odcDamage: singleDamage ?? (rawDamages.isNotEmpty ? rawDamages.join(', ') : null),
      odcCause: singleCause ?? (rawCauses.isNotEmpty ? rawCauses.join(', ') : null),
      odcDamages: rawDamages,
      odcCauses: rawCauses,
      downtimeMinutes: (map['downtimeMinutes'] is num) ? (map['downtimeMinutes'] as num).toInt() : null,
      rectifiedBy: map['rectifiedBy'],
    );
  }

  Map<String, dynamic> toMap() {
    final effectiveDamage = odcDamage ?? (odcDamages.isNotEmpty ? odcDamages.join(', ') : null);
    final effectiveCause = odcCause ?? (odcCauses.isNotEmpty ? odcCauses.join(', ') : null);
    final effectiveDateStr = shiftDate ?? WorkShiftHelper.formatShiftDate(WorkShiftHelper.resolveShiftDate(reportedAt));
    final effectiveYm = yearMonth ?? effectiveDateStr.substring(0, 7);

    return {
      'schemaVersion': schemaVersion,
      'masterEquipmentId': masterEquipmentId,
      'equipmentName': equipmentName,
      'equipmentType': equipmentType,
      'assetId': assetId,
      'locationId': locationId,
      'panelRoomId': panelRoomId,
      'panelId': panelId,
      'feederId': feederId,
      'plantId': plantId,
      'unitId': unitId,
      'reportedByUserId': reportedByUserId,
      'reportedByName': reportedByName,
      'reportedAt': Timestamp.fromDate(reportedAt),
      'shiftDate': effectiveDateStr,
      'yearMonth': effectiveYm,
      'occurredAt': occurredAt != null ? Timestamp.fromDate(occurredAt!) : null,
      'restoredAt': restoredAt != null ? Timestamp.fromDate(restoredAt!) : null,
      'category': category.name,
      'priority': priority.name,
      'faultTypeId': faultTypeId,
      'cause': cause,
      'odcId': odcId,
      'odc': odc,
      'odcObject': odcObject,
      'odcDamage': effectiveDamage,
      'odcCause': effectiveCause,
      'odcDamages': odcDamages.isNotEmpty ? odcDamages : (effectiveDamage != null ? [effectiveDamage] : []),
      'odcCauses': odcCauses.isNotEmpty ? odcCauses : (effectiveCause != null ? [effectiveCause] : []),
      'actionTaken': actionTaken,
      'status': status.name,
      'pendingReason': status == FaultStatus.closed ? PendingReason.none.name : pendingReason.name,
      'shift': shift.name,
      'assignedEngineerIds': assignedEngineerIds,
      'assignedEngineers': assignedEngineers,
      'assignedTechnicianIds': assignedTechnicianIds,
      'assignedTechnicians': assignedTechnicians,
      'isOdcApplicable': isOdcApplicable,
      'isOdcClosed': isOdcClosed,
      'downtimeMinutes': effectiveDowntimeMinutes,
      'rectifiedBy': rectifiedBy,
    };
  }
}
