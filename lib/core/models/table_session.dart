// lib/core/models/table_session.dart
import 'dart:convert';

/// The table a customer is sitting at, from scanning the QR on it.
class TableSession {
  final String businessId;

  /// The POS's id for the table, when the QR carries one. The printed QR codes
  /// carry only the table's name, so this is often empty.
  final String tableId;

  /// What staff call it ("A1"). The label orders carry.
  final String name;

  /// When the table's session ends, as the backend says. Null if it did not.
  final DateTime? expiresAt;

  /// Whether this scan supplied the app's login token (a guest with no
  /// account), so it must be dropped again when the table session ends.
  final bool ownsToken;

  const TableSession({
    required this.businessId,
    required this.tableId,
    required this.name,
    this.expiresAt,
    this.ownsToken = false,
  });

  bool isExpired([DateTime? now]) =>
      expiresAt != null && !(now ?? DateTime.now()).isBefore(expiresAt!);

  /// The name without a leading "Table", for the places that add the word.
  String get shortName {
    final stripped = name.replaceFirst(RegExp(r'^\s*table[\s\-_:#]*', caseSensitive: false), '');
    return stripped.trim().isEmpty ? name : stripped.trim();
  }

  Map<String, dynamic> toJson() => {
        'businessId': businessId,
        'tableId': tableId,
        'name': name,
        if (expiresAt != null) 'expiresAt': expiresAt!.toIso8601String(),
        'ownsToken': ownsToken,
      };

  String encode() => jsonEncode(toJson());

  static TableSession? decode(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final j = jsonDecode(raw);
      if (j is! Map) return null;
      final b = j['businessId']?.toString() ?? '';
      final t = j['tableId']?.toString() ?? '';
      if (b.isEmpty) return null;
      return TableSession(
        businessId: b,
        tableId: t,
        name: j['name']?.toString() ?? 'Table',
        expiresAt: DateTime.tryParse(j['expiresAt']?.toString() ?? ''),
        ownsToken: j['ownsToken'] == true,
      );
    } catch (_) {
      return null;
    }
  }
}

/// What a table's QR code says, before the backend has been asked about it.
class TableQr {
  /// Null when the code carries only a table: the app's own business is then
  /// assumed.
  final String? businessId;

  /// Null when the code names the table instead, as the printed POS codes do
  /// (`…/table?businessId=…&name=A1`).
  final String? tableId;
  final String? name;

  const TableQr({this.businessId, this.tableId, this.name});

  static final _objectId = RegExp(r'^[a-fA-F0-9]{24}$');

  /// Reads the shapes a POS table QR is likely to take, and returns null for
  /// anything else:
  ///  * a link with the ids in its query, or as path segments
  ///    (`…?businessId=…&tableId=…&name=A1`, `…/b/<id>/t/<id>`);
  ///  * JSON (`{"businessId":…,"tableId":…}`);
  ///  * `<businessId>:<tableId>`, or just the 24-character table id.
  static TableQr? parse(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return null;

    // JSON
    if (text.startsWith('{')) {
      try {
        final j = jsonDecode(text);
        if (j is Map) return _fromMap(j.map((k, v) => MapEntry(k.toString(), v)));
      } catch (_) {}
      return null;
    }

    // Link
    final uri = Uri.tryParse(text);
    if (uri != null && uri.hasScheme && uri.host.isNotEmpty) {
      final fromQuery = _fromMap(uri.queryParameters);
      if (fromQuery != null) return fromQuery;
      // Path segments: …/<businessId>/<tableId>, with or without labels
      // between them.
      final ids = [
        for (final seg in uri.pathSegments)
          if (_objectId.hasMatch(seg)) seg,
      ];
      if (ids.length >= 2) {
        return TableQr(businessId: ids[ids.length - 2], tableId: ids.last);
      }
      if (ids.length == 1) return TableQr(tableId: ids.first);
      return null;
    }

    // <businessId>:<tableId>
    final pair = text.split(RegExp(r'[:|,\s]+'));
    if (pair.length == 2 && pair.every(_objectId.hasMatch)) {
      return TableQr(businessId: pair[0], tableId: pair[1]);
    }
    if (_objectId.hasMatch(text)) return TableQr(tableId: text);
    return null;
  }

  static String? _pick(Map<String, dynamic> m, List<String> keys) {
    final lower = {for (final e in m.entries) e.key.toLowerCase(): e.value};
    for (final k in keys) {
      final v = lower[k.toLowerCase()];
      if (v != null && v.toString().trim().isNotEmpty) return v.toString().trim();
    }
    return null;
  }

  static TableQr? _fromMap(Map<String, dynamic> m) {
    final table = _pick(m, ['tableId', 'table_id', 'table', 'tid', 't']);
    final name = _pick(m, ['name', 'tableName', 'table_name', 'label']);
    final business =
        _pick(m, ['businessId', 'business_id', 'business', 'biz', 'b']);
    // A table is named by its id, or by its name within a business.
    if (table == null && (name == null || business == null)) return null;
    return TableQr(businessId: business, tableId: table, name: name);
  }
}
