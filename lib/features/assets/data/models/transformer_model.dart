import 'package:cloud_firestore/cloud_firestore.dart';

class TransformerModel {
  final String id;
  final String name;
  final String windingType; // 'two_winding' | 'three_winding'
  final double ratingKva;
  final String primaryVoltage; // e.g. '11kV'
  final String secondaryVoltage; // e.g. '3.3kV' or '415V'
  final String? tertiaryVoltage; // e.g. '415V' for three-winding
  final String? primarySourceFeederId; // HT Feeder feeding this transformer
  final List<String> secondaryTargetPanelIds; // Panels fed by secondary (e.g. ['PCC-01', 'PCC-02'])
  final List<String> tertiaryTargetPanelIds;  // Panels fed by tertiary (e.g. ['3.3kV-SWG-1'])
  final String locationId; // Physical area / yard (e.g. SUBSTATION-YARD)
  final String plantId;
  final String unitId;
  final DateTime? createdAt;
  final String? createdBy;
  final DateTime? modifiedAt;
  final String? modifiedBy;

  TransformerModel({
    required this.id,
    required this.name,
    this.windingType = 'two_winding',
    required this.ratingKva,
    required this.primaryVoltage,
    required this.secondaryVoltage,
    this.tertiaryVoltage,
    this.primarySourceFeederId,
    List<String>? secondaryTargetPanelIds,
    String? secondaryTargetPanelId,
    List<String>? tertiaryTargetPanelIds,
    String? tertiaryTargetPanelId,
    required this.locationId,
    required this.plantId,
    required this.unitId,
    this.createdAt,
    this.createdBy,
    this.modifiedAt,
    this.modifiedBy,
  })  : secondaryTargetPanelIds = secondaryTargetPanelIds ??
            parsePanelIds(secondaryTargetPanelId),
        tertiaryTargetPanelIds = tertiaryTargetPanelIds ??
            parsePanelIds(tertiaryTargetPanelId);

  bool get isThreeWinding => windingType.toLowerCase().contains('three');

  /// Backward-compatible single-item getters (return first linked panel or null).
  String? get secondaryTargetPanelId =>
      secondaryTargetPanelIds.isNotEmpty ? secondaryTargetPanelIds.first : null;
  String? get tertiaryTargetPanelId =>
      tertiaryTargetPanelIds.isNotEmpty ? tertiaryTargetPanelIds.first : null;

  /// Parses a List or comma/semicolon-separated String into clean unique panel IDs.
  static List<String> parsePanelIds(dynamic raw) {
    if (raw == null) return const [];
    final List<String> result = [];
    void addToken(String token) {
      final clean = token.trim();
      if (clean.isEmpty || clean.toLowerCase() == 'none') return;
      if (!result.contains(clean)) result.add(clean);
    }

    if (raw is Iterable) {
      for (final item in raw) {
        if (item == null) continue;
        final s = item.toString();
        if (s.contains(',') || s.contains(';')) {
          for (final part in s.split(RegExp(r'[,;]'))) {
            addToken(part);
          }
        } else {
          addToken(s);
        }
      }
      return result;
    }

    final str = raw.toString();
    for (final part in str.split(RegExp(r'[,;]'))) {
      addToken(part);
    }
    return result;
  }

  /// Convenience helper for parsing prefixed panel IDs (adds `PLANT-UNIT-` if missing).
  static List<String> parseAndPrefixPanelIds(
    dynamic raw,
    String plantId,
    String unitId,
    String Function(String id, String p, String u) prefixFn,
  ) {
    return parsePanelIds(raw).map((id) => prefixFn(id, plantId, unitId)).toSet().toList();
  }

  factory TransformerModel.fromMap(Map<String, dynamic> map, String id) {
    final secIds = parsePanelIds(
      map['secondaryTargetPanelIds'] ?? map['secondaryTargetPanelId'],
    );
    final tertIds = parsePanelIds(
      map['tertiaryTargetPanelIds'] ?? map['tertiaryTargetPanelId'],
    );
    return TransformerModel(
      id: id,
      name: map['name'] ?? '',
      windingType: map['windingType'] ?? 'two_winding',
      ratingKva: (map['ratingKva'] is num)
          ? (map['ratingKva'] as num).toDouble()
          : double.tryParse(map['ratingKva']?.toString() ?? '0') ?? 0.0,
      primaryVoltage: map['primaryVoltage'] ?? '11kV',
      secondaryVoltage: map['secondaryVoltage'] ?? '415V',
      tertiaryVoltage: map['tertiaryVoltage'],
      primarySourceFeederId: map['primarySourceFeederId'],
      secondaryTargetPanelIds: secIds,
      tertiaryTargetPanelIds: tertIds,
      locationId: map['locationId'] ?? '',
      plantId: map['plantId'] ?? '',
      unitId: map['unitId'] ?? '',
      createdAt: (map['createdAt'] as Timestamp?)?.toDate(),
      createdBy: map['createdBy'],
      modifiedAt: (map['modifiedAt'] as Timestamp?)?.toDate(),
      modifiedBy: map['modifiedBy'],
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'windingType': windingType,
      'ratingKva': ratingKva,
      'primaryVoltage': primaryVoltage,
      'secondaryVoltage': secondaryVoltage,
      'tertiaryVoltage': tertiaryVoltage,
      'primarySourceFeederId': primarySourceFeederId,
      'secondaryTargetPanelIds': secondaryTargetPanelIds,
      'tertiaryTargetPanelIds': tertiaryTargetPanelIds,
      // Keep legacy single-value fields synced for backward compatibility
      'secondaryTargetPanelId': secondaryTargetPanelId,
      'tertiaryTargetPanelId': tertiaryTargetPanelId,
      'locationId': locationId,
      'plantId': plantId,
      'unitId': unitId,
      'createdAt': createdAt ?? FieldValue.serverTimestamp(),
      'createdBy': createdBy,
      'modifiedAt': modifiedAt ?? FieldValue.serverTimestamp(),
      'modifiedBy': modifiedBy,
    };
  }
}
