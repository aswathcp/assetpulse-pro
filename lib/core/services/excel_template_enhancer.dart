import 'dart:convert';
import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:xml/xml.dart';

/// Column validation definition for an Excel worksheet.
class ExcelDropdownRule {
  /// 1-based column index (1 = A, 2 = B, ...).
  final int colIndex;

  /// Either a comma-separated inline list (short static lists) OR an Excel
  /// range/formula (e.g. `'_Lookups'!$A$2:$A$50` or `INDIRECT(...)`).
  final String formula;

  /// Set true when [formula] is an Excel range/formula rather than inline items.
  final bool isRangeOrFormula;

  /// Optional input prompt title/body shown when the user selects a cell.
  final String? promptTitle;
  final String? prompt;

  /// Allow users to type custom values outside the dropdown list (warning style).
  final bool allowCustom;

  const ExcelDropdownRule({
    required this.colIndex,
    required this.formula,
    this.isRangeOrFormula = false,
    this.promptTitle,
    this.prompt,
    this.allowCustom = false,
  });

  /// Convenience factory for a static inline list of options.
  factory ExcelDropdownRule.inline({
    required int colIndex,
    required List<String> options,
    String? promptTitle,
    String? prompt,
    bool allowCustom = false,
  }) {
    final safe = options.map((e) => e.replaceAll('"', '').trim()).join(',');
    return ExcelDropdownRule(
      colIndex: colIndex,
      formula: '"$safe"',
      isRangeOrFormula: false,
      promptTitle: promptTitle,
      prompt: prompt,
      allowCustom: allowCustom,
    );
  }
}

/// Custom formula validation definition (e.g. duplicate ID blocking).
class ExcelCustomValidationRule {
  /// 1-based column index.
  final int colIndex;

  /// Excel formula without leading `=`, e.g. `COUNTIF(Col_Tbl_Panels_ID,A2)=1`.
  final String formula;

  /// Error style: `'stop'` (blocks invalid entry), `'warning'`, or `'information'`.
  final String errorStyle;

  final String? errorTitle;
  final String? errorMessage;
  final String? promptTitle;
  final String? prompt;

  const ExcelCustomValidationRule({
    required this.colIndex,
    required this.formula,
    this.errorStyle = 'stop',
    this.errorTitle,
    this.errorMessage,
    this.promptTitle,
    this.prompt,
  });
}

/// Conditional formatting palette indices injected into `xl/styles.xml` `<dxfs>`.
enum ExcelHighlightStyle {
  red, // dxfId 0: Error / Critical / Scrapped / TRIPPED / Duplicate
  amber, // dxfId 1: Warning / Major / Under Maintenance / OPEN / Spare
  green, // dxfId 2: Active / OK / Minor / Low / CLOSED / TRUE
  blue, // dxfId 3: Info / Electrical / Three-winding
}

/// Conditional formatting rule for a column.
class ExcelConditionalRule {
  /// 1-based column index.
  final int colIndex;

  /// Match type: `'equal'`, `'duplicateValues'`, or `'blanks'`.
  final String type;

  /// Text value to match (used when [type] == `'equal'`).
  final String? matchValue;

  /// Highlight style to apply.
  final ExcelHighlightStyle style;

  const ExcelConditionalRule({
    required this.colIndex,
    required this.type,
    this.matchValue,
    required this.style,
  });
}

/// Full enhancement configuration for a single worksheet.
class ExcelSheetConfig {
  final String sheetName;
  final List<String> headers;
  final int dataRowCount;
  final List<ExcelDropdownRule> dropdowns;
  final List<ExcelCustomValidationRule> customValidations;
  final List<ExcelConditionalRule> conditionalRules;

  /// 1-based index of the primary unique ID column. When set (> 0), the enhancer
  /// automatically creates a workbook defined name pointing to the table column
  /// (`Col_<TableName>_ID` -> `<TableName>[<Header>]`) and attaches a STOP-level
  /// duplicate-ID validation (`COUNTIF(Col_<TableName>_ID,A2)=1`) plus red
  /// duplicate conditional formatting.
  final int? uniqueIdColIndex;

  /// Minimum total rows (including header) covered by dropdowns & conditional formatting.
  final int validationMaxRow;

  /// Excel built-in table style name.
  final String tableStyle;

  /// Optional column widths (1-based index -> width in characters).
  final Map<int, double>? columnWidths;

  /// When true, the table is created without freezing header / conditional formatting
  /// (useful for hidden `_Lookups` tables so structured references work everywhere).
  final bool isLookupTable;

  const ExcelSheetConfig({
    required this.sheetName,
    required this.headers,
    required this.dataRowCount,
    this.dropdowns = const [],
    this.customValidations = const [],
    this.conditionalRules = const [],
    this.uniqueIdColIndex = 1,
    this.validationMaxRow = 500,
    this.tableStyle = 'TableStyleMedium2',
    this.columnWidths,
    this.isLookupTable = false,
  });
}

/// Optional workbook-level defined name (used for cascading INDIRECT dropdowns).
class ExcelDefinedName {
  final String name;
  final String refersTo;

  const ExcelDefinedName({required this.name, required this.refersTo});
}

/// Post-processes `.xlsx` bytes produced by `package:excel` to add:
/// - Proper Excel Tables (`ListObject` with AutoFilter and table styling)
/// - Frozen header row (`pane state="frozen"`)
/// - Readable column widths
/// - Dropdown & interconnected cascading (`INDIRECT`) data validations
/// - Conditional formatting (duplicate IDs, status/severity/state colors)
/// - Hidden helper sheets (e.g. `_Lookups`)
class ExcelTemplateEnhancer {
  static const List<String> _worksheetChildOrder = [
    'sheetPr',
    'dimension',
    'sheetViews',
    'sheetFormatPr',
    'cols',
    'sheetData',
    'sheetCalcPr',
    'sheetProtection',
    'protectedRanges',
    'scenarios',
    'autoFilter',
    'sortState',
    'dataConsolidate',
    'customSheetViews',
    'mergeCells',
    'phoneticPr',
    'conditionalFormatting',
    'dataValidations',
    'hyperlinks',
    'printOptions',
    'pageMargins',
    'pageSetup',
    'headerFooter',
    'rowBreaks',
    'colBreaks',
    'customProperties',
    'cellWatches',
    'ignoredErrors',
    'smartTags',
    'drawing',
    'legacyDrawing',
    'legacyDrawingHF',
    'picture',
    'oleObjects',
    'controls',
    'webPublishItems',
    'tableParts',
    'extLst',
  ];

  /// Converts a 1-based column index to Excel column letters (1 -> A, 27 -> AA).
  static String colLetter(int index) {
    int n = index;
    final sb = StringBuffer();
    while (n > 0) {
      final rem = (n - 1) % 26;
      sb.writeCharCode(65 + rem);
      n = (n - 1) ~/ 26;
    }
    return sb.toString().split('').reversed.join();
  }

  /// Sanitizes a string so it is a valid Excel Table name or Defined Name.
  static String sanitizeExcelName(String raw) {
    final cleaned = raw.replaceAll(RegExp(r'[^A-Za-z0-9_]'), '_');
    if (cleaned.isEmpty) return 'Tbl_Data';
    if (RegExp(r'^[0-9]').hasMatch(cleaned)) return 'T_$cleaned';
    return cleaned;
  }

  /// Enhances `.xlsx` bytes safely. If anything fails, returns the original bytes.
  static List<int> enhance({
    required List<int> rawBytes,
    required List<ExcelSheetConfig> sheets,
    List<String> hiddenSheetNames = const [],
    List<ExcelDefinedName> definedNames = const [],
    bool freezeHeader = true,
  }) {
    try {
      final archive = ZipDecoder().decodeBytes(rawBytes);
      final Map<String, ArchiveFile> fileMap = {
        for (final f in archive) f.name: f,
      };

      // 1. Locate sheetName -> target path using workbook.xml + workbook.xml.rels
      final wbFile = fileMap['xl/workbook.xml'];
      final wbRelsFile = fileMap['xl/_rels/workbook.xml.rels'];
      if (wbFile == null || wbRelsFile == null) return rawBytes;

      final wbDoc = XmlDocument.parse(utf8.decode(wbFile.content as List<int>));
      final wbRelsDoc =
          XmlDocument.parse(utf8.decode(wbRelsFile.content as List<int>));

      final Map<String, String> rIdToTarget = {};
      bool wbRelsChanged = false;
      for (final rel in wbRelsDoc.findAllElements('Relationship')) {
        final id = rel.getAttribute('Id') ?? '';
        var target = rel.getAttribute('Target') ?? '';
        if (target.startsWith('/xl/')) {
          target = target.substring(4);
          rel.setAttribute('Target', target);
          wbRelsChanged = true;
        }
        rIdToTarget[id] = target.startsWith('xl/') ? target : 'xl/$target';
      }

      final Map<String, String> sheetNameToPath = {};
      final hiddenLower = hiddenSheetNames.map((e) => e.toLowerCase()).toSet();
      bool wbChanged = false;

      for (final sheetEl in wbDoc.findAllElements('sheet')) {
        final name = sheetEl.getAttribute('name') ?? '';
        final rId = sheetEl.getAttribute('r:id') ?? '';
        final target = rIdToTarget[rId];
        if (target != null && name.isNotEmpty) {
          sheetNameToPath[name] = target;
        }
        if (hiddenLower.contains(name.toLowerCase())) {
          sheetEl.setAttribute('state', 'hidden');
          wbChanged = true;
        }
      }

      // 2. Auto-build defined names for each table's unique ID column so
      //    duplicate-ID formulas use dynamic table structured references.
      final List<ExcelDefinedName> allDefinedNames = List.of(definedNames);
      for (final config in sheets) {
        if (config.isLookupTable || config.headers.isEmpty) continue;
        final idCol = config.uniqueIdColIndex;
        if (idCol != null && idCol >= 1 && idCol <= config.headers.length) {
          final tableName = sanitizeExcelName('Tbl_${config.sheetName}');
          final headerName = config.headers[idCol - 1];
          allDefinedNames.add(ExcelDefinedName(
            name: 'Col_${tableName}_ID',
            refersTo: '$tableName[$headerName]',
          ));
        }
      }

      // Inject definedNames (for table-based dropdowns & duplicate checks)
      if (allDefinedNames.isNotEmpty) {
        final workbookEl = wbDoc.rootElement;
        workbookEl.findElements('definedNames').toList().forEach((e) => e.remove());
        final dnEl = XmlElement(
          XmlName('definedNames'),
          [],
          allDefinedNames.map((dn) => XmlElement(
                XmlName('definedName'),
                [XmlAttribute(XmlName('name'), dn.name)],
                [XmlText(dn.refersTo)],
              )),
        );
        // Place definedNames right before calcPr if present
        final calcPr = workbookEl.findElements('calcPr').firstOrNull;
        if (calcPr != null) {
          final idx = workbookEl.children.indexOf(calcPr);
          workbookEl.children.insert(idx, dnEl);
        } else {
          workbookEl.children.add(dnEl);
        }
        wbChanged = true;
      }

      if (wbChanged) {
        final bytes = utf8.encode(wbDoc.toXmlString());
        fileMap['xl/workbook.xml'] =
            ArchiveFile('xl/workbook.xml', bytes.length, bytes);
      }
      if (wbRelsChanged) {
        final bytes = utf8.encode(wbRelsDoc.toXmlString());
        fileMap['xl/_rels/workbook.xml.rels'] =
            ArchiveFile('xl/_rels/workbook.xml.rels', bytes.length, bytes);
      }

      // 3. Inject differential formats (<dxfs>) into xl/styles.xml for conditional formatting
      final stylesFile = fileMap['xl/styles.xml'];
      final Map<ExcelHighlightStyle, int> dxfIds = {};
      if (stylesFile != null) {
        final stylesDoc =
            XmlDocument.parse(utf8.decode(stylesFile.content as List<int>));
        final styleSheet = stylesDoc.rootElement;
        var dxfsEl = styleSheet.findElements('dxfs').firstOrNull;
        if (dxfsEl == null) {
          dxfsEl = XmlElement(
            XmlName('dxfs'),
            [XmlAttribute(XmlName('count'), '0')],
          );
          final tableStyles = styleSheet.findElements('tableStyles').firstOrNull;
          final extLst = styleSheet.findElements('extLst').firstOrNull;
          final anchor = tableStyles ?? extLst;
          if (anchor != null) {
            styleSheet.children.insert(styleSheet.children.indexOf(anchor), dxfsEl);
          } else {
            styleSheet.children.add(dxfsEl);
          }
        }
        int nextDxf = dxfsEl.findElements('dxf').length;

        void addDxf(ExcelHighlightStyle key, String fontRgb, String bgRgb) {
          dxfIds[key] = nextDxf++;
          dxfsEl!.children.add(XmlDocument.parse(
            '<dxf>'
            '<font><color rgb="$fontRgb"/><b/></font>'
            '<fill><patternFill patternType="solid"><bgColor rgb="$bgRgb"/></patternFill></fill>'
            '</dxf>',
          ).rootElement.copy());
        }

        addDxf(ExcelHighlightStyle.red, 'FF991B1B', 'FFFEE2E2');
        addDxf(ExcelHighlightStyle.amber, 'FF92400E', 'FFFEF3C7');
        addDxf(ExcelHighlightStyle.green, 'FF065F46', 'FFD1FAE5');
        addDxf(ExcelHighlightStyle.blue, 'FF1E40AF', 'FFDBEAFE');
        dxfsEl.setAttribute('count', '$nextDxf');

        final bytes = utf8.encode(stylesDoc.toXmlString());
        fileMap['xl/styles.xml'] =
            ArchiveFile('xl/styles.xml', bytes.length, bytes);
      }

      // 4. Prepare [Content_Types].xml to register tables
      final ctFile = fileMap['[Content_Types].xml'];
      final ctDoc = ctFile != null
          ? XmlDocument.parse(utf8.decode(ctFile.content as List<int>))
          : null;
      bool ctChanged = false;

      int tableCounter = 1;

      // 5. Enhance each configured worksheet
      for (final config in sheets) {
        final sheetPath = sheetNameToPath[config.sheetName];
        if (sheetPath == null) continue;
        final sheetFile = fileMap[sheetPath];
        if (sheetFile == null || config.headers.isEmpty) continue;

        final sheetDoc =
            XmlDocument.parse(utf8.decode(sheetFile.content as List<int>));
        final ws = sheetDoc.rootElement;

        final tableName = sanitizeExcelName('Tbl_${config.sheetName}');
        final lastCol = colLetter(config.headers.length);
        final tableLastRow = (config.dataRowCount + 1) < 2 ? 2 : (config.dataRowCount + 1);
        final maxValRow = config.validationMaxRow < tableLastRow
            ? tableLastRow
            : config.validationMaxRow;

        // 5a. Freeze header row
        if (freezeHeader && !config.isLookupTable) {
          var sheetViews = ws.findElements('sheetViews').firstOrNull;
          if (sheetViews == null) {
            sheetViews = XmlElement(XmlName('sheetViews'));
            _insertInOrder(ws, sheetViews);
          }
          var sheetView = sheetViews.findElements('sheetView').firstOrNull;
          if (sheetView == null) {
            sheetView = XmlElement(
              XmlName('sheetView'),
              [XmlAttribute(XmlName('workbookViewId'), '0')],
            );
            sheetViews.children.add(sheetView);
          }
          sheetView.findElements('pane').toList().forEach((e) => e.remove());
          sheetView.children.insert(
            0,
            XmlElement(XmlName('pane'), [
              XmlAttribute(XmlName('ySplit'), '1'),
              XmlAttribute(XmlName('topLeftCell'), 'A2'),
              XmlAttribute(XmlName('activePane'), 'bottomLeft'),
              XmlAttribute(XmlName('state'), 'frozen'),
            ]),
          );
        }

        // 5b. Auto-fit readable column widths
        ws.findElements('cols').toList().forEach((e) => e.remove());
        final colsEl = XmlElement(XmlName('cols'));
        for (int i = 0; i < config.headers.length; i++) {
          final colIdx = i + 1;
          final headerLen = config.headers[i].length;
          final customW = config.columnWidths?[colIdx];
          final width = customW ??
              ((headerLen + 8).clamp(16, 38)).toDouble();
          colsEl.children.add(XmlElement(XmlName('col'), [
            XmlAttribute(XmlName('min'), '$colIdx'),
            XmlAttribute(XmlName('max'), '$colIdx'),
            XmlAttribute(XmlName('width'), width.toStringAsFixed(1)),
            XmlAttribute(XmlName('customWidth'), '1'),
          ]));
        }
        _insertInOrder(ws, colsEl);

        // 5c. Conditional formatting (skipped on hidden lookup tables)
        ws.findElements('conditionalFormatting').toList().forEach((e) => e.remove());
        if (!config.isLookupTable) {
          int priority = 1;
          for (final rule in config.conditionalRules) {
            final dxfId = dxfIds[rule.style];
            if (dxfId == null) continue;
            final col = colLetter(rule.colIndex);
            final sqref = '${col}2:$col$maxValRow';

            XmlElement cfRule;
            if (rule.type == 'duplicateValues') {
              cfRule = XmlElement(XmlName('cfRule'), [
                XmlAttribute(XmlName('type'), 'duplicateValues'),
                XmlAttribute(XmlName('dxfId'), '$dxfId'),
                XmlAttribute(XmlName('priority'), '${priority++}'),
              ]);
            } else if (rule.type == 'blanks') {
              cfRule = XmlElement(XmlName('cfRule'), [
                XmlAttribute(XmlName('type'), 'containsBlanks'),
                XmlAttribute(XmlName('dxfId'), '$dxfId'),
                XmlAttribute(XmlName('priority'), '${priority++}'),
              ], [
                XmlElement(XmlName('formula'), [], [
                  XmlText('LEN(TRIM(${col}2))=0'),
                ]),
              ]);
            } else {
              // cellIs equal
              final val = (rule.matchValue ?? '').replaceAll('"', '""');
              cfRule = XmlElement(XmlName('cfRule'), [
                XmlAttribute(XmlName('type'), 'cellIs'),
                XmlAttribute(XmlName('dxfId'), '$dxfId'),
                XmlAttribute(XmlName('priority'), '${priority++}'),
                XmlAttribute(XmlName('operator'), 'equal'),
              ], [
                XmlElement(XmlName('formula'), [], [XmlText('"$val"')]),
              ]);
            }

            final cfEl = XmlElement(
              XmlName('conditionalFormatting'),
              [XmlAttribute(XmlName('sqref'), sqref)],
              [cfRule],
            );
            _insertInOrder(ws, cfEl);
          }
        }

        // 5d. Data Validations (dropdown lists + duplicate-ID STOP blocking + custom formulas)
        ws.findElements('dataValidations').toList().forEach((e) => e.remove());
        if (!config.isLookupTable) {
          final List<XmlElement> validationNodes = [];

          // Auto duplicate-ID blocking rule using dynamic Table structured reference
          final idCol = config.uniqueIdColIndex;
          if (idCol != null && idCol >= 1 && idCol <= config.headers.length) {
            final col = colLetter(idCol);
            final headerName = config.headers[idCol - 1];
            final definedIdRef = 'Col_${tableName}_ID';
            validationNodes.add(XmlElement(
              XmlName('dataValidation'),
              [
                XmlAttribute(XmlName('type'), 'custom'),
                XmlAttribute(XmlName('allowBlank'), '1'),
                XmlAttribute(XmlName('errorStyle'), 'stop'),
                XmlAttribute(XmlName('showInputMessage'), '1'),
                XmlAttribute(XmlName('showErrorMessage'), '1'),
                XmlAttribute(XmlName('promptTitle'), 'Unique $headerName'),
                XmlAttribute(XmlName('prompt'), 'Must be strictly unique in $tableName. Duplicates are blocked.'),
                XmlAttribute(XmlName('errorTitle'), 'Duplicate ID Not Allowed'),
                XmlAttribute(XmlName('error'), 'This $headerName already exists in $tableName. Every ID must be strictly unique.'),
                XmlAttribute(XmlName('sqref'), '${col}2:$col$maxValRow'),
              ],
              [
                XmlElement(XmlName('formula1'), [], [
                  XmlText('COUNTIF($definedIdRef,${col}2)=1'),
                ]),
              ],
            ));
          }

          for (final dv in config.dropdowns) {
            final col = colLetter(dv.colIndex);
            final attrs = <XmlAttribute>[
              XmlAttribute(XmlName('type'), 'list'),
              XmlAttribute(XmlName('allowBlank'), '1'),
              XmlAttribute(XmlName('showInputMessage'), '1'),
              XmlAttribute(XmlName('showErrorMessage'), '1'),
              XmlAttribute(XmlName('sqref'), '${col}2:$col$maxValRow'),
            ];
            if (dv.allowCustom) {
              attrs.add(XmlAttribute(XmlName('errorStyle'), 'information'));
            }
            if (dv.promptTitle != null && dv.promptTitle!.isNotEmpty) {
              attrs.add(XmlAttribute(XmlName('promptTitle'), dv.promptTitle!));
            }
            if (dv.prompt != null && dv.prompt!.isNotEmpty) {
              attrs.add(XmlAttribute(XmlName('prompt'), dv.prompt!));
            }
            validationNodes.add(XmlElement(
              XmlName('dataValidation'),
              attrs,
              [XmlElement(XmlName('formula1'), [], [XmlText(dv.formula)])],
            ));
          }

          for (final cv in config.customValidations) {
            final col = colLetter(cv.colIndex);
            final attrs = <XmlAttribute>[
              XmlAttribute(XmlName('type'), 'custom'),
              XmlAttribute(XmlName('allowBlank'), '1'),
              XmlAttribute(XmlName('errorStyle'), cv.errorStyle),
              XmlAttribute(XmlName('showInputMessage'), '1'),
              XmlAttribute(XmlName('showErrorMessage'), '1'),
              XmlAttribute(XmlName('sqref'), '${col}2:$col$maxValRow'),
            ];
            if (cv.promptTitle != null && cv.promptTitle!.isNotEmpty) {
              attrs.add(XmlAttribute(XmlName('promptTitle'), cv.promptTitle!));
            }
            if (cv.prompt != null && cv.prompt!.isNotEmpty) {
              attrs.add(XmlAttribute(XmlName('prompt'), cv.prompt!));
            }
            if (cv.errorTitle != null && cv.errorTitle!.isNotEmpty) {
              attrs.add(XmlAttribute(XmlName('errorTitle'), cv.errorTitle!));
            }
            if (cv.errorMessage != null && cv.errorMessage!.isNotEmpty) {
              attrs.add(XmlAttribute(XmlName('error'), cv.errorMessage!));
            }
            validationNodes.add(XmlElement(
              XmlName('dataValidation'),
              attrs,
              [XmlElement(XmlName('formula1'), [], [XmlText(cv.formula)])],
            ));
          }

          if (validationNodes.isNotEmpty) {
            final dvContainer = XmlElement(
              XmlName('dataValidations'),
              [XmlAttribute(XmlName('count'), '${validationNodes.length}')],
              validationNodes,
            );
            _insertInOrder(ws, dvContainer);
          }
        }

        // 5e. Proper Excel Table (ListObject)
        final tableId = tableCounter++;
        final tableFileName = 'table$tableId.xml';
        final tableZipPath = 'xl/tables/$tableFileName';
        final tableRef = 'A1:$lastCol$tableLastRow';

        final tableColumns = XmlElement(
          XmlName('tableColumns'),
          [XmlAttribute(XmlName('count'), '${config.headers.length}')],
          List.generate(
            config.headers.length,
            (i) => XmlElement(XmlName('tableColumn'), [
              XmlAttribute(XmlName('id'), '${i + 1}'),
              XmlAttribute(XmlName('name'), config.headers[i]),
            ]),
          ),
        );

        final tableDoc = XmlDocument([
          XmlProcessing('xml', 'version="1.0" encoding="UTF-8" standalone="yes"'),
          XmlElement(
            XmlName('table'),
            [
              XmlAttribute(XmlName('xmlns'),
                  'http://schemas.openxmlformats.org/spreadsheetml/2006/main'),
              XmlAttribute(XmlName('id'), '$tableId'),
              XmlAttribute(XmlName('name'), tableName),
              XmlAttribute(XmlName('displayName'), tableName),
              XmlAttribute(XmlName('ref'), tableRef),
              XmlAttribute(XmlName('totalsRowShown'), '0'),
            ],
            [
              XmlElement(XmlName('autoFilter'), [
                XmlAttribute(XmlName('ref'), tableRef),
              ]),
              tableColumns,
              XmlElement(XmlName('tableStyleInfo'), [
                XmlAttribute(XmlName('name'), config.tableStyle),
                XmlAttribute(XmlName('showFirstColumn'), '0'),
                XmlAttribute(XmlName('showLastColumn'), '0'),
                XmlAttribute(XmlName('showRowStripes'), '1'),
                XmlAttribute(XmlName('showColumnStripes'), '0'),
              ]),
            ],
          ),
        ]);

        final tableBytes = utf8.encode(tableDoc.toXmlString());
        fileMap[tableZipPath] =
            ArchiveFile(tableZipPath, tableBytes.length, tableBytes);

        // Register table relationship in xl/worksheets/_rels/sheetN.xml.rels
        final sheetFileName = sheetPath.split('/').last;
        final sheetRelsPath = 'xl/worksheets/_rels/$sheetFileName.rels';
        final existingRelsFile = fileMap[sheetRelsPath];
        final sheetRelsDoc = existingRelsFile != null
            ? XmlDocument.parse(
                utf8.decode(existingRelsFile.content as List<int>))
            : XmlDocument([
                XmlProcessing(
                    'xml', 'version="1.0" encoding="UTF-8" standalone="yes"'),
                XmlElement(XmlName('Relationships'), [
                  XmlAttribute(XmlName('xmlns'),
                      'http://schemas.openxmlformats.org/package/2006/relationships'),
                ]),
              ]);
        final tableRelId = 'rIdTbl$tableId';
        sheetRelsDoc.rootElement.children.add(XmlElement(
          XmlName('Relationship'),
          [
            XmlAttribute(XmlName('Id'), tableRelId),
            XmlAttribute(XmlName('Type'),
                'http://schemas.openxmlformats.org/officeDocument/2006/relationships/table'),
            XmlAttribute(XmlName('Target'), '../tables/$tableFileName'),
          ],
        ));
        final relsBytes = utf8.encode(sheetRelsDoc.toXmlString());
        fileMap[sheetRelsPath] =
            ArchiveFile(sheetRelsPath, relsBytes.length, relsBytes);

        // Ensure worksheet declares xmlns:r and tableParts
        if (ws.getAttribute('xmlns:r') == null) {
          ws.setAttribute('xmlns:r',
              'http://schemas.openxmlformats.org/officeDocument/2006/relationships');
        }
        ws.findElements('tableParts').toList().forEach((e) => e.remove());
        _insertInOrder(
          ws,
          XmlElement(
            XmlName('tableParts'),
            [XmlAttribute(XmlName('count'), '1')],
            [
              XmlElement(XmlName('tablePart'), [
                XmlAttribute(XmlName('r:id'), tableRelId),
              ]),
            ],
          ),
        );

        // Register table Override in [Content_Types].xml
        if (ctDoc != null) {
          ctDoc.rootElement.children.add(XmlElement(
            XmlName('Override'),
            [
              XmlAttribute(XmlName('PartName'), '/$tableZipPath'),
              XmlAttribute(XmlName('ContentType'),
                  'application/vnd.openxmlformats-officedocument.spreadsheetml.table+xml'),
            ],
          ));
          ctChanged = true;
        }

        // Save modified worksheet XML back
        final updatedSheetBytes = utf8.encode(sheetDoc.toXmlString());
        fileMap[sheetPath] =
            ArchiveFile(sheetPath, updatedSheetBytes.length, updatedSheetBytes);
      }

      if (ctChanged && ctDoc != null) {
        final ctBytes = utf8.encode(ctDoc.toXmlString());
        fileMap['[Content_Types].xml'] =
            ArchiveFile('[Content_Types].xml', ctBytes.length, ctBytes);
      }

      // 6. Re-encode ZIP archive
      final outArchive = Archive();
      for (final file in fileMap.values) {
        outArchive.addFile(file);
      }
      return ZipEncoder().encode(outArchive) ?? rawBytes;
    } catch (e) {
      debugPrint('ExcelTemplateEnhancer warning (returned raw bytes): $e');
      return rawBytes;
    }
  }

  /// Inserts [element] into `<worksheet>` strictly respecting OOXML child order.
  static void _insertInOrder(XmlElement worksheet, XmlElement element) {
    final targetIdx = _worksheetChildOrder.indexOf(element.name.local);
    if (targetIdx == -1) {
      worksheet.children.add(element);
      return;
    }
    for (int i = 0; i < worksheet.children.length; i++) {
      final node = worksheet.children[i];
      if (node is XmlElement) {
        final nodeIdx = _worksheetChildOrder.indexOf(node.name.local);
        if (nodeIdx > targetIdx) {
          worksheet.children.insert(i, element);
          return;
        }
      }
    }
    worksheet.children.add(element);
  }
}
