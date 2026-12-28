import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:uuid/uuid.dart';

/// Asset & equipment checklist preset based directly on plant configuration.
class StandardChecklistPreset {
  final String key;
  final String name;
  final String category;
  final String checklistTypeKey;
  final String description;
  final bool isLocationRequired;
  final List<Map<String, dynamic>> fields;

  const StandardChecklistPreset({
    required this.key,
    required this.name,
    required this.category,
    required this.checklistTypeKey,
    required this.description,
    this.isLocationRequired = false,
    required this.fields,
  });

  Map<String, dynamic> toCustomChecklistMap({
    required String plantId,
    required String unitId,
    required String businessId,
    double latitude = 0.0,
    double longitude = 0.0,
  }) {
    return {
      'id': const Uuid().v4(),
      'name': name,
      'checklistTypeKey': checklistTypeKey,
      'plantId': plantId,
      'unitId': unitId,
      'businessId': businessId,
      'isLocationRequired': isLocationRequired,
      'latitude': latitude,
      'longitude': longitude,
      'fields': fields,
      'category': category,
      'description': description,
      'presetKey': key,
      'createdAt': DateTime.now().toIso8601String(),
    };
  }
}

/// Ordered, grouped standard unit checklist presets with normal/warning/critical limits,
/// conditional VFD parameters for RWP & HBS, and plant personnel selectors.
/// Note: PCC Status (old Section 11) and Panel Room Observations (old Section 17)
/// have been removed per plant requirement; final Shift Remarks lives at the end.
const List<StandardChecklistPreset> kStandardUnitChecklistPresets = [
  // ─── 1. Personnel Details (pulls from plant_personnel collection) ──────
  StandardChecklistPreset(
    key: 'section0_personnel',
    name: 'Personnel Details',
    category: 'Personnel',
    checklistTypeKey: 'personnel',
    description: 'Select SS, Shift Engineer, Electrician, CR Engineers, Mech Engineer & Inst Tech.',
    fields: [
      {'name': 'Electrical Engineer', 'type': 'personnel', 'role': 'Electrical Engineer', 'group': 'Shift Team'},
      {'name': 'Electrician', 'type': 'personnel', 'role': 'Electrician', 'group': 'Shift Team'},
      {'name': 'Shift Superintendent (SS)', 'type': 'personnel', 'role': 'Shift Superintendent (SS)', 'group': 'Shift Team'},
      {'name': 'BF1 Control Room Engineer', 'type': 'personnel', 'role': 'Control Room Engineer', 'group': 'Control Room'},
      {'name': 'BF2 Control Room Engineer', 'type': 'personnel', 'role': 'Control Room Engineer', 'group': 'Control Room'},
      {'name': 'Mechanical Engineer', 'type': 'personnel', 'role': 'Mechanical Engineer', 'group': 'Support Team'},
      {'name': 'Instrumentation Technician', 'type': 'personnel', 'role': 'Instrumentation Technician', 'group': 'Support Team'},
    ],
  ),

  // ─── 2. Cooling Tower Pumps (CTP) — exact old-app 4 pumps + 7 AC points ─
  StandardChecklistPreset(
    key: 'section1_ctp',
    name: 'Cooling Tower Pumps (CTP)',
    category: 'Motor & Pumps',
    checklistTypeKey: 'motor_status',
    description: 'BF1 & BF2 CTP 1–2 (280 kW, 415V, sync 1500 RPM) plus Old & New CT Panel Room AC status.',
    fields: [
      // BF1 CTP-1
      {'name': 'BF1 CTP-1 Running', 'type': 'toggle', 'options': ['Running', 'Stopped'], 'group': 'BF1 CTP-1'},
      {'name': 'BF1 CTP-1 Starter', 'type': 'toggle', 'options': ['SS', 'VFD'], 'group': 'BF1 CTP-1'},
      {'name': 'BF1 CTP-1 Start Selection', 'type': 'toggle', 'options': ['Auto', 'Manual', 'Off'], 'warnOptions': ['Manual', 'Off'], 'group': 'BF1 CTP-1'},
      {'name': 'BF1 CTP-1 Current (A)', 'type': 'numeric', 'normalRange': 'Normal: 0–470 A (280 kW, 415V)', 'nominalValue': 420.0, 'warningMax': 470.0, 'criticalMax': 500.0, 'group': 'BF1 CTP-1', 'showWhenField': 'BF1 CTP-1 Running', 'showWhenEquals': 'Running'},
      {'name': 'BF1 CTP-1 RPM', 'type': 'numeric', 'normalRange': 'Normal: 900–1490 RPM (Sync 1500)', 'nominalValue': 1480.0, 'warningMin': 850.0, 'warningMax': 1495.0, 'criticalMax': 1510.0, 'group': 'BF1 CTP-1', 'showWhenAll': [{'field': 'BF1 CTP-1 Running', 'equals': 'Running'}, {'field': 'BF1 CTP-1 Starter', 'equals': 'VFD'}]},
      {'name': 'BF1 CTP-1 PU Temp (°C)', 'type': 'numeric', 'normalRange': 'VFD Power Unit: < 85°C', 'warningMax': 85.0, 'criticalMax': 95.0, 'group': 'BF1 CTP-1', 'showWhenAll': [{'field': 'BF1 CTP-1 Running', 'equals': 'Running'}, {'field': 'BF1 CTP-1 Starter', 'equals': 'VFD'}]},
      {'name': 'BF1 CTP-1 PM Temp (°C)', 'type': 'numeric', 'normalRange': 'VFD Power Module: < 75°C', 'warningMax': 75.0, 'criticalMax': 85.0, 'group': 'BF1 CTP-1', 'showWhenAll': [{'field': 'BF1 CTP-1 Running', 'equals': 'Running'}, {'field': 'BF1 CTP-1 Starter', 'equals': 'VFD'}]},
      {'name': 'BF1 CTP-1 VFD Fan Status', 'type': 'toggle', 'options': ['Running', 'Stopped'], 'warnOptions': ['Stopped'], 'group': 'BF1 CTP-1', 'showWhenAll': [{'field': 'BF1 CTP-1 Running', 'equals': 'Running'}, {'field': 'BF1 CTP-1 Starter', 'equals': 'VFD'}]},
      // BF1 CTP-2
      {'name': 'BF1 CTP-2 Running', 'type': 'toggle', 'options': ['Running', 'Stopped'], 'group': 'BF1 CTP-2'},
      {'name': 'BF1 CTP-2 Starter', 'type': 'toggle', 'options': ['SS', 'VFD'], 'group': 'BF1 CTP-2'},
      {'name': 'BF1 CTP-2 Start Selection', 'type': 'toggle', 'options': ['Auto', 'Manual', 'Off'], 'warnOptions': ['Manual', 'Off'], 'group': 'BF1 CTP-2'},
      {'name': 'BF1 CTP-2 Current (A)', 'type': 'numeric', 'normalRange': 'Normal: 0–470 A (280 kW, 415V)', 'nominalValue': 420.0, 'warningMax': 470.0, 'criticalMax': 500.0, 'group': 'BF1 CTP-2', 'showWhenField': 'BF1 CTP-2 Running', 'showWhenEquals': 'Running'},
      {'name': 'BF1 CTP-2 RPM', 'type': 'numeric', 'normalRange': 'Normal: 900–1490 RPM (Sync 1500)', 'nominalValue': 1480.0, 'warningMin': 850.0, 'warningMax': 1495.0, 'criticalMax': 1510.0, 'group': 'BF1 CTP-2', 'showWhenAll': [{'field': 'BF1 CTP-2 Running', 'equals': 'Running'}, {'field': 'BF1 CTP-2 Starter', 'equals': 'VFD'}]},
      {'name': 'BF1 CTP-2 PU Temp (°C)', 'type': 'numeric', 'normalRange': 'VFD Power Unit: < 85°C', 'warningMax': 85.0, 'criticalMax': 95.0, 'group': 'BF1 CTP-2', 'showWhenAll': [{'field': 'BF1 CTP-2 Running', 'equals': 'Running'}, {'field': 'BF1 CTP-2 Starter', 'equals': 'VFD'}]},
      {'name': 'BF1 CTP-2 PM Temp (°C)', 'type': 'numeric', 'normalRange': 'VFD Power Module: < 75°C', 'warningMax': 75.0, 'criticalMax': 85.0, 'group': 'BF1 CTP-2', 'showWhenAll': [{'field': 'BF1 CTP-2 Running', 'equals': 'Running'}, {'field': 'BF1 CTP-2 Starter', 'equals': 'VFD'}]},
      {'name': 'BF1 CTP-2 VFD Fan Status', 'type': 'toggle', 'options': ['Running', 'Stopped'], 'warnOptions': ['Stopped'], 'group': 'BF1 CTP-2', 'showWhenAll': [{'field': 'BF1 CTP-2 Running', 'equals': 'Running'}, {'field': 'BF1 CTP-2 Starter', 'equals': 'VFD'}]},
      // BF2 CTP-1
      {'name': 'BF2 CTP-1 Running', 'type': 'toggle', 'options': ['Running', 'Stopped'], 'group': 'BF2 CTP-1'},
      {'name': 'BF2 CTP-1 Starter', 'type': 'toggle', 'options': ['SS', 'VFD'], 'group': 'BF2 CTP-1'},
      {'name': 'BF2 CTP-1 Start Selection', 'type': 'toggle', 'options': ['Auto', 'Manual', 'Off'], 'warnOptions': ['Manual', 'Off'], 'group': 'BF2 CTP-1'},
      {'name': 'BF2 CTP-1 Current (A)', 'type': 'numeric', 'normalRange': 'Normal: 0–470 A (280 kW, 415V)', 'nominalValue': 420.0, 'warningMax': 470.0, 'criticalMax': 500.0, 'group': 'BF2 CTP-1', 'showWhenField': 'BF2 CTP-1 Running', 'showWhenEquals': 'Running'},
      {'name': 'BF2 CTP-1 RPM', 'type': 'numeric', 'normalRange': 'Normal: 900–1490 RPM (Sync 1500)', 'nominalValue': 1480.0, 'warningMin': 850.0, 'warningMax': 1495.0, 'criticalMax': 1510.0, 'group': 'BF2 CTP-1', 'showWhenAll': [{'field': 'BF2 CTP-1 Running', 'equals': 'Running'}, {'field': 'BF2 CTP-1 Starter', 'equals': 'VFD'}]},
      {'name': 'BF2 CTP-1 PU Temp (°C)', 'type': 'numeric', 'normalRange': 'VFD Power Unit: < 85°C', 'warningMax': 85.0, 'criticalMax': 95.0, 'group': 'BF2 CTP-1', 'showWhenAll': [{'field': 'BF2 CTP-1 Running', 'equals': 'Running'}, {'field': 'BF2 CTP-1 Starter', 'equals': 'VFD'}]},
      {'name': 'BF2 CTP-1 PM Temp (°C)', 'type': 'numeric', 'normalRange': 'VFD Power Module: < 75°C', 'warningMax': 75.0, 'criticalMax': 85.0, 'group': 'BF2 CTP-1', 'showWhenAll': [{'field': 'BF2 CTP-1 Running', 'equals': 'Running'}, {'field': 'BF2 CTP-1 Starter', 'equals': 'VFD'}]},
      {'name': 'BF2 CTP-1 VFD Fan Status', 'type': 'toggle', 'options': ['Running', 'Stopped'], 'warnOptions': ['Stopped'], 'group': 'BF2 CTP-1', 'showWhenAll': [{'field': 'BF2 CTP-1 Running', 'equals': 'Running'}, {'field': 'BF2 CTP-1 Starter', 'equals': 'VFD'}]},
      // BF2 CTP-2
      {'name': 'BF2 CTP-2 Running', 'type': 'toggle', 'options': ['Running', 'Stopped'], 'group': 'BF2 CTP-2'},
      {'name': 'BF2 CTP-2 Starter', 'type': 'toggle', 'options': ['SS', 'VFD'], 'group': 'BF2 CTP-2'},
      {'name': 'BF2 CTP-2 Start Selection', 'type': 'toggle', 'options': ['Auto', 'Manual', 'Off'], 'warnOptions': ['Manual', 'Off'], 'group': 'BF2 CTP-2'},
      {'name': 'BF2 CTP-2 Current (A)', 'type': 'numeric', 'normalRange': 'Normal: 0–470 A (280 kW, 415V)', 'nominalValue': 420.0, 'warningMax': 470.0, 'criticalMax': 500.0, 'group': 'BF2 CTP-2', 'showWhenField': 'BF2 CTP-2 Running', 'showWhenEquals': 'Running'},
      {'name': 'BF2 CTP-2 RPM', 'type': 'numeric', 'normalRange': 'Normal: 900–1490 RPM (Sync 1500)', 'nominalValue': 1480.0, 'warningMin': 850.0, 'warningMax': 1495.0, 'criticalMax': 1510.0, 'group': 'BF2 CTP-2', 'showWhenAll': [{'field': 'BF2 CTP-2 Running', 'equals': 'Running'}, {'field': 'BF2 CTP-2 Starter', 'equals': 'VFD'}]},
      {'name': 'BF2 CTP-2 PU Temp (°C)', 'type': 'numeric', 'normalRange': 'VFD Power Unit: < 85°C', 'warningMax': 85.0, 'criticalMax': 95.0, 'group': 'BF2 CTP-2', 'showWhenAll': [{'field': 'BF2 CTP-2 Running', 'equals': 'Running'}, {'field': 'BF2 CTP-2 Starter', 'equals': 'VFD'}]},
      {'name': 'BF2 CTP-2 PM Temp (°C)', 'type': 'numeric', 'normalRange': 'VFD Power Module: < 75°C', 'warningMax': 75.0, 'criticalMax': 85.0, 'group': 'BF2 CTP-2', 'showWhenAll': [{'field': 'BF2 CTP-2 Running', 'equals': 'Running'}, {'field': 'BF2 CTP-2 Starter', 'equals': 'VFD'}]},
      {'name': 'BF2 CTP-2 VFD Fan Status', 'type': 'toggle', 'options': ['Running', 'Stopped'], 'warnOptions': ['Stopped'], 'group': 'BF2 CTP-2', 'showWhenAll': [{'field': 'BF2 CTP-2 Running', 'equals': 'Running'}, {'field': 'BF2 CTP-2 Starter', 'equals': 'VFD'}]},
      // CT Panel Room AC Status (exact old app points)
      {'name': 'Old CT Room - Entrance AC', 'type': 'toggle', 'options': ['Effective', 'Not Effective'], 'warnOptions': ['Not Effective'], 'group': 'Old CT Panel Room AC'},
      {'name': 'Old CT Room - End AC', 'type': 'toggle', 'options': ['Effective', 'Not Effective'], 'warnOptions': ['Not Effective'], 'group': 'Old CT Panel Room AC'},
      {'name': 'Old CT Room - Left Side AC', 'type': 'toggle', 'options': ['Effective', 'Not Effective'], 'warnOptions': ['Not Effective'], 'group': 'Old CT Panel Room AC'},
      {'name': 'Old CT Room - Right Side AC', 'type': 'toggle', 'options': ['Effective', 'Not Effective'], 'warnOptions': ['Not Effective'], 'group': 'Old CT Panel Room AC'},
      {'name': 'New CT Room - Entrance AC', 'type': 'toggle', 'options': ['Effective', 'Not Effective'], 'warnOptions': ['Not Effective'], 'group': 'New CT Panel Room AC'},
      {'name': 'New CT Room - PLC Panel Side AC', 'type': 'toggle', 'options': ['Effective', 'Not Effective'], 'warnOptions': ['Not Effective'], 'group': 'New CT Panel Room AC'},
      {'name': 'New CT Room - CT MCC3 Side AC', 'type': 'toggle', 'options': ['Effective', 'Not Effective'], 'warnOptions': ['Not Effective'], 'group': 'New CT Panel Room AC'},
    ],
  ),

  // ─── 3. Return Water Pumps (RWP) — exact old-app BF1 (1,2,3) & BF2 (1,3,4)
  StandardChecklistPreset(
    key: 'section2_rwp',
    name: 'Return Water Pumps (RWP)',
    category: 'Motor & Pumps',
    checklistTypeKey: 'motor_status',
    description: 'BF1 (RWP-1,2,3) & BF2 (RWP-1,3,4) — 110 kW, 415V, sync 1500 RPM. VFD shows Current & RPM.',
    fields: [
      // BF1 RWP-1
      {'name': 'BF1 RWP-1 Running', 'type': 'toggle', 'options': ['Running', 'Stopped'], 'group': 'BF1 RWP-1'},
      {'name': 'BF1 RWP-1 Starter', 'type': 'toggle', 'options': ['Star-Delta', 'VFD'], 'group': 'BF1 RWP-1'},
      {'name': 'BF1 RWP-1 Start Selection', 'type': 'toggle', 'options': ['Auto', 'Manual', 'Off'], 'warnOptions': ['Manual', 'Off'], 'group': 'BF1 RWP-1'},
      {'name': 'BF1 RWP-1 VFD Current (A)', 'type': 'numeric', 'normalRange': 'Normal: 0–190 A (110 kW, 415V)', 'nominalValue': 160.0, 'warningMax': 190.0, 'criticalMax': 205.0, 'group': 'BF1 RWP-1', 'showWhenAll': [{'field': 'BF1 RWP-1 Running', 'equals': 'Running'}, {'field': 'BF1 RWP-1 Starter', 'equals': 'VFD'}]},
      {'name': 'BF1 RWP-1 VFD RPM', 'type': 'numeric', 'normalRange': 'Normal: 700–1490 RPM (Sync 1500)', 'nominalValue': 1480.0, 'warningMin': 650.0, 'warningMax': 1495.0, 'criticalMax': 1510.0, 'group': 'BF1 RWP-1', 'showWhenAll': [{'field': 'BF1 RWP-1 Running', 'equals': 'Running'}, {'field': 'BF1 RWP-1 Starter', 'equals': 'VFD'}]},
      {'name': 'BF1 RWP-1 VFD Fan Status', 'type': 'toggle', 'options': ['Running', 'Stopped'], 'warnOptions': ['Stopped'], 'group': 'BF1 RWP-1', 'showWhenAll': [{'field': 'BF1 RWP-1 Running', 'equals': 'Running'}, {'field': 'BF1 RWP-1 Starter', 'equals': 'VFD'}]},
      // BF1 RWP-2
      {'name': 'BF1 RWP-2 Running', 'type': 'toggle', 'options': ['Running', 'Stopped'], 'group': 'BF1 RWP-2'},
      {'name': 'BF1 RWP-2 Starter', 'type': 'toggle', 'options': ['Star-Delta', 'VFD'], 'group': 'BF1 RWP-2'},
      {'name': 'BF1 RWP-2 Start Selection', 'type': 'toggle', 'options': ['Auto', 'Manual', 'Off'], 'warnOptions': ['Manual', 'Off'], 'group': 'BF1 RWP-2'},
      {'name': 'BF1 RWP-2 VFD Current (A)', 'type': 'numeric', 'normalRange': 'Normal: 0–190 A (110 kW, 415V)', 'nominalValue': 160.0, 'warningMax': 190.0, 'criticalMax': 205.0, 'group': 'BF1 RWP-2', 'showWhenAll': [{'field': 'BF1 RWP-2 Running', 'equals': 'Running'}, {'field': 'BF1 RWP-2 Starter', 'equals': 'VFD'}]},
      {'name': 'BF1 RWP-2 VFD RPM', 'type': 'numeric', 'normalRange': 'Normal: 700–1490 RPM (Sync 1500)', 'nominalValue': 1480.0, 'warningMin': 650.0, 'warningMax': 1495.0, 'criticalMax': 1510.0, 'group': 'BF1 RWP-2', 'showWhenAll': [{'field': 'BF1 RWP-2 Running', 'equals': 'Running'}, {'field': 'BF1 RWP-2 Starter', 'equals': 'VFD'}]},
      {'name': 'BF1 RWP-2 VFD Fan Status', 'type': 'toggle', 'options': ['Running', 'Stopped'], 'warnOptions': ['Stopped'], 'group': 'BF1 RWP-2', 'showWhenAll': [{'field': 'BF1 RWP-2 Running', 'equals': 'Running'}, {'field': 'BF1 RWP-2 Starter', 'equals': 'VFD'}]},
      // BF1 RWP-3
      {'name': 'BF1 RWP-3 Running', 'type': 'toggle', 'options': ['Running', 'Stopped'], 'group': 'BF1 RWP-3'},
      {'name': 'BF1 RWP-3 Starter', 'type': 'toggle', 'options': ['Star-Delta', 'VFD'], 'group': 'BF1 RWP-3'},
      {'name': 'BF1 RWP-3 Start Selection', 'type': 'toggle', 'options': ['Auto', 'Manual', 'Off'], 'warnOptions': ['Manual', 'Off'], 'group': 'BF1 RWP-3'},
      {'name': 'BF1 RWP-3 VFD Current (A)', 'type': 'numeric', 'normalRange': 'Normal: 0–190 A (110 kW, 415V)', 'nominalValue': 160.0, 'warningMax': 190.0, 'criticalMax': 205.0, 'group': 'BF1 RWP-3', 'showWhenAll': [{'field': 'BF1 RWP-3 Running', 'equals': 'Running'}, {'field': 'BF1 RWP-3 Starter', 'equals': 'VFD'}]},
      {'name': 'BF1 RWP-3 VFD RPM', 'type': 'numeric', 'normalRange': 'Normal: 700–1490 RPM (Sync 1500)', 'nominalValue': 1480.0, 'warningMin': 650.0, 'warningMax': 1495.0, 'criticalMax': 1510.0, 'group': 'BF1 RWP-3', 'showWhenAll': [{'field': 'BF1 RWP-3 Running', 'equals': 'Running'}, {'field': 'BF1 RWP-3 Starter', 'equals': 'VFD'}]},
      {'name': 'BF1 RWP-3 VFD Fan Status', 'type': 'toggle', 'options': ['Running', 'Stopped'], 'warnOptions': ['Stopped'], 'group': 'BF1 RWP-3', 'showWhenAll': [{'field': 'BF1 RWP-3 Running', 'equals': 'Running'}, {'field': 'BF1 RWP-3 Starter', 'equals': 'VFD'}]},
      // BF2 RWP-1
      {'name': 'BF2 RWP-1 Running', 'type': 'toggle', 'options': ['Running', 'Stopped'], 'group': 'BF2 RWP-1'},
      {'name': 'BF2 RWP-1 Starter', 'type': 'toggle', 'options': ['Star-Delta', 'VFD'], 'group': 'BF2 RWP-1'},
      {'name': 'BF2 RWP-1 Start Selection', 'type': 'toggle', 'options': ['Auto', 'Manual', 'Off'], 'warnOptions': ['Manual', 'Off'], 'group': 'BF2 RWP-1'},
      {'name': 'BF2 RWP-1 VFD Current (A)', 'type': 'numeric', 'normalRange': 'Normal: 0–190 A (110 kW, 415V)', 'nominalValue': 160.0, 'warningMax': 190.0, 'criticalMax': 205.0, 'group': 'BF2 RWP-1', 'showWhenAll': [{'field': 'BF2 RWP-1 Running', 'equals': 'Running'}, {'field': 'BF2 RWP-1 Starter', 'equals': 'VFD'}]},
      {'name': 'BF2 RWP-1 VFD RPM', 'type': 'numeric', 'normalRange': 'Normal: 700–1490 RPM (Sync 1500)', 'nominalValue': 1480.0, 'warningMin': 650.0, 'warningMax': 1495.0, 'criticalMax': 1510.0, 'group': 'BF2 RWP-1', 'showWhenAll': [{'field': 'BF2 RWP-1 Running', 'equals': 'Running'}, {'field': 'BF2 RWP-1 Starter', 'equals': 'VFD'}]},
      {'name': 'BF2 RWP-1 VFD Fan Status', 'type': 'toggle', 'options': ['Running', 'Stopped'], 'warnOptions': ['Stopped'], 'group': 'BF2 RWP-1', 'showWhenAll': [{'field': 'BF2 RWP-1 Running', 'equals': 'Running'}, {'field': 'BF2 RWP-1 Starter', 'equals': 'VFD'}]},
      // BF2 RWP-3
      {'name': 'BF2 RWP-3 Running', 'type': 'toggle', 'options': ['Running', 'Stopped'], 'group': 'BF2 RWP-3'},
      {'name': 'BF2 RWP-3 Starter', 'type': 'toggle', 'options': ['Star-Delta', 'VFD'], 'group': 'BF2 RWP-3'},
      {'name': 'BF2 RWP-3 Start Selection', 'type': 'toggle', 'options': ['Auto', 'Manual', 'Off'], 'warnOptions': ['Manual', 'Off'], 'group': 'BF2 RWP-3'},
      {'name': 'BF2 RWP-3 VFD Current (A)', 'type': 'numeric', 'normalRange': 'Normal: 0–190 A (110 kW, 415V)', 'nominalValue': 160.0, 'warningMax': 190.0, 'criticalMax': 205.0, 'group': 'BF2 RWP-3', 'showWhenAll': [{'field': 'BF2 RWP-3 Running', 'equals': 'Running'}, {'field': 'BF2 RWP-3 Starter', 'equals': 'VFD'}]},
      {'name': 'BF2 RWP-3 VFD RPM', 'type': 'numeric', 'normalRange': 'Normal: 700–1490 RPM (Sync 1500)', 'nominalValue': 1480.0, 'warningMin': 650.0, 'warningMax': 1495.0, 'criticalMax': 1510.0, 'group': 'BF2 RWP-3', 'showWhenAll': [{'field': 'BF2 RWP-3 Running', 'equals': 'Running'}, {'field': 'BF2 RWP-3 Starter', 'equals': 'VFD'}]},
      {'name': 'BF2 RWP-3 VFD Fan Status', 'type': 'toggle', 'options': ['Running', 'Stopped'], 'warnOptions': ['Stopped'], 'group': 'BF2 RWP-3', 'showWhenAll': [{'field': 'BF2 RWP-3 Running', 'equals': 'Running'}, {'field': 'BF2 RWP-3 Starter', 'equals': 'VFD'}]},
      // BF2 RWP-4
      {'name': 'BF2 RWP-4 Running', 'type': 'toggle', 'options': ['Running', 'Stopped'], 'group': 'BF2 RWP-4'},
      {'name': 'BF2 RWP-4 Starter', 'type': 'toggle', 'options': ['Star-Delta', 'VFD'], 'group': 'BF2 RWP-4'},
      {'name': 'BF2 RWP-4 Start Selection', 'type': 'toggle', 'options': ['Auto', 'Manual', 'Off'], 'warnOptions': ['Manual', 'Off'], 'group': 'BF2 RWP-4'},
      {'name': 'BF2 RWP-4 VFD Current (A)', 'type': 'numeric', 'normalRange': 'Normal: 0–190 A (110 kW, 415V)', 'nominalValue': 160.0, 'warningMax': 190.0, 'criticalMax': 205.0, 'group': 'BF2 RWP-4', 'showWhenAll': [{'field': 'BF2 RWP-4 Running', 'equals': 'Running'}, {'field': 'BF2 RWP-4 Starter', 'equals': 'VFD'}]},
      {'name': 'BF2 RWP-4 VFD RPM', 'type': 'numeric', 'normalRange': 'Normal: 700–1490 RPM (Sync 1500)', 'nominalValue': 1480.0, 'warningMin': 650.0, 'warningMax': 1495.0, 'criticalMax': 1510.0, 'group': 'BF2 RWP-4', 'showWhenAll': [{'field': 'BF2 RWP-4 Running', 'equals': 'Running'}, {'field': 'BF2 RWP-4 Starter', 'equals': 'VFD'}]},
      {'name': 'BF2 RWP-4 VFD Fan Status', 'type': 'toggle', 'options': ['Running', 'Stopped'], 'warnOptions': ['Stopped'], 'group': 'BF2 RWP-4', 'showWhenAll': [{'field': 'BF2 RWP-4 Running', 'equals': 'Running'}, {'field': 'BF2 RWP-4 Starter', 'equals': 'VFD'}]},
    ],
  ),

  // ─── 4. Fire Hydrant Pumps ─────────────────────────────────────────────
  StandardChecklistPreset(
    key: 'section3_fire_hydrant',
    name: 'Fire Hydrant Pumps',
    category: 'Motor & Pumps',
    checklistTypeKey: 'motor_status',
    description: 'Main, Jockey and Diesel fire pumps running & auto readiness.',
    fields: [
      {'name': 'Main Pump Running', 'type': 'toggle', 'options': ['Running', 'Stopped'], 'group': 'Main Pump'},
      {'name': 'Main Pump Start Selection', 'type': 'toggle', 'options': ['Auto', 'Manual', 'Off'], 'warnOptions': ['Manual'], 'criticalOptions': ['Off'], 'group': 'Main Pump'},
      {'name': 'Jockey Pump Running', 'type': 'toggle', 'options': ['Running', 'Stopped'], 'group': 'Jockey Pump'},
      {'name': 'Jockey Pump Start Selection', 'type': 'toggle', 'options': ['Auto', 'Manual', 'Off'], 'warnOptions': ['Manual'], 'criticalOptions': ['Off'], 'group': 'Jockey Pump'},
      {'name': 'Diesel Pump Running', 'type': 'toggle', 'options': ['Running', 'Stopped'], 'group': 'Diesel Pump'},
      {'name': 'Diesel Pump Start Selection', 'type': 'toggle', 'options': ['Auto', 'Manual', 'Off'], 'warnOptions': ['Manual'], 'criticalOptions': ['Off'], 'group': 'Diesel Pump'},
    ],
  ),

  // ─── 5. HBS — Running/Stopped + Mode always visible; VFD params only when Running & VFD
  StandardChecklistPreset(
    key: 'section13_hbs',
    name: 'HBS',
    category: 'Motor & Pumps',
    checklistTypeKey: 'motor_status',
    description: 'BF1 & BF2 HBS running status & mode plus VFD Current & RPM when running in VFD.',
    fields: [
      // BF1 HBS (75 kW, 415V, 50 Hz, 900 RPM sync)
      {'name': 'BF1 HBS Running', 'type': 'toggle', 'options': ['Running', 'Stopped'], 'group': 'BF1 HBS'},
      {'name': 'BF1 HBS Starter', 'type': 'toggle', 'options': ['Star Delta', 'VFD'], 'group': 'BF1 HBS'},
      {'name': 'BF1 HBS Start Selection', 'type': 'toggle', 'options': ['Auto', 'Manual', 'Off'], 'warnOptions': ['Manual', 'Off'], 'group': 'BF1 HBS'},
      {'name': 'BF1 HBS VFD Current (A)', 'type': 'numeric', 'normalRange': 'Normal: 0–135 A (75 kW, 415V)', 'nominalValue': 115.0, 'warningMax': 135.0, 'criticalMax': 150.0, 'group': 'BF1 HBS', 'showWhenAll': [{'field': 'BF1 HBS Running', 'equals': 'Running'}, {'field': 'BF1 HBS Starter', 'equals': 'VFD'}]},
      {'name': 'BF1 HBS VFD RPM', 'type': 'numeric', 'normalRange': 'Normal: 450–895 RPM (Sync 900)', 'nominalValue': 885.0, 'warningMin': 400.0, 'warningMax': 900.0, 'criticalMax': 920.0, 'group': 'BF1 HBS', 'showWhenAll': [{'field': 'BF1 HBS Running', 'equals': 'Running'}, {'field': 'BF1 HBS Starter', 'equals': 'VFD'}]},
      {'name': 'BF1 VFD Fan Status', 'type': 'toggle', 'options': ['Running', 'Stopped'], 'warnOptions': ['Stopped'], 'group': 'BF1 HBS', 'showWhenAll': [{'field': 'BF1 HBS Running', 'equals': 'Running'}, {'field': 'BF1 HBS Starter', 'equals': 'VFD'}]},
      // BF2 HBS (55 kW, 415V, 50 Hz, 900 RPM sync)
      {'name': 'BF2 HBS Running', 'type': 'toggle', 'options': ['Running', 'Stopped'], 'group': 'BF2 HBS'},
      {'name': 'BF2 HBS Starter', 'type': 'toggle', 'options': ['Star Delta', 'VFD'], 'group': 'BF2 HBS'},
      {'name': 'BF2 HBS Start Selection', 'type': 'toggle', 'options': ['Auto', 'Manual', 'Off'], 'warnOptions': ['Manual', 'Off'], 'group': 'BF2 HBS'},
      {'name': 'BF2 HBS VFD Current (A)', 'type': 'numeric', 'normalRange': 'Normal: 0–100 A (55 kW, 415V)', 'nominalValue': 85.0, 'warningMax': 100.0, 'criticalMax': 115.0, 'group': 'BF2 HBS', 'showWhenAll': [{'field': 'BF2 HBS Running', 'equals': 'Running'}, {'field': 'BF2 HBS Starter', 'equals': 'VFD'}]},
      {'name': 'BF2 HBS VFD RPM', 'type': 'numeric', 'normalRange': 'Normal: 450–895 RPM (Sync 900)', 'nominalValue': 885.0, 'warningMin': 400.0, 'warningMax': 900.0, 'criticalMax': 920.0, 'group': 'BF2 HBS', 'showWhenAll': [{'field': 'BF2 HBS Running', 'equals': 'Running'}, {'field': 'BF2 HBS Starter', 'equals': 'VFD'}]},
      {'name': 'BF2 VFD Fan Status', 'type': 'toggle', 'options': ['Running', 'Stopped'], 'warnOptions': ['Stopped'], 'group': 'BF2 HBS', 'showWhenAll': [{'field': 'BF2 HBS Running', 'equals': 'Running'}, {'field': 'BF2 HBS Starter', 'equals': 'VFD'}]},
    ],
  ),

  // ─── 6. Blower 1 Dampers (Inlet removed, Mode Auto/Manual, ABB In Line/Bypassed)
  StandardChecklistPreset(
    key: 'section14_blower_1_dampers',
    name: 'Blower 1 Dampers',
    category: 'Motor & Pumps',
    checklistTypeKey: 'motor_status',
    description: 'BF1 & BF2 Blower dampers (Outlet, Bypass, Newline), control mode, spring charge & ABB relay.',
    fields: [
      {'name': 'BF1 Blower 1 Outlet Damper', 'type': 'toggle', 'options': ['Close', 'Open'], 'group': 'BF1 Blower 1'},
      {'name': 'BF1 Blower 1 Bypass Damper', 'type': 'toggle', 'options': ['Open', 'Close'], 'group': 'BF1 Blower 1'},
      {'name': 'BF1 Blower 1 Newline Damper', 'type': 'toggle', 'options': ['Close', 'Open'], 'group': 'BF1 Blower 1'},
      {'name': 'BF1 Blower 1 Control Mode', 'type': 'toggle', 'options': ['PLC', 'Manual'], 'warnOptions': ['Manual'], 'group': 'BF1 Blower 1'},
      {'name': 'BF1 Blower 1 Spring Charge', 'type': 'toggle', 'options': ['Yes', 'NA', 'No'], 'warnOptions': ['NA'], 'criticalOptions': ['No'], 'group': 'BF1 Blower 1'},
      {'name': 'BF1 Blower 1 Mode', 'type': 'toggle', 'options': ['Auto', 'Manual'], 'warnOptions': ['Manual'], 'group': 'BF1 Blower 1'},
      {'name': 'BF1 Blower 1 ABB Relay', 'type': 'toggle', 'options': ['In Line', 'Bypassed'], 'warnOptions': ['Bypassed'], 'group': 'BF1 Blower 1'},
      {'name': 'BF2 Blower 1 Outlet Damper', 'type': 'toggle', 'options': ['Close', 'Open'], 'group': 'BF2 Blower 1'},
      {'name': 'BF2 Blower 1 Bypass Damper', 'type': 'toggle', 'options': ['Open', 'Close'], 'group': 'BF2 Blower 1'},
      {'name': 'BF2 Blower 1 Newline Damper', 'type': 'toggle', 'options': ['Close', 'Open'], 'group': 'BF2 Blower 1'},
      {'name': 'BF2 Blower 1 Control Mode', 'type': 'toggle', 'options': ['PLC', 'Manual'], 'warnOptions': ['Manual'], 'group': 'BF2 Blower 1'},
      {'name': 'BF2 Blower 1 Spring Charge', 'type': 'toggle', 'options': ['Yes', 'NA', 'No'], 'warnOptions': ['NA'], 'criticalOptions': ['No'], 'group': 'BF2 Blower 1'},
      {'name': 'BF2 Blower 1 Mode', 'type': 'toggle', 'options': ['Auto', 'Manual'], 'warnOptions': ['Manual'], 'group': 'BF2 Blower 1'},
      {'name': 'BF2 Blower 1 ABB Relay', 'type': 'toggle', 'options': ['In Line', 'Bypassed'], 'warnOptions': ['Bypassed'], 'group': 'BF2 Blower 1'},
    ],
  ),

  // ─── 7. Fire Hydrant Charger (12V Lead-Acid) ───────────────────────────
  StandardChecklistPreset(
    key: 'section4_fire_hydrant_charger',
    name: 'Fire Hydrant Charger',
    category: 'Battery & Charger',
    checklistTypeKey: 'battery_charger',
    description: 'Fire hydrant 12V lead-acid battery charger selection, mode, voltage & current.',
    fields: [
      {'name': 'Charger Selection', 'type': 'toggle', 'options': ['Auto', 'Manual'], 'warnOptions': ['Manual'], 'group': 'Charger'},
      {'name': 'Charger Mode', 'type': 'toggle', 'options': ['Float', 'Boost'], 'group': 'Charger'},
      {'name': 'DC Current (A)', 'type': 'numeric', 'normalRange': 'Normal: 0–10 A', 'warningMax': 10.0, 'criticalMax': 15.0, 'group': 'Charger'},
      {'name': 'DC Voltage (V)', 'type': 'numeric', 'normalRange': '12V Lead-Acid: 12.5–14.5 V', 'nominalValue': 13.8, 'warningMin': 12.0, 'warningMax': 14.8, 'criticalMin': 11.5, 'criticalMax': 15.2, 'group': 'Charger'},
    ],
  ),

  // ─── 8. INTAC DG Charger (12V / 24V Selector with dynamic limits) ──────
  StandardChecklistPreset(
    key: 'section5_intac_dg_charger',
    name: 'INTAC DG Charger',
    category: 'Battery & Charger',
    checklistTypeKey: 'battery_charger',
    description: 'INTAC DG lead-acid battery charger (12V/24V selector — limits switch automatically).',
    fields: [
      {'name': 'Charger Selection', 'type': 'toggle', 'options': ['Auto', 'Manual'], 'warnOptions': ['Manual'], 'group': 'Charger'},
      {'name': 'Charger Mode', 'type': 'toggle', 'options': ['Float', 'Boost'], 'group': 'Charger'},
      {'name': 'Voltage Selection', 'type': 'toggle', 'options': ['24V', '12V'], 'group': 'Charger'},
      {'name': 'DC Current (A)', 'type': 'numeric', 'normalRange': 'Normal: 0–15 A', 'warningMax': 15.0, 'criticalMax': 20.0, 'group': 'Charger'},
      {'name': 'DC Voltage (V) [24V]', 'type': 'numeric', 'normalRange': '24V Lead-Acid: 24.5–28.2 V', 'nominalValue': 27.0, 'warningMin': 23.5, 'warningMax': 28.8, 'criticalMin': 22.5, 'criticalMax': 29.5, 'group': 'Charger', 'showWhenField': 'Voltage Selection', 'showWhenEquals': '24V'},
      {'name': 'DC Voltage (V) [12V]', 'type': 'numeric', 'normalRange': '12V Lead-Acid: 12.5–14.5 V', 'nominalValue': 13.8, 'warningMin': 12.0, 'warningMax': 14.8, 'criticalMin': 11.5, 'criticalMax': 15.2, 'group': 'Charger', 'showWhenField': 'Voltage Selection', 'showWhenEquals': '12V'},
    ],
  ),

  // ─── 9. BF1 Battery Charger (110V Lead-Acid) ───────────────────────────
  StandardChecklistPreset(
    key: 'section8_bf1_battery_charger',
    name: 'BF1 Battery Charger',
    category: 'Battery & Charger',
    checklistTypeKey: 'battery_charger',
    description: 'BF1 110V lead-acid charger readings, battery current, H2 %LEL safety monitor & exhaust fan.',
    fields: [
      {'name': 'Charger Selection', 'type': 'toggle', 'options': ['Auto', 'Manual'], 'warnOptions': ['Manual'], 'group': 'BF1 Charger'},
      {'name': 'Charger Mode', 'type': 'toggle', 'options': ['Float', 'Boost'], 'group': 'BF1 Charger'},
      {'name': 'DC Current (A)', 'type': 'numeric', 'normalRange': 'Normal: 0–40 A', 'warningMax': 40.0, 'criticalMax': 55.0, 'group': 'BF1 Charger'},
      {'name': 'DC Voltage (V)', 'type': 'numeric', 'normalRange': '110V Lead-Acid: 110–126 V', 'nominalValue': 122.0, 'warningMin': 108.0, 'warningMax': 128.0, 'criticalMin': 105.0, 'criticalMax': 132.0, 'group': 'BF1 Charger'},
      {'name': 'Battery Current (A)', 'type': 'numeric', 'normalRange': 'Normal: 0–15 A', 'warningMax': 15.0, 'criticalMax': 25.0, 'group': 'Battery Room Safety'},
      {'name': 'H2 %LEL', 'type': 'numeric', 'normalRange': 'Safe: < 10% LEL (Old app limit)', 'warningMax': 10.0, 'criticalMax': 20.0, 'group': 'Battery Room Safety'},
      {'name': 'Exhaust Fan', 'type': 'toggle', 'options': ['On', 'Off'], 'criticalOptions': ['Off'], 'group': 'Battery Room Safety'},
    ],
  ),

  // ─── 10. BF2 Battery Charger (110V Lead-Acid) ──────────────────────────
  StandardChecklistPreset(
    key: 'section9_bf2_battery_charger',
    name: 'BF2 Battery Charger',
    category: 'Battery & Charger',
    checklistTypeKey: 'battery_charger',
    description: 'BF2 110V lead-acid charger readings, battery current, H2 %LEL safety monitor & exhaust fan.',
    fields: [
      {'name': 'Charger Selection', 'type': 'toggle', 'options': ['Auto', 'Manual'], 'warnOptions': ['Manual'], 'group': 'BF2 Charger'},
      {'name': 'Charger Mode', 'type': 'toggle', 'options': ['Float', 'Boost'], 'group': 'BF2 Charger'},
      {'name': 'DC Current (A)', 'type': 'numeric', 'normalRange': 'Normal: 0–40 A', 'warningMax': 40.0, 'criticalMax': 55.0, 'group': 'BF2 Charger'},
      {'name': 'DC Voltage (V)', 'type': 'numeric', 'normalRange': '110V Lead-Acid: 110–126 V', 'nominalValue': 122.0, 'warningMin': 108.0, 'warningMax': 128.0, 'criticalMin': 105.0, 'criticalMax': 132.0, 'group': 'BF2 Charger'},
      {'name': 'Battery Current (A)', 'type': 'numeric', 'normalRange': 'Normal: 0–15 A', 'warningMax': 15.0, 'criticalMax': 25.0, 'group': 'Battery Room Safety'},
      {'name': 'H2 %LEL', 'type': 'numeric', 'normalRange': 'Safe: < 10% LEL (Old app limit)', 'warningMax': 10.0, 'criticalMax': 20.0, 'group': 'Battery Room Safety'},
      {'name': 'Exhaust Fan', 'type': 'toggle', 'options': ['On', 'Off'], 'criticalOptions': ['Off'], 'group': 'Battery Room Safety'},
    ],
  ),

  // ─── 11. CAT DG Battery Charger (12V / 24V Selector with dynamic limits)
  StandardChecklistPreset(
    key: 'section10_cat_dg_battery_charger',
    name: 'CAT DG Battery Charger',
    category: 'Battery & Charger',
    checklistTypeKey: 'battery_charger',
    description: 'CAT DG lead-acid battery charger (12V/24V selector — limits switch automatically).',
    fields: [
      {'name': 'Charger Selection', 'type': 'toggle', 'options': ['Auto', 'Manual'], 'warnOptions': ['Manual'], 'group': 'Charger'},
      {'name': 'Charger Mode', 'type': 'toggle', 'options': ['Float', 'Boost'], 'group': 'Charger'},
      {'name': 'Voltage Selection', 'type': 'toggle', 'options': ['24V', '12V'], 'group': 'Charger'},
      {'name': 'DC Current (A)', 'type': 'numeric', 'normalRange': 'Normal: 0–20 A', 'warningMax': 20.0, 'criticalMax': 30.0, 'group': 'Charger'},
      {'name': 'DC Voltage (V) [24V]', 'type': 'numeric', 'normalRange': '24V Lead-Acid: 24.5–28.2 V', 'nominalValue': 27.0, 'warningMin': 23.5, 'warningMax': 28.8, 'criticalMin': 22.5, 'criticalMax': 29.5, 'group': 'Charger', 'showWhenField': 'Voltage Selection', 'showWhenEquals': '24V'},
      {'name': 'DC Voltage (V) [12V]', 'type': 'numeric', 'normalRange': '12V Lead-Acid: 12.5–14.5 V', 'nominalValue': 13.8, 'warningMin': 12.0, 'warningMax': 14.8, 'criticalMin': 11.5, 'criticalMax': 15.2, 'group': 'Charger', 'showWhenField': 'Voltage Selection', 'showWhenEquals': '12V'},
    ],
  ),

  // ─── 12. HT PCC 24V DC Supply & CAT DG Readiness (Separate Checklist) ──
  StandardChecklistPreset(
    key: 'section10b_ht_pcc_cat_dg_readiness',
    name: 'HT PCC 24V DC Supply & CAT DG Readiness',
    category: 'Power Outage Readiness',
    checklistTypeKey: 'pcc_mcc',
    description: '24V DC control supply source for HT PCC breakers (CAT DG & Incomer) and CAT DG readiness. DG kept in Auto should ideally be kept in High Idle.',
    fields: [
      {'name': '24V DC Source for HT PCC', 'type': 'toggle', 'options': ['CAT Battery Charger', 'INTAC Battery Charger'], 'group': 'HT PCC 24V DC Control Supply'},
      {'name': 'CAT DG-1 Mode', 'type': 'toggle', 'options': ['Auto', 'Manual'], 'warnOptions': ['Manual'], 'group': 'CAT DG-1'},
      {'name': 'CAT DG-1 Idle', 'type': 'toggle', 'options': ['High Idle', 'Low Idle'], 'group': 'CAT DG-1'},
      {'name': 'CAT DG-2 Mode', 'type': 'toggle', 'options': ['Auto', 'Manual'], 'warnOptions': ['Manual'], 'group': 'CAT DG-2'},
      {'name': 'CAT DG-2 Idle', 'type': 'toggle', 'options': ['High Idle', 'Low Idle'], 'group': 'CAT DG-2'},
      {'name': 'CAT DG-3 Mode', 'type': 'toggle', 'options': ['Auto', 'Manual'], 'warnOptions': ['Manual'], 'group': 'CAT DG-3'},
      {'name': 'CAT DG-3 Idle', 'type': 'toggle', 'options': ['High Idle', 'Low Idle'], 'group': 'CAT DG-3'},
    ],
  ),

  // ─── 12. Transformers (4 MVA & 5.5 MVA) ────────────────────────────────
  StandardChecklistPreset(
    key: 'section7_transformers',
    name: 'Transformers (4 MVA & 5.5 MVA)',
    category: 'Transformers',
    checklistTypeKey: 'transformer',
    description: 'Oil temp, winding temp(s), oil level %, silica gel color & oil leakage alerts.',
    fields: [
      // 4 MVA
      {'name': '4 MVA Oil Temp (°C)', 'type': 'numeric', 'normalRange': 'Normal: < 70°C', 'warningMax': 70.0, 'criticalMax': 80.0, 'group': '4 MVA Transformer'},
      {'name': '4 MVA Winding Temp (°C)', 'type': 'numeric', 'normalRange': 'Normal: < 80°C', 'warningMax': 80.0, 'criticalMax': 95.0, 'group': '4 MVA Transformer'},
      {'name': '4 MVA Oil Level (%)', 'type': 'numeric', 'normalRange': 'Normal: 40–85%', 'warningMin': 40.0, 'warningMax': 85.0, 'criticalMin': 25.0, 'criticalMax': 92.0, 'group': '4 MVA Transformer'},
      {'name': '4 MVA Silica Gel Color', 'type': 'toggle', 'options': ['Blue', 'Pink', 'White'], 'warnOptions': ['Pink'], 'criticalOptions': ['White'], 'group': '4 MVA Transformer'},
      {'name': '4 MVA Oil Leakage', 'type': 'toggle', 'options': ['No Leakage', 'Minor', 'Major'], 'warnOptions': ['Minor'], 'criticalOptions': ['Major'], 'group': '4 MVA Transformer'},
      // 5.5 MVA-1
      {'name': '5.5 MVA-1 Oil Temp (°C)', 'type': 'numeric', 'normalRange': 'Normal: < 70°C', 'warningMax': 70.0, 'criticalMax': 80.0, 'group': '5.5 MVA Transformer 1'},
      {'name': '5.5 MVA-1 Winding Temp (°C)', 'type': 'numeric', 'normalRange': 'Normal: < 80°C', 'warningMax': 80.0, 'criticalMax': 95.0, 'group': '5.5 MVA Transformer 1'},
      {'name': '5.5 MVA-1 Oil Level (%)', 'type': 'numeric', 'normalRange': 'Normal: 40–85%', 'warningMin': 40.0, 'warningMax': 85.0, 'criticalMin': 25.0, 'criticalMax': 92.0, 'group': '5.5 MVA Transformer 1'},
      {'name': '5.5 MVA-1 Silica Gel Color', 'type': 'toggle', 'options': ['Blue', 'Pink', 'White'], 'warnOptions': ['Pink'], 'criticalOptions': ['White'], 'group': '5.5 MVA Transformer 1'},
      {'name': '5.5 MVA-1 Oil Leakage', 'type': 'toggle', 'options': ['No Leakage', 'Minor', 'Major'], 'warnOptions': ['Minor'], 'criticalOptions': ['Major'], 'group': '5.5 MVA Transformer 1'},
      // 5.5 MVA-2 (3-winding: LV1, LV2, HV)
      {'name': '5.5 MVA-2 Oil Temp (°C)', 'type': 'numeric', 'normalRange': 'Normal: < 70°C', 'warningMax': 70.0, 'criticalMax': 80.0, 'group': '5.5 MVA Transformer 2'},
      {'name': '5.5 MVA-2 Winding LV1 (°C)', 'type': 'numeric', 'normalRange': 'Normal: < 80°C', 'warningMax': 80.0, 'criticalMax': 95.0, 'group': '5.5 MVA Transformer 2'},
      {'name': '5.5 MVA-2 Winding LV2 (°C)', 'type': 'numeric', 'normalRange': 'Normal: < 80°C', 'warningMax': 80.0, 'criticalMax': 95.0, 'group': '5.5 MVA Transformer 2'},
      {'name': '5.5 MVA-2 Winding HV (°C)', 'type': 'numeric', 'normalRange': 'Normal: < 80°C', 'warningMax': 80.0, 'criticalMax': 95.0, 'group': '5.5 MVA Transformer 2'},
      {'name': '5.5 MVA-2 Oil Level (%)', 'type': 'numeric', 'normalRange': 'Normal: 40–85%', 'warningMin': 40.0, 'warningMax': 85.0, 'criticalMin': 25.0, 'criticalMax': 92.0, 'group': '5.5 MVA Transformer 2'},
      {'name': '5.5 MVA-2 Silica Gel Color', 'type': 'toggle', 'options': ['Blue', 'Pink', 'White'], 'warnOptions': ['Pink'], 'criticalOptions': ['White'], 'group': '5.5 MVA Transformer 2'},
      {'name': '5.5 MVA-2 Oil Leakage', 'type': 'toggle', 'options': ['No Leakage', 'Minor', 'Major'], 'warnOptions': ['Minor'], 'criticalOptions': ['Major'], 'group': '5.5 MVA Transformer 2'},
    ],
  ),

  // ─── 13. Diesel Stock (exact old-app tank capacities & L/cm factors) ────
  StandardChecklistPreset(
    key: 'section6_diesel_stock',
    name: 'Diesel Stock',
    category: 'Diesel Stock',
    checklistTypeKey: 'diesel_stock',
    description: 'Main tank (41,000 L) and DG day tanks (825 L each) with low-stock alerts.',
    fields: [
      {'name': 'Main Tank (Litre)', 'type': 'numeric', 'normalRange': 'Max 41,000 L  |  Warn < 15,000 L', 'warningMin': 15000.0, 'criticalMin': 8000.0, 'group': 'Fuel Tanks'},
      {'name': 'CAT DG1 (cm)', 'type': 'numeric', 'normalRange': 'Max 114 cm (825 L @ 7.23 L/cm)  |  Warn < 55 cm', 'warningMin': 55.0, 'criticalMin': 28.0, 'group': 'DG Day Tanks'},
      {'name': 'CAT DG2 (cm)', 'type': 'numeric', 'normalRange': 'Max 113 cm (825 L @ 7.3 L/cm)  |  Warn < 55 cm', 'warningMin': 55.0, 'criticalMin': 27.0, 'group': 'DG Day Tanks'},
      {'name': 'CAT DG3 (cm)', 'type': 'numeric', 'normalRange': 'Max 113 cm (825 L @ 7.3 L/cm)  |  Warn < 55 cm', 'warningMin': 55.0, 'criticalMin': 27.0, 'group': 'DG Day Tanks'},
      {'name': 'INTAC DG (cm)', 'type': 'numeric', 'normalRange': 'Max 75 cm (825 L @ 11.0 L/cm)  |  Warn < 36 cm', 'warningMin': 36.0, 'criticalMin': 18.0, 'group': 'DG Day Tanks'},
    ],
  ),

  // ─── 14. HMC Panel ─────────────────────────────────────────────────────
  StandardChecklistPreset(
    key: 'section12_hmc_panel',
    name: 'HMC Panel',
    category: 'Panel Room',
    checklistTypeKey: 'panel_room',
    description: 'BF1 HMC and BF2 HMC air conditioning status.',
    fields: [
      {'name': 'BF1 HMC AC Main', 'type': 'toggle', 'options': ['Running', 'Stopped'], 'warnOptions': ['Stopped'], 'group': 'HMC Air Conditioning'},
      {'name': 'BF2 HMC AC Entrance', 'type': 'toggle', 'options': ['Running', 'Stopped'], 'warnOptions': ['Stopped'], 'group': 'HMC Air Conditioning'},
      {'name': 'BF2 HMC AC End', 'type': 'toggle', 'options': ['Running', 'Stopped'], 'warnOptions': ['Stopped'], 'group': 'HMC Air Conditioning'},
    ],
  ),

  // ─── 15. Power Plant Monitoring ────────────────────────────────────────
  StandardChecklistPreset(
    key: 'section16_power_plant_monitoring',
    name: 'Power Plant Monitoring',
    category: 'Power Plant',
    checklistTypeKey: 'power_plant',
    description: 'PP-1 (GEPL 30 MW) & PP-2 (NPP 35 MW) Generation, Export and Gas (KNm³/Hr).',
    fields: [
      {'name': 'PP-1 (GEPL) Generation (MW)', 'type': 'numeric', 'normalRange': 'Max: 30.0 MW', 'warningMax': 29.0, 'criticalMax': 30.5, 'group': 'PP-1 (GEPL)'},
      {'name': 'PP-1 (GEPL) Export (MW)', 'type': 'numeric', 'normalRange': 'Normal: 0–30 MW', 'warningMax': 29.0, 'group': 'PP-1 (GEPL)'},
      {'name': 'PP-1 (GEPL) Gas (KNm³/Hr)', 'type': 'numeric', 'normalRange': 'Max: 100 KNm³/Hr', 'warningMax': 90.0, 'criticalMax': 100.0, 'group': 'PP-1 (GEPL)'},
      {'name': 'PP-2 (NPP) Generation (MW)', 'type': 'numeric', 'normalRange': 'Max: 35.0 MW', 'warningMax': 34.0, 'criticalMax': 35.5, 'group': 'PP-2 (NPP)'},
      {'name': 'PP-2 (NPP) Export (MW)', 'type': 'numeric', 'normalRange': 'Normal: 0–35 MW', 'warningMax': 34.0, 'group': 'PP-2 (NPP)'},
      {'name': 'PP-2 (NPP) Gas (KNm³/Hr)', 'type': 'numeric', 'normalRange': 'Max: 100 KNm³/Hr', 'warningMax': 90.0, 'criticalMax': 100.0, 'group': 'PP-2 (NPP)'},
    ],
  ),

  // ─── 16. Tools Checking (fixed typos + steppers) ───────────────────────
  StandardChecklistPreset(
    key: 'section15_tools_checking',
    name: 'Tools Checking',
    category: 'Tools & Safety',
    checklistTypeKey: 'tools_safety',
    description: 'Quantities of shift electrical tools and safety gear.',
    fields: [
      {'name': 'Clamp Meter', 'type': 'stepper', 'group': 'Test Instruments'},
      {'name': 'Voltmeter', 'type': 'stepper', 'group': 'Test Instruments'},
      {'name': 'HV Non-Contact Voltage Detector', 'type': 'stepper', 'group': 'Test Instruments'},
      {'name': 'Megger', 'type': 'stepper', 'group': 'Test Instruments'},
      {'name': 'Leakage Tester', 'type': 'stepper', 'group': 'Test Instruments'},
      {'name': 'CO Monitor', 'type': 'stepper', 'group': 'Safety Gear'},
      {'name': 'DSAR Rod', 'type': 'stepper', 'group': 'Safety Gear'},
      {'name': 'Torch', 'type': 'stepper', 'group': 'Safety Gear'},
      {'name': 'Sealant (Anabond)', 'type': 'stepper', 'group': 'Consumables'},
      {'name': 'Contact Lubricant (AC-90)', 'type': 'stepper', 'group': 'Consumables'},
      {'name': 'Walkie Talkie', 'type': 'stepper', 'group': 'Communication'},
      {'name': 'Shift Mobile', 'type': 'stepper', 'group': 'Communication'},
      {'name': 'Shift Mobile Charger', 'type': 'stepper', 'group': 'Communication'},
    ],
  ),

  // ─── 17. First Aid Box (steppers) ──────────────────────────────────────
  StandardChecklistPreset(
    key: 'section18_first_aid_box',
    name: 'First Aid Box',
    category: 'Tools & Safety',
    checklistTypeKey: 'tools_safety',
    description: 'Dressings, cotton wool, eye pads, burn ointment & antiseptic stock levels.',
    fields: [
      {'name': 'Small sterilised dressing (Qty)', 'type': 'stepper', 'minQty': 10, 'group': 'Dressings & Pads'},
      {'name': 'Medium size sterilised dressing (Qty)', 'type': 'stepper', 'minQty': 8, 'group': 'Dressings & Pads'},
      {'name': 'Large size sterilised dressing (Qty)', 'type': 'stepper', 'minQty': 5, 'group': 'Dressings & Pads'},
      {'name': 'Large size sterilised burn dressing (Qty)', 'type': 'stepper', 'minQty': 5, 'group': 'Dressings & Pads'},
      {'name': 'Packets (15g) of sterilised cotton wool (Qty)', 'type': 'stepper', 'minQty': 5, 'group': 'Dressings & Pads'},
      {'name': 'Pieces of sterilised eye pads (Qty)', 'type': 'stepper', 'minQty': 5, 'group': 'Dressings & Pads'},
      {'name': 'Scissors (Qty)', 'type': 'stepper', 'minQty': 1, 'group': 'Accessories'},
      {'name': 'First-aid leaflets (Qty)', 'type': 'stepper', 'minQty': 1, 'group': 'Accessories'},
      {'name': 'Pack (20g) potassium permanganate crystals (%)', 'type': 'numeric', 'normalRange': 'Normal: ≥ 30%', 'warningMin': 30.0, 'criticalMin': 10.0, 'group': 'Solutions & Ointments'},
      {'name': 'Cetrimide solution (1%) / Antiseptic (%)', 'type': 'numeric', 'normalRange': 'Normal: ≥ 30%', 'warningMin': 30.0, 'criticalMin': 10.0, 'group': 'Solutions & Ointments'},
      {'name': 'Mercurochrome (2%) solution (%)', 'type': 'numeric', 'normalRange': 'Normal: ≥ 30%', 'warningMin': 30.0, 'criticalMin': 10.0, 'group': 'Solutions & Ointments'},
      {'name': 'Ointment for burn (%)', 'type': 'numeric', 'normalRange': 'Normal: ≥ 30%', 'warningMin': 30.0, 'criticalMin': 10.0, 'group': 'Solutions & Ointments'},
      {'name': 'Roll of adhesive plaster (6cm x 5m) (%)', 'type': 'numeric', 'normalRange': 'Normal: ≥ 30%', 'warningMin': 30.0, 'criticalMin': 10.0, 'group': 'Solutions & Ointments'},
      {'name': 'Roll of adhesive plaster (2cm x 1m) (%)', 'type': 'numeric', 'normalRange': 'Normal: ≥ 30%', 'warningMin': 30.0, 'criticalMin': 10.0, 'group': 'Solutions & Ointments'},
    ],
  ),

  // ─── 18. Shift Specific, Space Heaters & Final Remarks ─────────────────
  StandardChecklistPreset(
    key: 'section19_shift_specific',
    name: 'Shift Specific, Space Heaters & Remarks',
    category: 'Shift Summary',
    checklistTypeKey: 'panel_room',
    description: 'EV charger kWh, motor space heaters (all in A, derived from V/Z at 230V) & final shift remarks.',
    fields: [
      {'name': 'EV Charger Consumption (kWh)', 'type': 'numeric', 'onlyShifts': ['AS'], 'group': 'Energy (A-Shift Only)'},
      {'name': 'Daily Consumption (kWh)', 'type': 'numeric', 'onlyShifts': ['AS'], 'group': 'Energy (A-Shift Only)'},
      {'name': 'CT Motor 1 Space Heater Status', 'type': 'toggle', 'options': ['ON', 'OFF'], 'group': 'Space Heaters'},
      {'name': 'CT Motor 1 Space Heater Current (A)', 'type': 'numeric', 'supplyVoltage': 230.0, 'nominalImpedance': 576.0, 'nominalValue': 0.40, 'normalRange': '230V / 576Ω ≈ 0.40 A (±15%)', 'warningMin': 0.34, 'warningMax': 0.46, 'criticalMin': 0.28, 'criticalMax': 0.52, 'group': 'Space Heaters', 'showWhenField': 'CT Motor 1 Space Heater Status', 'showWhenEquals': 'ON'},
      {'name': 'CT Motor 2 Space Heater Status', 'type': 'toggle', 'options': ['ON', 'OFF'], 'group': 'Space Heaters'},
      {'name': 'CT Motor 2 Space Heater Current (A)', 'type': 'numeric', 'supplyVoltage': 230.0, 'nominalImpedance': 576.0, 'nominalValue': 0.40, 'normalRange': '230V / 576Ω ≈ 0.40 A (±15%)', 'warningMin': 0.34, 'warningMax': 0.46, 'criticalMin': 0.28, 'criticalMax': 0.52, 'group': 'Space Heaters', 'showWhenField': 'CT Motor 2 Space Heater Status', 'showWhenEquals': 'ON'},
      {'name': 'HT Motor 1 Space Heater Status', 'type': 'toggle', 'options': ['ON', 'OFF'], 'group': 'Space Heaters'},
      {'name': 'HT Motor 1 Space Heater Current (A)', 'type': 'numeric', 'supplyVoltage': 230.0, 'nominalImpedance': 174.0, 'nominalValue': 1.32, 'normalRange': '230V / 174Ω ≈ 1.32 A (±15%)', 'warningMin': 1.12, 'warningMax': 1.52, 'criticalMin': 0.92, 'criticalMax': 1.72, 'group': 'Space Heaters', 'showWhenField': 'HT Motor 1 Space Heater Status', 'showWhenEquals': 'ON'},
      {'name': 'HT Motor 2 Space Heater Status', 'type': 'toggle', 'options': ['ON', 'OFF'], 'group': 'Space Heaters'},
      {'name': 'HT Motor 2 Space Heater Current (A)', 'type': 'numeric', 'supplyVoltage': 230.0, 'nominalImpedance': 62.0, 'nominalValue': 3.71, 'normalRange': '230V / 62Ω ≈ 3.71 A (±15%)', 'warningMin': 3.15, 'warningMax': 4.27, 'criticalMin': 2.60, 'criticalMax': 4.82, 'group': 'Space Heaters', 'showWhenField': 'HT Motor 2 Space Heater Status', 'showWhenEquals': 'ON'},
      {'name': 'HT Motor 3 Space Heater Status', 'type': 'toggle', 'options': ['ON', 'OFF'], 'group': 'Space Heaters'},
      {'name': 'HT Motor 3 Space Heater Current (A)', 'type': 'numeric', 'supplyVoltage': 230.0, 'nominalImpedance': 174.0, 'nominalValue': 1.32, 'normalRange': '230V / 174Ω ≈ 1.32 A (±15%)', 'warningMin': 1.12, 'warningMax': 1.52, 'criticalMin': 0.92, 'criticalMax': 1.72, 'group': 'Space Heaters', 'showWhenField': 'HT Motor 3 Space Heater Status', 'showWhenEquals': 'ON'},
      {'name': 'HT Motor 4 Space Heater Status', 'type': 'toggle', 'options': ['ON', 'OFF'], 'group': 'Space Heaters'},
      {'name': 'HT Motor 4 Space Heater Current (A)', 'type': 'numeric', 'supplyVoltage': 230.0, 'nominalImpedance': 174.0, 'nominalValue': 1.32, 'normalRange': '230V / 174Ω ≈ 1.32 A (±15%)', 'warningMin': 1.12, 'warningMax': 1.52, 'criticalMin': 0.92, 'criticalMax': 1.72, 'group': 'Space Heaters', 'showWhenField': 'HT Motor 4 Space Heater Status', 'showWhenEquals': 'ON'},
      {'name': 'Final Shift Remarks', 'type': 'text', 'group': 'Final Remarks'},
    ],
  ),
];

/// Service to batch-seed standard checklist presets or import/export configuration.
class ShiftChecklistPresetService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  /// Batch-insert all or selected presets for a given plant & unit into `custom_checklists`.
  Future<int> seedPresetsForUnit({
    required String plantId,
    required String unitId,
    required String businessId,
    List<String>? selectedKeys,
    bool overwrite = false,
  }) async {
    final presetsToSeed = selectedKeys == null
        ? kStandardUnitChecklistPresets
        : kStandardUnitChecklistPresets
            .where((p) => selectedKeys.contains(p.key))
            .toList();

    if (presetsToSeed.isEmpty) return 0;

    final existingSnapshot = await _firestore
        .collection('custom_checklists')
        .where('plantId', isEqualTo: plantId)
        .where('unitId', isEqualTo: unitId)
        .get();

    final existingNames = {
      for (final doc in existingSnapshot.docs)
        (doc.data()['name'] as String? ?? '').toLowerCase(): doc.id,
    };

    final batch = _firestore.batch();
    int count = 0;

    for (final preset in presetsToSeed) {
      final docNameKey = preset.name.toLowerCase();
      if (!overwrite && existingNames.containsKey(docNameKey)) {
        continue;
      }

      final docId = existingNames[docNameKey] ?? const Uuid().v4();
      final docRef = _firestore.collection('custom_checklists').doc(docId);

      final checklistData = preset.toCustomChecklistMap(
        plantId: plantId,
        unitId: unitId,
        businessId: businessId,
      );
      checklistData['id'] = docId;

      batch.set(docRef, checklistData, SetOptions(merge: true));
      count++;
    }

    if (count > 0) {
      await batch.commit();
    }

    return count;
  }

  /// Export current unit checklists as a formatted JSON string.
  Future<String> exportUnitChecklistsAsJson({
    required String plantId,
    required String unitId,
  }) async {
    final snapshot = await _firestore
        .collection('custom_checklists')
        .where('plantId', isEqualTo: plantId)
        .where('unitId', isEqualTo: unitId)
        .get();

    final list = snapshot.docs.map((d) => d.data()).toList()
      ..sort((a, b) {
        final ao = (a['sortOrder'] as num?)?.toInt() ?? 9999;
        final bo = (b['sortOrder'] as num?)?.toInt() ?? 9999;
        if (ao != bo) return ao.compareTo(bo);
        return (a['name'] ?? '')
            .toString()
            .toLowerCase()
            .compareTo((b['name'] ?? '').toString().toLowerCase());
      });
    return const JsonEncoder.withIndent('  ').convert({
      'exportVersion': 2,
      'exportedAt': DateTime.now().toIso8601String(),
      'plantId': plantId,
      'unitId': unitId,
      'checklists': list,
    });
  }

  /// Import checklists from a JSON string into `custom_checklists`.
  /// When [overwrite] is true, existing checklists with the same name (case-insensitive)
  /// are updated in place instead of creating duplicates.
  Future<int> importChecklistsFromJson(
    String jsonString, {
    required String plantId,
    required String unitId,
    required String businessId,
    bool overwrite = true,
  }) async {
    final decoded = jsonDecode(jsonString);
    final rawList = decoded is List
        ? decoded
        : (decoded is Map<String, dynamic>
            ? (decoded['checklists'] as List? ?? [])
            : []);
    if (rawList.isEmpty) return 0;

    final existingSnapshot = await _firestore
        .collection('custom_checklists')
        .where('plantId', isEqualTo: plantId)
        .where('unitId', isEqualTo: unitId)
        .get();

    final existingByName = <String, String>{
      for (final doc in existingSnapshot.docs)
        (doc.data()['name'] as String? ?? '').trim().toLowerCase(): doc.id,
    };

    final batch = _firestore.batch();
    int count = 0;

    for (final raw in rawList) {
      if (raw is! Map) continue;
      final item = Map<String, dynamic>.from(raw);
      final nameKey = (item['name'] as String? ?? '').trim().toLowerCase();
      if (nameKey.isEmpty) continue;

      if (!overwrite && existingByName.containsKey(nameKey)) {
        continue;
      }

      final id = existingByName[nameKey] ?? const Uuid().v4();
      item['id'] = id;
      item['plantId'] = plantId;
      item['unitId'] = unitId;
      item['businessId'] = businessId;
      item['updatedAt'] = DateTime.now().toIso8601String();

      final docRef = _firestore.collection('custom_checklists').doc(id);
      batch.set(docRef, item, SetOptions(merge: true));
      count++;
    }

    if (count > 0) {
      await batch.commit();
    }

    return count;
  }
}
