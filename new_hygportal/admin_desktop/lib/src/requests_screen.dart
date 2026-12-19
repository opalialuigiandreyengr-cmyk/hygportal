part of '../main.dart';

/// Formats a 24-hour time string (e.g. "14:30:00" or "08:00") into 12-hour format ("2:30 PM", "8:00 AM").
/// Used by UI Data Table, Request Details, and Excel Export to display standard human-readable times.
String _format12HourTime(String? timeStr) {
  if (timeStr == null || timeStr.trim().isEmpty) return '';
  final trimmed = timeStr.trim();

  // If already in 12-hour format without range
  if (trimmed.toUpperCase().contains('AM') || trimmed.toUpperCase().contains('PM')) {
    return trimmed;
  }

  // Handle range with " - " or " to "
  if (trimmed.contains(' - ')) {
    final rangeParts = trimmed.split(RegExp(r'\s*-\s*'));
    if (rangeParts.length == 2) {
      final f = _format12HourTime(rangeParts[0]);
      final t = _format12HourTime(rangeParts[1]);
      if (f.isNotEmpty && t.isNotEmpty) {
        return '$f - $t';
      }
    }
  } else if (trimmed.toLowerCase().contains(' to ')) {
    final rangeParts = trimmed.split(RegExp(r'\s+to\s+', caseSensitive: false));
    if (rangeParts.length == 2) {
      final f = _format12HourTime(rangeParts[0]);
      final t = _format12HourTime(rangeParts[1]);
      if (f.isNotEmpty && t.isNotEmpty) {
        return '$f - $t';
      }
    }
  }

  try {
    final parts = trimmed.split(':');
    if (parts.isEmpty) return trimmed;
    int hour = int.parse(parts[0]);
    int minute = parts.length > 1 ? int.parse(parts[1]) : 0;

    String period = 'AM';
    if (hour >= 12) {
      period = 'PM';
      if (hour > 12) {
        hour -= 12;
      }
    } else if (hour == 0) {
      hour = 12;
    }

    final minStr = minute.toString().padLeft(2, '0');
    return '$hour:$minStr $period';
  } catch (_) {
    return trimmed;
  }
}

/// Formats a time range (timeFrom and timeTo) into standard 12-hour format ("8:00 AM - 6:00 PM").
String _formatTimeRange(String? tf, String? tt) {
  final from = _format12HourTime(tf);
  final to = _format12HourTime(tt);
  if (from.isNotEmpty && to.isNotEmpty) {
    return '$from - $to';
  }
  return from.isNotEmpty ? from : (to.isNotEmpty ? to : '');
}

/// Normalizes ESARF transaction type strings into standardized short abbreviations for UI uniformity.
/// Examples: "Overtime" -> "OT", "Official Business" -> "OB", "Failure to Punch In/Out" -> "FIO".
String _formatEsarfTransactionAbbr(String? raw) {
  if (raw == null || raw.trim().isEmpty) return '—';
  final text = raw.trim();
  final lower = text.toLowerCase();

  if (lower == 'use offset' || lower.contains('use offset') || lower == 'use_offset' || lower == 'uo') return 'Use Offset';
  if (lower == 'offset' || lower.contains('offset')) return 'Offset';
  if (lower == 'ut' || lower.contains('undertime') || lower == 'under time') return 'UT';
  if (lower == 'fio' || lower.contains('failure to punch') || lower.contains('punch in_out') || lower.contains('punch in/out') || lower.contains('punch')) return 'FIO';
  if (lower == 'ob' || lower.contains('official business')) return 'OB';
  if (lower == 'cs' || lower.contains('change schedule') || lower.contains('schedule change') || lower.contains('change of schedule')) return 'CS';
  if (lower == 'ot' || lower.contains('overtime') || lower == 'over time') return 'OT';
  if (lower == 'adjustment' || lower.contains('adjustment')) return 'Adj';
  
  if (text.length <= 4) return text.toUpperCase();

  return text;
}

/// Extracts individual standardized ESARF transaction type abbreviations
/// from a compound or raw string (e.g. "OT/FIO/OB", "FIO, OB", "Failure to Punch In/Out (FIO) + Official Business (OB)").
List<String> _extractEsarfTransactionTypes(String? raw) {
  if (raw == null || raw.trim().isEmpty) return const [];
  // Normalize "in/out" so the slash isn't mistaken for a transaction separator
  final clean = raw.replaceAll(RegExp(r'in/out', caseSensitive: false), 'in_out');
  final parts = clean
      .split(RegExp(r'[,/\\+&]+'))
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty);

  final List<String> result = [];
  for (final part in parts) {
    final abbr = _formatEsarfTransactionAbbr(part);
    if (abbr.isNotEmpty && abbr != '—' && !result.contains(abbr)) {
      result.add(abbr);
    }
  }
  return result;
}


/// Formats a numeric days value (e.g. 1.0 -> "1d", 1.5 -> "1.5d", 0 -> "0d").
String _formatDaysNum(double? d) {
  if (d == null) return '0d';
  if (d == d.roundToDouble()) {
    return '${d.toInt()}d';
  }
  return '${d}d';
}

List<String> _getEsarfTypes(AdminRequestItem item) {
  final List<String> types = [];

  // 1. Check entry-level transaction types if entries exist
  if (item.entries.isNotEmpty) {
    for (final e in item.entries) {
      final t = (e.transactionType != null && e.transactionType!.trim().isNotEmpty)
          ? e.transactionType!.trim()
          : null;
      if (t != null) {
        final extracted = _extractEsarfTransactionTypes(t);
        for (final ex in extracted) {
          if (!types.contains(ex)) {
            types.add(ex);
          }
        }
      }
    }
  }

  // 2. Check top-level transactionType on item
  final rawTx = (item.transactionType != null && item.transactionType!.trim().isNotEmpty)
      ? item.transactionType!.trim()
      : null;
  if (rawTx != null) {
    final extracted = _extractEsarfTransactionTypes(rawTx);
    for (final ex in extracted) {
      if (!types.contains(ex)) {
        types.add(ex);
      }
    }
  }

  // 3. Fallback: parse entry blocks from reason if types is still empty
  if (types.isEmpty) {
    final reasonText = (item.reason ?? '').trim();
    if (reasonText.isNotEmpty && reasonText.contains('[Entry ')) {
      final matches = RegExp(r'\[Entry\s+\d+\]\s*\(([^)]+)\)').allMatches(reasonText);
      for (final m in matches) {
        final label = m.group(1)?.trim();
        if (label != null && label.isNotEmpty) {
          final extracted = _extractEsarfTransactionTypes(label);
          for (final ex in extracted) {
            if (!types.contains(ex)) {
              types.add(ex);
            }
          }
        }
      }
    }
  }

  // 4. Fallback strictly based on specific requestTypeCode ONLY if no transactionType was specified
  if (types.isEmpty) {
    final code = item.requestTypeCode.toLowerCase().trim();
    if (code == 'use_offset') {
      types.add('Use Offset');
    } else if (code == 'offset_earn' || code == 'offset') {
      types.add('Offset');
    } else if (code == 'overtime' || code == 'ot') {
      types.add('OT');
    }
  }

  return types;
}

/// Formats a date string (e.g. "2026-10-18T00:00:00Z" or "10/18/2026") into "YYYY-MM-DD" or "YYYY-MM-DD HH:mm".
String? _formatDateString(String? dateStr, {bool includeTime = false}) {
  if (dateStr == null || dateStr.trim().isEmpty) return null;
  final trimmed = dateStr.trim();
  try {
    if (trimmed.contains('/')) {
      final parts = trimmed.split('/');
      if (parts.length == 3 && parts[2].length == 4) {
        final y = parts[2];
        final m = parts[0].padLeft(2, '0');
        final d = parts[1].padLeft(2, '0');
        return '$y-$m-$d';
      }
    }
    final dt = DateTime.parse(trimmed).toLocal();
    final y = dt.year;
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    if (includeTime) {
      final hh = dt.hour.toString().padLeft(2, '0');
      final mm = dt.minute.toString().padLeft(2, '0');
      return '$y-$m-$d $hh:$mm';
    }
    return '$y-$m-$d';
  } catch (_) {
    return trimmed;
  }
}

const List<String> _kShortMonths = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

DateTime? _parseRequestDate(String? dateStr) {
  if (dateStr == null || dateStr.trim().isEmpty || dateStr.trim() == '—') {
    return null;
  }
  final trimmed = dateStr.trim();
  if (trimmed.contains('/')) {
    final parts = trimmed.split('/');
    if (parts.length == 3 && parts[2].length == 4) {
      final m = int.tryParse(parts[0]);
      final d = int.tryParse(parts[1]);
      final y = int.tryParse(parts[2]);
      if (m != null && d != null && y != null) {
        return DateTime(y, m, d);
      }
    }
  }
  final datePart = trimmed.split('T').first.split(' ').first;
  return DateTime.tryParse(datePart) ?? DateTime.tryParse(trimmed)?.toLocal();
}

/// Formats a single date string as e.g. "Dec 11, 2026".
String _formatReadableDate(String? dateStr) {
  final dt = _parseRequestDate(dateStr);
  if (dt == null) {
    final trimmed = dateStr?.trim() ?? '';
    return trimmed.isEmpty ? '—' : trimmed;
  }
  return '${_kShortMonths[dt.month - 1]} ${dt.day}, ${dt.year}';
}

/// Formats a date range as e.g. "Dec 11-13, 2026" or "Dec 11, 2026".
String _formatReadableDateRange(String? fromStr, String? toStr) {
  final fromDt = _parseRequestDate(fromStr);
  final toDt = _parseRequestDate(toStr);

  if (fromDt == null && toDt == null) {
    final f = fromStr?.trim() ?? '';
    return f.isEmpty ? '—' : f;
  }
  if (fromDt != null && toDt == null) return _formatReadableDate(fromStr);
  if (fromDt == null && toDt != null) return _formatReadableDate(toStr);

  final a = fromDt!;
  final b = toDt!;
  if (a.year == b.year && a.month == b.month && a.day == b.day) {
    return '${_kShortMonths[a.month - 1]} ${a.day}, ${a.year}';
  }
  if (a.year == b.year && a.month == b.month) {
    return '${_kShortMonths[a.month - 1]} ${a.day}-${b.day}, ${a.year}';
  }
  if (a.year == b.year) {
    return '${_kShortMonths[a.month - 1]} ${a.day} - ${_kShortMonths[b.month - 1]} ${b.day}, ${a.year}';
  }
  return '${_kShortMonths[a.month - 1]} ${a.day}, ${a.year} - ${_kShortMonths[b.month - 1]} ${b.day}, ${b.year}';
}

List<String> _getEsarfDates(AdminRequestItem item) {
  final List<String> dates = [];

  if (item.entries.isNotEmpty) {
    for (final e in item.entries) {
      final df = e.dateFrom?.trim();
      final dt = e.dateTo?.trim();

      String dStr = '';
      if ((df != null && df.isNotEmpty) || (dt != null && dt.isNotEmpty)) {
        dStr = _formatReadableDateRange(df, dt);
      } else if (e.datesText.trim().isNotEmpty) {
        dStr = _formatReadableDate(e.datesText.trim());
      }

      if (dStr.isNotEmpty && dStr != '—' && !dates.contains(dStr)) {
        dates.add(dStr);
      }
    }
  }

  if (dates.isEmpty) {
    final df = item.dateFrom?.trim();
    final dt = item.dateTo?.trim();
    if ((df != null && df.isNotEmpty) || (dt != null && dt.isNotEmpty)) {
      final dStr = _formatReadableDateRange(df, dt);
      if (dStr != '—') {
        dates.add(dStr);
      }
    }
  }

  return dates;
}

String _getDisplayTransactionType(AdminRequestItem item) {
  if (item.category == AdminRequestCategory.esarf) {
    final types = _getEsarfTypes(item);
    if (types.isNotEmpty) {
      final displayTypes = item.isPreApprovedStatus
          ? types.map((t) => t == 'OT' ? 'OT for Pre-Approval' : t).toList()
          : types;
      final entryCount = item.entries.length;
      final typeStr = displayTypes.join(', ');
      return entryCount > 1 ? '$typeStr ($entryCount entries)' : typeStr;
    }
    return item.requestTypeName;
  } else if (item.category == AdminRequestCategory.leave) {
    final cat = item.leaveCategory?.trim() ?? '';
    final type = item.leaveType?.trim() ?? '';
    if (cat.isNotEmpty && type.isNotEmpty) {
      return '$cat ($type)';
    } else if (cat.isNotEmpty) {
      return cat;
    } else if (type.isNotEmpty) {
      return type;
    }
    return item.requestTypeName;
  } else if (item.category == AdminRequestCategory.travelOrder) {
    return 'Official Travel Order';
  } else if (item.category == AdminRequestCategory.perk) {
    final kind = item.requestTypeCode == 'discount' ? 'Discount' : 'Charge';
    final product = item.perkProductName?.trim() ?? '';
    if (product.isNotEmpty) {
      return '$kind - $product';
    }
    return kind;
  }

  return item.requestTypeName;
}

/// Normalizes department name into a single canonical sentence-case string (e.g. "LOGISTICS" -> "Logistics").
String _canonicalDepartmentName(String raw) {
  final clean = raw.trim();
  if (clean.isEmpty) return '';
  final lower = clean.toLowerCase();

  if (lower == 'it' ||
      lower == 'information technology' ||
      lower == 'info tech' ||
      lower == 'i.t.' ||
      lower == 'i.t') {
    return 'IT';
  }
  if (lower == 'hr' ||
      lower == 'human resources' ||
      lower == 'human resource' ||
      lower == 'h.r.' ||
      lower == 'h.r') {
    return 'HR';
  }
  if (lower == 'admin' ||
      lower == 'administration' ||
      lower == 'administrative') {
    return 'Admin';
  }
  if (lower == 'accounting' || lower == 'finance' || lower == 'acctg') {
    return 'Accounting';
  }
  if (lower == 'accounting and inventory' || lower == 'accounting & inventory') {
    return 'Accounting & Inventory';
  }
  if (lower == 'marketing' || lower == 'mktg') {
    return 'Marketing';
  }
  if (lower == 'logistics' ||
      lower == 'warehouse & logistics' ||
      lower == 'logistics & warehouse') {
    return 'Logistics';
  }
  if (lower == 'motorpool' || lower == 'motor pool') {
    return 'Motorpool';
  }
  if (lower == 'inventory') {
    return 'Inventory';
  }
  if (lower == 'audit' || lower == 'internal audit') {
    return 'Audit';
  }
  if (lower == 'maintenance') {
    return 'Maintenance';
  }
  if (lower == 'operations' || lower == 'operation' || lower == 'ops') {
    return 'Operations';
  }
  if (lower == 'purchasing') {
    return 'Purchasing';
  }
  if (lower == 'customer service') {
    return 'Customer Service';
  }

  return clean.split(' ').map((word) {
    if (word.isEmpty) return '';
    return word[0].toUpperCase() + word.substring(1).toLowerCase();
  }).join(' ');
}

/// Helper to match an AdminRequestItem against a department filter string.
bool _matchesDepartment(AdminRequestItem item, String filter) {
  if (filter == 'all') return true;
  final itemDept = (item.departmentName ?? '').trim().toLowerCase();
  final filterDept = filter.trim().toLowerCase();
  if (itemDept == filterDept) return true;
  final itemCanon = _canonicalDepartmentName(item.departmentName ?? '').toLowerCase();
  final filterCanon = _canonicalDepartmentName(filter).toLowerCase();
  return itemCanon == filterCanon;
}

/// Helper to match an AdminRequestItem against a store filter string.
bool _matchesStore(AdminRequestItem item, String filter) {
  if (filter == 'all') return true;
  final itemStore = (item.storeName ?? '').trim().toLowerCase();
  final filterStore = filter.trim().toLowerCase();
  if (itemStore == filterStore) return true;
  if (itemStore.contains(',') || itemStore.contains('/')) {
    final parts = itemStore
        .split(RegExp(r'[,/]'))
        .map((s) => s.trim().toLowerCase())
        .where((s) => s.isNotEmpty);
    if (parts.contains(filterStore)) return true;
  }
  return false;
}

/// Helper to match an ESARF AdminRequestItem against a transaction type filter
/// (e.g. 'OT', 'UT', 'Offset', 'Use Offset', 'FIO', 'OB').
/// Strictly checks the transaction type(s) of the request, without checking total hours.
bool _matchesEsarfTransactionType(AdminRequestItem item, String filter) {
  if (filter == 'all') return true;
  final filterLower = filter.toLowerCase().trim();
  final types = _getEsarfTypes(item);

  for (final t in types) {
    if (t.toLowerCase().trim() == filterLower) return true;
  }

  return false;
}

const _defaultLeaveCategories = [
  'Vacation Leave',
  'Sick Leave',
  'Birthday Leave',
  'Emergency Leave',
  'Bereavement Leave',
  'Maternity Leave',
  'Paternity Leave',
  'Solo Parent Leave',
];

/// Normalizes leave category (e.g. 'Birthday Leave Grant' -> 'Birthday Leave').
String _canonicalLeaveCategory(String raw) {
  final clean = raw.trim();
  if (clean.isEmpty) return '';
  final lower = clean.toLowerCase();
  if (lower == 'birthday leave grant' || lower == 'birthday leave') {
    return 'Birthday Leave';
  }
  return clean;
}

/// Helper to match an AdminRequestItem against a leave category filter string.
bool _matchesLeaveCategory(AdminRequestItem item, String filter) {
  if (filter == 'all') return true;
  final filterCanon = _canonicalLeaveCategory(filter).toLowerCase();
  final itemCanon = _canonicalLeaveCategory(item.leaveCategory ?? '').toLowerCase();
  if (itemCanon.isNotEmpty && itemCanon == filterCanon) return true;
  if (itemCanon.isEmpty && item.requestTypeName.toLowerCase().contains(filterCanon)) {
    return true;
  }
  if (filterCanon == 'birthday leave' &&
      (item.isAutoApprovedBirthdayGrant ||
          item.requestTypeName.toLowerCase().contains('birthday'))) {
    return true;
  }
  return false;
}

// Ã¢â€â‚¬Ã¢â€â‚¬ Header Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

class RequestsHeader extends StatelessWidget {
  const RequestsHeader({
    this.onRefresh,
    this.requests = const [],
    this.stores,
    this.onOpenValidatedRequests,
    this.canEditApprovalAndProof = true,
    super.key,
  });

  final VoidCallback? onRefresh;
  final List<AdminRequestItem> requests;
  final List<StorePreview>? stores;
  final VoidCallback? onOpenValidatedRequests;
  final bool canEditApprovalAndProof;

  void _handleOpenValidated(BuildContext context) {
    if (onOpenValidatedRequests != null) {
      onOpenValidatedRequests!();
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (ctx) => _ValidatedRequestsScreen(
          initialCategory: AdminRequestCategory.esarf,
          allRequests: requests,
          stores: stores,
          onRefreshParent: onRefresh ?? () {},
          canEditApprovalAndProof: canEditApprovalAndProof,
        ),
      ),
    ).then((_) {
      if (onRefresh != null) onRefresh!();
    });
  }

  @override
  Widget build(BuildContext context) {
          final validatedCount = requests
              .where((r) => r.status.trim().toLowerCase() == 'validated')
              .length;

          return Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: HygColors.border),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 10,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.inbox_outlined,
                  color: HygColors.goldStrong,
                  size: 42,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Kicker('Admin Control Center'),
                      const SizedBox(height: 4),
                      Text(
                        'All Employee Requests',
                        style: HygTypography.pageTitle,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'View and monitor ESARF, Leave, and Perk requests across the organisation.',
                        style: HygTypography.body,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 14),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: HygColors.ink,
                    elevation: 0,
                    side: const BorderSide(color: Color(0xFFCBD5E1)),
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: () => _handleOpenValidated(context),
                  icon: const Icon(Icons.verified_outlined, size: 19, color: Color(0xFF059669)),
                  label: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('Validated Requests', style: TextStyle(fontWeight: FontWeight.w700)),
                      if (validatedCount > 0) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFFD1FAE5),
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Text(
                            '$validatedCount',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF065F46),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
          if (onRefresh != null) ...[
            const SizedBox(width: 10),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: HygColors.gold,
                foregroundColor: HygColors.ink,
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: onRefresh,
              icon: const Icon(Icons.refresh, size: 19, color: HygColors.ink),
              label: const Text('Refresh', style: TextStyle(fontWeight: FontWeight.w700)),
            ),
          ],
        ],
      ),
    );
  }
}

// Ã¢â€â‚¬Ã¢â€â‚¬ Tabbed Panel Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

class RequestsPanel extends StatefulWidget {
  const RequestsPanel({
    required this.requests,
    required this.isLoading,
    required this.error,
    required this.onRefresh,
    this.stores,
    this.onDeleteRequest,
    this.showDeleteAction = true,
    this.showReassignAction = true,
    this.showExcelExport = true,
    this.canEditApprovalAndProof = true,
    this.initialTabIndex = 0,
    super.key,
  });

  final List<AdminRequestItem> requests;
  final List<StorePreview>? stores;
  final bool isLoading;
  final String? error;
  final VoidCallback onRefresh;
  final Future<String> Function(String requestId, bool isPerk)? onDeleteRequest;
  final bool showDeleteAction;
  final bool showReassignAction;
  final bool showExcelExport;
  final bool canEditApprovalAndProof;
  final int initialTabIndex;

  @override
  State<RequestsPanel> createState() => _RequestsPanelState();
}

class _RequestsPanelState extends State<RequestsPanel>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  String _searchQuery = '';
  String _statusFilter = 'all';
  String _departmentFilter = 'all';
  String _storeFilter = 'all';
  String _txTypeFilter = 'all';
  String _leaveCategoryFilter = 'all';
  List<String> _loadedDepartments = [];
  List<StorePreview> _loadedStores = [];
  DateTime? _dateFrom;
  DateTime? _dateTo;
  bool _isRefreshingApprovers = false;
  int _currentPage = 1;
  static const int _pageSize = 20;

  static const _tabs = ['ESARF / Time', 'Leave', 'Travel Order', 'Perks'];

  @override
  void initState() {
    super.initState();
    final idx = (widget.initialTabIndex >= 0 && widget.initialTabIndex < _tabs.length)
        ? widget.initialTabIndex
        : 0;
    _tabController = TabController(length: _tabs.length, vsync: this, initialIndex: idx);
    _tabController.addListener(() => setState(() {
      _currentPage = 1;
    }));
    _loadDepartments();
    _loadStores();
  }

  Future<void> _loadDepartments() async {
    try {
      final list = await DepartmentDirectoryService.loadDepartments();
      if (mounted) {
        setState(() {
          _loadedDepartments = list
              .map((d) => d.name.trim())
              .where((n) => n.isNotEmpty)
              .toList();
        });
      }
    } catch (_) {}
  }

  Future<void> _loadStores() async {
    if (widget.stores != null && widget.stores!.isNotEmpty) {
      _loadedStores = widget.stores!;
      return;
    }
    try {
      final list = await StoreDirectoryService.loadStores();
      if (mounted) {
        setState(() {
          _loadedStores = list;
        });
      }
    } catch (_) {}
  }

  List<String> get _departmentOptions {
    final map = <String, String>{};
    for (final d in _loadedDepartments) {
      final canon = _canonicalDepartmentName(d);
      if (canon.isNotEmpty && canon != '-' && canon != '—') {
        map.putIfAbsent(canon.toLowerCase(), () => canon);
      }
    }
    for (final r in widget.requests) {
      final d = r.departmentName?.trim();
      if (d != null && d.isNotEmpty && d != '-' && d != '—') {
        final canon = _canonicalDepartmentName(d);
        if (canon.isNotEmpty && canon != '-' && canon != '—') {
          map.putIfAbsent(canon.toLowerCase(), () => canon);
        }
      }
    }
    final sorted = map.values.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return sorted;
  }

  List<String> get _storeOptions {
    final map = <String, String>{};
    for (final s in _loadedStores) {
      final name = s.name.trim();
      if (name.isNotEmpty && name != '-' && name != '—' && name.toLowerCase() != 'n/a') {
        map.putIfAbsent(name.toLowerCase(), () => name);
      }
    }
    for (final r in widget.requests) {
      final s = r.storeName?.trim();
      if (s != null && s.isNotEmpty && s != '-' && s != '—' && s.toLowerCase() != 'n/a') {
        map.putIfAbsent(s.toLowerCase(), () => s);
      }
    }
    final sorted = map.values.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return sorted;
  }

  List<String> get _leaveCategoryOptions {
    final map = <String, String>{};
    for (final c in _defaultLeaveCategories) {
      map[c.toLowerCase()] = c;
    }
    for (final r in widget.requests) {
      if (r.category == AdminRequestCategory.leave) {
        final rawCat = r.leaveCategory?.trim();
        if (rawCat != null && rawCat.isNotEmpty && rawCat != '-' && rawCat != '—') {
          final canon = _canonicalLeaveCategory(rawCat);
          if (canon.isNotEmpty) {
            map.putIfAbsent(canon.toLowerCase(), () => canon);
          }
        }
      }
    }
    final sorted = map.values.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return sorted;
  }

  @override
  void didUpdateWidget(RequestsPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.stores != oldWidget.stores && widget.stores != null && widget.stores!.isNotEmpty) {
      _loadedStores = widget.stores!;
    }
    if (widget.initialTabIndex != oldWidget.initialTabIndex &&
        widget.initialTabIndex >= 0 &&
        widget.initialTabIndex < _tabs.length &&
        _tabController.index != widget.initialTabIndex) {
      _tabController.animateTo(widget.initialTabIndex);
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  List<AdminRequestItem> _itemsForTab(int tabIndex) {
    final category = switch (tabIndex) {
      0 => AdminRequestCategory.esarf,
      1 => AdminRequestCategory.leave,
      2 => AdminRequestCategory.travelOrder,
      _ => AdminRequestCategory.perk,
    };

    var items = widget.requests
        .where((r) => r.category == category && r.status.trim().toLowerCase() != 'validated')
        .toList();

    if (_statusFilter != 'all') {
      items = items
          .where((r) {
            final rawStatus = r.status.trim().toLowerCase();
            final effectiveStatus = (rawStatus == 'validated' || rawStatus == 'rejected' || rawStatus == 'cancelled')
                ? rawStatus
                : (r.isAutoApprovedBirthdayGrant
                    ? 'approved'
                    : (r.isPreApprovedStatus
                        ? (r.hasAnyApprovedStep ? 'pre_approved' : 'pending')
                        : rawStatus));
            return effectiveStatus == _statusFilter;
          })
          .toList();
    }

    if (_dateFrom != null || _dateTo != null) {
      items = items.where((r) {
        if (r.submittedAt == null || r.submittedAt!.isEmpty) return false;
        try {
          final dt = DateTime.parse(r.submittedAt!).toUtc();
          final submitted = DateTime(dt.year, dt.month, dt.day);
          if (_dateFrom != null && submitted.isBefore(_dateFrom!)) return false;
          if (_dateTo != null && submitted.isAfter(_dateTo!)) return false;
          return true;
        } catch (_) {
          return false;
        }
      }).toList();
    }

    // Department filter applies to all tabs (ESARF / Time, Leave, Travel Order, Perks)
    if (_departmentFilter != 'all') {
      items = items.where((r) => _matchesDepartment(r, _departmentFilter)).toList();
    }

    // Store filter applies to all tabs (ESARF / Time, Leave, Travel Order, Perks)
    if (_storeFilter != 'all') {
      items = items.where((r) => _matchesStore(r, _storeFilter)).toList();
    }

    // ESARF / Time tab specific filter: Transaction Type
    if (tabIndex == 0) {
      if (_txTypeFilter != 'all') {
        items = items.where((r) => _matchesEsarfTransactionType(r, _txTypeFilter)).toList();
      }
    }

    // Leave tab specific filter: Leave Category
    if (tabIndex == 1) {
      if (_leaveCategoryFilter != 'all') {
        items = items.where((r) => _matchesLeaveCategory(r, _leaveCategoryFilter)).toList();
      }
    }

    // Search by Employee name, Employee No, or Travel Order No (on Travel tab)
    if (_searchQuery.trim().isNotEmpty) {
      final q = _searchQuery.trim().toLowerCase();
      items = items.where((r) {
        final matchesName = (r.employeeName ?? '').toLowerCase().contains(q);
        final matchesEmpNo = (r.employeeNo ?? '').toLowerCase().contains(q);
        final matchesToNo = r.category == AdminRequestCategory.travelOrder &&
            r.travelOrderNo.toLowerCase().contains(q);
        return matchesName || matchesEmpNo || matchesToNo;
      }).toList();
    }

    items.sort((a, b) {
      final da = a.submittedDateTime;
      final db = b.submittedDateTime;
      if (da == null && db == null) return 0;
      if (da == null) return 1;
      if (db == null) return -1;
      return db.compareTo(da);
    });

    return items;
  }

  int _countForTab(int tabIndex) {
    final category = switch (tabIndex) {
      0 => AdminRequestCategory.esarf,
      1 => AdminRequestCategory.leave,
      2 => AdminRequestCategory.travelOrder,
      _ => AdminRequestCategory.perk,
    };
    return widget.requests
        .where((r) => r.category == category && r.status.trim().toLowerCase() != 'validated')
        .length;
  }

  // Ã¢â€â‚¬Ã¢â€â‚¬ Action helpers Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

  bool _isPerk(AdminRequestItem item) =>
      item.category == AdminRequestCategory.perk;

  Future<void> _validateRequest(AdminRequestItem item) async {
    final ok = await performValidation(context, item);
    if (ok && mounted) {
      widget.onRefresh();
    }
  }

  static Future<bool> performValidation(BuildContext context, AdminRequestItem item) async {
    if (item.category == AdminRequestCategory.leave) {
      return await _validateLeave(context, item);
    } else if (item.category == AdminRequestCategory.esarf) {
      return await _validateEsarf(context, item);
    } else if (item.category == AdminRequestCategory.travelOrder) {
      return await _validateTravelOrder(context, item);
    } else if (item.category == AdminRequestCategory.perk) {
      return await _validatePerk(context, item);
    }
    return false;
  }

  static Future<bool> _validateTravelOrder(BuildContext context, AdminRequestItem item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Validate Travel Order'),
        content: Text('Are you sure you want to validate Travel Order request for ${item.employeeName ?? "this employee"}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              await AdminRequestsService.updateRequestStatus(
                requestId: item.requestId,
                isPerk: false,
                newStatus: 'validated',
              );
              if (ctx.mounted) Navigator.of(ctx).pop(true);
            },
            child: const Text('Validate'),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Travel order request validated successfully!'),
          backgroundColor: Color(0xFF059669),
        ),
      );
      return true;
    }
    return false;
  }

  static Future<bool> _validateLeave(BuildContext context, AdminRequestItem item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => _ValidateLeaveDialogContent(
        item: item,
        onConfirm: (paid, unpaid) async {
          await AdminRequestsService.validateLeaveRequest(
            requestId: item.requestId,
            newPaidDays: paid,
            newUnpaidDays: unpaid,
            oldPaidDays: item.paidDays ?? (item.isAutoApprovedBirthdayGrant ? 1.0 : 0.0),
            userProfileId: item.userProfileId,
          );
        },
      ),
    );
    if (confirmed == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Leave request validated and credits adjusted successfully!'),
          backgroundColor: Color(0xFF059669),
        ),
      );
      return true;
    }
    return false;
  }

  static Future<bool> _validateEsarf(BuildContext context, AdminRequestItem item) async {
    final isValidated = item.status.trim().toLowerCase() == 'validated';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => _ValidateEsarfDialogContent(
        item: item,
        onConfirm: (newTotalHours, newReason) async {
          await AdminRequestsService.validateEsarfRequest(
            requestId: item.requestId,
            newTotalHours: newTotalHours ?? item.totalHours ?? 0.0,
            oldTotalHours: item.totalHours ?? 0.0,
            newReason: newReason,
            userProfileId: item.userProfileId,
          );
        },
      ),
    );
    if (confirmed == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isValidated
                ? 'ESARF request re-validated and hours adjusted successfully!'
                : 'ESARF request validated and hours adjusted successfully!',
          ),
          backgroundColor: const Color(0xFF059669),
        ),
      );
      return true;
    }
    return false;
  }

  static Future<bool> _validatePerk(BuildContext context, AdminRequestItem item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => _ValidatePerkDialogContent(
        item: item,
        onConfirm: () async {
          await AdminRequestsService.updateRequestStatus(
            requestId: item.requestId,
            isPerk: true,
            newStatus: 'validated',
          );
        },
      ),
    );
    if (confirmed == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Perk request validated successfully!'),
          backgroundColor: Color(0xFF059669),
        ),
      );
      return true;
    }
    return false;
  }

  Future<void> _openReassignApproverDialog(
    AdminRequestItem item, {
    String? stepId,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => _ReassignApproverDialog(
        item: item,
        stepId: stepId,
      ),
    );
    if (result == true) {
      widget.onRefresh();
    }
  }

  Future<void> _confirmDelete(AdminRequestItem item) async {

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => Dialog(
        insetPadding: const EdgeInsets.all(28),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        backgroundColor: Colors.white,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 54,
                      height: 54,
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFF1F2),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: const Icon(
                        Icons.warning_amber_rounded,
                        color: Color(0xFFF97316),
                        size: 34,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Delete request?',
                            style: TextStyle(
                              color: HygColors.ink,
                              fontSize: 18,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            'This action cannot be undone.',
                            style: HygTypography.body.copyWith(
                              color: const Color(0xFF475569),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 12),
                          RichText(
                            text: TextSpan(
                              style: HygTypography.body.copyWith(
                                color: HygColors.ink,
                              ),
                              children: [
                                const TextSpan(
                                  text: 'Are you sure you want to delete the request from ',
                                ),
                                TextSpan(
                                  text: '"${item.employeeName ?? 'Unknown'}"',
                                  style: const TextStyle(
                                    color: Color(0xFFDC2626),
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                                const TextSpan(text: '?'),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1F5F9),
                    border: Border.all(color: const Color(0xFFDCE7F3)),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          color: const Color(0xFFDBEAFE),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: const Icon(
                          Icons.info_outline,
                          color: Color(0xFF2563EB),
                          size: 16,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _getDisplayTransactionType(item),
                          style: HygTypography.body.copyWith(
                            color: const Color(0xFF475569),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                const Text(
                  'What happens next?',
                  style: TextStyle(
                    color: HygColors.ink,
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0,
                  ),
                ),
                const SizedBox(height: 10),
                const _DeleteBullet(
                  'The request and its details will be permanently removed.',
                ),
                const SizedBox(height: 7),
                const _DeleteBullet(
                  'Employee profiles and history remain unchanged.',
                ),
                const SizedBox(height: 7),
                const _DeleteBullet(
                  'Approval records linked to this request will also be deleted.',
                ),
                const SizedBox(height: 20),
                Align(
                  alignment: Alignment.centerRight,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 102,
                        height: 40,
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFF475569),
                            side: const BorderSide(color: HygColors.border),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          onPressed: () => Navigator.of(ctx).pop(false),
                          child: const Text('Cancel'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      SizedBox(
                        width: 184,
                        height: 40,
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFFDC2626),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          onPressed: () => Navigator.of(ctx).pop(true),
                          icon: const Icon(Icons.delete_outline, size: 16),
                          label: const Text(
                            'Delete Request',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (confirmed != true) return;

    final msg = widget.onDeleteRequest != null
        ? await widget.onDeleteRequest!(item.requestId, _isPerk(item))
        : 'Delete not configured.';

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor:
          msg.toLowerCase().contains('fail') ? const Color(0xFFB91C1C) : null,
      duration: const Duration(seconds: 3),
    ));
    widget.onRefresh();
  }

  Future<void> _refreshAssignedApprovers() async {
    setState(() => _isRefreshingApprovers = true);
    try {
      final msg = await AdminRequestsService.refreshAssignedApprovers();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(msg),
        backgroundColor:
            msg.toLowerCase().contains('fail') ? const Color(0xFFB91C1C) : const Color(0xFF166534),
        duration: const Duration(seconds: 4),
      ));
      widget.onRefresh();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Failed to refresh approver assignments: $e'),
        backgroundColor: const Color(0xFFB91C1C),
        duration: const Duration(seconds: 4),
      ));
    } finally {
      if (mounted) {
        setState(() => _isRefreshingApprovers = false);
      }
    }
  }

  // Ã¢â€â‚¬Ã¢â€â‚¬ Excel export Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

  Future<void> _downloadExcel() async {
    final tabIndex = _tabController.index;
    final items = _itemsForTab(tabIndex);
    final tabLabel = _tabs[tabIndex];
    await exportRequestsToExcel(
      context: context,
      tabIndex: tabIndex,
      items: items,
      tabLabel: tabLabel,
      dateFrom: _dateFrom,
      dateTo: _dateTo,
      filePrefix: 'Requests',
    );
  }

  static Future<void> exportRequestsToExcel({
    required BuildContext context,
    required int tabIndex,
    required List<AdminRequestItem> items,
    required String tabLabel,
    DateTime? dateFrom,
    DateTime? dateTo,
    String filePrefix = 'Requests',
  }) async {
    if (items.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No data to export for the current filters.'),
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }

    final now = DateTime.now();
    final dateTag =
        '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';
    final defaultFileName =
        '${filePrefix}_${tabLabel.replaceAll(RegExp(r'[^A-Za-z0-9]'), '_')}_$dateTag.xlsx';

    // Rename sheet to tab name (sanitized to meet Excel worksheet name constraints)
    String sanitizedSheetName = tabLabel.replaceAll(RegExp(r'[\\/?*\[\]:]'), '_');
    if (sanitizedSheetName.length > 31) {
      sanitizedSheetName = sanitizedSheetName.substring(0, 31);
    }

    // Ã¢â€â‚¬Ã¢â€â‚¬ build workbook Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬
    final excel = Excel.createExcel();
    final sheet = excel.getDefaultSheet()!;
    excel.rename(sheet, sanitizedSheetName);
    final sheetObj = excel.sheets[sanitizedSheetName]!;

    // Styles
    final stripeBg = ExcelColor.fromHexString('#F8FAFC');

    // Header styling: Sleek dark navy matching HygColors.ink
    final headerStyle = CellStyle(
      bold: true,
      fontColorHex: ExcelColor.white,
      backgroundColorHex: ExcelColor.fromHexString('#071426'),
      fontFamily: 'Segoe UI',
      fontSize: 11,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );

    // Standard alignments (Segoe UI for premium feel)
    final dataStyleLeft = CellStyle(
      fontFamily: 'Segoe UI',
      fontSize: 10,
      fontColorHex: ExcelColor.fromHexString('#1E293B'),
      horizontalAlign: HorizontalAlign.Left,
      verticalAlign: VerticalAlign.Center,
    );
    final dataStyleLeftStripe = CellStyle(
      fontFamily: 'Segoe UI',
      fontSize: 10,
      fontColorHex: ExcelColor.fromHexString('#1E293B'),
      backgroundColorHex: stripeBg,
      horizontalAlign: HorizontalAlign.Left,
      verticalAlign: VerticalAlign.Center,
    );

    final dataStyleCenter = CellStyle(
      fontFamily: 'Segoe UI',
      fontSize: 10,
      fontColorHex: ExcelColor.fromHexString('#1E293B'),
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final dataStyleCenterStripe = CellStyle(
      fontFamily: 'Segoe UI',
      fontSize: 10,
      fontColorHex: ExcelColor.fromHexString('#1E293B'),
      backgroundColorHex: stripeBg,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );

    final dataStyleRight = CellStyle(
      fontFamily: 'Segoe UI',
      fontSize: 10,
      fontColorHex: ExcelColor.fromHexString('#1E293B'),
      horizontalAlign: HorizontalAlign.Right,
      verticalAlign: VerticalAlign.Center,
    );
    final dataStyleRightStripe = CellStyle(
      fontFamily: 'Segoe UI',
      fontSize: 10,
      fontColorHex: ExcelColor.fromHexString('#1E293B'),
      backgroundColorHex: stripeBg,
      horizontalAlign: HorizontalAlign.Right,
      verticalAlign: VerticalAlign.Center,
    );

    // Numeric formats
    final dataStyleDecimal = dataStyleRight.copyWith(numberFormat: NumFormat.standard_2);
    final dataStyleDecimalStripe = dataStyleRightStripe.copyWith(numberFormat: NumFormat.standard_2);

    final dataStyleCurrency = dataStyleRight.copyWith(numberFormat: NumFormat.standard_4);
    final dataStyleCurrencyStripe = dataStyleRightStripe.copyWith(numberFormat: NumFormat.standard_4);

    final dataStyleInteger = dataStyleRight.copyWith(numberFormat: NumFormat.standard_3);
    final dataStyleIntegerStripe = dataStyleRightStripe.copyWith(numberFormat: NumFormat.standard_3);

    // Bold numeric formats
    final dataStyleDecimalBold = dataStyleRight.copyWith(boldVal: true, numberFormat: NumFormat.standard_2);
    final dataStyleDecimalStripeBold = dataStyleRightStripe.copyWith(boldVal: true, numberFormat: NumFormat.standard_2);

    final dataStyleCurrencyBold = dataStyleRight.copyWith(boldVal: true, numberFormat: NumFormat.standard_4);
    final dataStyleCurrencyStripeBold = dataStyleRightStripe.copyWith(boldVal: true, numberFormat: NumFormat.standard_4);

    // Status styles: soft background colors with dark text
    final approvedStyle = CellStyle(
      fontFamily: 'Segoe UI',
      fontSize: 10,
      bold: true,
      fontColorHex: ExcelColor.fromHexString('#166534'),
      backgroundColorHex: ExcelColor.fromHexString('#DCFCE7'),
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final approvedStyleStripe = CellStyle(
      fontFamily: 'Segoe UI',
      fontSize: 10,
      bold: true,
      fontColorHex: ExcelColor.fromHexString('#166534'),
      backgroundColorHex: ExcelColor.fromHexString('#D1FAE5'),
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );

    final pendingStyle = CellStyle(
      fontFamily: 'Segoe UI',
      fontSize: 10,
      bold: true,
      fontColorHex: ExcelColor.fromHexString('#9A3412'),
      backgroundColorHex: ExcelColor.fromHexString('#FEF3C7'),
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final pendingStyleStripe = CellStyle(
      fontFamily: 'Segoe UI',
      fontSize: 10,
      bold: true,
      fontColorHex: ExcelColor.fromHexString('#9A3412'),
      backgroundColorHex: ExcelColor.fromHexString('#FDE68A'),
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );

    final rejectedStyle = CellStyle(
      fontFamily: 'Segoe UI',
      fontSize: 10,
      bold: true,
      fontColorHex: ExcelColor.fromHexString('#991B1B'),
      backgroundColorHex: ExcelColor.fromHexString('#FEE2E2'),
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final rejectedStyleStripe = CellStyle(
      fontFamily: 'Segoe UI',
      fontSize: 10,
      bold: true,
      fontColorHex: ExcelColor.fromHexString('#991B1B'),
      backgroundColorHex: ExcelColor.fromHexString('#FCA5A5'),
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );

    final defaultStatusStyle = CellStyle(
      fontFamily: 'Segoe UI',
      fontSize: 10,
      bold: true,
      fontColorHex: ExcelColor.fromHexString('#374151'),
      backgroundColorHex: ExcelColor.fromHexString('#F3F4F6'),
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final defaultStatusStyleStripe = CellStyle(
      fontFamily: 'Segoe UI',
      fontSize: 10,
      bold: true,
      fontColorHex: ExcelColor.fromHexString('#374151'),
      backgroundColorHex: ExcelColor.fromHexString('#E5E7EB'),
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );

    CellStyle getStatusStyle(String status, bool isStripe) {
      final s = status.toLowerCase();
      if (s.contains('approved')) {
        return isStripe ? approvedStyleStripe : approvedStyle;
      } else if (s.contains('pending') || s.contains('needs review')) {
        return isStripe ? pendingStyleStripe : pendingStyle;
      } else if (s.contains('rejected')) {
        return isStripe ? rejectedStyleStripe : rejectedStyle;
      } else {
        return isStripe ? defaultStatusStyleStripe : defaultStatusStyle;
      }
    }

    String getStatusWithEmoji(String status) {
      final s = status.toLowerCase();
      if (s.contains('approved')) {
        return 'Ã°Å¸Å¸Â¢ Approved';
      } else if (s.contains('pending') || s.contains('needs review')) {
        return 'Ã°Å¸Å¸Â¡ Pending';
      } else if (s.contains('rejected')) {
        return 'Ã°Å¸â€Â´ Rejected';
      } else if (s.contains('cancelled') || s.contains('canceled')) {
        return 'Ã¢Å¡Âª Cancelled';
      } else {
        return 'Ã¢Å¡Âª $status';
      }
    }

    // Column headers by category (Reason is removed, it will be a sub-row)
    final List<String> headers;
    switch (tabIndex) {
      case 0: // ESARF
        headers = [
          'Employee No', 'Employee Name', 'Department', 'Store',
          'Request Type', 'Status', 'Date', 'Time From', 'Time To',
          'Total Hours', 'Submitted',
        ];
        break;
      case 1: // Leave
        headers = [
          'Employee No', 'Employee Name', 'Department', 'Store',
          'Leave Type', 'Leave Category', 'Leave Credits', 'Date', 'Total Days',
          'Paid Days', 'Unpaid Days', 'Status', 'Submitted',
        ];
        break;
      case 2: // Travel Order
        headers = [
          'Travel Order No', 'Employee No', 'Employee Name', 'Department', 'Store',
          'Departure Date', 'Departure Time', 'Return Date', 'Return Time',
          'Purpose / Itinerary', 'Status', 'Submitted',
        ];
        break;
      default: // Perk
        headers = [
          'Employee No', 'Employee Name', 'Department', 'Store',
          'Product', 'Quantity', 'Amount', 'Discount', 'Final Amount',
          'Benefit', 'Status', 'Submitted',
        ];
    }

    // Local helper to style and merge a range of cells
    void styleRange({
      required int startCol,
      required int startRow,
      required int endCol,
      required int endRow,
      required CellStyle cellStyle,
      bool merge = false,
      CellValue? value,
    }) {
      for (int r = startRow; r <= endRow; r++) {
        for (int c = startCol; c <= endCol; c++) {
          excel.updateCell(
            sanitizedSheetName,
            CellIndex.indexByColumnRow(columnIndex: c, rowIndex: r),
            (r == startRow && c == startCol) ? (value ?? TextCellValue('')) : TextCellValue(''),
            cellStyle: cellStyle,
          );
        }
      }
      if (merge && (startCol != endCol || startRow != endRow)) {
        excel.merge(
          sanitizedSheetName,
          CellIndex.indexByColumnRow(columnIndex: startCol, rowIndex: startRow),
          CellIndex.indexByColumnRow(columnIndex: endCol, rowIndex: endRow),
        );
      }
    }

    // Helper functions for date formatting
    String formatDateStr(DateTime dt) {
      final months = [
        'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
        'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
      ];
      return '${months[dt.month - 1]} ${dt.day}, ${dt.year}';
    }

    String getDateSubtitle(DateTime dt) {
      if (dateFrom != null && dateTo != null) {
        return '${formatDateStr(dateFrom)} - ${formatDateStr(dateTo)}';
      } else if (dateFrom != null) {
        return 'From ${formatDateStr(dateFrom)} onwards';
      } else if (dateTo != null) {
        return 'Until ${formatDateStr(dateTo)}';
      } else {
        // Current month date range as default
        final start = DateTime(dt.year, dt.month, 1);
        final end = DateTime(dt.year, dt.month + 1, 0);
        return '${formatDateStr(start)} - ${formatDateStr(end)}';
      }
    }

    String formatRange(String? from, String? to) {
      if ((from == null || from.isEmpty) && (to == null || to.isEmpty)) return '';
      if (from != null && from.isNotEmpty && to != null && to.isNotEmpty) {
        if (from == to) return from;
        return '$from - $to';
      }
      final val = (from != null && from.isNotEmpty) ? from : to;
      return val ?? '';
    }

    String format12HourTime(String? timeStr) {
      if (timeStr == null || timeStr.trim().isEmpty) return '';
      try {
        final parts = timeStr.trim().split(':');
        if (parts.isEmpty) return timeStr;
        int hour = int.parse(parts[0]);
        int minute = parts.length > 1 ? int.parse(parts[1]) : 0;
        
        String period = 'AM';
        if (hour >= 12) {
          period = 'PM';
          if (hour > 12) {
            hour -= 12;
          }
        } else if (hour == 0) {
          hour = 12;
        }
        
        final minStr = minute.toString().padLeft(2, '0');
        return '$hour:$minStr $period';
      } catch (_) {
        return timeStr;
      }
    }

    // Ã¢â€â‚¬Ã¢â€â‚¬ 1. Write Title Block (Rows 0 & 1) Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬
    final titleStyle = CellStyle(
      fontFamily: 'Segoe UI',
      fontSize: 16,
      bold: true,
      fontColorHex: ExcelColor.white,
      backgroundColorHex: ExcelColor.fromHexString('#071426'),
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );

    final subtitleStyle = CellStyle(
      fontFamily: 'Segoe UI',
      fontSize: 11,
      bold: true,
      fontColorHex: ExcelColor.fromHexString('#E2B93B'), // Elegant gold
      backgroundColorHex: ExcelColor.fromHexString('#071426'),
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );

    styleRange(
      startCol: 0,
      startRow: 0,
      endCol: headers.length - 1,
      endRow: 0,
      cellStyle: titleStyle,
      merge: true,
      value: TextCellValue(tabIndex == 0
          ? 'EMPLOYEE SALARY ADJUSTMENT REQUEST FORM (ESARF)'
          : (tabIndex == 1
              ? 'EMPLOYEE LEAVE REQUESTS'
              : (tabIndex == 2
                  ? 'OFFICIAL TRAVEL ORDERS'
                  : 'EMPLOYEE PERKS & DISCOUNTS'))),
    );
    sheetObj.setRowHeight(0, 35.0);

    styleRange(
      startCol: 0,
      startRow: 1,
      endCol: headers.length - 1,
      endRow: 1,
      cellStyle: subtitleStyle,
      merge: true,
      value: TextCellValue(getDateSubtitle(now)),
    );
    sheetObj.setRowHeight(1, 24.0);

    // Empty Spacer Row 2
    sheetObj.setRowHeight(2, 15.0);

    // Ã¢â€â‚¬Ã¢â€â‚¬ 4. Write Table Headers (Row 3) Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬
    for (var c = 0; c < headers.length; c++) {
      excel.updateCell(
        sanitizedSheetName,
        CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 3),
        TextCellValue(headers[c]),
        cellStyle: headerStyle,
      );
    }
    sheetObj.setRowHeight(3, 22.0);

    // Helper to extract values
    List<CellValue?> getRowValues(int tIndex, AdminRequestItem item) {
      switch (tIndex) {
        case 0: // ESARF
          final dateFromStr = _formatDateString(item.dateFrom);
          final dateToStr = _formatDateString(item.dateTo);
          final dateRange = formatRange(dateFromStr, dateToStr);
          // Format times for Excel export
          final timeFromStr = _format12HourTime(item.timeFrom);
          final timeToStr = _format12HourTime(item.timeTo);
          return [
            item.employeeNo != null ? TextCellValue(item.employeeNo!) : null,
            item.employeeName != null ? TextCellValue(item.employeeName!) : null,
            item.departmentName != null ? TextCellValue(item.departmentName!) : null,
            item.storeName != null ? TextCellValue(item.storeName!) : null,
            // Export abbreviated ESARF transaction type (OT, OB, FIO, CS, etc.)
            TextCellValue(
              _formatEsarfTransactionAbbr(
                (item.transactionType != null && item.transactionType!.isNotEmpty)
                    ? item.transactionType!
                    : item.requestTypeName,
              ),
            ),
            TextCellValue(item.statusLabel),
            TextCellValue(dateRange),
            // Export Time From and Time To in separate Excel columns
            TextCellValue(timeFromStr.isNotEmpty ? timeFromStr : 'Ã¢â‚¬â€'),
            TextCellValue(timeToStr.isNotEmpty ? timeToStr : 'Ã¢â‚¬â€'),
            item.totalHours != null ? DoubleCellValue(item.totalHours!) : null,
            item.submittedAt != null ? TextCellValue(_formatDateString(item.submittedAt, includeTime: true)!) : null,
          ];
        case 1: // Leave
          final dateRange = formatRange(_formatDateString(item.startDate), _formatDateString(item.endDate));
          final leaveTypeDisplay = (item.leaveType?.trim().toLowerCase() == 'both' || item.leaveType?.trim().toLowerCase() == 'with and without pay')
              ? 'Both (${_formatDaysNum(item.paidDays)} Paid, ${_formatDaysNum(item.unpaidDays)} Unpaid)'
              : (item.leaveType ?? 'Ã¢â‚¬â€');
          return [
            item.employeeNo != null ? TextCellValue(item.employeeNo!) : null,
            item.employeeName != null ? TextCellValue(item.employeeName!) : null,
            item.departmentName != null ? TextCellValue(item.departmentName!) : null,
            item.storeName != null ? TextCellValue(item.storeName!) : null,
            TextCellValue(leaveTypeDisplay),
            item.leaveCategory != null ? TextCellValue(item.leaveCategory!) : null,
            item.leaveCredits != null ? DoubleCellValue(item.leaveCredits!) : null,
            TextCellValue(dateRange),
            item.totalDays != null ? DoubleCellValue(item.totalDays!) : null,
            item.paidDays != null ? DoubleCellValue(item.paidDays!) : null,
            item.unpaidDays != null ? DoubleCellValue(item.unpaidDays!) : null,
            TextCellValue(item.statusLabel),
            item.submittedAt != null ? TextCellValue(_formatDateString(item.submittedAt, includeTime: true)!) : null,
          ];
        case 2: // Travel Order
          final depDate = _formatDateString(item.dateFrom ?? item.startDate);
          final depTime = _format12HourTime(item.timeFrom);
          final retDate = _formatDateString(item.dateTo ?? item.endDate);
          final retTime = _format12HourTime(item.timeTo);
          return [
            TextCellValue(item.travelOrderNo),
            item.employeeNo != null ? TextCellValue(item.employeeNo!) : null,
            item.employeeName != null ? TextCellValue(item.employeeName!) : null,
            item.departmentName != null ? TextCellValue(item.departmentName!) : null,
            item.storeName != null ? TextCellValue(item.storeName!) : null,
            TextCellValue(depDate ?? '—'),
            TextCellValue(depTime.isNotEmpty ? depTime : '—'),
            TextCellValue(retDate ?? '—'),
            TextCellValue(retTime.isNotEmpty ? retTime : '—'),
            item.reason != null ? TextCellValue(item.reason!) : null,
            TextCellValue(item.statusLabel),
            item.submittedAt != null ? TextCellValue(_formatDateString(item.submittedAt, includeTime: true)!) : null,
          ];
        default: // Perk
          return [
            item.employeeNo != null ? TextCellValue(item.employeeNo!) : null,
            item.employeeName != null ? TextCellValue(item.employeeName!) : null,
            item.departmentName != null ? TextCellValue(item.departmentName!) : null,
            item.storeName != null ? TextCellValue(item.storeName!) : null,
            item.perkProductName != null ? TextCellValue(item.perkProductName!) : null,
            item.perkQuantity != null ? IntCellValue(item.perkQuantity!) : null,
            item.perkAmount != null ? DoubleCellValue(item.perkAmount!) : null,
            item.perkDiscountAmount != null ? DoubleCellValue(item.perkDiscountAmount!) : null,
            item.perkFinalAmount != null ? DoubleCellValue(item.perkFinalAmount!) : null,
            item.perkBenefit != null ? TextCellValue(item.perkBenefit!) : null,
            TextCellValue(item.statusLabel),
            item.submittedAt != null ? TextCellValue(_formatDateString(item.submittedAt, includeTime: true)!) : null,
          ];
      }
    }

    final centerCols = {'Travel Order No', 'Employee No', 'Status', 'Date', 'Time', 'Departure Date', 'Departure Time', 'Return Date', 'Return Time', 'Submitted'};
    final currencyCols = {'Amount', 'Discount', 'Final Amount'};
    final decimalCols = {'Total Hours', 'Total Days', 'Paid Days', 'Unpaid Days', 'Leave Credits'};
    final integerCols = {'Quantity'};

    // ————————————————————————————————————————————————————————————————————————
    int currentRow = 4;
    for (var r = 0; r < items.length; r++) {
      final item = items[r];
      final isStripe = r % 2 == 1;
      final values = getRowValues(tabIndex, item);

      // A. Write Main Request Row
      for (var c = 0; c < values.length; c++) {
        final colName = headers[c];
        
        CellStyle cellStyle;
        if (colName == 'Status') {
          cellStyle = getStatusStyle(item.statusLabel, isStripe);
        } else if (colName == 'Total Hours' || colName == 'Total Days') {
          cellStyle = isStripe ? dataStyleDecimalStripeBold : dataStyleDecimalBold;
        } else if (colName == 'Final Amount') {
          cellStyle = isStripe ? dataStyleCurrencyStripeBold : dataStyleCurrencyBold;
        } else if (currencyCols.contains(colName)) {
          cellStyle = isStripe ? dataStyleCurrencyStripe : dataStyleCurrency;
        } else if (decimalCols.contains(colName)) {
          cellStyle = isStripe ? dataStyleDecimalStripe : dataStyleDecimal;
        } else if (integerCols.contains(colName)) {
          cellStyle = isStripe ? dataStyleIntegerStripe : dataStyleInteger;
        } else if (centerCols.contains(colName)) {
          cellStyle = isStripe ? dataStyleCenterStripe : dataStyleCenter;
        } else {
          cellStyle = isStripe ? dataStyleLeftStripe : dataStyleLeft;
        }

        CellValue cellValue = values[c] ?? TextCellValue('');
        if (colName == 'Status') {
          cellValue = TextCellValue(getStatusWithEmoji(item.statusLabel));
        }

        excel.updateCell(
          sanitizedSheetName,
          CellIndex.indexByColumnRow(columnIndex: c, rowIndex: currentRow),
          cellValue,
          cellStyle: cellStyle,
        );
      }
      sheetObj.setRowHeight(currentRow, 20.0);
      currentRow++;

      // B. Write Detail Reason Row
      final reasonBg = isStripe ? stripeBg : ExcelColor.white;
      final reasonStyle = CellStyle(
        fontFamily: 'Segoe UI',
        fontSize: 9,
        italic: true,
        fontColorHex: ExcelColor.fromHexString('#64748B'),
        backgroundColorHex: reasonBg,
        horizontalAlign: HorizontalAlign.Left,
        verticalAlign: VerticalAlign.Center,
      );

      final String reasonVal = item.reason != null && item.reason!.isNotEmpty
          ? 'Reason: ${item.reason}'
          : 'Reason: No reason provided';

      styleRange(
        startCol: 0,
        startRow: currentRow,
        endCol: headers.length - 1,
        endRow: currentRow,
        cellStyle: reasonStyle,
        merge: true,
        value: TextCellValue(reasonVal),
      );
      sheetObj.setRowHeight(currentRow, 18.0);
      currentRow++;
    }

    // ————————————————————————————————————————————————————————————————————————
    final maxColWidths = List<int>.generate(headers.length, (c) => headers[c].length + 4);

    for (var r = 0; r < items.length; r++) {
      final item = items[r];
      final values = getRowValues(tabIndex, item);
      for (var c = 0; c < values.length; c++) {
        final colName = headers[c];
        String valStr = '';
        if (colName == 'Status') {
          valStr = getStatusWithEmoji(item.statusLabel);
        } else {
          valStr = values[c]?.toString() ?? '';
        }
        final valLen = valStr.length;
        if (valLen + 3 > maxColWidths[c]) {
          maxColWidths[c] = valLen + 3;
        }
      }
    }

    for (var c = 0; c < headers.length; c++) {
      double width = maxColWidths[c].toDouble();
      if (width < 12.0) width = 12.0;
      if (width > 45.0) width = 45.0; // clamp overly long text to keep layout neat
      sheetObj.setColumnWidth(c, width);
    }

    final encodedBytes = excel.encode();
    if (encodedBytes == null) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Failed to generate Excel file.'),
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }
    
    // Post-process ZIP bytes to remove unused drawing definitions and prevent corruption warning in MS Excel
    final fixedBytesList = _postProcessExcelBytes(encodedBytes);
    final fileBytes = Uint8List.fromList(fixedBytesList);

    // Ã¢â€â‚¬Ã¢â€â‚¬ save via file picker Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬
    final savePath = await FilePicker.saveFile(
      dialogTitle: 'Save Excel file',
      fileName: defaultFileName,
      type: FileType.custom,
      allowedExtensions: ['xlsx'],
      bytes: fileBytes,
    );

    if (!context.mounted) return;
    if (savePath == null) return; // user cancelled

    try {
      // On desktop, bytes are already written by file_picker.
      // Verify the file exists.
      final fileExists = await File(savePath).exists();
      if (!fileExists) {
        await File(savePath).writeAsBytes(fileBytes);
      }
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Saved to: $savePath'),
          backgroundColor: const Color(0xFF166534),
          duration: const Duration(seconds: 10),
          action: SnackBarAction(
            label: 'Open folder',
            textColor: Colors.white,
            onPressed: () {
              Process.run('explorer', ['/select,', savePath]);
            },
          ),
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Save failed: $e'),
          backgroundColor: const Color(0xFFB91C1C),
          duration: const Duration(seconds: 3),
        ),
      );
    }
  }


  static List<int> _postProcessExcelBytes(List<int> encodedBytes) {
    try {
      final archive = ZipDecoder().decodeBytes(encodedBytes);
      final outArchive = Archive();
      
      for (final file in archive.files) {
        if (file.name == '[Content_Types].xml') {
          final contentBytes = file.content as List<int>;
          final xmlContent = utf8.decode(contentBytes);
          final fixedXml = xmlContent.replaceAll(
            RegExp(r'<Override[^>]*drawing1\.xml[^>]*/>'),
            '',
          );
          final fixedBytes = utf8.encode(fixedXml);
          outArchive.addFile(ArchiveFile(file.name, fixedBytes.length, fixedBytes));
        } else if (file.name.startsWith('xl/worksheets/_rels/') ||
                   file.name.startsWith('xl/drawings/')) {
          continue;
        } else {
          outArchive.addFile(file);
        }
      }
      
      final fixed = ZipEncoder().encode(outArchive);
      return fixed ?? encodedBytes;
    } catch (_) {
      return encodedBytes;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.isLoading) {
      return const _RequestsLoadingCard();
    }

    if (widget.error != null) {
      return _RequestsErrorCard(
        message: widget.error!,
        onRetry: widget.onRefresh,
      );
    }

    final tabIndex = _tabController.index;
    final allFilteredItems = _itemsForTab(tabIndex);
    final totalItems = allFilteredItems.length;
    final totalPages = (totalItems / _pageSize).ceil();
    final effectiveTotalPages = totalPages == 0 ? 1 : totalPages;
    final safePage = _currentPage.clamp(1, effectiveTotalPages);
    if (_currentPage != safePage) {
      _currentPage = safePage;
    }
    final startIndex = (safePage - 1) * _pageSize;
    final endIndex = (startIndex + _pageSize > totalItems) ? totalItems : (startIndex + _pageSize);
    final paginatedItems = (startIndex < totalItems)
        ? allFilteredItems.sublist(startIndex, endIndex)
        : <AdminRequestItem>[];

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: HygColors.border),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 0),
            child: Row(
              children: [
                Expanded(
                  child: Container(
                    height: 44,
                    decoration: BoxDecoration(
                      color: HygColors.background,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: TabBar(
                      controller: _tabController,
                      indicator: BoxDecoration(
                        color: HygColors.gold,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      indicatorSize: TabBarIndicatorSize.tab,
                      dividerColor: Colors.transparent,
                      labelColor: HygColors.ink,
                      unselectedLabelColor: HygColors.muted,
                      labelStyle: HygTypography.tableHeader.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                      unselectedLabelStyle: HygTypography.tableHeader.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                      tabs: [
                        for (int i = 0; i < _tabs.length; i++)
                          Tab(
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(_tabs[i]),
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _tabController.index == i
                                        ? HygColors.ink.withValues(alpha: 0.12)
                                        : const Color(0xFFE2E8F0),
                                    borderRadius: BorderRadius.circular(99),
                                  ),
                                  child: Text(
                                    '${_countForTab(i)}',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: _tabController.index == i
                                          ? HygColors.ink
                                          : HygColors.muted,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 0),
            child: Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 38,
                    child: TextField(
                      onChanged: (v) => setState(() { _searchQuery = v; _currentPage = 1; }),
                      style: HygTypography.input.copyWith(fontSize: 13),
                      decoration: InputDecoration(
                        hintText: 'Search employee name...',
                        prefixIcon: const Icon(
                          Icons.search,
                          color: Color(0xFF94A3B8),
                          size: 18,
                        ),
                        filled: true,
                        fillColor: HygColors.background,
                        contentPadding:
                            const EdgeInsets.symmetric(vertical: 10),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(9),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(9),
                          borderSide:
                              const BorderSide(color: Color(0xFFCBD5E1)),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                // Department Dropdown
                Builder(
                  builder: (context) {
                    final deptOptions = _departmentOptions;
                    final effectiveDept = _departmentFilter == 'all'
                        ? 'all'
                        : (deptOptions.firstWhere(
                            (d) => d.toLowerCase() == _departmentFilter.toLowerCase(),
                            orElse: () => 'all',
                          ));
                    return SizedBox(
                      width: 170,
                      height: 38,
                      child: DropdownButtonFormField<String>(
                        key: ValueKey('req_dept_$effectiveDept'),
                        initialValue: effectiveDept,
                        isExpanded: true,
                        onChanged: (v) => setState(() {
                          _departmentFilter = v ?? 'all';
                          _currentPage = 1;
                        }),
                        style: HygTypography.tableBody,
                        decoration: InputDecoration(
                          filled: true,
                          fillColor: HygColors.background,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(9),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(9),
                            borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                          ),
                        ),
                        items: [
                          const DropdownMenuItem(
                            value: 'all',
                            child: Text('All Departments', overflow: TextOverflow.ellipsis),
                          ),
                          ...deptOptions.map(
                            (dept) => DropdownMenuItem(
                              value: dept,
                              child: Text(dept, overflow: TextOverflow.ellipsis),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
                const SizedBox(width: 10),
                // Store Dropdown
                Builder(
                  builder: (context) {
                    final storeOptions = _storeOptions;
                    final effectiveStore = _storeFilter == 'all'
                        ? 'all'
                        : (storeOptions.firstWhere(
                            (s) => s.toLowerCase() == _storeFilter.toLowerCase(),
                            orElse: () => 'all',
                          ));
                    return SizedBox(
                      width: 170,
                      height: 38,
                      child: DropdownButtonFormField<String>(
                        key: ValueKey('req_store_$effectiveStore'),
                        initialValue: effectiveStore,
                        isExpanded: true,
                        onChanged: (v) => setState(() {
                          _storeFilter = v ?? 'all';
                          _currentPage = 1;
                        }),
                        style: HygTypography.tableBody,
                        decoration: InputDecoration(
                          filled: true,
                          fillColor: HygColors.background,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(9),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(9),
                            borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                          ),
                        ),
                        items: [
                          const DropdownMenuItem(
                            value: 'all',
                            child: Text('All Stores', overflow: TextOverflow.ellipsis),
                          ),
                          ...storeOptions.map(
                            (store) => DropdownMenuItem(
                              value: store,
                              child: Text(store, overflow: TextOverflow.ellipsis),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
                const SizedBox(width: 10),
                if (_tabController.index == 0) ...[
                  // Transaction Type Dropdown
                  SizedBox(
                    width: 155,
                    height: 38,
                    child: DropdownButtonFormField<String>(
                      key: ValueKey('req_tx_$_txTypeFilter'),
                      initialValue: _txTypeFilter,
                      isExpanded: true,
                      onChanged: (v) => setState(() {
                        _txTypeFilter = v ?? 'all';
                        _currentPage = 1;
                      }),
                      style: HygTypography.tableBody,
                      decoration: InputDecoration(
                        filled: true,
                        fillColor: HygColors.background,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(9),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(9),
                          borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                        ),
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'all',
                          child: Text('All Types', overflow: TextOverflow.ellipsis),
                        ),
                        DropdownMenuItem(
                          value: 'OT',
                          child: Text('OT', overflow: TextOverflow.ellipsis),
                        ),
                        DropdownMenuItem(
                          value: 'UT',
                          child: Text('UT', overflow: TextOverflow.ellipsis),
                        ),
                        DropdownMenuItem(
                          value: 'Offset',
                          child: Text('Offset', overflow: TextOverflow.ellipsis),
                        ),
                        DropdownMenuItem(
                          value: 'Use Offset',
                          child: Text('Use Offset', overflow: TextOverflow.ellipsis),
                        ),
                        DropdownMenuItem(
                          value: 'FIO',
                          child: Text('FIO', overflow: TextOverflow.ellipsis),
                        ),
                        DropdownMenuItem(
                          value: 'OB',
                          child: Text('OB', overflow: TextOverflow.ellipsis),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                if (_tabController.index == 1) ...[
                  // Leave Category Dropdown
                  Builder(
                    builder: (context) {
                      final catOptions = _leaveCategoryOptions;
                      final effectiveCat = _leaveCategoryFilter == 'all'
                          ? 'all'
                          : (catOptions.firstWhere(
                              (c) => c.toLowerCase() == _leaveCategoryFilter.toLowerCase(),
                              orElse: () => 'all',
                            ));
                      return SizedBox(
                        width: 170,
                        height: 38,
                        child: DropdownButtonFormField<String>(
                          key: ValueKey('req_leave_cat_$effectiveCat'),
                          initialValue: effectiveCat,
                          isExpanded: true,
                          onChanged: (v) => setState(() {
                            _leaveCategoryFilter = v ?? 'all';
                            _currentPage = 1;
                          }),
                          style: HygTypography.tableBody,
                          decoration: InputDecoration(
                            filled: true,
                            fillColor: HygColors.background,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(9),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(9),
                              borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                            ),
                          ),
                          items: [
                            const DropdownMenuItem(
                              value: 'all',
                              child: Text('All Categories', overflow: TextOverflow.ellipsis),
                            ),
                            ...catOptions.map(
                              (cat) => DropdownMenuItem(
                                value: cat,
                                child: Text(cat, overflow: TextOverflow.ellipsis),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                  const SizedBox(width: 10),
                ],
                SizedBox(
                  width: 145,
                  height: 38,
                  child: DropdownButtonFormField<String>(
                    isExpanded: true,
                    key: ValueKey(_statusFilter),
                    initialValue: _statusFilter,
                    onChanged: (v) =>
                        setState(() { _statusFilter = v ?? 'all'; _currentPage = 1; }),
                    style: HygTypography.tableBody,
                    decoration: InputDecoration(
                      filled: true,
                      fillColor: HygColors.background,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(9),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(9),
                        borderSide:
                            const BorderSide(color: Color(0xFFCBD5E1)),
                      ),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'all', child: Text('All Status', overflow: TextOverflow.ellipsis)),
                      DropdownMenuItem(value: 'pending', child: Text('Pending', overflow: TextOverflow.ellipsis)),
                      DropdownMenuItem(
                          value: 'pre_approved', child: Text('Pre-approved', overflow: TextOverflow.ellipsis)),
                      DropdownMenuItem(
                          value: 'approved', child: Text('Approved', overflow: TextOverflow.ellipsis)),
                      DropdownMenuItem(
                          value: 'rejected', child: Text('Rejected', overflow: TextOverflow.ellipsis)),
                      DropdownMenuItem(
                          value: 'cancelled', child: Text('Cancelled', overflow: TextOverflow.ellipsis)),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Ã¢â€â‚¬Ã¢â€â‚¬ Date submitted filter + Download Excel Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 0),
            child: Row(
              children: [
                const Icon(Icons.date_range, size: 16, color: Color(0xFF64748B)),
                const SizedBox(width: 6),
                Text('Submitted:',
                    style: HygTypography.tableHeader
                        .copyWith(color: const Color(0xFF64748B))),
                const SizedBox(width: 8),
                _DateRangePill(
                  dateFrom: _dateFrom,
                  dateTo: _dateTo,
                  onPick: () async {
                    final result = await showDateRangePicker(
                      context: context,
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2100),
                      initialDateRange: _dateFrom != null && _dateTo != null
                          ? DateTimeRange(start: _dateFrom!, end: _dateTo!)
                          : null,
                      initialEntryMode: DatePickerEntryMode.calendar,
                      builder: (context, child) {
                        return Theme(
                          data: Theme.of(context).copyWith(
                            dialogTheme: DialogThemeData(
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                            datePickerTheme: DatePickerThemeData(
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                            colorScheme: const ColorScheme.light(
                              primary: Color(0xFF1E40AF),
                              onPrimary: Colors.white,
                              surface: Colors.white,
                              onSurface: HygColors.ink,
                            ),
                          ),
                          child: UnconstrainedBox(
                            child: Container(
                              width: 400,
                              height: 520,
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(16),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.18),
                                    blurRadius: 20,
                                    offset: const Offset(0, 8),
                                  ),
                                ],
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(16),
                                child: child ?? const SizedBox.shrink(),
                              ),
                            ),
                          ),
                        );
                      },
                    );
                    if (result != null) {
                      setState(() {
                        _dateFrom = result.start;
                        _dateTo = result.end;
                      });
                    }
                  },
                ),
                if (_dateFrom != null || _dateTo != null) ...[
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: () => setState(() {
                      _dateFrom = null;
                      _dateTo = null;
                    }),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEE2E2),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text(
                        'Clear dates',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFFB91C1C),
                        ),
                      ),
                    ),
                  ),
                ],
                if (_departmentFilter != 'all' ||
                    _storeFilter != 'all' ||
                    (_tabController.index == 0 && _txTypeFilter != 'all') ||
                    (_tabController.index == 1 && _leaveCategoryFilter != 'all')) ...[
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: () => setState(() {
                      _departmentFilter = 'all';
                      _storeFilter = 'all';
                      _txTypeFilter = 'all';
                      _leaveCategoryFilter = 'all';
                      _currentPage = 1;
                    }),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEFF6FF),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: const Color(0xFFBFDBFE)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: const [
                          Icon(Icons.close, size: 12, color: Color(0xFF1D4ED8)),
                          SizedBox(width: 4),
                          Text(
                            'Reset filters',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF1D4ED8),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                const Spacer(),
                if (widget.showReassignAction &&
                    _tabController.index < _tabs.length &&
                    _tabs[_tabController.index] != 'Perks') ...[
                  SizedBox(
                    height: 34,
                    child: ElevatedButton.icon(
                      onPressed: _isRefreshingApprovers ? null : _refreshAssignedApprovers,
                      icon: _isRefreshingApprovers
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.sync, size: 16),
                      label: const Text('Refresh Assigned Approver'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF1E40AF),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        textStyle: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                if (widget.showExcelExport)
                  SizedBox(
                    height: 34,
                    child: ElevatedButton.icon(
                      onPressed: _downloadExcel,
                      icon: const Icon(Icons.download, size: 16),
                      label: const Text('Download Excel'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF166534),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        textStyle: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),

          const SizedBox(height: 14),

          if (allFilteredItems.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 26),
              child: EmployeesStateMessage(
                icon: Icons.inbox_outlined,
                title: 'No requests found',
                message: _searchQuery.isNotEmpty ||
                        _statusFilter != 'all' ||
                        _departmentFilter != 'all' ||
                        _storeFilter != 'all' ||
                        _txTypeFilter != 'all' ||
                        _leaveCategoryFilter != 'all' ||
                        _dateFrom != null ||
                        _dateTo != null
                    ? 'Try adjusting your filters.'
                    : 'No requests in this category yet.',
              ),
            )
          else ...[
            _RequestsTable(
              items: paginatedItems,
              category: switch (tabIndex) {
                0 => AdminRequestCategory.esarf,
                1 => AdminRequestCategory.leave,
                2 => AdminRequestCategory.travelOrder,
                _ => AdminRequestCategory.perk,
              },
              showDelete: widget.showDeleteAction,
              showReassign: widget.showReassignAction,
              canEditApprovalAndProof: widget.canEditApprovalAndProof,
              onDelete: _confirmDelete,
              onReassign: (item, stepId) => _openReassignApproverDialog(item, stepId: stepId),
              onValidate: _validateRequest,
            ),

            // Pagination Footer Bar
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
              child: EmployeePagination(
                currentPage: safePage - 1,
                pageCount: effectiveTotalPages,
                totalEmployees: totalItems,
                employeesPerPage: _pageSize,
                itemLabel: 'requests',
                onPageSelected: (page) => setState(() => _currentPage = page + 1),
              ),
            ),
          ],

        ],
      ),
    );
  }
}

// Ã¢â€â‚¬Ã¢â€â‚¬ Loading Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

class _RequestsLoadingCard extends StatelessWidget {
  const _RequestsLoadingCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 60),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: HygColors.border),
        borderRadius: BorderRadius.circular(14),
      ),
      child: const Center(
        child: CircularProgressIndicator(color: HygColors.gold),
      ),
    );
  }
}

// Ã¢â€â‚¬Ã¢â€â‚¬ Error Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

class _RequestsErrorCard extends StatelessWidget {
  const _RequestsErrorCard({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 40),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: HygColors.border),
        borderRadius: BorderRadius.circular(14),
      ),
      child: EmployeesStateMessage(
        icon: Icons.cloud_off_outlined,
        title: 'Unable to load requests',
        message: message,
        actionLabel: 'Retry',
        onAction: onRetry,
      ),
    );
  }
}

// Ã¢â€â‚¬Ã¢â€â‚¬ Date-range pill Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

class _DateRangePill extends StatelessWidget {
  const _DateRangePill({
    required this.dateFrom,
    required this.dateTo,
    required this.onPick,
  });
  final DateTime? dateFrom;
  final DateTime? dateTo;
  final VoidCallback onPick;

  String _fmt(DateTime d) => '${d.month}/${d.day}/${d.year}';

  @override
  Widget build(BuildContext context) {
    final isActive = dateFrom != null && dateTo != null;
    final label = isActive
        ? '${_fmt(dateFrom!)}  -  ${_fmt(dateTo!)}'
        : 'Pick date range';

    return GestureDetector(
      onTap: onPick,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: isActive ? const Color(0xFFDBEAFE) : HygColors.background,
          border: Border.all(
            color: isActive ? const Color(0xFF3B82F6) : const Color(0xFFCBD5E1),
          ),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.date_range,
              size: 15,
              color: isActive ? const Color(0xFF1E40AF) : const Color(0xFF94A3B8),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: isActive ? const Color(0xFF1E40AF) : const Color(0xFF64748B),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ApproverEntry {
  const _ApproverEntry({
    required this.name,
    required this.status,
    required this.level,
    this.stepId,
  });
  final String name;
  final String status;
  final String? level;
  final String? stepId;
}

// Ã¢â€â‚¬Ã¢â€â‚¬ Table Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

// ── Table (Employee-Style Cards & Rounded Header) ──────────────────────────

class _RequestColDef {
  const _RequestColDef({
    required this.title,
    required this.width,
    this.alignment = Alignment.centerLeft,
  });

  final String title;
  final double width;
  final Alignment alignment;
}

class _RequestsTable extends StatefulWidget {
  const _RequestsTable({
    required this.items,
    required this.category,
    required this.onDelete,
    required this.showDelete,
    required this.onReassign,
    this.showReassign = true,
    this.canEditApprovalAndProof = true,
    this.onValidate,
    this.isValidatedScreen = false,
  });

  final List<AdminRequestItem> items;
  final AdminRequestCategory category;
  final void Function(AdminRequestItem) onDelete;
  final bool showDelete;
  final void Function(AdminRequestItem item, String? stepId) onReassign;
  final bool showReassign;
  final bool canEditApprovalAndProof;
  final void Function(AdminRequestItem)? onValidate;
  final bool isValidatedScreen;

  @override
  State<_RequestsTable> createState() => _RequestsTableState();
}

class _RequestsTableState extends State<_RequestsTable> {
  static const double _kFloatingBarHeight = 26.0;
  static const double _kBottomDockInset = 4.0;
  static const double _kViewportBottomClearance = 10.0;

  final ScrollController _scrollController = ScrollController();
  final ScrollController _floatingScrollController = ScrollController();
  final ValueNotifier<double> _floatingBarY = ValueNotifier<double>(0.0);
  final ValueNotifier<bool> _isFloatingBarVisible = ValueNotifier<bool>(false);

  ScrollPosition? _ancestorPosition;
  ScrollableState? _ancestorScrollable;
  bool _isSyncingScroll = false;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onTableScroll);
    _floatingScrollController.addListener(_onFloatingScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _updateFloatingPosition();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scrollable = Scrollable.maybeOf(context);
    if (_ancestorScrollable != scrollable) {
      _ancestorPosition?.removeListener(_onAncestorScroll);
      _ancestorScrollable = scrollable;
      _ancestorPosition = scrollable?.position;
      _ancestorPosition?.addListener(_onAncestorScroll);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _updateFloatingPosition();
    });
  }

  @override
  void didUpdateWidget(_RequestsTable oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.items != widget.items || oldWidget.category != widget.category) {
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(0);
      }
      if (_floatingScrollController.hasClients) {
        _floatingScrollController.jumpTo(0);
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _updateFloatingPosition();
      });
    }
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onTableScroll);
    _floatingScrollController.removeListener(_onFloatingScroll);
    _ancestorPosition?.removeListener(_onAncestorScroll);
    _scrollController.dispose();
    _floatingScrollController.dispose();
    _floatingBarY.dispose();
    _isFloatingBarVisible.dispose();
    super.dispose();
  }

  void _onTableScroll() {
    if (_isSyncingScroll) return;
    _isSyncingScroll = true;
    try {
      if (_floatingScrollController.hasClients && _scrollController.hasClients) {
        final target = _scrollController.offset.clamp(
          0.0,
          _floatingScrollController.position.maxScrollExtent,
        );
        if ((_floatingScrollController.offset - target).abs() > 0.5) {
          _floatingScrollController.jumpTo(target);
        }
      }
    } finally {
      _isSyncingScroll = false;
    }
  }

  void _onFloatingScroll() {
    if (_isSyncingScroll) return;
    _isSyncingScroll = true;
    try {
      if (_scrollController.hasClients && _floatingScrollController.hasClients) {
        final target = _floatingScrollController.offset.clamp(
          0.0,
          _scrollController.position.maxScrollExtent,
        );
        if ((_scrollController.offset - target).abs() > 0.5) {
          _scrollController.jumpTo(target);
        }
      }
    } finally {
      _isSyncingScroll = false;
    }
  }

  void _onAncestorScroll() {
    _updateFloatingPosition();
  }

  void _updateFloatingPosition() {
    if (!mounted) return;

    final tableRenderObject = context.findRenderObject();
    if (tableRenderObject is! RenderBox || !tableRenderObject.hasSize || !tableRenderObject.attached) {
      return;
    }

    final scrollable = _ancestorScrollable ?? Scrollable.maybeOf(context);
    final viewportRenderObject = scrollable?.context.findRenderObject();
    if (viewportRenderObject is! RenderBox || !viewportRenderObject.hasSize || !viewportRenderObject.attached) {
      final double fallbackY = math.max(0.0, tableRenderObject.size.height - _kFloatingBarHeight - _kBottomDockInset);
      if (_floatingBarY.value != fallbackY) {
        _floatingBarY.value = fallbackY;
      }
      if (!_isFloatingBarVisible.value) {
        _isFloatingBarVisible.value = true;
      }
      return;
    }

    final tableGlobal = tableRenderObject.localToGlobal(Offset.zero);
    final viewportGlobal = viewportRenderObject.localToGlobal(Offset.zero);

    final double topInViewport = tableGlobal.dy - viewportGlobal.dy;
    final double tableHeight = tableRenderObject.size.height;
    final double bottomInViewport = topInViewport + tableHeight;
    final double viewportHeight = viewportRenderObject.size.height;

    final bool isTableVisible = topInViewport < (viewportHeight - _kFloatingBarHeight) &&
        bottomInViewport > (_kFloatingBarHeight + 20.0);

    if (!isTableVisible) {
      if (_isFloatingBarVisible.value) {
        _isFloatingBarVisible.value = false;
      }
      return;
    }

    final double visibleBottom = math.min(bottomInViewport, viewportHeight - _kViewportBottomClearance);
    double localY = visibleBottom - topInViewport - _kFloatingBarHeight;

    final double maxLocalY = math.max(0.0, tableHeight - _kFloatingBarHeight - _kBottomDockInset);
    localY = localY.clamp(0.0, maxLocalY);

    if ((_floatingBarY.value - localY).abs() > 0.5) {
      _floatingBarY.value = localY;
    }
    if (!_isFloatingBarVisible.value) {
      _isFloatingBarVisible.value = true;
    }
  }

  Widget _buildFloatingScrollbar(double availableWidth, double rowWidth) {
    return Tooltip(
      message: 'Drag or click to scroll table horizontally',
      waitDuration: const Duration(milliseconds: 700),
      child: Container(
        width: availableWidth,
        height: _kFloatingBarHeight,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.95),
          borderRadius: BorderRadius.circular(_kFloatingBarHeight / 2),
          border: Border.all(
            color: const Color(0xFFCBD5E1),
            width: 1,
          ),
          boxShadow: [
            BoxShadow(
              color: HygColors.ink.withValues(alpha: 0.12),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        child: ClipRRect(
          borderRadius: BorderRadius.circular((_kFloatingBarHeight - 6) / 2),
          child: ScrollConfiguration(
            behavior: ScrollConfiguration.of(context).copyWith(
              dragDevices: {
                PointerDeviceKind.touch,
                PointerDeviceKind.mouse,
                PointerDeviceKind.trackpad,
                PointerDeviceKind.stylus,
              },
            ),
            child: RawScrollbar(
              controller: _floatingScrollController,
              thumbVisibility: true,
              trackVisibility: true,
              thickness: 9,
              radius: const Radius.circular(5),
              thumbColor: const Color(0xFF64748B),
              trackColor: const Color(0xFFF1F5F9),
              trackBorderColor: Colors.transparent,
              interactive: true,
              child: SingleChildScrollView(
                controller: _floatingScrollController,
                scrollDirection: Axis.horizontal,
                physics: const ClampingScrollPhysics(),
                child: SizedBox(
                  width: rowWidth,
                  height: _kFloatingBarHeight - 6,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<_RequestColDef> _getBaseColumns() {
    switch (widget.category) {
      case AdminRequestCategory.esarf:
        return [
          const _RequestColDef(title: 'Employee', width: 200),
          const _RequestColDef(title: 'Department', width: 140),
          const _RequestColDef(title: 'Store', width: 110),
          const _RequestColDef(title: 'Date', width: 130),
          const _RequestColDef(title: 'Type', width: 150),
          const _RequestColDef(title: 'Approver', width: 240),
          const _RequestColDef(title: 'Status', width: 120),
          const _RequestColDef(title: 'Submitted', width: 140),
          _RequestColDef(
            title: 'Actions',
            width: widget.isValidatedScreen ? 165 : 120,
            alignment: Alignment.center,
          ),
        ];
      case AdminRequestCategory.leave:
        return [
          const _RequestColDef(title: 'Employee', width: 190),
          const _RequestColDef(title: 'Department', width: 130),
          const _RequestColDef(title: 'Store', width: 100),
          const _RequestColDef(title: 'Leave Category', width: 130),
          const _RequestColDef(title: 'Leave Credits', width: 100),
          const _RequestColDef(title: 'Start', width: 100),
          const _RequestColDef(title: 'End', width: 100),
          const _RequestColDef(title: 'Days', width: 70),
          const _RequestColDef(title: 'Leave Type', width: 140),
          const _RequestColDef(title: 'Reason', width: 180),
          const _RequestColDef(title: 'Approver', width: 240),
          const _RequestColDef(title: 'Status', width: 120),
          const _RequestColDef(title: 'Submitted', width: 140),
          _RequestColDef(
            title: 'Actions',
            width: widget.isValidatedScreen ? 165 : 120,
            alignment: Alignment.center,
          ),
        ];
      case AdminRequestCategory.travelOrder:
        return [
          const _RequestColDef(title: 'Travel Order No', width: 145),
          const _RequestColDef(title: 'Employee', width: 190),
          const _RequestColDef(title: 'Department', width: 130),
          const _RequestColDef(title: 'Store', width: 110),
          const _RequestColDef(title: 'Departure', width: 120),
          const _RequestColDef(title: 'Return', width: 120),
          const _RequestColDef(title: 'Purpose / Itinerary', width: 200),
          const _RequestColDef(title: 'Approver', width: 240),
          const _RequestColDef(title: 'Status', width: 120),
          const _RequestColDef(title: 'Submitted', width: 140),
          _RequestColDef(
            title: 'Actions',
            width: widget.isValidatedScreen ? 165 : 120,
            alignment: Alignment.center,
          ),
        ];
      case AdminRequestCategory.perk:
        return [
          const _RequestColDef(title: 'Employee', width: 190),
          const _RequestColDef(title: 'Department', width: 130),
          const _RequestColDef(title: 'Store', width: 100),
          const _RequestColDef(title: 'Type', width: 100),
          const _RequestColDef(title: 'Product', width: 160),
          const _RequestColDef(title: 'Qty', width: 60),
          const _RequestColDef(title: 'Amount', width: 100),
          const _RequestColDef(title: 'Final', width: 100),
          const _RequestColDef(title: 'Txn Date', width: 100),
          const _RequestColDef(title: 'Approver', width: 240),
          const _RequestColDef(title: 'Status', width: 120),
          const _RequestColDef(title: 'Submitted', width: 140),
          if (widget.showDelete || widget.onValidate != null)
            _RequestColDef(
              title: 'Actions',
              width: widget.isValidatedScreen ? 130 : 90,
              alignment: Alignment.center,
            ),
        ];
    }
  }

  static const double _rowHorizontalInset = 32.0; // 14 padding + 1 border each side + safety buffer

  List<_RequestColDef> _computeScaledColumns(
    List<_RequestColDef> baseColumns,
    double availableWidth,
  ) {
    final double contentAvailable = math.max(0.0, availableWidth - _rowHorizontalInset);
    final double totalBaseWidth = baseColumns.fold(0.0, (sum, col) => sum + col.width);

    if (contentAvailable <= totalBaseWidth || totalBaseWidth == 0) {
      return baseColumns;
    }

    final double scale = contentAvailable / totalBaseWidth;
    return baseColumns.map((col) {
      return _RequestColDef(
        title: col.title,
        width: col.width * scale,
        alignment: col.alignment,
      );
    }).toList();
  }

  Widget _buildHeader(List<_RequestColDef> columns, double rowWidth) {
    return Container(
      width: rowWidth,
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 15),
      decoration: BoxDecoration(
        color: HygColors.background,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: columns.map((col) {
          return Container(
            width: col.width,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            alignment: col.alignment,
            child: Text(
              col.title,
              style: HygTypography.tableHeader,
              overflow: TextOverflow.ellipsis,
            ),
          );
        }).toList(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final baseColumns = _getBaseColumns();
    final double totalBaseWidth = baseColumns.fold(0.0, (sum, col) => sum + col.width) + _rowHorizontalInset;

    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 0, 18, 0),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final availableWidth = constraints.maxWidth;
          final columns = _computeScaledColumns(baseColumns, availableWidth);
          final double rowWidth = math.max(availableWidth, totalBaseWidth);
          final bool needsHorizontalScroll = totalBaseWidth > availableWidth;

          WidgetsBinding.instance.addPostFrameCallback((_) {
            _updateFloatingPosition();
          });

          return Stack(
            clipBehavior: Clip.none,
            children: [
              ScrollConfiguration(
                behavior: ScrollConfiguration.of(context).copyWith(
                  dragDevices: {
                    PointerDeviceKind.touch,
                    PointerDeviceKind.mouse,
                    PointerDeviceKind.trackpad,
                    PointerDeviceKind.stylus,
                  },
                ),
                child: SingleChildScrollView(
                  controller: _scrollController,
                  scrollDirection: Axis.horizontal,
                  padding: EdgeInsets.only(bottom: needsHorizontalScroll ? 36 : 12),
                  child: SizedBox(
                    width: rowWidth,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildHeader(columns, rowWidth),
                        const SizedBox(height: 8),
                        ...widget.items.map(
                          (item) => _RequestCardRow(
                            key: ValueKey(item.requestId),
                            item: item,
                            columns: columns,
                            rowWidth: rowWidth,
                            category: widget.category,
                            showDelete: widget.showDelete,
                            showReassign: widget.showReassign,
                            canEditApprovalAndProof: widget.canEditApprovalAndProof,
                            onDelete: widget.onDelete,
                            onReassign: widget.onReassign,
                            onValidate: widget.onValidate,
                            isValidatedScreen: widget.isValidatedScreen,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (needsHorizontalScroll)
                ValueListenableBuilder<bool>(
                  valueListenable: _isFloatingBarVisible,
                  builder: (context, isVisible, _) {
                    if (!isVisible) return const SizedBox.shrink();
                    return ValueListenableBuilder<double>(
                      valueListenable: _floatingBarY,
                      builder: (context, yOffset, _) {
                        return Positioned(
                          top: yOffset,
                          left: 0,
                          right: 0,
                          child: _buildFloatingScrollbar(availableWidth, rowWidth),
                        );
                      },
                    );
                  },
                ),
            ],
          );
        },
      ),
    );
  }
}

class _RequestCardRow extends StatefulWidget {
  const _RequestCardRow({
    required this.item,
    required this.columns,
    required this.rowWidth,
    required this.category,
    required this.showDelete,
    required this.onDelete,
    required this.onReassign,
    this.showReassign = true,
    this.canEditApprovalAndProof = true,
    this.onValidate,
    this.isValidatedScreen = false,
    super.key,
  });

  final AdminRequestItem item;
  final List<_RequestColDef> columns;
  final double rowWidth;
  final AdminRequestCategory category;
  final bool showDelete;
  final void Function(AdminRequestItem) onDelete;
  final void Function(AdminRequestItem item, String? stepId) onReassign;
  final bool showReassign;
  final bool canEditApprovalAndProof;
  final void Function(AdminRequestItem)? onValidate;
  final bool isValidatedScreen;

  @override
  State<_RequestCardRow> createState() => _RequestCardRowState();
}

class _RequestCardRowState extends State<_RequestCardRow> {
  bool _isHovered = false;

  String _storeLabel(String? storeName) {
    final value = storeName?.trim();
    if (value == null || value.isEmpty) return 'N/A';
    return value;
  }

  Widget _buildStoreCell(AdminRequestItem item) {
    final store = _storeLabel(item.storeName);
    return Tooltip(
      message: store,
      child: Text(
        store,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: HygTypography.tableBody,
      ),
    );
  }

  Widget _buildReasonCell(String value) {
    final clean = value
        .replaceAll(RegExp(r'\[Break:\s*[^\]]+\]', caseSensitive: false), '')
        .replaceAll(RegExp(r'\[OffsetSourceId:\s*[^\]]+\]', caseSensitive: false), '')
        .replaceAll(RegExp(r'\[OffsetSourceTxId:\s*[^\]]+\]', caseSensitive: false), '')
        .replaceAll(RegExp(r'\[OffsetSource:\s*[^\]]+\]', caseSensitive: false), '')
        .replaceAll(RegExp(r'\[OffsetSourceReason:\s*[^\]]+\]', caseSensitive: false), '')
        .replaceAll(RegExp(r'[ \t]{2,}'), ' ')
        .trim();
    final display = clean.isNotEmpty ? clean : '—';
    return Tooltip(
      message: display,
      child: Text(
        display,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: HygTypography.tableBody,
      ),
    );
  }

  Widget _buildProductCell(AdminRequestItem item) {
    final product = item.perkProductName ?? '—';
    return Tooltip(
      message: product,
      child: Text(
        product,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: HygTypography.tableBody,
      ),
    );
  }

  Widget _buildLeaveTypeCell(AdminRequestItem item) {
    final leaveType = item.leaveType?.trim() ?? '';
    if (leaveType.isEmpty) {
      return const Text('—', style: HygTypography.tableBody);
    }

    if (leaveType.toLowerCase() == 'both' || leaveType.toLowerCase() == 'with and without pay') {
      final paidStr = _formatDaysNum(item.paidDays);
      final unpaidStr = _formatDaysNum(item.unpaidDays);
      final detail = '$paidStr Paid, $unpaidStr Unpaid';

      return Tooltip(
        message: 'Both ($detail)',
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Both',
              style: HygTypography.tableBody.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              '$paidStr Paid • $unpaidStr Unpaid',
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: Color(0xFF64748B),
              ),
            ),
          ],
        ),
      );
    }

    return Text(leaveType, style: HygTypography.tableBody);
  }

  Widget _buildEsarfDateCell(AdminRequestItem item) {
    final dates = _getEsarfDates(item);

    if (dates.isEmpty) {
      return const Text('—', style: HygTypography.tableBody);
    }

    final entryCount = item.entries.length;
    final firstDate = dates.first;
    final otherDates = dates.skip(1).toList();

    // Time subtitle if available
    String timeSubtitle = '';
    final tf = (item.entries.isNotEmpty ? item.entries.first.timeFrom : item.timeFrom)?.trim();
    final tt = (item.entries.isNotEmpty ? item.entries.first.timeTo : item.timeTo)?.trim();
    if (tf != null && tf.isNotEmpty && tt != null && tt.isNotEmpty) {
      final fmtF = _format12HourTime(tf);
      final fmtT = _format12HourTime(tt);
      timeSubtitle = (fmtF.isNotEmpty && fmtT.isNotEmpty) ? '$fmtF - $fmtT' : '$tf - $tt';
    } else if (tf != null && tf.isNotEmpty) {
      final fmtF = _format12HourTime(tf);
      timeSubtitle = fmtF.isNotEmpty ? fmtF : tf;
    } else if (item.totalHours != null && item.totalHours! > 0) {
      final hrs = item.totalHours!;
      timeSubtitle = '${hrs.toStringAsFixed(hrs == hrs.roundToDouble() ? 0 : 1)} hrs';
    }

    // Build rich tooltip
    final String tooltipText;
    if (entryCount > 1 && item.entries.isNotEmpty) {
      final lines = <String>[];
      for (int i = 0; i < item.entries.length; i++) {
        final e = item.entries[i];
        final d = (e.dateFrom?.trim().isNotEmpty == true || e.dateTo?.trim().isNotEmpty == true)
            ? _formatReadableDateRange(e.dateFrom, e.dateTo)
            : firstDate;
        final t = (e.timeFrom != null && e.timeFrom!.isNotEmpty && e.timeTo != null && e.timeTo!.isNotEmpty)
            ? '${_format12HourTime(e.timeFrom)} - ${_format12HourTime(e.timeTo)}'
            : (e.timeFrom != null && e.timeFrom!.isNotEmpty ? _format12HourTime(e.timeFrom) : '');
        final h = e.totalHours != null && e.totalHours! > 0
            ? '${e.totalHours!.toStringAsFixed(e.totalHours! == e.totalHours!.roundToDouble() ? 0 : 1)} hrs'
            : '';
        final details = [if (t.isNotEmpty) t, if (h.isNotEmpty) h].join(', ');
        lines.add('Entry #${i + 1}: $d${details.isNotEmpty ? ' ($details)' : ''}');
      }
      tooltipText = lines.join('\n');
    } else if (dates.length > 1) {
      tooltipText = dates.join(', ');
    } else if (timeSubtitle.isNotEmpty) {
      tooltipText = '$firstDate ($timeSubtitle)';
    } else {
      tooltipText = firstDate;
    }

    return Tooltip(
      message: tooltipText,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: double.infinity,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      firstDate,
                      style: HygTypography.tableBody.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),
                  ),
                  if (dates.length > 1) ...[
                    const SizedBox(width: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEFF6FF),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        '${dates.length} dates',
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF1D4ED8),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (otherDates.isNotEmpty) ...[
              const SizedBox(height: 2),
              ...otherDates.take(2).map(
                (d) => SizedBox(
                  width: double.infinity,
                  child: Text(
                    d,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: Color(0xFF64748B),
                    ),
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                  ),
                ),
              ),
              if (otherDates.length > 2)
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Text(
                    '+${otherDates.length - 2} more',
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF94A3B8),
                    ),
                  ),
                ),
            ] else if (timeSubtitle.isNotEmpty) ...[
              const SizedBox(height: 2),
              SizedBox(
                width: double.infinity,
                child: Text(
                  timeSubtitle,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: Color(0xFF64748B),
                  ),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildEsarfTypeCell(AdminRequestItem item) {
    final types = _getEsarfTypes(item);

    if (types.isEmpty) {
      types.add('—');
    }

    final entryCount = item.entries.length;
    final firstType = types.first;
    final otherTypes = types.skip(1).toList();
    final tooltipText = '${types.join(', ')}${entryCount > 1 ? ' ($entryCount entries)' : ''}';

    return Tooltip(
      message: tooltipText,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: double.infinity,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      firstType,
                      style: HygTypography.tableBody.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),
                  ),
                  if (entryCount > 1) ...[
                    const SizedBox(width: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                      decoration: BoxDecoration(
                        color: const Color(0xFFDCFCE7),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        '$entryCount entries',
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF15803D),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (otherTypes.isNotEmpty) ...[
              const SizedBox(height: 2),
              ...otherTypes.take(2).map(
                (t) => SizedBox(
                  width: double.infinity,
                  child: Text(
                    t,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: Color(0xFF64748B),
                    ),
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                  ),
                ),
              ),
              if (otherTypes.length > 2)
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Text(
                    '+${otherTypes.length - 2} more',
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF94A3B8),
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildTravelOrderNoCell(AdminRequestItem item) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Tooltip(
        message: 'Travel Order No: ${item.travelOrderNo}',
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: const Color(0xFFEFF6FF),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: const Color(0xFFBFDBFE), width: 0.8),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.assignment_outlined, size: 13, color: Color(0xFF1D4ED8)),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  item.travelOrderNo,
                  style: const TextStyle(
                    color: Color(0xFF1D4ED8),
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.3,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmployeeCell(AdminRequestItem item) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        CircleAvatar(
          radius: 15,
          backgroundColor: const Color(0xFFE2E8F0),
          child: Text(
            (item.employeeName ?? '?').substring(0, 1).toUpperCase(),
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: HygColors.ink,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.employeeName ?? 'Unknown',
                style: HygTypography.tablePrimary,
                overflow: TextOverflow.ellipsis,
              ),
              if (item.employeeNo != null)
                Text(
                  item.employeeNo!,
                  style: HygTypography.tableMuted,
                  overflow: TextOverflow.ellipsis,
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildStatusCell(AdminRequestItem item) {
    final rawStatus = item.status.trim().toLowerCase();
    final isBirthdayLeave = item.isAutoApprovedBirthdayGrant;

    final resolvedStatus = item.isPreApprovedStatus
        ? 'pre_approved'
        : rawStatus;

    final statusKey = resolvedStatus == 'validated'
        ? 'validated'
        : (isBirthdayLeave ? 'approved' : resolvedStatus);

    final color = switch (statusKey) {
      'approved' || 'validated' => const Color(0xFF166534),
      'rejected' => const Color(0xFFB91C1C),
      'cancelled' => const Color(0xFF64748B),
      'needs_admin_review' => const Color(0xFFB45309),
      'pending' || 'submitted' || 'waiting' => const Color(0xFFB45309),
      'pre_approved' || 'pre-approved' => const Color(0xFF1E40AF),
      _ => const Color(0xFF475569),
    };

    final bgColor = switch (statusKey) {
      'approved' || 'validated' => const Color(0xFFDCFCE7),
      'rejected' => const Color(0xFFFEE2E2),
      'cancelled' => const Color(0xFFF1F5F9),
      'needs_admin_review' => const Color(0xFFFEF3C7),
      'pending' || 'submitted' || 'waiting' => const Color(0xFFFEF3C7),
      'pre_approved' || 'pre-approved' => const Color(0xFFDBEAFE),
      _ => const Color(0xFFF1F5F9),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        item.statusLabel,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }

  Widget _buildSubmittedCell(AdminRequestItem item) {
    final raw = item.submittedAt;

    if (raw == null || raw.isEmpty) {
      return const Text('—', style: HygTypography.tableMuted);
    }

    try {
      final dt = DateTime.parse(raw);
      final ph = dt.toUtc().add(const Duration(hours: 8));
      final label =
          '${ph.month}/${ph.day}/${ph.year} ${ph.hour.toString().padLeft(2, '0')}:${ph.minute.toString().padLeft(2, '0')}';

      return Text(label, style: HygTypography.tableMuted);
    } catch (_) {
      return Text(raw, style: HygTypography.tableMuted);
    }
  }

  Widget _buildActionsCell(BuildContext context, AdminRequestItem item) {
    final isAutoApproved = item.isAutoApprovedBirthdayGrant;
    final status = item.status.trim().toLowerCase();
    final isApproved = status == 'approved' ||
        status == 'validated' ||
        (isAutoApproved && status != 'rejected' && status != 'cancelled');
    final isRevalidate = widget.isValidatedScreen || status == 'validated';
    final isDownloadable = item.category == AdminRequestCategory.esarf ||
        item.category == AdminRequestCategory.leave ||
        item.category == AdminRequestCategory.travelOrder;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (isDownloadable) ...[
          Tooltip(
            message: item.category == AdminRequestCategory.travelOrder
                ? 'Download Travel Order (PDF)'
                : 'Download Request (PDF)',
            child: InkWell(
              borderRadius: BorderRadius.circular(6),
              onTap: () => RequestPdfService.downloadRequestPdf(context: context, item: item),
              child: Container(
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF2F2),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: const Color(0xFFFECACA), width: 0.8),
                ),
                child: const Icon(
                  Icons.picture_as_pdf_outlined,
                  size: 16,
                  color: Color(0xFFDC2626),
                ),
              ),
            ),
          ),
          if ((isApproved && widget.onValidate != null) || widget.showDelete)
            const SizedBox(width: 8),
        ],
        if (isApproved && widget.onValidate != null) ...[
          if (isRevalidate) ...[
            Tooltip(
              message: 'Re-validate request',
              child: SizedBox(
                height: 28,
                child: ElevatedButton.icon(
                  onPressed: () => widget.onValidate!(item),
                  icon: const Icon(Icons.refresh_rounded, size: 13),
                  label: const Text('Re-validate'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF047857),
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    textStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ),
          ] else ...[
            Tooltip(
              message: 'Validate request',
              child: InkWell(
                borderRadius: BorderRadius.circular(6),
                onTap: () => widget.onValidate!(item),
                child: Container(
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    color: const Color(0xFFD1FAE5),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Icon(
                    Icons.check_circle_outline,
                    size: 16,
                    color: Color(0xFF059669),
                  ),
                ),
              ),
            ),
          ],
          if (widget.showDelete) const SizedBox(width: 8),
        ],
        if (widget.showDelete)
          Tooltip(
            message: 'Delete request',
            child: InkWell(
              borderRadius: BorderRadius.circular(6),
              onTap: () => widget.onDelete(item),
              child: Container(
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEE2E2),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Icon(
                  Icons.delete_outline,
                  size: 16,
                  color: Color(0xFFB91C1C),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildApproverCell(AdminRequestItem item) {
    final isBirthdayLeave = item.isAutoApprovedBirthdayGrant;

    if (isBirthdayLeave) {
      return Tooltip(
        message: 'HYG Portal System (Auto-Approved)',
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
          decoration: BoxDecoration(
            color: const Color(0xFF166534).withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: const [
              Icon(Icons.check, size: 16, color: Color(0xFF166534)),
              SizedBox(width: 5),
              Flexible(
                child: Text(
                  'HYG Portal System',
                  style: TextStyle(
                    color: Color(0xFF166534),
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (item.approvalSummary.isEmpty) {
      final isPerk = item.category == AdminRequestCategory.perk;
      final isUnknownOrFallback = !isPerk &&
          (item.status.toLowerCase() == 'admin_fallback' ||
          item.status.toLowerCase() == 'needs_admin_review' ||
          item.approverNames.toLowerCase().contains('unknown'));

      if (isUnknownOrFallback && widget.showReassign) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('—', style: HygTypography.tableBody),
            const SizedBox(width: 6),
            InkWell(
              onTap: () => widget.onReassign(item, null),
              borderRadius: BorderRadius.circular(4),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFF1E40AF).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: const Color(0xFF1E40AF).withValues(alpha: 0.3)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: const [
                    Icon(Icons.swap_horiz, size: 12, color: Color(0xFF1E40AF)),
                    SizedBox(width: 3),
                    Text(
                      'Reassign',
                      style: TextStyle(
                        color: Color(0xFF1E40AF),
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      }

      return Tooltip(
        message: '—',
        child: const Text('—', style: HygTypography.tableBody),
      );
    }

    final entries = item.approvalSummary.map((entry) {
          var rawName = (entry['approver_name'] ?? entry['name'] ?? '').toString().trim();
          if (rawName.isEmpty || rawName.toLowerCase() == 'unknown') {
            final remarks = (entry['remarks'] ?? '').toString().toLowerCase();
            if (remarks.contains('system auto-approved') || item.isAutoApprovedBirthdayGrant) {
              rawName = 'HYG Portal System';
            }
          }
          final name = rawName.isEmpty ? 'Unknown' : rawName;
          final status = (entry['status'] ?? 'pending').toString().toLowerCase();
          final posName = entry['approver_position_name']?.toString();
          final fallbackPosLevel = PositionDirectoryService.lookupAuthorityLevel(posName);
          final level = (entry['position_level'] ??
                  fallbackPosLevel ??
                  entry['approver_level'] ??
                  entry['level'] ??
                  entry['required_level'])
              ?.toString();
          final stepId = (entry['step_id'] ?? entry['id'])?.toString();
          return _ApproverEntry(name: name, status: status, level: level, stepId: stepId);
        }).toList(growable: false);
    final highlights = _resolveHighlights(entries);

    return Tooltip(
      message: item.approverDetail,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: entries.map((entry) {
          final (icon, color) = _iconForStatus(entry.status);
          final isHighlighted = highlights.contains(entry);
          final isPerk = item.category == AdminRequestCategory.perk;
          final isEditableStatus = !isPerk &&
              entry.status != 'approved' &&
              entry.status != 'rejected' &&
              entry.status != 'cancelled' &&
              item.status.toLowerCase() != 'approved' &&
              item.status.toLowerCase() != 'rejected' &&
              item.status.toLowerCase() != 'cancelled';

          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
            margin: const EdgeInsets.only(bottom: 2),
            decoration: BoxDecoration(
              color: isHighlighted ? color.withValues(alpha: 0.12) : null,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 16, color: color),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    entry.name,
                    style: HygTypography.tableBody.copyWith(
                      color: color,
                      fontSize: 11,
                      fontWeight: isHighlighted ? FontWeight.w800 : FontWeight.w600,
                    ),
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                  ),
                ),
                if (isEditableStatus && widget.showReassign) ...[
                  const SizedBox(width: 6),
                  InkWell(
                    onTap: () => widget.onReassign(item, entry.stepId),
                    borderRadius: BorderRadius.circular(4),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1E40AF).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: const Color(0xFF1E40AF).withValues(alpha: 0.3)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: const [
                          Icon(Icons.swap_horiz, size: 12, color: Color(0xFF1E40AF)),
                          SizedBox(width: 3),
                          Text(
                            'Reassign',
                            style: TextStyle(
                              color: Color(0xFF1E40AF),
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  (IconData icon, Color color) _iconForStatus(String status) {
    switch (status) {
      case 'approved':
      case 'validated':
        return (Icons.check, const Color(0xFF166534));
      case 'rejected':
      case 'cancelled':
        return (Icons.error_outline, const Color(0xFFB91C1C));
      case 'needs_admin_review':
        return (Icons.warning_amber_rounded, const Color(0xFFB45309));
      case 'pending':
      case 'waiting':
        return (Icons.access_time_rounded, const Color(0xFF1E40AF));
      default:
        return (Icons.warning_amber_rounded, const Color(0xFF1E40AF));
    }
  }

  Set<_ApproverEntry> _resolveHighlights(List<_ApproverEntry> entries) {
    if (entries.isEmpty) return const {};

    final sorted = entries.toList(growable: false);
    sorted.sort(
      (a, b) => _levelValue(a.level).compareTo(_levelValue(b.level)),
    );

    final result = <_ApproverEntry>{};

    final first = sorted.first;
    final firstMatch = entries.firstWhere(
        (e) => e.name == first.name && _levelValue(e.level) == _levelValue(first.level) && e.status == first.status,
    orElse: () => first);
    result.add(firstMatch);

    if (sorted.length > 1) {
      final last = sorted.last;
      final lastMatch = entries.firstWhere(
          (e) => e.name == last.name && _levelValue(e.level) == _levelValue(last.level) && e.status == last.status,
      orElse: () => last);
      result.add(lastMatch);
    }

    return result;
  }

  int _levelValue(String? level) {
    if (level == null) return 999999;
    final parsed = int.tryParse(level);
    if (parsed != null) return parsed;
    final normalized = level.codeUnits.fold<int>(0, (sum, c) => sum + c);
    return -normalized;
  }

  List<Widget> _buildRowCells(BuildContext context, AdminRequestItem item) {
    switch (widget.category) {
      case AdminRequestCategory.esarf:
        return [
          _buildEmployeeCell(item),
          Text(
            item.departmentName ?? '-',
            style: HygTypography.tableBody,
            overflow: TextOverflow.ellipsis,
          ),
          _buildStoreCell(item),
          _buildEsarfDateCell(item),
          _buildEsarfTypeCell(item),
          _buildApproverCell(item),
          _buildStatusCell(item),
          _buildSubmittedCell(item),
          _buildActionsCell(context, item),
        ];

      case AdminRequestCategory.leave:
        return [
          _buildEmployeeCell(item),
          Text(
            item.departmentName ?? '—',
            style: HygTypography.tableBody,
            overflow: TextOverflow.ellipsis,
          ),
          _buildStoreCell(item),
          Text(
            item.leaveCategory ?? '—',
            style: HygTypography.tableBody,
            overflow: TextOverflow.ellipsis,
          ),
          Text(
            item.leaveCredits != null ? _formatDaysNum(item.leaveCredits) : '—',
            style: HygTypography.tableBody,
          ),
          Text(
            _formatReadableDate(item.startDate),
            style: HygTypography.tableBody,
          ),
          Text(
            _formatReadableDate(item.endDate),
            style: HygTypography.tableBody,
          ),
          Text(
            item.totalDays != null ? _formatDaysNum(item.totalDays) : '—',
            style: HygTypography.tableBody,
          ),
          _buildLeaveTypeCell(item),
          _buildReasonCell(item.cleanReasonText.isNotEmpty ? item.cleanReasonText : (item.reason ?? '—')),
          _buildApproverCell(item),
          _buildStatusCell(item),
          _buildSubmittedCell(item),
          _buildActionsCell(context, item),
        ];

      case AdminRequestCategory.travelOrder:
        final depDate = _formatReadableDate(item.dateFrom ?? item.startDate);
        final depTime = item.timeFrom != null && item.timeFrom!.isNotEmpty ? ' (${item.timeFrom})' : '';
        final retDate = _formatReadableDate(item.dateTo ?? item.endDate);
        final retTime = item.timeTo != null && item.timeTo!.isNotEmpty ? ' (${item.timeTo})' : '';
        final purpose = item.reason != null && item.reason!.isNotEmpty ? item.reason! : 'Official Travel Order';

        return [
          _buildTravelOrderNoCell(item),
          _buildEmployeeCell(item),
          Text(
            item.departmentName ?? '—',
            style: HygTypography.tableBody,
            overflow: TextOverflow.ellipsis,
          ),
          _buildStoreCell(item),
          Text(
            '$depDate$depTime',
            style: HygTypography.tableBody,
            overflow: TextOverflow.ellipsis,
          ),
          Text(
            '$retDate$retTime',
            style: HygTypography.tableBody,
            overflow: TextOverflow.ellipsis,
          ),
          _buildReasonCell(purpose),
          _buildApproverCell(item),
          _buildStatusCell(item),
          _buildSubmittedCell(item),
          _buildActionsCell(context, item),
        ];

      case AdminRequestCategory.perk:
        return [
          _buildEmployeeCell(item),
          Text(
            item.departmentName ?? '—',
            style: HygTypography.tableBody,
            overflow: TextOverflow.ellipsis,
          ),
          _buildStoreCell(item),
          Text(
            item.requestTypeCode.toLowerCase().contains('discount')
                ? 'Discount'
                : (item.requestTypeCode.toLowerCase().contains('charge')
                    ? 'Charge'
                    : (item.requestTypeName.isNotEmpty ? item.requestTypeName : 'Perk')),
            style: HygTypography.tableBody,
          ),
          _buildProductCell(item),
          Text(
            '${item.perkQuantity ?? 0}',
            style: HygTypography.tableBody,
          ),
          Text(
            item.perkAmount != null
                ? '₱${item.perkAmount!.toStringAsFixed(2)}'
                : '—',
            style: HygTypography.tableBody,
          ),
          Text(
            item.perkFinalAmount != null
                ? '₱${item.perkFinalAmount!.toStringAsFixed(2)}'
                : '—',
            style: HygTypography.tableBody,
          ),
          Text(
            _formatReadableDate(item.dateFrom),
            style: HygTypography.tableBody,
          ),
          _buildApproverCell(item),
          _buildStatusCell(item),
          _buildSubmittedCell(item),
          if (widget.showDelete || widget.onValidate != null) _buildActionsCell(context, item),
        ];
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final cells = _buildRowCells(context, item);

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: Container(
        width: widget.rowWidth,
        margin: const EdgeInsets.only(bottom: 8),
        constraints: const BoxConstraints(minHeight: 64),
        decoration: BoxDecoration(
          color: _isHovered ? const Color(0xFFF8FAFC) : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: _isHovered ? const Color(0xFFCBD5E1) : HygColors.border,
          ),
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => _showDetailModal(
        context,
        item,
        canEditApprovalAndProof: widget.canEditApprovalAndProof,
      ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: ClipRect(
                child: Row(
                  children: List.generate(widget.columns.length, (index) {
                    final col = widget.columns[index];
                    final cellContent = index < cells.length ? cells[index] : const SizedBox.shrink();
                    return Container(
                      width: col.width,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      alignment: col.alignment,
                      child: cellContent,
                    );
                  }),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DeleteBullet extends StatelessWidget {
  const _DeleteBullet(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(
          Icons.check_circle_outline,
          color: Color(0xFF65A30D),
          size: 17,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              color: Color(0xFF475569),
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

// Ã¢â€â‚¬Ã¢â€â‚¬ Reassign Approver Dialog Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬Ã¢â€â‚¬

class _ReassignApproverDialog extends StatefulWidget {
  const _ReassignApproverDialog({
    required this.item,
    this.stepId,
  });

  final AdminRequestItem item;
  final String? stepId;

  @override
  State<_ReassignApproverDialog> createState() => _ReassignApproverDialogState();
}

class _ReassignApproverDialogState extends State<_ReassignApproverDialog> {
  List<EmployeePreview> _allEmployees = [];
  bool _isLoadingEmployees = true;
  String _searchQuery = '';
  EmployeePreview? _selectedEmployee;
  bool _isSubmitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _fetchEmployees();
  }

  Future<void> _fetchEmployees() async {
    try {
      final employees = await EmployeeDirectoryService.loadEmployees();
      if (mounted) {
        setState(() {
          _allEmployees = employees;
          _isLoadingEmployees = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Failed to load employee list: $e';
          _isLoadingEmployees = false;
        });
      }
    }
  }

  List<EmployeePreview> get _filteredEmployees {
    if (_searchQuery.trim().isEmpty) {
      return _allEmployees;
    }
    final q = _searchQuery.trim().toLowerCase();
    return _allEmployees.where((emp) {
      final name = emp.name.toLowerCase();
      final empNo = emp.idNumber.toLowerCase();
      final dept = emp.departmentName.toLowerCase();
      final pos = emp.positionName.toLowerCase();
      final store = emp.companyName.toLowerCase();
      return name.contains(q) ||
          empNo.contains(q) ||
          dept.contains(q) ||
          pos.contains(q) ||
          store.contains(q);
    }).toList(growable: false);
  }

  Future<void> _confirmReassign() async {
    if (_selectedEmployee == null || _isSubmitting) return;

    setState(() {
      _isSubmitting = true;
      _error = null;
    });

    final message = await AdminRequestsService.reassignApprover(
      requestId: widget.item.requestId,
      newApproverEmployeeId: _selectedEmployee!.id,
      stepId: widget.stepId,
    );

    if (!mounted) return;

    if (message.toLowerCase().contains('failed') || message.toLowerCase().contains('error')) {
      setState(() {
        _error = message;
        _isSubmitting = false;
      });
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Approver reassigned to ${_selectedEmployee!.name}'),
          backgroundColor: const Color(0xFF166534),
        ),
      );
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.all(28),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      backgroundColor: Colors.white,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 580, maxHeight: 680),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: const Color(0xFFEFF6FF),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.person_add_alt_1_rounded,
                      color: Color(0xFF1E40AF),
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Reassign Approver',
                          style: TextStyle(
                            color: HygColors.ink,
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Select an approver for ${widget.item.employeeName ?? "Request"}\'s ${_getDisplayTransactionType(widget.item)}',
                          style: HygTypography.body.copyWith(
                            color: const Color(0xFF64748B),
                            fontSize: 12,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    icon: const Icon(Icons.close, color: Color(0xFF64748B)),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const Divider(height: 1, color: Color(0xFFE2E8F0)),
              const SizedBox(height: 16),

              // Search bar
              TextField(
                decoration: InputDecoration(
                  hintText: 'Search by employee name, ID, position, department...',
                  prefixIcon: const Icon(Icons.search, size: 20, color: Color(0xFF94A3B8)),
                  filled: true,
                  fillColor: const Color(0xFFF8FAFC),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                  ),
                ),
                onChanged: (val) => setState(() => _searchQuery = val),
              ),
              const SizedBox(height: 12),

              if (_error != null) ...[
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEE2E2),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.error_outline, size: 18, color: Color(0xFFB91C1C)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _error!,
                          style: const TextStyle(color: Color(0xFFB91C1C), fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],

              // Employee candidates list
              Expanded(
                child: _isLoadingEmployees
                    ? const Center(child: CircularProgressIndicator())
                    : _filteredEmployees.isEmpty
                        ? const Center(
                            child: Text(
                              'No matching employees found.',
                              style: TextStyle(color: Color(0xFF64748B)),
                            ),
                          )
                        : ListView.separated(
                            itemCount: _filteredEmployees.length,
                            separatorBuilder: (_, __) => const Divider(height: 1, color: Color(0xFFF1F5F9)),
                            itemBuilder: (context, index) {
                              final emp = _filteredEmployees[index];
                              final isSelected = _selectedEmployee?.id == emp.id;

                              return InkWell(
                                onTap: () => setState(() => _selectedEmployee = emp),
                                borderRadius: BorderRadius.circular(8),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                  decoration: BoxDecoration(
                                    color: isSelected ? const Color(0xFFEFF6FF) : Colors.transparent,
                                    borderRadius: BorderRadius.circular(8),
                                    border: isSelected
                                        ? Border.all(color: const Color(0xFF2563EB), width: 1.5)
                                        : null,
                                  ),
                                  child: Row(
                                    children: [
                                      _buildEmployeeAvatar(emp),
                                      const SizedBox(width: 12),

                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              emp.name,
                                              style: TextStyle(
                                                fontSize: 13,
                                                fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                                                color: HygColors.ink,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              '${emp.positionName} • ${emp.departmentName} (${emp.idNumber})',
                                              style: const TextStyle(
                                                fontSize: 11,
                                                color: Color(0xFF64748B),
                                              ),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ],
                                        ),
                                      ),
                                      if (isSelected)
                                        const Icon(
                                          Icons.check_circle_rounded,
                                          color: Color(0xFF2563EB),
                                          size: 20,
                                        ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
              ),
              const SizedBox(height: 16),
              const Divider(height: 1, color: Color(0xFFE2E8F0)),
              const SizedBox(height: 16),

              // Action buttons
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton(
                    onPressed: _isSubmitting ? null : () => Navigator.of(context).pop(false),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: Color(0xFFCBD5E1)),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    ),
                    child: const Text('Cancel', style: TextStyle(color: Color(0xFF475569))),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton(
                    onPressed: (_selectedEmployee == null || _isSubmitting)
                        ? null
                        : _confirmReassign,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF1E40AF),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                    ),
                    child: _isSubmitting
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text('Confirm Reassign'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmployeeAvatar(EmployeePreview emp) {
    final photoUrl = emp.photoUrl?.trim() ?? '';
    final hasPhoto = photoUrl.isNotEmpty;
    final (bg, fg) = _getAvatarColors(emp);

    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: bg,
        boxShadow: [
          BoxShadow(
            color: bg.withValues(alpha: 0.3),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ClipOval(
        child: hasPhoto
            ? Image.network(
                photoUrl,
                width: 36,
                height: 36,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => _buildInitialFallback(emp, bg, fg),
                loadingBuilder: (context, child, loadingProgress) {
                  if (loadingProgress == null) return child;
                  return _buildInitialFallback(emp, bg, fg);
                },
              )
            : _buildInitialFallback(emp, bg, fg),
      ),
    );
  }

  Widget _buildInitialFallback(EmployeePreview emp, Color bg, Color fg) {
    return Container(
      color: bg,
      alignment: Alignment.center,
      child: Text(
        emp.initial.toUpperCase(),
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w800,
          color: fg,
          letterSpacing: 0.5,
        ),
      ),
    );
  }

  (Color bg, Color fg) _getAvatarColors(EmployeePreview emp) {
    const solidColors = [
      Color(0xFF1E40AF), // Royal Blue
      Color(0xFF6D28D9), // Deep Violet
      Color(0xFF047857), // Forest Emerald
      Color(0xFFC2410C), // Deep Burnt Orange
      Color(0xFFBE185D), // Dark Rose
      Color(0xFF0369A1), // Deep Ocean Sky
    ];
    final hash = emp.name.codeUnits.fold<int>(0, (sum, c) => sum + c);
    final bg = solidColors[hash % solidColors.length];
    return (bg, Colors.white);
  }
}


class _ValidateLeaveDialogContent extends StatefulWidget {
  const _ValidateLeaveDialogContent({required this.item, required this.onConfirm, super.key});
  final AdminRequestItem item;
  final Future<void> Function(double paid, double unpaid) onConfirm;

  @override
  State<_ValidateLeaveDialogContent> createState() => _ValidateLeaveDialogContentState();
}

class _ValidateLeaveDialogContentState extends State<_ValidateLeaveDialogContent> {
  late TextEditingController _paidCtrl;
  late TextEditingController _unpaidCtrl;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    final defaultPaid = widget.item.paidDays ?? (widget.item.isAutoApprovedBirthdayGrant ? 1.0 : 0.0);
    final defaultUnpaid = widget.item.unpaidDays ?? 0.0;
    _paidCtrl = TextEditingController(
      text: defaultPaid == defaultPaid.roundToDouble()
          ? defaultPaid.toInt().toString()
          : defaultPaid.toString(),
    );
    _unpaidCtrl = TextEditingController(
      text: defaultUnpaid == defaultUnpaid.roundToDouble()
          ? defaultUnpaid.toInt().toString()
          : defaultUnpaid.toString(),
    );
  }

  @override
  void dispose() {
    _paidCtrl.dispose();
    _unpaidCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final paid = double.tryParse(_paidCtrl.text) ?? 0.0;
    final unpaid = double.tryParse(_unpaidCtrl.text) ?? 0.0;
    setState(() => _isLoading = true);
    try {
      await widget.onConfirm(paid, unpaid);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      setState(() => _isLoading = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.all(28),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      backgroundColor: Colors.white,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Validate Leave Request', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 16),
              const Text('Are you sure you want to validate this request?', style: TextStyle(color: Colors.black87)),
              const SizedBox(height: 16),
              _buildRow('Category', widget.item.leaveCategory ?? 'Ã¢â‚¬â€'),
              _buildRow('Credits Available', widget.item.leaveCredits?.toString() ?? 'Ã¢â‚¬â€'),
              _buildRow('Leave Type', widget.item.leaveType ?? 'Ã¢â‚¬â€'),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _paidCtrl,
                      decoration: const InputDecoration(labelText: 'With Pay (Days)', border: OutlineInputBorder()),
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: TextField(
                      controller: _unpaidCtrl,
                      decoration: const InputDecoration(labelText: 'Without Pay (Days)', border: OutlineInputBorder()),
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: _isLoading ? null : () => Navigator.of(context).pop(false),
                    child: const Text('Cancel', style: TextStyle(color: Colors.black54)),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton(
                    onPressed: _isLoading ? null : _submit,
                    style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669)),
                    child: _isLoading ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)) : const Text('Validate & Save', style: TextStyle(color: Colors.white)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRow(String label, String value) {
    var displayVal = value;
    if (displayVal.contains('Ã') || displayVal == '—') {
      displayVal = '—';
    }
    if (widget.item.isAutoApprovedBirthdayGrant) {
      if (label == 'Category' && (displayVal == '—' || displayVal.isEmpty)) {
        displayVal = 'Birthday Leave Grant';
      } else if (label == 'Leave Type' && (displayVal == '—' || displayVal.isEmpty)) {
        displayVal = 'With Pay';
      }
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(width: 120, child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600, color: Colors.black54))),
          Expanded(child: Text(displayVal, style: const TextStyle(fontWeight: FontWeight.w500))),
        ],
      ),
    );
  }
}

class _ValidateEsarfDialogContent extends StatefulWidget {
  const _ValidateEsarfDialogContent({
    required this.item,
    required this.onConfirm,
    super.key,
  });

  final AdminRequestItem item;
  final Future<void> Function(double? newTotalHours, String? newReason) onConfirm;

  @override
  State<_ValidateEsarfDialogContent> createState() =>
      _ValidateEsarfDialogContentState();
}

class _ValidateEsarfDialogContentState
    extends State<_ValidateEsarfDialogContent> {
  late TextEditingController _hoursCtrl;
  final List<TextEditingController> _entryHoursCtrls = [];
  late final List<EsarfEntryItem> _entries;
  late final bool _isMultiEntry;
  bool _isLoading = false;

  bool get _hasHours =>
      widget.item.totalHours != null || widget.item.isOffsetRequest;

  @override
  void initState() {
    super.initState();
    final defaultHours = widget.item.totalHours ?? 0.0;
    _hoursCtrl = TextEditingController(
      text: defaultHours == defaultHours.roundToDouble()
          ? defaultHours.toInt().toString()
          : defaultHours.toString(),
    );

    _entries = EsarfEntryItem.parseEsarfEntriesFromReason(widget.item.rawRow);
    _isMultiEntry = _entries.length > 1;

    if (_isMultiEntry) {
      for (final entry in _entries) {
        final entryHrs = entry.totalHours ?? 0.0;
        final ctrl = TextEditingController(
          text: entryHrs == entryHrs.roundToDouble()
              ? entryHrs.toInt().toString()
              : entryHrs.toString(),
        );
        ctrl.addListener(() {
          if (mounted) setState(() {});
        });
        _entryHoursCtrls.add(ctrl);
      }
    }
  }

  @override
  void dispose() {
    _hoursCtrl.dispose();
    for (final ctrl in _entryHoursCtrls) {
      ctrl.dispose();
    }
    super.dispose();
  }

  double _calculateMultiEntryTotal() {
    double sum = 0.0;
    for (int i = 0; i < _entries.length; i++) {
      if (_entries[i].isRejected) continue;
      final val = double.tryParse(_entryHoursCtrls[i].text.trim()) ?? 0.0;
      sum += val;
    }
    return (sum * 100).round() / 100.0;
  }

  Future<void> _submit() async {
    double? newHours;
    String? newReason;

    if (_isMultiEntry) {
      for (int i = 0; i < _entries.length; i++) {
        if (_entries[i].isRejected) continue;
        final val = double.tryParse(_entryHoursCtrls[i].text.trim());
        if (val == null || val < 0) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Please enter valid hours (0 or greater) for Entry #${i + 1}.'),
            ),
          );
          return;
        }
      }

      newHours = _calculateMultiEntryTotal();
      if (newHours <= 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Total hours must be greater than zero.'),
          ),
        );
        return;
      }

      final updatedHoursMap = <int, double>{};
      for (int i = 0; i < _entries.length; i++) {
        if (!_entries[i].isRejected) {
          updatedHoursMap[i] = double.tryParse(_entryHoursCtrls[i].text.trim()) ?? 0.0;
        }
      }

      newReason = EsarfEntryItem.buildUpdatedReasonText(
        currentReason: widget.item.reason,
        entries: _entries,
        updatedHoursMap: updatedHoursMap,
      );
    } else if (_hasHours) {
      newHours = double.tryParse(_hoursCtrl.text.trim());
      if (newHours == null || newHours <= 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Please enter a valid number of hours (greater than 0).'),
          ),
        );
        return;
      }
    }

    setState(() => _isLoading = true);
    try {
      await widget.onConfirm(newHours, newReason);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      setState(() => _isLoading = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final isValidated = item.status.trim().toLowerCase() == 'validated';
    final dateStr = item.dateFrom != null && item.dateFrom!.isNotEmpty
        ? (item.dateTo != null &&
                item.dateTo!.isNotEmpty &&
                item.dateTo != item.dateFrom
            ? '${item.dateFrom} - ${item.dateTo}'
            : item.dateFrom!)
        : '—';

    final originalTotal = item.totalHours ?? 0.0;
    final currentTotal = _isMultiEntry
        ? _calculateMultiEntryTotal()
        : (double.tryParse(_hoursCtrl.text.trim()) ?? originalTotal);
    final diff = currentTotal - originalTotal;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      backgroundColor: Colors.white,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: _isMultiEntry ? 680 : 480,
          maxHeight: _isMultiEntry ? 740 : 600,
        ),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isValidated ? 'Re-validate ESARF Request' : 'Validate ESARF Request',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              Text(
                _isMultiEntry
                    ? (isValidated
                        ? 'Adjust hours per entry below. Total hours and offset adjustment will update automatically.'
                        : 'Review and adjust hours per entry before validating.')
                    : (isValidated
                        ? 'Are you sure you want to re-validate and adjust this request?'
                        : 'Are you sure you want to validate this request?'),
                style: const TextStyle(color: Colors.black54, fontSize: 13),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Column(
                  children: [
                    _buildRow('Employee', '${item.employeeName ?? "—"} (${item.employeeNo ?? "—"})'),
                    _buildRow('Department', item.departmentName ?? '—'),
                    _buildRow('Transaction Type', item.transactionType ?? item.requestTypeName),
                    _buildRow('Date', dateStr),
                    _buildRow('Status', item.statusLabel),
                    if (_isMultiEntry)
                      _buildRow('Entries Count', '${_entries.length} entries'),
                    _buildRow('Current Total', '${originalTotal.toStringAsFixed(1)} hrs'),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              if (!_isMultiEntry) ...[
                if (_hasHours) ...[
                  TextField(
                    controller: _hoursCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Total Hours (hrs)',
                      border: OutlineInputBorder(),
                      suffixText: 'hrs',
                    ),
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 12),
                ],
              ] else ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'ENTRIES BREAKDOWN (${_entries.length})',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0F172A),
                        letterSpacing: 0.5,
                      ),
                    ),
                    Text(
                      'Adjust each entry separately',
                      style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Flexible(
                  child: Container(
                    decoration: BoxDecoration(
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: _entries.length,
                        separatorBuilder: (_, __) =>
                            const Divider(height: 1, color: Color(0xFFE2E8F0)),
                        itemBuilder: (context, index) {
                          final entry = _entries[index];
                          final isRejected = entry.isRejected;
                          return Container(
                            color: isRejected
                                ? const Color(0xFFFFF1F2)
                                : Colors.white,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 10),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF0F172A),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        '#${index + 1}',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 11,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFEFF6FF),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        entry.transactionType ??
                                            item.transactionType ??
                                            'ESARF',
                                        style: const TextStyle(
                                          color: Color(0xFF1E40AF),
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    if (isRejected) ...[
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFFFE4E6),
                                          borderRadius:
                                              BorderRadius.circular(4),
                                        ),
                                        child: const Text(
                                          'REJECTED',
                                          style: TextStyle(
                                            color: Color(0xFFBE123C),
                                            fontSize: 10,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                    ],
                                    const Spacer(),
                                    Text(
                                      (entry.dateFrom?.trim().isNotEmpty == true ||
                                              entry.dateTo?.trim().isNotEmpty == true)
                                          ? _formatReadableDateRange(
                                              entry.dateFrom,
                                              entry.dateTo,
                                            )
                                          : _formatReadableDate(entry.datesText),
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: Color(0xFF1E293B),
                                      ),
                                    ),
                                    if (entry.timesText.isNotEmpty) ...[
                                      const SizedBox(width: 6),
                                      Text(
                                        '(${entry.timesText})',
                                        style: const TextStyle(
                                            fontSize: 11,
                                            color: Color(0xFF64748B)),
                                      ),
                                    ],
                                  ],
                                ),
                                if (entry.cleanReasonText.isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  Text(
                                    '"${entry.cleanReasonText}"',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontStyle: FontStyle.italic,
                                      color: Color(0xFF475569),
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    Text(
                                      'Original: ${(entry.totalHours ?? 0.0).toStringAsFixed(1)} hrs',
                                      style: const TextStyle(
                                          fontSize: 12,
                                          color: Color(0xFF64748B)),
                                    ),
                                    const Spacer(),
                                    if (isRejected)
                                      const Text(
                                        'Excluded from total',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: Color(0xFFBE123C),
                                          fontStyle: FontStyle.italic,
                                        ),
                                      )
                                    else ...[
                                      const Text(
                                        'Adjusted Hours: ',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: Color(0xFF1E293B),
                                        ),
                                      ),
                                      SizedBox(
                                        width: 105,
                                        height: 36,
                                        child: TextField(
                                          controller: _entryHoursCtrls[index],
                                          keyboardType: const TextInputType
                                              .numberWithOptions(decimal: true),
                                          textAlign: TextAlign.center,
                                          style: const TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.bold),
                                          decoration: const InputDecoration(
                                            contentPadding:
                                                EdgeInsets.symmetric(
                                                    horizontal: 8, vertical: 8),
                                            suffixText: 'hrs',
                                            suffixStyle: TextStyle(
                                                fontSize: 11,
                                                color: Color(0xFF64748B)),
                                            border: OutlineInputBorder(),
                                            isDense: true,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: diff < 0
                      ? const Color(0xFFFFF1F2)
                      : (diff > 0
                          ? const Color(0xFFF0FDF4)
                          : const Color(0xFFF8FAFC)),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: diff < 0
                        ? const Color(0xFFFECDD3)
                        : (diff > 0
                            ? const Color(0xFFBBF7D0)
                            : const Color(0xFFCBD5E1)),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Original: ${originalTotal.toStringAsFixed(1)} hrs',
                          style: const TextStyle(
                              fontSize: 12, color: Color(0xFF64748B)),
                        ),
                        Row(
                          children: [
                            const Text(
                              'New Total: ',
                              style: TextStyle(
                                  fontSize: 12, fontWeight: FontWeight.bold),
                            ),
                            Text(
                              '${currentTotal.toStringAsFixed(1)} hrs',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF0F172A),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: diff < 0
                                    ? const Color(0xFFFFE4E6)
                                    : (diff > 0
                                        ? const Color(0xFFDCFCE7)
                                        : const Color(0xFFE2E8F0)),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                diff == 0
                                    ? 'No Change'
                                    : (diff > 0
                                        ? '+${diff.toStringAsFixed(1)} hrs'
                                        : '${diff.toStringAsFixed(1)} hrs'),
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: diff < 0
                                      ? const Color(0xFFBE123C)
                                      : (diff > 0
                                          ? const Color(0xFF15803D)
                                          : const Color(0xFF475569)),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    if (diff != 0) ...[
                      const SizedBox(height: 4),
                      Text(
                        diff < 0
                            ? '⚠️ ${(-diff).toStringAsFixed(1)} hrs will be deducted from offset balance (Offset Deducted).'
                            : '✅ ${diff.toStringAsFixed(1)} hrs will be added to offset balance (Offset Added).',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: diff < 0
                              ? const Color(0xFFBE123C)
                              : const Color(0xFF15803D),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: _isLoading
                        ? null
                        : () => Navigator.of(context).pop(false),
                    child: const Text('Cancel',
                        style: TextStyle(color: Colors.black54)),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton(
                    onPressed: _isLoading ? null : _submit,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF059669),
                    ),
                    child: _isLoading
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2,
                            ),
                          )
                        : Text(
                            isValidated
                                ? 'Re-validate & Save'
                                : 'Validate & Save',
                            style: const TextStyle(color: Colors.white),
                          ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 130,
            child: Text(
              label,
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                color: Colors.black54,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }
}

class _ValidatePerkDialogContent extends StatefulWidget {
  const _ValidatePerkDialogContent({
    required this.item,
    required this.onConfirm,
    super.key,
  });

  final AdminRequestItem item;
  final Future<void> Function() onConfirm;

  @override
  State<_ValidatePerkDialogContent> createState() =>
      _ValidatePerkDialogContentState();
}

class _ValidatePerkDialogContentState
    extends State<_ValidatePerkDialogContent> {
  bool _isLoading = false;

  Future<void> _submit() async {
    setState(() => _isLoading = true);
    try {
      await widget.onConfirm();
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      setState(() => _isLoading = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    return Dialog(
      insetPadding: const EdgeInsets.all(28),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      backgroundColor: Colors.white,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Validate Perk Request',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 16),
              const Text(
                'Are you sure you want to validate this request?',
                style: TextStyle(color: Colors.black87),
              ),
              const SizedBox(height: 16),
              _buildRow('Employee', item.employeeName ?? '—'),
              _buildRow('Employee No', item.employeeNo ?? '—'),
              _buildRow(
                'Benefit Type',
                item.perkBenefit ?? item.requestTypeName,
              ),
              if (item.perkProductName != null &&
                  item.perkProductName!.isNotEmpty)
                _buildRow('Product / Item', item.perkProductName!),
              if (item.perkQuantity != null && item.perkQuantity! > 0)
                _buildRow('Quantity', '${item.perkQuantity}'),
              if (item.perkAmount != null)
                _buildRow(
                  'Amount',
                  '₱${item.perkAmount!.toStringAsFixed(2)}',
                ),
              if (item.perkFinalAmount != null)
                _buildRow(
                  'Final Amount',
                  '₱${item.perkFinalAmount!.toStringAsFixed(2)}',
                ),
              _buildRow('Current Status', item.statusLabel),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed:
                        _isLoading ? null : () => Navigator.of(context).pop(false),
                    child: const Text('Cancel',
                        style: TextStyle(color: Colors.black54)),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton(
                    onPressed: _isLoading ? null : _submit,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF059669),
                    ),
                    child: _isLoading
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2,
                            ),
                          )
                        : const Text('Validate & Save',
                            style: TextStyle(color: Colors.white)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 130,
            child: Text(
              label,
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                color: Colors.black54,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }
}

void _showDetailModal(
  BuildContext context,
  AdminRequestItem item, {
  bool canEditApprovalAndProof = true,
}) {
  showDialog(
    context: context,
    builder: (context) => _RequestDetailModal(
      item: item,
      canEditApprovalAndProof: canEditApprovalAndProof,
    ),
  );
}

class _TravelOrderDetails {
  final String destinationsText;
  final List<String> destinationStores;
  final String departureDate;
  final String departureTime;
  final String returnDate;
  final String returnTime;
  final String transportMode;
  final String plateNo;
  final String purposeOfTravel;
  final String purposeDetails;
  final double transportBudget;
  final double mealBudget;
  final double emergencyBudget;
  final double totalBudget;
  final String costCenterCode;
  final String chargeToStore;

  _TravelOrderDetails({
    required this.destinationsText,
    required this.destinationStores,
    required this.departureDate,
    required this.departureTime,
    required this.returnDate,
    required this.returnTime,
    required this.transportMode,
    required this.plateNo,
    required this.purposeOfTravel,
    required this.purposeDetails,
    required this.transportBudget,
    required this.mealBudget,
    required this.emergencyBudget,
    required this.totalBudget,
    required this.costCenterCode,
    required this.chargeToStore,
  });

  factory _TravelOrderDetails.fromFallback(AdminRequestItem item) {
    final rawReason = item.reason ?? item.remarks ?? '';
    String destText = '';
    List<String> stores = [];
    final destMatch = RegExp(r'Destination:\s*([^|]+)', caseSensitive: false).firstMatch(rawReason);
    if (destMatch != null) {
      destText = destMatch.group(1)?.trim() ?? '';
      stores = destText.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
    }
    if (destText.isEmpty && item.storeName != null && item.storeName!.isNotEmpty) {
      destText = item.storeName!;
    }

    String purpose = '';
    final purposeMatch = RegExp(r'Purpose:\s*([^(|]+)', caseSensitive: false).firstMatch(rawReason);
    if (purposeMatch != null) {
      purpose = purposeMatch.group(1)?.trim() ?? '';
    }

    String purposeDet = '';
    final purposeDetMatch = RegExp(r'\(([^)]+)\)', caseSensitive: false).firstMatch(rawReason);
    if (purposeDetMatch != null) {
      purposeDet = purposeDetMatch.group(1)?.trim() ?? '';
    }

    String trans = '';
    final transMatch = RegExp(r'Transport:\s*([^[\n|]+)', caseSensitive: false).firstMatch(rawReason);
    if (transMatch != null) {
      trans = transMatch.group(1)?.trim() ?? '';
    }

    String plate = '';
    final plateMatch = RegExp(r'\[([^\]]+)\]', caseSensitive: false).firstMatch(rawReason);
    if (plateMatch != null) {
      plate = plateMatch.group(1)?.trim() ?? '';
    }

    double totBudget = 0.0;
    final budgetMatch = RegExp(r'Budget:\s*(?:PHP)?\s*([\d,.]+)', caseSensitive: false).firstMatch(rawReason);
    if (budgetMatch != null) {
      final s = budgetMatch.group(1)?.replaceAll(',', '');
      totBudget = double.tryParse(s ?? '') ?? 0.0;
    }

    return _TravelOrderDetails(
      destinationsText: destText.isNotEmpty ? destText : (item.storeName ?? '—'),
      destinationStores: stores,
      departureDate: item.dateFrom ?? item.startDate ?? '—',
      departureTime: item.timeFrom ?? '—',
      returnDate: item.dateTo ?? item.endDate ?? item.dateFrom ?? '—',
      returnTime: item.timeTo ?? '—',
      transportMode: trans.isNotEmpty ? trans : 'Not specified',
      plateNo: plate,
      purposeOfTravel: purpose.isNotEmpty ? purpose : 'Not specified',
      purposeDetails: purposeDet,
      transportBudget: totBudget,
      mealBudget: 0.0,
      emergencyBudget: 0.0,
      totalBudget: totBudget,
      costCenterCode: '000000',
      chargeToStore: item.storeName ?? '—',
    );
  }

  _TravelOrderDetails copyWithMap(Map<String, dynamic> row) {
    List<String> stores = List<String>.from(destinationStores);
    if (row['destination_stores'] is List) {
      stores = (row['destination_stores'] as List).map((e) => e.toString()).toList();
    }
    String dest = row['destinations']?.toString() ?? destinationsText;
    if (dest.isEmpty && stores.isNotEmpty) {
      dest = stores.join(', ');
    }

    final tBudget = (row['transport_budget'] is num)
        ? (row['transport_budget'] as num).toDouble()
        : (double.tryParse(row['transport_budget']?.toString() ?? '') ?? transportBudget);
    final mBudget = (row['meal_budget'] is num)
        ? (row['meal_budget'] as num).toDouble()
        : (double.tryParse(row['meal_budget']?.toString() ?? '') ?? mealBudget);
    final eBudget = (row['emergency_budget'] is num)
        ? (row['emergency_budget'] as num).toDouble()
        : (double.tryParse(row['emergency_budget']?.toString() ?? '') ?? emergencyBudget);
    double tot = (row['total_budget'] is num)
        ? (row['total_budget'] as num).toDouble()
        : (double.tryParse(row['total_budget']?.toString() ?? '') ?? totalBudget);
    if (tot == 0.0 && (tBudget > 0 || mBudget > 0 || eBudget > 0)) {
      tot = tBudget + mBudget + eBudget;
    }

    return _TravelOrderDetails(
      destinationsText: dest.isNotEmpty ? dest : destinationsText,
      destinationStores: stores.isNotEmpty ? stores : destinationStores,
      departureDate: row['departure_date']?.toString() ?? departureDate,
      departureTime: row['departure_time']?.toString() ?? departureTime,
      returnDate: row['return_date']?.toString() ?? returnDate,
      returnTime: row['return_time']?.toString() ?? returnTime,
      transportMode: row['transport_mode']?.toString() ?? transportMode,
      plateNo: row['plate_no']?.toString() ?? plateNo,
      purposeOfTravel: row['purpose_of_travel']?.toString() ?? purposeOfTravel,
      purposeDetails: row['purpose_details']?.toString() ?? purposeDetails,
      transportBudget: tBudget,
      mealBudget: mBudget,
      emergencyBudget: eBudget,
      totalBudget: tot,
      costCenterCode: row['cost_center_code']?.toString() ?? costCenterCode,
      chargeToStore: row['charge_to_store']?.toString() ?? chargeToStore,
    );
  }
}

class _DetailGridItem {
  final String label;
  final String value;
  final Widget? trailingBadge;

  const _DetailGridItem(this.label, this.value, {this.trailingBadge});
}

class _RequestDetailModal extends StatefulWidget {
  const _RequestDetailModal({
    super.key,
    required this.item,
    this.canEditApprovalAndProof = true,
  });
  final AdminRequestItem item;
  final bool canEditApprovalAndProof;

  @override
  State<_RequestDetailModal> createState() => _RequestDetailModalState();

  static Future<void> _launchUrlInBrowser(String url) => _RequestDetailModalState._launchUrlInBrowser(url);
  static String _getDirectProofImageUrl(String url) => _RequestDetailModalState._getDirectProofImageUrl(url);
  static String? _extractDriveFileId(String url) => _RequestDetailModalState._extractDriveFileId(url);
  static Widget _buildProofImageWidget(
    String url, {
    required BoxFit fit,
    Widget Function(BuildContext, Widget, ImageChunkEvent?)? loadingBuilder,
    Widget Function(BuildContext, Object, StackTrace?)? errorBuilder,
  }) =>
      _RequestDetailModalState._buildProofImageWidget(
        url,
        fit: fit,
        loadingBuilder: loadingBuilder,
        errorBuilder: errorBuilder,
      );
  static Future<String?> reverseGeocodeCoordinates(double lat, double lon) =>
      _RequestDetailModalState.reverseGeocodeCoordinates(lat, lon);
  static void _showProofPreviewDialog(
    BuildContext context,
    String rawUrl, {
    String? title,
    String? proofTime,
    String? proofLocation,
    String? proofId,
    String? proofSource,
    String? employeeName,
    String? employeeId,
    String? storeName,
    String? department,
    List<RequestProofItem>? allProofs,
    int initialIndex = 0,
  }) =>
      _RequestDetailModalState._showProofPreviewDialog(
        context,
        rawUrl,
        title: title,
        proofTime: proofTime,
        proofLocation: proofLocation,
        proofId: proofId,
        proofSource: proofSource,
        employeeName: employeeName,
        employeeId: employeeId,
        storeName: storeName,
        department: department,
        allProofs: allProofs,
        initialIndex: initialIndex,
      );
  static void _unusedLegacyProofPreviewDialog(BuildContext context, String rawUrl, {String? title}) =>
      _RequestDetailModalState._unusedLegacyProofPreviewDialog(context, rawUrl, title: title);
}

class _RequestDetailModalState extends State<_RequestDetailModal> {
  AdminRequestItem get item => widget.item;
  final List<RequestProofItem> _adminAttachedProofs = [];
  final Set<String> _removedProofUrls = <String>{};

  _TravelOrderDetails? _travelDetails;

  @override
  void initState() {
    super.initState();
    if (widget.item.category == AdminRequestCategory.travelOrder) {
      _travelDetails = _TravelOrderDetails.fromFallback(widget.item);
      _fetchTravelOrderDetails();
    }
  }

  Future<void> _fetchTravelOrderDetails() async {
    try {
      final res = await Supabase.instance.client
          .from('travel_order_request_details')
          .select('*')
          .eq('request_id', widget.item.requestId)
          .maybeSingle();
      if (res != null && mounted) {
        setState(() {
          _travelDetails = (_travelDetails ?? _TravelOrderDetails.fromFallback(widget.item)).copyWithMap(res);
        });
      }
    } catch (e) {
      debugPrint('[TravelOrderDetails] Non-fatal error loading travel order details: $e');
    }
  }

  Future<void> _editApprovalStepStatus(
    BuildContext context,
    AdminRequestItem request,
    Map<String, dynamic> raw,
  ) async {
    final stepOrder = int.tryParse(
      (raw['step_order'] ?? raw['approval_step_order'] ?? '').toString(),
    );
    if (stepOrder == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('This approval step has no editable step order.')),
      );
      return;
    }

    final currentStatus = (raw['status'] ?? 'pending').toString().toLowerCase();
    final nextStatus = await showDialog<String>(
      context: context,
      builder: (_) => _ApprovalStatusDialog(
        approverName: (raw['approver_name'] ?? raw['name'] ?? 'Approver').toString(),
        initialStatus: currentStatus,
      ),
    );
    if (nextStatus == null || nextStatus == currentStatus || !mounted) return;

    final result = await AdminRequestsService.updateApprovalStepStatus(
      requestId: request.requestId,
      stepOrder: stepOrder,
      status: nextStatus,
    );
    if (!mounted) return;

    final failed = result.toLowerCase().startsWith('failed');
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(result)));
    if (failed) return;

    setState(() {
      raw['status'] = nextStatus;
      raw['acted_at'] = nextStatus == 'pending' ? null : DateTime.now().toIso8601String();
    });
  }

  Future<void> _removeAdminAttachedProof(
    BuildContext context,
    AdminRequestItem request,
    RequestProofItem proof,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Remove photo proof?'),
        content: const Text('This removes the photo proof from this request. The original system photo will not be deleted.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFB91C1C)),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final currentReason = (request.rawRow['reason'] ?? request.reason ?? request.remarks ?? '').toString();
    final proofPattern = RegExp(
      r'\s*\[Proof:\s*' + RegExp.escape(proof.proofUrl.trim()) +
          r'\](?:\s*\[(?:ProofSource|ProofTime|ProofLoc|ProofId):[^\]]*\])*',
      caseSensitive: false,
    );
    final updatedReason = currentReason.replaceAll(proofPattern, '').replaceAll(RegExp(r'[ \t]{2,}'), ' ').trim();
    final result = await AdminRequestsService.updateRequestData(
      requestId: request.requestId,
      isPerk: false,
      reason: updatedReason,
    );
    if (!mounted) return;

    if (result.toLowerCase().startsWith('failed')) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(result)));
      return;
    }
    request.rawRow['reason'] = updatedReason;
    request.rawRow['remarks'] = updatedReason;
    setState(() {
      _adminAttachedProofs.remove(proof);
      _removedProofUrls.add(proof.proofUrl.trim());
    });
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Photo proof removed.')));
  }

  String _formatDateMDY(String? dateStr) {
    return _formatReadableDate(dateStr);
  }

  String _formatCurrency(double amount) {
    if (amount == 0.0) return '0.00';
    final parts = amount.toStringAsFixed(2).split('.');
    final intPart = parts[0].replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (Match m) => '${m[1]},',
    );
    return '$intPart.${parts[1]}';
  }

  Widget _buildTravelItineraryCard(BuildContext context, _TravelOrderDetails details) {
    final hasCompanyVehicle = details.transportMode.toLowerCase().contains('company vehicle') || details.plateNo.isNotEmpty;
    final hasOthersPurpose = details.purposeOfTravel.toLowerCase().contains('others') || details.purposeDetails.isNotEmpty;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: HygColors.border),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.explore_outlined, size: 16, color: Color(0xFF64748B)),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Travel Itinerary & Specific Work Intent',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: HygColors.ink,
                  ),
                ),
              ),
              OutlinedButton.icon(
                onPressed: () => RequestPdfService.downloadRequestPdf(
                  context: context,
                  item: item,
                  travelDetails: _travelDetails,
                ),
                icon: const Icon(Icons.picture_as_pdf_outlined, size: 14, color: Color(0xFFDC2626)),
                label: const Text('Download PDF', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFFDC2626))),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: Color(0xFFFECACA), width: 0.8),
                  backgroundColor: const Color(0xFFFEF2F2),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Divider(height: 1, color: Color(0xFFF1F5F9)),
          const SizedBox(height: 12),

          // Travel Order No & Submitted Date Banner
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Travel Order No: ',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF64748B),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEFF6FF),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: const Color(0xFFBFDBFE), width: 0.8),
                      ),
                      child: Text(
                        item.travelOrderNo,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF1E40AF),
                          letterSpacing: 0.4,
                        ),
                      ),
                    ),
                  ],
                ),
                if (item.submittedAt != null)
                  Text(
                    'Submitted: ${_formatDateMDY(item.submittedAt)}',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: Color(0xFF64748B),
                    ),
                  ),
              ],
            ),
          ),

          // Destination Stores
          const Text(
            'Destination Store(s)',
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: Color(0xFF64748B)),
          ),
          const SizedBox(height: 3),
          Text(
            details.destinationsText.isNotEmpty ? details.destinationsText : 'Not specified',
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: HygColors.ink),
          ),
          const SizedBox(height: 12),

          // Departure Date & Time
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Departure Date',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: Color(0xFF64748B)),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      _formatDateMDY(details.departureDate),
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: HygColors.ink),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Departure Time',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: Color(0xFF64748B)),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      _format12HourTime(details.departureTime).isNotEmpty
                          ? _format12HourTime(details.departureTime)
                          : (details.departureTime.isNotEmpty ? details.departureTime : '—'),
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: HygColors.ink),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Return Date & Time
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Return Date',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: Color(0xFF64748B)),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      _formatDateMDY(details.returnDate),
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: HygColors.ink),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Return Time',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: Color(0xFF64748B)),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      _format12HourTime(details.returnTime).isNotEmpty
                          ? _format12HourTime(details.returnTime)
                          : (details.returnTime.isNotEmpty ? details.returnTime : '—'),
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: HygColors.ink),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Transport Mode & Purpose
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Specific Mode of Transport',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: Color(0xFF64748B)),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      details.transportMode.isNotEmpty ? details.transportMode : 'Not specified',
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: HygColors.ink),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Purpose of Travel',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: Color(0xFF64748B)),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      details.purposeOfTravel.isNotEmpty ? details.purposeOfTravel : 'Not specified',
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: HygColors.ink),
                    ),
                  ],
                ),
              ),
            ],
          ),

          // Boxed Plate No (if company vehicle or specified)
          if (hasCompanyVehicle) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border.all(color: const Color(0xFFE2E8F0)),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Vehicle Plate No. *',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      border: Border.all(color: const Color(0xFFCBD5E1)),
                      borderRadius: BorderRadius.circular(6),
                      color: Colors.white,
                    ),
                    child: Text(
                      details.plateNo.isNotEmpty ? details.plateNo : 'None specified',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: details.plateNo.isNotEmpty ? HygColors.ink : const Color(0xFF94A3B8),
                        fontStyle: details.plateNo.isNotEmpty ? FontStyle.normal : FontStyle.italic,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          // Boxed Specific Detailed Operational Tasks (if Others or specified)
          if (hasOthersPurpose) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border.all(color: const Color(0xFFE2E8F0)),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Specific Detailed Operational Tasks*',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    width: double.infinity,
                    constraints: const BoxConstraints(minHeight: 46),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      border: Border.all(color: const Color(0xFFCBD5E1)),
                      borderRadius: BorderRadius.circular(6),
                      color: Colors.white,
                    ),
                    child: Text(
                      details.purposeDetails.isNotEmpty ? details.purposeDetails : 'No detailed tasks provided.',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: details.purposeDetails.isNotEmpty ? HygColors.ink : const Color(0xFF94A3B8),
                        fontStyle: details.purposeDetails.isNotEmpty ? FontStyle.normal : FontStyle.italic,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildExpenseRow(String title, String subtitle, double amount) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: RichText(
            text: TextSpan(
              style: const TextStyle(fontSize: 12, color: HygColors.ink),
              children: [
                TextSpan(
                  text: title,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                TextSpan(
                  text: ' $subtitle',
                  style: const TextStyle(fontSize: 11, color: Color(0xFF64748B), fontWeight: FontWeight.normal),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 12),
        Container(
          width: 125,
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            border: Border.all(color: const Color(0xFFCBD5E1)),
            borderRadius: BorderRadius.circular(6),
          ),
          alignment: Alignment.centerLeft,
          child: Row(
            children: [
              const Text(
                '₱ ',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF64748B)),
              ),
              Expanded(
                child: Text(
                  _formatCurrency(amount),
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: HygColors.ink),
                  textAlign: TextAlign.right,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTravelFinancialCard(BuildContext context, _TravelOrderDetails details) {
    double transportCost = details.transportBudget;
    if (transportCost == 0 && details.mealBudget == 0 && details.emergencyBudget == 0 && details.totalBudget > 0) {
      transportCost = details.totalBudget;
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: HygColors.border),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: const [
              Icon(Icons.payments_outlined, size: 16, color: Color(0xFF64748B)),
              SizedBox(width: 8),
              Text(
                'Financial Authorization & Per Diem Allowances',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: HygColors.ink,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Divider(height: 1, color: Color(0xFFF1F5F9)),
          const SizedBox(height: 12),

          // Table Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: const [
              Text(
                'Expense Classification',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF64748B)),
              ),
              Text(
                'Pre-authorized Budget',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF64748B)),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Row 1: Transport Costs
          _buildExpenseRow(
            'Transport Costs',
            '(Fuel, Tolls, Commuter Fares)',
            transportCost,
          ),
          const SizedBox(height: 8),

          // Row 2: Meal / Per Diem Allowance
          _buildExpenseRow(
            'Meal / Per Diem Allowance',
            '(Standard Food Rate)',
            details.mealBudget,
          ),
          const SizedBox(height: 8),

          // Row 3: Emergency Out-of-Pocket Expense
          _buildExpenseRow(
            'Emergency Out-of-Pocket Expense',
            '(Capped Parts/Tools)',
            details.emergencyBudget,
          ),
          const SizedBox(height: 10),

          // Total Row
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFFFFBEB),
              border: Border.all(color: const Color(0xFFFDE68A)),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Total Pre-authorized Budget',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: HygColors.ink),
                ),
                Text(
                  '₱ ${_formatCurrency(details.totalBudget)}',
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Color(0xFFB45309)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Accounting Fund Source & Control Codes
          const Text(
            'Accounting Fund Source & Control Codes',
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF64748B)),
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Cost Center Code',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: Color(0xFF64748B)),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      details.costCenterCode.isNotEmpty ? details.costCenterCode : '000000',
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: HygColors.ink),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Charge to Store/Branch',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: Color(0xFF64748B)),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      details.chargeToStore.isNotEmpty ? details.chargeToStore : (item.storeName ?? '—'),
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: HygColors.ink),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTravelApprovalTimelineCard(BuildContext context, AdminRequestItem item) {
    final hasTimeline = item.approvalSummary.isNotEmpty || item.isAutoApprovedBirthdayGrant;
    final cleanStore = _cleanTimelineStoreName(
      item.storeName,
      departmentName: item.departmentName,
    );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: HygColors.border),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.account_tree_outlined, size: 16, color: Color(0xFF64748B)),
              const SizedBox(width: 8),
              const Text(
                'Approval Timeline',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: HygColors.ink,
                ),
              ),
              if (cleanStore != null) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: _buildTimelineStoreBadge(cleanStore),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          const Divider(height: 1, color: Color(0xFFF1F5F9)),
          const SizedBox(height: 10),
          if (hasTimeline)
            _buildGlobalApprovalTimeline(context, item)
          else
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'No approval steps recorded.',
                style: TextStyle(fontSize: 12, color: Color(0xFF64748B), fontStyle: FontStyle.italic),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isEsarf = item.category == AdminRequestCategory.esarf;
    final entries = isEsarf
        ? (item.entries.isNotEmpty
            ? item.entries
            : EsarfEntryItem.parseEsarfEntriesFromReason(item.rawRow))
        : <EsarfEntryItem>[];

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 40, vertical: 30),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      backgroundColor: Colors.white,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: 580,
          maxHeight: 780,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header Bar (White)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(10)),
                border: Border(bottom: BorderSide(color: HygColors.border)),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 18,
                    backgroundColor: HygColors.gold,
                    child: Text(
                      (item.employeeName != null && item.employeeName!.isNotEmpty)
                          ? item.employeeName![0].toUpperCase()
                          : 'E',
                      style: const TextStyle(fontWeight: FontWeight.bold, color: HygColors.ink, fontSize: 16),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.employeeName ?? 'Employee Request Details',
                          style: const TextStyle(color: HygColors.ink, fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 2),
                        if (item.category == AdminRequestCategory.travelOrder || item.employeeNo != null) ...[
                          Row(
                            children: [
                              if (item.category == AdminRequestCategory.travelOrder) ...[
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1.5),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFEFF6FF),
                                    border: Border.all(color: const Color(0xFFBFDBFE)),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    item.travelOrderNo,
                                    style: const TextStyle(
                                      color: Color(0xFF1D4ED8),
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0.3,
                                    ),
                                  ),
                                ),
                                if (item.employeeNo != null) const SizedBox(width: 8),
                              ],
                              if (item.employeeNo != null)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFEF3C7),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    'Emp #${item.employeeNo}',
                                    style: const TextStyle(color: Color(0xFFB45309), fontSize: 11, fontWeight: FontWeight.w600),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 4),
                        ],
                        Text(
                          '${item.departmentName ?? 'Department'} • ${item.storeName ?? 'Store'}',
                          style: const TextStyle(color: Color(0xFF64748B), fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                  if (widget.canEditApprovalAndProof &&
                      item.category == AdminRequestCategory.esarf) ...[
                    OutlinedButton.icon(
                      onPressed: () => _showAttachPhotoProofDialog(
                        context,
                        item,
                        onSaved: (proof) => setState(() {
                          _removedProofUrls.remove(proof.proofUrl.trim());
                          _adminAttachedProofs.add(proof);
                        }),
                      ),
                      icon: const Icon(Icons.add_a_photo_outlined, size: 15),
                      label: const Text('Attach photo proof'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF0369A1),
                        side: const BorderSide(color: Color(0xFFBAE6FD)),
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
                        textStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                      ),
                    ),
                    const SizedBox(width: 4),
                  ],
                  IconButton(
                    icon: const Icon(Icons.close, color: Color(0xFF64748B), size: 20),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),

            // Content Body
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // ESARF Layout
                    if (isEsarf) ...[
                      _buildEsarfEntriesTable(context, item, entries),
                      if (_adminAttachedProofs.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        _buildReasonCard(
                          context,
                          item,
                          'Photo proof attached by admin',
                          _adminAttachedProofs,
                          photoTitlePrefix: 'Admin attached proof',
                          onRemove: (proof) => _removeAdminAttachedProof(context, item, proof),
                        ),
                      ],
                    ] else if (item.category == AdminRequestCategory.travelOrder) ...[
                      // Travel Order Layout (3 Distinct Cards)
                      if (item.status.trim().toLowerCase() == 'rejected' && item.rejectedReason != null && item.rejectedReason!.trim().isNotEmpty) ...[
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFEF2F2),
                            border: Border.all(color: const Color(0xFFFCA5A5)),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Reason for Rejection:',
                                style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFFB91C1C)),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                item.rejectedReason!,
                                style: const TextStyle(fontSize: 12, color: Color(0xFF7F1D1D)),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                      ],

                      // Card 1: Travel Itinerary & Specific Work Intent
                      _buildTravelItineraryCard(context, _travelDetails ?? _TravelOrderDetails.fromFallback(item)),
                      const SizedBox(height: 14),

                      // Card 2: Financial Authorization & Per Diem Allowances
                      _buildTravelFinancialCard(context, _travelDetails ?? _TravelOrderDetails.fromFallback(item)),
                      const SizedBox(height: 14),

                      // Card 3: Approval Timeline
                      _buildTravelApprovalTimelineCard(context, item),

                      // Attached Proofs if any
                      if (item.proofs.isNotEmpty || (item.proofUrl != null && item.proofUrl!.isNotEmpty)) ...[
                        const SizedBox(height: 14),
                        _buildReasonCard(
                          context,
                          item,
                          'Travel Documentation & Attachments',
                          item.proofs,
                          fallbackProofUrl: item.proofUrl,
                          fallbackProofTime: item.isGallery ? null : item.proofTime,
                          fallbackProofLocation: item.isGallery ? null : item.proofLocation,
                          fallbackProofId: item.isGallery ? null : item.proofId,
                          fallbackProofSource: item.proofSource,
                        ),
                      ],
                    ] else ...[
                      // Leave & Perk Details
                      _buildNonEsarfDetails(context, item),

                      // Global Reason (Only for Non-ESARF)
                      if ((item.reason != null && item.reason!.isNotEmpty) || (item.remarks != null && item.remarks!.isNotEmpty) || item.proofs.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        _buildReasonCard(
                          context,
                          item,
                          item.cleanReasonText.isNotEmpty ? item.cleanReasonText : (item.reason ?? item.remarks ?? '—'),
                          item.proofs,
                          fallbackProofUrl: item.proofUrl,
                          fallbackProofTime: item.isGallery ? null : item.proofTime,
                          fallbackProofLocation: item.isGallery ? null : item.proofLocation,
                          fallbackProofId: item.isGallery ? null : item.proofId,
                          fallbackProofSource: item.proofSource,
                        ),
                      ],

                      // Global Workflow Timeline (Only for Non-ESARF)
                      if (item.approvalSummary.isNotEmpty || item.isAutoApprovedBirthdayGrant) ...[
                        const SizedBox(height: 14),
                        _buildApprovalTimelineCard(
                          context,
                          _buildGlobalApprovalTimeline(context, item),
                          storeName: item.storeName,
                          departmentName: item.departmentName,
                        ),
                      ],
                    ],
                  ],
                ),
              ),
            ),

            // Footer
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: HygColors.border)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (isEsarf ||
                      item.category == AdminRequestCategory.leave ||
                      item.category == AdminRequestCategory.travelOrder) ...[
                    ElevatedButton.icon(
                      onPressed: () => RequestPdfService.downloadRequestPdf(
                        context: context,
                        item: item,
                        travelDetails: _travelDetails,
                      ),
                      icon: const Icon(Icons.picture_as_pdf_outlined, size: 15, color: Colors.white),
                      label: Text(item.category == AdminRequestCategory.travelOrder
                          ? 'Download Travel Order (PDF)'
                          : 'Download Request (PDF)'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFDC2626),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                        textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  ElevatedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: HygColors.ink,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                    ),
                    child: const Text('Close', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEsarfEntriesTable(BuildContext context, AdminRequestItem item, List<EsarfEntryItem> entries) {
    final list = entries.isNotEmpty
        ? entries
        : [
            EsarfEntryItem(
              id: item.requestId,
              requestId: item.requestId,
              dateFrom: item.dateFrom,
              dateTo: item.dateTo,
              timeFrom: item.timeFrom,
              timeTo: item.timeTo,
              timeSchedule: item.timeSchedule,
              dayOff: item.dayOff,
              payrollClass: item.payrollClass,
              transactionType: item.transactionType ?? item.requestTypeName,
              totalHours: item.totalHours,
              reason: item.cleanReasonText.isNotEmpty ? item.cleanReasonText : null,
              status: item.status,
              proofUrl: item.proofUrl,
              proofTime: item.proofTime,
              proofLocation: item.proofLocation,
              proofId: item.proofId,
              breakTime: item.breakTime,
              breakFrom: item.breakFrom,
              breakTo: item.breakTo,
              proofs: item.proofs,
            ),
          ];

    if (list.length > 1) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              children: [
                const Icon(Icons.layers_outlined, size: 16, color: HygColors.ink),
                const SizedBox(width: 6),
                Text(
                  'Request Entries (${list.length})',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: HygColors.ink,
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEFF6FF),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFBFDBFE)),
                  ),
                  child: Text(
                    '${list.length} separate entries',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF1D4ED8),
                    ),
                  ),
                ),
              ],
            ),
          ),
          for (int i = 0; i < list.length; i++) ...[
            Container(
              margin: const EdgeInsets.only(bottom: 14),
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border.all(color: HygColors.border),
                borderRadius: BorderRadius.circular(10),
              ),
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildEntryTopHeader(item, list[i], i + 1),
                  const SizedBox(height: 12),
                  const Divider(height: 1, color: HygColors.border),
                  const SizedBox(height: 12),
                  _buildDetailGrid(_buildEsarfEntryGridItems(list[i]), cols: 3),
                  if ((list[i].adjustmentReason ?? item.adjustmentReason) != null &&
                      (list[i].adjustmentReason ?? item.adjustmentReason)!.trim().isNotEmpty) ...[
                    const SizedBox(height: 12),
                    _buildAdjustmentReasonCard(
                        (list[i].adjustmentReason ?? item.adjustmentReason)!),
                  ],
                  if (list[i].cleanReasonText.isNotEmpty || list[i].proofs.isNotEmpty || (list[i].proofUrl != null && list[i].proofUrl!.isNotEmpty)) ...[
                    const SizedBox(height: 12),
                    _buildReasonCard(
                      context,
                      item,
                      list[i].cleanReasonText,
                      list[i].proofs,
                      photoTitlePrefix: 'Request #${i + 1} (${list[i].txAbbr})',
                      fallbackProofUrl: list[i].proofUrl,
                      fallbackProofTime: list[i].isGallery ? null : list[i].proofTime,
                      fallbackProofLocation: list[i].isGallery ? null : list[i].proofLocation,
                      fallbackProofId: list[i].isGallery ? null : list[i].proofId,
                      fallbackProofSource: list[i].proofSource,
                      onRemove: (proof) => _removeAdminAttachedProof(context, item, proof),
                    ),
                  ],
                  if ((list[i].offsetSourceLabel != null && list[i].offsetSourceLabel!.isNotEmpty) ||
                      (list[i].offsetSourceReason != null && list[i].offsetSourceReason!.isNotEmpty)) ...[
                    const SizedBox(height: 12),
                    _buildOffsetBasisCard(
                      list[i].offsetSourceLabel,
                      list[i].offsetSourceReason,
                    ),
                  ],
                  if (item.approvalSummary.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    _buildApprovalTimelineCard(
                      context,
                      _buildApprovalTimelineForEntry(context, item, list[i]),
                      storeName: item.storeName,
                      departmentName: item.departmentName,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      );
    }

    // Single entry ESARF
    final entry = list.first;
    final singleReason = entry.cleanReasonText.isNotEmpty
        ? entry.cleanReasonText
        : item.cleanReasonText;
    final singleProofs = entry.proofs.isNotEmpty ? entry.proofs : item.proofs;
    final singleProofUrl = (entry.proofUrl != null && entry.proofUrl!.isNotEmpty)
        ? entry.proofUrl
        : item.proofUrl;
    final singleAdjReason = entry.adjustmentReason ?? item.adjustmentReason;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Entry Details Card
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: HygColors.border),
            borderRadius: BorderRadius.circular(10),
          ),
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildEntryTopHeader(item, entry, 1),
              const SizedBox(height: 12),
              const Divider(height: 1, color: HygColors.border),
              const SizedBox(height: 12),
              _buildDetailGrid(_buildEsarfEntryGridItems(entry), cols: 3),
              if (singleAdjReason != null && singleAdjReason.trim().isNotEmpty) ...[
                const SizedBox(height: 12),
                _buildAdjustmentReasonCard(singleAdjReason),
              ],
            ],
          ),
        ),

        // Reason Card
        if (singleReason.isNotEmpty || singleProofs.isNotEmpty || (singleProofUrl != null && singleProofUrl.isNotEmpty)) ...[
          const SizedBox(height: 14),
          _buildReasonCard(
            context,
            item,
            singleReason,
            singleProofs,
            photoTitlePrefix: 'Request #1 (${entry.txAbbr})',
            fallbackProofUrl: singleProofUrl,
            fallbackProofTime: (entry.isGallery || item.isGallery) ? null : (entry.proofTime ?? (entry.proofs.isNotEmpty ? null : item.proofTime)),
            fallbackProofLocation: (entry.isGallery || item.isGallery) ? null : (entry.proofLocation ?? (entry.proofs.isNotEmpty ? null : item.proofLocation)),
            fallbackProofId: (entry.isGallery || item.isGallery) ? null : (entry.proofId ?? (entry.proofs.isNotEmpty ? null : item.proofId)),
            fallbackProofSource: entry.proofSource ?? item.proofSource,
            onRemove: (proof) => _removeAdminAttachedProof(context, item, proof),
          ),
        ],

        // Offset Basis Card (Approved Offset Request / Admin Credit)
        if (((entry.offsetSourceLabel ?? item.offsetSourceLabel)?.isNotEmpty ?? false) ||
            ((entry.offsetSourceReason ?? item.offsetSourceReason)?.isNotEmpty ?? false)) ...[
          const SizedBox(height: 14),
          _buildOffsetBasisCard(
            entry.offsetSourceLabel ?? item.offsetSourceLabel,
            entry.offsetSourceReason ?? item.offsetSourceReason,
          ),
        ],

        // Approval Workflow Timeline
        if (item.approvalSummary.isNotEmpty || item.isAutoApprovedBirthdayGrant) ...[
          const SizedBox(height: 14),
          _buildApprovalTimelineCard(
            context,
            _buildApprovalTimelineForEntry(context, item, entry),
            storeName: item.storeName,
            departmentName: item.departmentName,
          ),
        ],
      ],
    );
  }

  Widget _buildEntryTopHeader(AdminRequestItem item, EsarfEntryItem entry, int index) {
    final entryStatusLower = (entry.status ?? '').toLowerCase().trim();
    final itemStatusLower = item.status.toLowerCase().trim();

    final isRejected = entry.isRejected || entryStatusLower == 'rejected' || itemStatusLower == 'rejected';
    final isValidated = itemStatusLower == 'validated' || entryStatusLower == 'validated';
    final isApproved = !isRejected && !isValidated && (entryStatusLower == 'approved' || itemStatusLower == 'approved');

    // Pre-approved status is strictly for scheduled OT or Offset only
    final entryTx = (entry.transactionType ?? entry.txAbbr).toLowerCase().trim();
    final isEntryFioObUtCs = entryTx.contains('fio') ||
        entryTx.contains('punch') ||
        entryTx.contains('ob') ||
        entryTx.contains('business') ||
        entryTx.contains('undertime') ||
        entryTx.contains('ut') ||
        entryTx.contains('change of schedule') ||
        entryTx.contains('cs');
    final isEntryOtOrOffset = !isEntryFioObUtCs &&
        (entryTx == 'ot' ||
            entryTx == 'overtime' ||
            entryTx.contains('overtime') ||
            (entryTx.contains('offset') && !entryTx.contains('use_offset') && !entryTx.contains('use offset')));
    final hasEntryProof = entry.proofs.isNotEmpty || (entry.proofUrl != null && entry.proofUrl!.trim().isNotEmpty);
    final isEntryEvent = (entry.eventName != null && entry.eventName!.trim().isNotEmpty) ||
        RegExp(r'(?:^|[\s\[(])(event|activity):', caseSensitive: false).hasMatch(entry.reason ?? '');
    final isPreApproved = !isRejected &&
        !isValidated &&
        !isApproved &&
        isEntryOtOrOffset &&
        !hasEntryProof &&
        (item.isPreApprovedStatus || isEntryEvent || item.status.contains('pre_approved') || item.status.contains('pre-approved'));

    final resolvedStatus = isRejected
        ? 'rejected'
        : (isValidated
            ? 'validated'
            : (isApproved
                ? 'approved'
                : (isPreApproved
                    ? (item.hasAnyApprovedStep ? 'pre_approved' : 'pre_approved_pending')
                    : 'pending')));

    return Row(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
          decoration: BoxDecoration(
            color: const Color(0xFFFEF3C7),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Text(
            '#$index',
            style: const TextStyle(
              color: Color(0xFFB45309),
              fontSize: 11,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
          decoration: BoxDecoration(
            color: const Color(0xFFEFF6FF),
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: const Color(0xFFBFDBFE)),
          ),
          child: Text(
            entry.txAbbr,
            style: const TextStyle(
              color: Color(0xFF1D4ED8),
              fontSize: 11,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        const Spacer(),
        _buildStatusBadge(resolvedStatus),
      ],
    );
  }

  String _formatHoursDisplay(String raw) {
    var v = raw.trim();
    v = v.replaceAll(RegExp(r'^(?:orig(?:inal)?(?:hours)?|actual):\s*', caseSensitive: false), '').trim();
    if (!v.toLowerCase().endsWith('hrs') && !v.toLowerCase().endsWith('hr')) {
      v = '$v hrs';
    }
    return v;
  }

  List<_DetailGridItem> _buildEsarfEntryGridItems(EsarfEntryItem entry) {
    final formattedTime = _formatTimeRange(entry.timeFrom, entry.timeTo);
    final displayTime = formattedTime.isNotEmpty
        ? formattedTime
        : (_format12HourTime(entry.timesText).isNotEmpty
            ? _format12HourTime(entry.timesText)
            : '—');

    final breakTimeVal = entry.breakTimeText.isNotEmpty
        ? entry.breakTimeText
        : item.breakTimeText;

    final payrollClassVal = (entry.payrollClass ?? item.payrollClass)?.trim();

    final origVal = entry.origHours ?? item.origHours;
    final actualVal = entry.actualHours ?? item.actualHours;

    Widget? hoursBadge;
    if (origVal != null && origVal.trim().isNotEmpty) {
      hoursBadge = Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
        decoration: BoxDecoration(
          color: const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: const Color(0xFFCBD5E1)),
        ),
        child: Text(
          'Actual Hrs: ${_formatHoursDisplay(origVal)}',
          style: const TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w600,
            color: Color(0xFF475569),
          ),
        ),
      );
    } else if (actualVal != null && actualVal.trim().isNotEmpty) {
      hoursBadge = Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
        decoration: BoxDecoration(
          color: const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: const Color(0xFFCBD5E1)),
        ),
        child: Text(
          'Actual: ${_formatHoursDisplay(actualVal)}',
          style: const TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w600,
            color: Color(0xFF475569),
          ),
        ),
      );
    }

    final items = <_DetailGridItem>[
      _DetailGridItem('Payroll Class', (payrollClassVal != null && payrollClassVal.isNotEmpty) ? payrollClassVal : '—'),
      _DetailGridItem('Schedule', entry.timeScheduleText.isNotEmpty ? entry.timeScheduleText : (item.timeSchedule ?? '—')),
      _DetailGridItem('Day Off', entry.dayOffText.isNotEmpty ? entry.dayOffText : (item.dayOff ?? '—')),
      _DetailGridItem(
        'Date',
        (entry.dateFrom?.trim().isNotEmpty == true ||
                entry.dateTo?.trim().isNotEmpty == true)
            ? _formatReadableDateRange(entry.dateFrom, entry.dateTo)
            : (entry.datesText.isNotEmpty
                ? _formatReadableDate(entry.datesText)
                : _formatReadableDateRange(item.dateFrom, item.dateTo)),
      ),
      _DetailGridItem('Time', displayTime != '—' ? displayTime : (_formatTimeRange(item.timeFrom, item.timeTo).isNotEmpty ? _formatTimeRange(item.timeFrom, item.timeTo) : '—')),
      _DetailGridItem(
        'Total Hours',
        (entry.totalHours ?? item.totalHours) != null
            ? '${(entry.totalHours ?? item.totalHours)!.toStringAsFixed(1)} hrs'
            : '—',
        trailingBadge: hoursBadge,
      ),
      if (breakTimeVal.isNotEmpty)
        _DetailGridItem('Break Time', breakTimeVal),
    ];
    return items;
  }

  Widget _buildOffsetBasisCard(String? label, String? sourceReason) {
    final safeLabel = (label ?? '').trim();
    final safeReason = (sourceReason ?? '').trim();
    if (safeLabel.isEmpty && safeReason.isEmpty) return const SizedBox.shrink();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF0FDF4),
        border: Border.all(color: const Color(0xFFBBF7D0)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.schedule_outlined, size: 14, color: Color(0xFF047857)),
              SizedBox(width: 6),
              Text(
                'OFFSET BASIS (APPROVED OFFSET REQUEST)',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF047857),
                  letterSpacing: 0.3,
                ),
              ),
            ],
          ),
          if (safeLabel.isNotEmpty) ...[
            const SizedBox(height: 5),
            Text(
              safeLabel,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.bold,
                color: Color(0xFF065F46),
              ),
            ),
          ],
          if (safeReason.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(
              'Reason: "$safeReason"',
              style: const TextStyle(
                fontSize: 12,
                fontStyle: FontStyle.italic,
                color: Color(0xFF047857),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildReasonCard(
    BuildContext context,
    AdminRequestItem item,
    String reasonText,
    List<RequestProofItem> proofs, {
    String? photoTitlePrefix,
    String? fallbackProofUrl,
    String? fallbackProofTime,
    String? fallbackProofLocation,
    String? fallbackProofId,
    String? fallbackProofSource,
    void Function(RequestProofItem proof)? onRemove,
  }) {
    final cleanedReasonText = reasonText
        .replaceAll(RegExp(r'\[Orig(?:inal)?(?:[_\s]*Hours)?:\s*[^\]]+\]', caseSensitive: false), '')
        .replaceAll(RegExp(r'\[Adjustment[_\s]*Reason:\s*[^\]]+\]', caseSensitive: false), '')
        .replaceAll(RegExp(r'\[Actual:\s*[\d.]+\s*hrs?\]', caseSensitive: false), '')
        .replaceAll(RegExp(r'\[Break:\s*[^\]]+\]', caseSensitive: false), '')
        .replaceAll(RegExp(r'[ \t]{2,}'), ' ')
        .trim();
    final hasReason = cleanedReasonText.isNotEmpty;
    final isFallbackGallery = fallbackProofSource == 'gallery' ||
        (fallbackProofTime == null && fallbackProofLocation == null && fallbackProofId == null && fallbackProofSource != 'camera' && fallbackProofSource != 'photo_proof');
    final visibleProofs = proofs
        .where((proof) => !_removedProofUrls.contains(proof.proofUrl.trim()))
        .toList(growable: false);
    final allProofs = visibleProofs.isNotEmpty
        ? visibleProofs
        : (fallbackProofUrl != null &&
                fallbackProofUrl.isNotEmpty &&
                !_removedProofUrls.contains(fallbackProofUrl.trim())
            ? [
                RequestProofItem(
                  proofUrl: fallbackProofUrl,
                  proofTime: isFallbackGallery ? null : (fallbackProofTime ?? item.proofTime),
                  proofLocation: isFallbackGallery ? null : (fallbackProofLocation ?? item.proofLocation),
                  proofId: isFallbackGallery ? null : (fallbackProofId ?? item.proofId),
                  proofSource: isFallbackGallery ? 'gallery' : (fallbackProofSource ?? item.proofSource),
                )
              ]
            : <RequestProofItem>[]);

    if (!hasReason && allProofs.isEmpty) return const SizedBox.shrink();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: HygColors.background,
        border: Border.all(color: HygColors.border),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Reason / Remarks',
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: HygColors.muted),
          ),
          const SizedBox(height: 4),
          Text(
            hasReason ? cleanedReasonText : '—',
            style: const TextStyle(fontSize: 12, color: HygColors.ink),
          ),
          if (allProofs.isNotEmpty) ...[
            if (allProofs.length > 1) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  const Icon(Icons.collections_outlined, size: 13, color: Color(0xFF64748B)),
                  const SizedBox(width: 5),
                  Text(
                    'Attached Photos (${allProofs.length})',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF64748B),
                    ),
                  ),
                ],
              ),
            ],
            for (int pIdx = 0; pIdx < allProofs.length; pIdx++) ...[
              _buildProofAttachmentCard(
                context,
                allProofs[pIdx].proofUrl,
                photoIndex: pIdx,
                totalPhotos: allProofs.length,
                allProofs: allProofs,
                title: allProofs.length > 1
                    ? 'Photo Proof #${pIdx + 1} • ${photoTitlePrefix ?? item.requestTypeName}'
                    : 'Photo Proof • ${photoTitlePrefix ?? item.requestTypeName}',
                proofTime: allProofs[pIdx].isGallery ? null : (allProofs[pIdx].proofTime ?? item.proofTime),
                proofLocation: allProofs[pIdx].isGallery ? null : (allProofs[pIdx].proofLocation ?? item.proofLocation),
                proofId: allProofs[pIdx].isGallery ? null : (allProofs[pIdx].proofId ?? item.proofId),
                proofSource: allProofs[pIdx].isGallery ? 'gallery' : (allProofs[pIdx].proofSource ?? item.proofSource),
                employeeName: item.employeeName,
                employeeId: item.employeeId,
                storeName: item.storeName,
                department: item.departmentName,
                onRemove: !widget.canEditApprovalAndProof
                    ? null
                    : onRemove != null
                    ? () => onRemove(allProofs[pIdx])
                    : (allProofs[pIdx].proofSource?.toLowerCase().trim() == 'admin_attached'
                        ? () => _removeAdminAttachedProof(context, item, allProofs[pIdx])
                        : null),
              ),
            ],
          ],
        ],
      ),
    );
  }

  String? _cleanTimelineStoreName(String? raw, {String? departmentName}) {
    final dept = (departmentName ?? '').trim().toLowerCase();
    if (!dept.contains('operations')) {
      return null;
    }
    final s = (raw ?? '').trim();
    if (s.isEmpty || s == '-' || s == '—' || s.toLowerCase() == 'n/a') {
      return null;
    }
    return s;
  }

  Widget _buildTimelineStoreBadge(String storeName) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF3C7),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: const Color(0xFFFDE68A)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.storefront_outlined,
            size: 12,
            color: Color(0xFF92400E),
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              storeName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: Color(0xFF92400E),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildApprovalTimelineCard(
    BuildContext context,
    Widget timelineContent, {
    String? storeName,
    String? departmentName,
  }) {
    final cleanStore = _cleanTimelineStoreName(
      storeName,
      departmentName: departmentName,
    );
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: HygColors.background,
        border: Border.all(color: HygColors.border),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.account_tree_outlined, size: 14, color: Color(0xFF64748B)),
              const SizedBox(width: 6),
              const Text(
                'Approval Workflow Timeline',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF64748B),
                ),
              ),
              if (cleanStore != null) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: _buildTimelineStoreBadge(cleanStore),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          timelineContent,
        ],
      ),
    );
  }

  static Future<void> _launchUrlInBrowser(String url) async {
    final cleanUrl = url.trim();
    if (cleanUrl.isEmpty) return;
    try {
      if (Platform.isWindows) {
        await Process.run('cmd', ['/c', 'start', '', cleanUrl]);
      } else if (Platform.isMacOS) {
        await Process.run('open', [cleanUrl]);
      } else if (Platform.isLinux) {
        await Process.run('xdg-open', [cleanUrl]);
      }
    } catch (e) {
      debugPrint('Error launching url in browser: $e');
    }
  }

  static String _getDirectProofImageUrl(String url) {
    final trimmed = url.trim();
    if (trimmed.startsWith('data:image/')) {
      return trimmed;
    }
    final lh3Match = RegExp(r'googleusercontent\.com/d/([a-zA-Z0-9_-]+)', caseSensitive: false).firstMatch(trimmed);
    if (lh3Match != null) {
      return 'https://lh3.googleusercontent.com/d/${lh3Match.group(1)}=w1000';
    }
    final driveMatch1 = RegExp(r'drive\.google\.com/file/d/([a-zA-Z0-9_-]+)', caseSensitive: false).firstMatch(trimmed);
    if (driveMatch1 != null) {
      return 'https://lh3.googleusercontent.com/d/${driveMatch1.group(1)}=w1000';
    }
    final driveMatch2 = RegExp(r'drive\.google\.com/open\?id=([a-zA-Z0-9_-]+)', caseSensitive: false).firstMatch(trimmed);
    if (driveMatch2 != null) {
      return 'https://lh3.googleusercontent.com/d/${driveMatch2.group(1)}=w1000';
    }
    final driveMatch3 = RegExp(r'drive\.google\.com/uc\?(?:export=view&)?id=([a-zA-Z0-9_-]+)', caseSensitive: false).firstMatch(trimmed);
    if (driveMatch3 != null) {
      return 'https://lh3.googleusercontent.com/d/${driveMatch3.group(1)}=w1000';
    }
    return trimmed;
  }

  static String? _extractDriveFileId(String url) {
    final trimmed = url.trim();
    final lh3Match = RegExp(r'googleusercontent\.com/d/([a-zA-Z0-9_-]+)', caseSensitive: false).firstMatch(trimmed);
    if (lh3Match != null) return lh3Match.group(1);
    final driveMatch1 = RegExp(r'drive\.google\.com/file/d/([a-zA-Z0-9_-]+)', caseSensitive: false).firstMatch(trimmed);
    if (driveMatch1 != null) return driveMatch1.group(1);
    final driveMatch2 = RegExp(r'drive\.google\.com/open\?id=([a-zA-Z0-9_-]+)', caseSensitive: false).firstMatch(trimmed);
    if (driveMatch2 != null) return driveMatch2.group(1);
    final driveMatch3 = RegExp(r'drive\.google\.com/uc\?(?:export=view&)?id=([a-zA-Z0-9_-]+)', caseSensitive: false).firstMatch(trimmed);
    if (driveMatch3 != null) return driveMatch3.group(1);
    if (RegExp(r'^[a-zA-Z0-9_-]{25,50}$').hasMatch(trimmed)) return trimmed;
    return null;
  }

  static Widget _buildProofImageWidget(
    String url, {
    required BoxFit fit,
    Widget Function(BuildContext, Widget, ImageChunkEvent?)? loadingBuilder,
    Widget Function(BuildContext, Object, StackTrace?)? errorBuilder,
  }) {
    final cleanUrl = url.trim();
    if (cleanUrl.startsWith('data:image/')) {
      try {
        final commaIdx = cleanUrl.indexOf(',');
        final b64 = commaIdx != -1 ? cleanUrl.substring(commaIdx + 1) : cleanUrl;
        final bytes = base64Decode(b64);
        return Image.memory(
          bytes,
          fit: fit,
          errorBuilder: errorBuilder ??
              (context, error, stackTrace) => const Center(
                    child: Icon(Icons.broken_image_outlined, color: Color(0xFF94A3B8), size: 24),
                  ),
        );
      } catch (e) {
        if (errorBuilder != null) {
          return errorBuilder(null as dynamic, e, null);
        }
        return const Center(
          child: Icon(Icons.broken_image_outlined, color: Color(0xFF94A3B8), size: 24),
        );
      }
    }
    return Image.network(
      cleanUrl,
      fit: fit,
      loadingBuilder: loadingBuilder,
      errorBuilder: errorBuilder,
    );
  }

  static final Map<String, String> _addressCache = {};

  static Future<String?> reverseGeocodeCoordinates(double lat, double lon) async {
    final key = '${lat.toStringAsFixed(5)},${lon.toStringAsFixed(5)}';
    if (_addressCache.containsKey(key)) return _addressCache[key];

    // 1. Nominatim
    try {
      final client = HttpClient();
      client.userAgent = 'HYGPortalAdminDesktop/1.0';
      final uri = Uri.parse('https://nominatim.openstreetmap.org/reverse?format=jsonv2&lat=$lat&lon=$lon&zoom=18&addressdetails=1');
      final req = await client.getUrl(uri);
      req.headers.set('Accept-Language', 'en');
      final resp = await req.close().timeout(const Duration(seconds: 4));
      if (resp.statusCode == 200) {
        final body = await resp.transform(utf8.decoder).join();
        final data = jsonDecode(body) as Map<String, dynamic>;
        final addr = (data['address'] as Map<String, dynamic>?) ?? {};
        final building = addr['amenity'] ?? addr['shop'] ?? addr['building'] ?? addr['office'] ?? '';
        final streetNum = addr['house_number'] ?? '';
        final road = addr['road'] ?? addr['street'] ?? addr['pedestrian'] ?? addr['path'] ?? '';
        final streetPart = [streetNum, road].where((s) => s.toString().isNotEmpty).join(' ');
        final barangay = addr['neighbourhood'] ?? addr['suburb'] ?? addr['quarter'] ?? addr['residential'] ?? addr['village'] ?? '';
        final city = addr['city'] ?? addr['town'] ?? addr['municipality'] ?? addr['city_district'] ?? '';
        final province = addr['state'] ?? addr['province'] ?? addr['region'] ?? '';
        final postcode = addr['postcode'] ?? '';

        final parts = <String>[];
        if (building.toString().isNotEmpty) parts.add(building.toString());
        if (streetPart.isNotEmpty) parts.add(streetPart);
        if (barangay.toString().isNotEmpty) parts.add(barangay.toString());
        if (city.toString().isNotEmpty) parts.add(city.toString());
        if (province.toString().isNotEmpty && province != city) parts.add(province.toString());
        if (postcode.toString().isNotEmpty) parts.add(postcode.toString());

        if (parts.length >= 2) {
          final res = parts.join(', ');
          _addressCache[key] = res;
          return res;
        } else if (data['display_name'] != null) {
          final res = data['display_name'].toString();
          _addressCache[key] = res;
          return res;
        }
      }
    } catch (_) {}

    // 2. BigDataCloud Fallback
    try {
      final client = HttpClient();
      final uri = Uri.parse('https://api.bigdatacloud.net/data/reverse-geocode-client?latitude=$lat&longitude=$lon&localityLanguage=en');
      final req = await client.getUrl(uri);
      final resp = await req.close().timeout(const Duration(seconds: 4));
      if (resp.statusCode == 200) {
        final body = await resp.transform(utf8.decoder).join();
        final data = jsonDecode(body) as Map<String, dynamic>;
        final parts = <String>[];
        final adminList = data['localityInfo']?['administrative'];
        if (adminList is List) {
          for (int i = adminList.length - 1; i >= 0; i--) {
            final item = adminList[i];
            if (item is Map && item['name'] != null && (item['order'] ?? 0) >= 4 && !parts.contains(item['name'])) {
              parts.add(item['name'].toString());
            }
          }
        }
        if (data['locality'] != null && !parts.contains(data['locality'])) parts.add(data['locality'].toString());
        if (data['city'] != null && !parts.contains(data['city'])) parts.add(data['city'].toString());
        if (data['principalSubdivision'] != null && !parts.contains(data['principalSubdivision'])) parts.add(data['principalSubdivision'].toString());
        if (parts.isNotEmpty) {
          final res = parts.join(', ');
          _addressCache[key] = res;
          return res;
        }
      }
    } catch (_) {}

    return null;
  }

  static void _showProofPreviewDialog(
    BuildContext context,
    String rawUrl, {
    String? title,
    String? proofTime,
    String? proofLocation,
    String? proofId,
    String? proofSource,
    String? employeeName,
    String? employeeId,
    String? storeName,
    String? department,
    List<RequestProofItem>? allProofs,
    int initialIndex = 0,
  }) {
    showDialog(
      context: context,
      builder: (ctx) => _RequestProofPreviewDialog(
        rawUrl: rawUrl,
        title: title,
        proofTime: proofTime,
        proofLocation: proofLocation,
        proofId: proofId,
        proofSource: proofSource,
        employeeName: employeeName,
        employeeId: employeeId,
        storeName: storeName,
        department: department,
        allProofs: allProofs,
        initialIndex: initialIndex,
      ),
    );
  }

  static void _unusedLegacyProofPreviewDialog(BuildContext context, String rawUrl, {String? title}) {
    final directUrl = _getDirectProofImageUrl(rawUrl);
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 40, vertical: 30),
        child: Container(
          width: 720,
          constraints: const BoxConstraints(maxHeight: 800),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            boxShadow: const [
              BoxShadow(
                color: Color(0x33000000),
                blurRadius: 24,
                offset: Offset(0, 10),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header Bar
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                decoration: const BoxDecoration(
                  color: Color(0xFF0F172A),
                  borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0284C7).withValues(alpha: 0.25),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Icon(Icons.photo_camera_outlined, color: Color(0xFF38BDF8), size: 16),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        title ?? 'Attached Photo Proof',
                        style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.open_in_new, color: Colors.white70, size: 18),
                      tooltip: 'Open in Browser',
                      onPressed: () => _launchUrlInBrowser(rawUrl),
                    ),
                    IconButton(
                      icon: const Icon(Icons.copy, color: Colors.white70, size: 18),
                      tooltip: 'Copy Link',
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: rawUrl));
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Proof URL copied to clipboard'),
                            duration: Duration(seconds: 2),
                          ),
                        );
                      },
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, color: Colors.white70, size: 20),
                      onPressed: () => Navigator.of(ctx).pop(),
                    ),
                  ],
                ),
              ),

              // Image Preview Area with InteractiveViewer
              Flexible(
                child: Container(
                  color: Colors.white,
                  constraints: const BoxConstraints(minHeight: 280, maxHeight: 580),
                  alignment: Alignment.center,
                  child: InteractiveViewer(
                    panEnabled: true,
                    boundaryMargin: const EdgeInsets.all(20),
                    minScale: 0.8,
                    maxScale: 4.0,
                    child: Image.network(
                      directUrl,
                      fit: BoxFit.contain,
                      loadingBuilder: (context, child, loadingProgress) {
                        if (loadingProgress == null) return child;
                        final total = loadingProgress.expectedTotalBytes;
                        final current = loadingProgress.cumulativeBytesLoaded;
                        return Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const CircularProgressIndicator(color: Color(0xFF0284C7)),
                              const SizedBox(height: 12),
                              Text(
                                total != null
                                    ? 'Loading proof: ${(current / total * 100).toInt()}%'
                                    : 'Loading photo proof...',
                                style: const TextStyle(color: Color(0xFF64748B), fontSize: 12),
                              ),
                            ],
                          ),
                        );
                      },
                      errorBuilder: (context, error, stackTrace) {
                        return Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.broken_image_outlined, color: Color(0xFF94A3B8), size: 48),
                              const SizedBox(height: 12),
                              const Text(
                                'Unable to preview image directly in-app.',
                                style: TextStyle(color: Color(0xFF0F172A), fontSize: 13, fontWeight: FontWeight.bold),
                              ),
                              const SizedBox(height: 6),
                              const Text(
                                'The image may be hosted on an external drive or require browser authentication.',
                                style: TextStyle(color: Color(0xFF64748B), fontSize: 12),
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 16),
                              ElevatedButton.icon(
                                onPressed: () => _launchUrlInBrowser(rawUrl),
                                icon: const Icon(Icons.open_in_new, size: 16),
                                label: const Text('Open Photo Proof in Browser'),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF0284C7),
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),

              // Footer Bar
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: const BoxDecoration(
                  color: Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.vertical(bottom: Radius.circular(14)),
                  border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        rawUrl,
                        style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 12),
                    OutlinedButton.icon(
                      onPressed: () => _launchUrlInBrowser(rawUrl),
                      icon: const Icon(Icons.open_in_new, size: 14),
                      label: const Text('Open in Browser', style: TextStyle(fontSize: 12)),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF0F172A),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0F172A),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      ),
                      child: const Text('Close', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildProofAttachmentCard(
    BuildContext context,
    String proofUrl, {
    int? photoIndex,
    int? totalPhotos,
    List<RequestProofItem>? allProofs,
    String? title,
    String? proofTime,
    String? proofLocation,
    String? proofId,
    String? proofSource,
    String? employeeName,
    String? employeeId,
    String? storeName,
    String? department,
    void Function()? onRemove,
  }) {
    return _RequestProofCardItem(
      proofUrl: proofUrl,
      photoIndex: photoIndex,
      totalPhotos: totalPhotos,
      allProofs: allProofs,
      title: title,
      proofTime: proofTime,
      proofLocation: proofLocation,
      proofId: proofId,
      proofSource: proofSource,
      employeeName: employeeName,
      employeeId: employeeId,
      storeName: storeName,
      department: department,
      onRemove: onRemove,
    );
  }

  Widget _buildAdjustmentReasonCard(String adjustmentReason) {
    final cleanReason = adjustmentReason
        .replaceAll(RegExp(r'^\[Adjustment[_\s]*Reason:\s*', caseSensitive: false), '')
        .replaceAll(RegExp(r'\]$'), '')
        .trim();
    if (cleanReason.isEmpty) return const SizedBox.shrink();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: const [
              Icon(Icons.edit_note_rounded, size: 16, color: Color(0xFF64748B)),
              SizedBox(width: 6),
              Text(
                'Total Hours Adjustment Reason',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF64748B),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            cleanReason,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: HygColors.ink,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNonEsarfDetails(BuildContext context, AdminRequestItem item) {
    final isLeave = item.category == AdminRequestCategory.leave;
    final adjReason = item.adjustmentReason;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: HygColors.border),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildDetailGrid(isLeave
              ? [
                  ('Payroll Class', (item.payrollClass != null && item.payrollClass!.trim().isNotEmpty) ? item.payrollClass! : 'N/A'),
                  ('Time Schedule', (item.timeSchedule != null && item.timeSchedule!.trim().isNotEmpty) ? item.timeSchedule! : 'N/A'),
                  ('Day Off', (item.dayOff != null && item.dayOff!.trim().isNotEmpty) ? item.dayOff! : 'N/A'),
                  ('Leave Type', item.leaveType ?? '—'),
                  ('Leave Category', item.leaveCategory ?? '—'),
                  ('Paid / Unpaid', (item.paidDays != null && item.unpaidDays != null)
                      ? '${_formatDaysNum(item.paidDays)} / ${_formatDaysNum(item.unpaidDays)}'
                      : '—'),
                  ('Start Date', _formatReadableDate(item.startDate)),
                  ('End Date', _formatReadableDate(item.endDate)),
                  ('Total Days', item.totalDays != null ? _formatDaysNum(item.totalDays) : '—'),
                  ('Available Credits', item.leaveCredits != null ? _formatDaysNum(item.leaveCredits) : '—'),
                ]
              : [
                  ('Type', item.requestTypeCode.toLowerCase().contains('discount')
                      ? 'Discount'
                      : (item.requestTypeCode.toLowerCase().contains('charge')
                          ? 'Charge'
                          : (item.requestTypeName.isNotEmpty ? item.requestTypeName : 'Perk'))),
                  ('Product', item.perkProductName ?? '—'),
                  ('Quantity', '${item.perkQuantity ?? 0}'),
                  ('Amount', item.perkAmount != null ? '₱${item.perkAmount!.toStringAsFixed(2)}' : '—'),
                  ('Final Amount', item.perkFinalAmount != null ? '₱${item.perkFinalAmount!.toStringAsFixed(2)}' : '—'),
                  ('Transaction Date', _formatReadableDate(item.dateFrom)),
                ]),
          if (adjReason != null && adjReason.trim().isNotEmpty) ...[
            const SizedBox(height: 12),
            _buildAdjustmentReasonCard(adjReason),
          ],
        ],
      ),
    );
  }

  Widget _buildDetailGrid(List<dynamic> items, {int cols = 3}) {
    final gridItems = items.map((item) {
      if (item is _DetailGridItem) return item;
      if (item is (String, String)) return _DetailGridItem(item.$1, item.$2);
      return _DetailGridItem(item.toString(), '');
    }).toList();

    final rows = <Widget>[];

    for (int i = 0; i < gridItems.length; i += cols) {
      final chunk = gridItems.sublist(i, (i + cols > gridItems.length) ? gridItems.length : i + cols);
      rows.add(
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final pair in chunk)
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      pair.label,
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: HygColors.muted),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Flexible(
                          child: Text(
                            pair.value,
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: HygColors.ink),
                          ),
                        ),
                        if (pair.trailingBadge != null) ...[
                          const SizedBox(width: 6),
                          pair.trailingBadge!,
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            for (int k = chunk.length; k < cols; k++) const Expanded(child: SizedBox.shrink()),
          ],
        ),
      );
      if (i + cols < gridItems.length) {
        rows.add(const SizedBox(height: 12));
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: rows,
    );
  }

  Widget _buildStatusBadge(String statusStr) {
    final st = statusStr.toLowerCase().trim();
    Color bg = const Color(0xFFFEF3C7);
    Color fg = const Color(0xFFB45309);
    String label = 'PENDING';

    if (st == 'validated') {
      bg = const Color(0xFFDCFCE7);
      fg = const Color(0xFF166534);
      label = 'VALIDATED';
    } else if (st == 'approved' || st == 'success') {
      bg = const Color(0xFFDCFCE7);
      fg = const Color(0xFF15803D);
      label = 'APPROVED';
    } else if (st == 'rejected') {
      bg = const Color(0xFFFEE2E2);
      fg = const Color(0xFFB91C1C);
      label = 'REJECTED';
    } else if (st == 'cancelled') {
      bg = const Color(0xFFF1F5F9);
      fg = const Color(0xFF64748B);
      label = 'CANCELLED';
    } else if (st == 'pre_approved_pending') {
      bg = const Color(0xFFDBEAFE);
      fg = const Color(0xFF1E40AF);
      label = 'PENDING';
    } else if (st == 'pre_approved' || st == 'pre-approved' || st == 'preapproved') {
      bg = const Color(0xFFDBEAFE);
      fg = const Color(0xFF1E40AF);
      label = 'PRE-APPROVED';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(4)),
      child: Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: fg)),
    );
  }

  String _formatApprovalLevel(Map<String, dynamic> raw, int fallbackIdx) {
    final posName = raw['approver_position_name']?.toString();
    final fallbackPosLevel = PositionDirectoryService.lookupAuthorityLevel(posName);
    final rawLevel = raw['position_level'] ??
        fallbackPosLevel ??
        raw['approver_level'] ??
        raw['level'] ??
        raw['required_level'] ??
        raw['route_level'];

    if (rawLevel != null) {
      String s = rawLevel.toString().trim();
      if (s.isNotEmpty) {
        if (s.toLowerCase().startsWith('level')) {
          s = s.substring(5).trim();
        } else if (s.toUpperCase().startsWith('L')) {
          s = s.substring(1).trim();
        }
        if (s.isNotEmpty) {
          return 'L$s';
        }
      }
    }
    return 'L${fallbackIdx + 1}';
  }

  String? _formatApprovalTimestamp(dynamic rawTs) {
    if (rawTs == null) return null;
    final str = rawTs.toString().trim();
    if (str.isEmpty) return null;

    try {
      final dt = DateTime.parse(str);
      final ph = dt.toUtc().add(const Duration(hours: 8));
      final months = const [
        'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
        'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
      ];
      final month = months[ph.month - 1];
      final day = ph.day.toString().padLeft(2, '0');
      final year = ph.year;
      final hour12 = ph.hour == 0 ? 12 : (ph.hour > 12 ? ph.hour - 12 : ph.hour);
      final minute = ph.minute.toString().padLeft(2, '0');
      final ampm = ph.hour >= 12 ? 'PM' : 'AM';
      return '$month $day, $year • $hour12:$minute $ampm';
    } catch (_) {
      return str;
    }
  }

  Widget _buildApprovalTimelineForEntry(BuildContext context, AdminRequestItem item, EsarfEntryItem? entry) {
    final summary = item.approvalSummary;
    if (summary.isEmpty) return const SizedBox.shrink();

    final isEntryRejected = entry != null && entry.status == 'rejected';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: summary.asMap().entries.map((mapEntry) {
        final idx = mapEntry.key;
        final raw = mapEntry.value;
        final rawStatus = (raw['status'] ?? 'pending').toString().toLowerCase();
        final name = (raw['approver_name'] ?? raw['name'] ?? 'Approver ${idx + 1}').toString();
        final level = _formatApprovalLevel(raw, idx);

        String displayStatus = rawStatus;
        if (isEntryRejected) {
          if (rawStatus == 'approved' || rawStatus == 'success' || rawStatus == 'pending') {
            displayStatus = 'rejected';
          } else {
            displayStatus = 'cancelled';
          }
        }

        final (icon, color) = _timelineIconAndColor(displayStatus);

        String? rawTs = raw['acted_at']?.toString() ?? raw['approved_at']?.toString();
        if ((rawTs == null || rawTs.isEmpty) && (displayStatus == 'approved' || displayStatus == 'success')) {
          if (summary.length == 1 || idx == summary.length - 1) {
            rawTs = item.finalApprovedAt;
          }
        } else if ((rawTs == null || rawTs.isEmpty) && displayStatus == 'rejected') {
          if (summary.length == 1 || idx == summary.length - 1) {
            rawTs = item.rejectedAt;
          }
        }
        final formattedTs = _formatApprovalTimestamp(rawTs);

        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(
            children: [
              Icon(icon, size: 15, color: color),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '$level • $name',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: color),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 12),
              if (formattedTs != null && formattedTs.isNotEmpty) ...[
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.access_time, size: 12, color: Color(0xFF64748B)),
                    const SizedBox(width: 4),
                    Text(
                      formattedTs,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 8),
              ],
              Container(
                alignment: Alignment.center,
                constraints: const BoxConstraints(minWidth: 72),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(4)),
                child: Text(
                  displayStatus.toUpperCase(),
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: color),
                ),
              ),
              if (widget.canEditApprovalAndProof)
                IconButton(
                  tooltip: 'Edit approval status',
                  icon: const Icon(Icons.edit_outlined, size: 14, color: Color(0xFF64748B)),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                  onPressed: () => _editApprovalStepStatus(context, item, raw),
                ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _buildGlobalApprovalTimeline(BuildContext context, AdminRequestItem item) {
    if (item.isAutoApprovedBirthdayGrant) {
      const color = Color(0xFF15803D);
      final formattedTs = _formatApprovalTimestamp(item.finalApprovedAt ?? item.submittedAt);
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          children: [
            const Icon(Icons.check_circle, size: 16, color: color),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'HYG Portal System',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: color),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 12),
            if (formattedTs != null && formattedTs.isNotEmpty) ...[
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.access_time, size: 12, color: Color(0xFF64748B)),
                  const SizedBox(width: 4),
                  Text(
                    formattedTs,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: Color(0xFF64748B),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 8),
            ],
            Container(
              alignment: Alignment.center,
              constraints: const BoxConstraints(minWidth: 72),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                item.status.trim().toLowerCase() == 'validated' ? 'VALIDATED' : 'APPROVED',
                style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: color),
              ),
            ),
          ],
        ),
      );
    }

    final summary = item.approvalSummary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: summary.asMap().entries.map((mapEntry) {
        final idx = mapEntry.key;
        final raw = mapEntry.value;
        final rawStatus = (raw['status'] ?? 'pending').toString().toLowerCase();
        final name = (raw['approver_name'] ?? raw['name'] ?? 'Approver ${idx + 1}').toString();
        final level = _formatApprovalLevel(raw, idx);
        final (icon, color) = _timelineIconAndColor(rawStatus);

        String? rawTs = raw['acted_at']?.toString() ?? raw['approved_at']?.toString();
        if ((rawTs == null || rawTs.isEmpty) && (rawStatus == 'approved' || rawStatus == 'success')) {
          if (summary.length == 1 || idx == summary.length - 1) {
            rawTs = item.finalApprovedAt;
          }
        } else if ((rawTs == null || rawTs.isEmpty) && rawStatus == 'rejected') {
          if (summary.length == 1 || idx == summary.length - 1) {
            rawTs = item.rejectedAt;
          }
        }
        final formattedTs = _formatApprovalTimestamp(rawTs);

        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(
            children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '$level • $name',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: color),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 12),
              if (formattedTs != null && formattedTs.isNotEmpty) ...[
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.access_time, size: 12, color: Color(0xFF64748B)),
                    const SizedBox(width: 4),
                    Text(
                      formattedTs,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 8),
              ],
              Container(
                alignment: Alignment.center,
                constraints: const BoxConstraints(minWidth: 72),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(4)),
                child: Text(rawStatus.toUpperCase(), style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: color)),
              ),
              if (widget.canEditApprovalAndProof)
                IconButton(
                  tooltip: 'Edit approval status',
                  icon: const Icon(Icons.edit_outlined, size: 14, color: Color(0xFF64748B)),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                  onPressed: () => _editApprovalStepStatus(context, item, raw),
                ),
            ],
          ),
        );
      }).toList(),
    );
  }

  (IconData, Color) _timelineIconAndColor(String status) {
    switch (status) {
      case 'approved':
      case 'success':
        return (Icons.check_circle, const Color(0xFF15803D));
      case 'rejected':
        return (Icons.cancel, const Color(0xFFB91C1C));
      case 'cancelled':
        return (Icons.block, const Color(0xFF64748B));
      default:
        return (Icons.access_time_filled, const Color(0xFFB45309));
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Dedicated Validated Requests Screen
// ─────────────────────────────────────────────────────────────────────────────

class _ApprovalStatusDialog extends StatefulWidget {
  const _ApprovalStatusDialog({
    required this.approverName,
    required this.initialStatus,
  });

  final String approverName;
  final String initialStatus;

  @override
  State<_ApprovalStatusDialog> createState() => _ApprovalStatusDialogState();
}

class _ApprovalStatusDialogState extends State<_ApprovalStatusDialog> {
  late String _status = widget.initialStatus;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Edit approval status'),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.approverName,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              value: _status,
              decoration: const InputDecoration(
                labelText: 'Status',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              items: const [
                DropdownMenuItem(value: 'pending', child: Text('Pending')),
                DropdownMenuItem(value: 'approved', child: Text('Approved')),
                DropdownMenuItem(value: 'rejected', child: Text('Rejected')),
                DropdownMenuItem(value: 'cancelled', child: Text('Cancelled')),
              ],
              onChanged: (value) {
                if (value != null) setState(() => _status = value);
              },
            ),
            const SizedBox(height: 10),
            const Text(
              'Changing this step also recalculates the request status.',
              style: TextStyle(fontSize: 11, color: Color(0xFF64748B)),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_status),
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class _ValidatedRequestsScreen extends StatefulWidget {
  const _ValidatedRequestsScreen({
    required this.initialCategory,
    required this.allRequests,
    required this.onRefreshParent,
    this.stores,
    this.canEditApprovalAndProof = true,
  });

  final AdminRequestCategory initialCategory;
  final List<AdminRequestItem> allRequests;
  final VoidCallback onRefreshParent;
  final List<StorePreview>? stores;
  final bool canEditApprovalAndProof;

  @override
  State<_ValidatedRequestsScreen> createState() => _ValidatedRequestsScreenState();
}

class _ValidatedRequestsScreenState extends State<_ValidatedRequestsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final _tabs = const ['ESARF / Time', 'Leave', 'Travel Order', 'Perks'];

  List<AdminRequestItem> _requests = [];
  bool _isLoading = false;
  String? _error;

  String _searchQuery = '';
  String _departmentFilter = 'all';
  String _storeFilter = 'all';
  String _txTypeFilter = 'all';
  String _leaveCategoryFilter = 'all';
  List<String> _loadedDepartments = [];
  List<StorePreview> _loadedStores = [];
  DateTime? _dateFrom;
  DateTime? _dateTo;

  int _currentPage = 1;
  static const int _pageSize = 15;

  @override
  void initState() {
    super.initState();
    final initialIndex = switch (widget.initialCategory) {
      AdminRequestCategory.esarf => 0,
      AdminRequestCategory.leave => 1,
      AdminRequestCategory.travelOrder => 2,
      AdminRequestCategory.perk => 3,
    };
    _tabController = TabController(
      length: _tabs.length,
      vsync: this,
      initialIndex: initialIndex,
    );
    _tabController.addListener(() {
      setState(() {
        _currentPage = 1;
      });
    });
    _requests = List<AdminRequestItem>.from(widget.allRequests);
    _loadDepartments();
    _loadStores();
    _fetchRequests();
  }

  Future<void> _loadDepartments() async {
    try {
      final list = await DepartmentDirectoryService.loadDepartments();
      if (mounted) {
        setState(() {
          _loadedDepartments = list
              .map((d) => d.name.trim())
              .where((n) => n.isNotEmpty)
              .toList();
        });
      }
    } catch (_) {}
  }

  Future<void> _loadStores() async {
    if (widget.stores != null && widget.stores!.isNotEmpty) {
      _loadedStores = widget.stores!;
      return;
    }
    try {
      final list = await StoreDirectoryService.loadStores();
      if (mounted) {
        setState(() {
          _loadedStores = list;
        });
      }
    } catch (_) {}
  }

  List<String> get _departmentOptions {
    final map = <String, String>{};
    for (final d in _loadedDepartments) {
      final canon = _canonicalDepartmentName(d);
      if (canon.isNotEmpty && canon != '-' && canon != '—') {
        map.putIfAbsent(canon.toLowerCase(), () => canon);
      }
    }
    for (final r in _requests) {
      final d = r.departmentName?.trim();
      if (d != null && d.isNotEmpty && d != '-' && d != '—') {
        final canon = _canonicalDepartmentName(d);
        if (canon.isNotEmpty && canon != '-' && canon != '—') {
          map.putIfAbsent(canon.toLowerCase(), () => canon);
        }
      }
    }
    final sorted = map.values.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return sorted;
  }

  List<String> get _storeOptions {
    final map = <String, String>{};
    for (final s in _loadedStores) {
      final name = s.name.trim();
      if (name.isNotEmpty && name != '-' && name != '—' && name.toLowerCase() != 'n/a') {
        map.putIfAbsent(name.toLowerCase(), () => name);
      }
    }
    for (final r in _requests) {
      final s = r.storeName?.trim();
      if (s != null && s.isNotEmpty && s != '-' && s != '—' && s.toLowerCase() != 'n/a') {
        map.putIfAbsent(s.toLowerCase(), () => s);
      }
    }
    final sorted = map.values.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return sorted;
  }

  List<String> get _leaveCategoryOptions {
    final map = <String, String>{};
    for (final c in _defaultLeaveCategories) {
      map[c.toLowerCase()] = c;
    }
    for (final r in _requests) {
      if (r.category == AdminRequestCategory.leave) {
        final rawCat = r.leaveCategory?.trim();
        if (rawCat != null && rawCat.isNotEmpty && rawCat != '-' && rawCat != '—') {
          final canon = _canonicalLeaveCategory(rawCat);
          if (canon.isNotEmpty) {
            map.putIfAbsent(canon.toLowerCase(), () => canon);
          }
        }
      }
    }
    final sorted = map.values.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return sorted;
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _fetchRequests() async {
    setState(() => _isLoading = true);
    try {
      final fetched = await AdminRequestsService.loadAllRequests();
      if (mounted) {
        setState(() {
          _requests = fetched;
          _isLoading = false;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _error = 'Failed to refresh requests: $e';
        });
      }
    }
  }

  List<AdminRequestItem> _validatedItemsForTab(int tabIndex) {
    final category = switch (tabIndex) {
      0 => AdminRequestCategory.esarf,
      1 => AdminRequestCategory.leave,
      2 => AdminRequestCategory.travelOrder,
      _ => AdminRequestCategory.perk,
    };

    var items = _requests
        .where((r) => r.category == category && r.status.trim().toLowerCase() == 'validated')
        .toList();

    if (_dateFrom != null || _dateTo != null) {
      items = items.where((r) {
        if (r.submittedAt == null || r.submittedAt!.isEmpty) return false;
        try {
          final dt = DateTime.parse(r.submittedAt!).toUtc();
          final submitted = DateTime(dt.year, dt.month, dt.day);
          if (_dateFrom != null && submitted.isBefore(_dateFrom!)) return false;
          if (_dateTo != null && submitted.isAfter(_dateTo!)) return false;
          return true;
        } catch (_) {
          return false;
        }
      }).toList();
    }

    // Department filter applies to all tabs (ESARF / Time, Leave, Travel Order, Perks)
    if (_departmentFilter != 'all') {
      items = items.where((r) => _matchesDepartment(r, _departmentFilter)).toList();
    }

    // Store filter applies to all tabs (ESARF / Time, Leave, Travel Order, Perks)
    if (_storeFilter != 'all') {
      items = items.where((r) => _matchesStore(r, _storeFilter)).toList();
    }

    // ESARF / Time tab specific filter: Transaction Type
    if (tabIndex == 0) {
      if (_txTypeFilter != 'all') {
        items = items.where((r) => _matchesEsarfTransactionType(r, _txTypeFilter)).toList();
      }
    }

    // Leave tab specific filter: Leave Category
    if (tabIndex == 1) {
      if (_leaveCategoryFilter != 'all') {
        items = items.where((r) => _matchesLeaveCategory(r, _leaveCategoryFilter)).toList();
      }
    }

    // Search by Employee name, Employee No, or Travel Order No (on Travel tab)
    if (_searchQuery.trim().isNotEmpty) {
      final q = _searchQuery.trim().toLowerCase();
      items = items.where((r) {
        final matchesName = (r.employeeName ?? '').toLowerCase().contains(q);
        final matchesEmpNo = (r.employeeNo ?? '').toLowerCase().contains(q);
        final matchesToNo = r.category == AdminRequestCategory.travelOrder &&
            r.travelOrderNo.toLowerCase().contains(q);
        return matchesName || matchesEmpNo || matchesToNo;
      }).toList();
    }

    items.sort((a, b) {
      final da = a.submittedDateTime;
      final db = b.submittedDateTime;
      if (da == null && db == null) return 0;
      if (da == null) return 1;
      if (db == null) return -1;
      return db.compareTo(da);
    });

    return items;
  }

  int _countForTab(int tabIndex) {
    final category = switch (tabIndex) {
      0 => AdminRequestCategory.esarf,
      1 => AdminRequestCategory.leave,
      2 => AdminRequestCategory.travelOrder,
      _ => AdminRequestCategory.perk,
    };
    return _requests
        .where((r) => r.category == category && r.status.trim().toLowerCase() == 'validated')
        .length;
  }

  Future<void> _validateRequest(AdminRequestItem item) async {
    final ok = await _RequestsPanelState.performValidation(context, item);
    if (ok && mounted) {
      widget.onRefreshParent();
      _fetchRequests();
    }
  }

  Future<void> _downloadExcel() async {
    final tabIndex = _tabController.index;
    final items = _validatedItemsForTab(tabIndex);
    final tabLabel = _tabs[tabIndex];
    await _RequestsPanelState.exportRequestsToExcel(
      context: context,
      tabIndex: tabIndex,
      items: items,
      tabLabel: 'Validated_$tabLabel',
      dateFrom: _dateFrom,
      dateTo: _dateTo,
      filePrefix: 'Validated_Requests',
    );
  }

  @override
  Widget build(BuildContext context) {
    final tabIndex = _tabController.index;
    final allFilteredItems = _validatedItemsForTab(tabIndex);
    final totalItems = allFilteredItems.length;
    final totalPages = (totalItems / _pageSize).ceil();
    final effectiveTotalPages = totalPages == 0 ? 1 : totalPages;
    final safePage = _currentPage.clamp(1, effectiveTotalPages);
    if (_currentPage != safePage) {
      _currentPage = safePage;
    }
    final startIndex = (safePage - 1) * _pageSize;
    final endIndex = (startIndex + _pageSize > totalItems) ? totalItems : (startIndex + _pageSize);
    final paginatedItems = (startIndex < totalItems)
        ? allFilteredItems.sublist(startIndex, endIndex)
        : <AdminRequestItem>[];

    return Scaffold(
      backgroundColor: const Color(0xFFF1F5F9),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top Header Bar
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: HygColors.border),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.04),
                      blurRadius: 10,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: const Color(0xFF0F766E),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.verified_outlined,
                        color: Colors.white,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Text(
                                'Validated Requests',
                                style: TextStyle(
                                  color: Color(0xFF0F172A),
                                  fontSize: 20,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 0,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFDCFCE7),
                                  borderRadius: BorderRadius.circular(99),
                                  border: Border.all(color: const Color(0xFF86EFAC)),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: const [
                                    Icon(Icons.check_circle_rounded, size: 13, color: Color(0xFF166534)),
                                    SizedBox(width: 4),
                                    Text(
                                      'VALIDATED ARCHIVE',
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 0.4,
                                        color: Color(0xFF166534),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          const Text(
                            'Stored and verified requests that have received final validation from administration.',
                            style: TextStyle(
                              color: Color(0xFF64748B),
                              fontSize: 13,
                              letterSpacing: 0,
                            ),
                          ),
                        ],
                      ),
                    ),
                    ElevatedButton.icon(
                      onPressed: _isLoading ? null : _fetchRequests,
                      icon: _isLoading
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: HygColors.ink,
                              ),
                            )
                          : const Icon(Icons.refresh, size: 16, color: HygColors.ink),
                      label: const Text('Refresh', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: HygColors.gold,
                        foregroundColor: HygColors.ink,
                        elevation: 0,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      ),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: () => Navigator.of(context).pop(),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF0F172A),
                        side: const BorderSide(color: Color(0xFFCBD5E1)),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      icon: const Icon(Icons.arrow_back, size: 16),
                      label: const Text(
                        'Back',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 14),

              // Main Content Card
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border.all(color: HygColors.border),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  children: [
                    // Tab Bar
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 16, 18, 0),
                      child: Row(
                        children: [
                          Expanded(
                            child: Container(
                              height: 44,
                              decoration: BoxDecoration(
                                color: HygColors.background,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: TabBar(
                                controller: _tabController,
                                indicator: BoxDecoration(
                                  color: HygColors.gold,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                indicatorSize: TabBarIndicatorSize.tab,
                                dividerColor: Colors.transparent,
                                labelColor: HygColors.ink,
                                unselectedLabelColor: HygColors.muted,
                                labelStyle: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                                tabs: [
                                  for (int i = 0; i < _tabs.length; i++)
                                    Tab(
                                      child: Row(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          Text(_tabs[i]),
                                          const SizedBox(width: 6),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 7,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: _tabController.index == i
                                                  ? HygColors.ink.withValues(alpha: 0.12)
                                                  : const Color(0xFFE2E8F0),
                                              borderRadius: BorderRadius.circular(99),
                                            ),
                                            child: Text(
                                              '${_countForTab(i)}',
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w700,
                                                color: _tabController.index == i
                                                    ? HygColors.ink
                                                    : HygColors.muted,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Search & Date filters + Excel Download
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 14, 18, 0),
                      child: Row(
                        children: [
                          Expanded(
                            child: SizedBox(
                              height: 38,
                              child: TextField(
                                onChanged: (v) => setState(() {
                                  _searchQuery = v;
                                  _currentPage = 1;
                                }),
                                style: HygTypography.input.copyWith(fontSize: 13),
                                decoration: InputDecoration(
                                  hintText: 'Search employee name...',
                                  prefixIcon: const Icon(
                                    Icons.search,
                                    color: Color(0xFF94A3B8),
                                    size: 18,
                                  ),
                                  filled: true,
                                  fillColor: HygColors.background,
                                  contentPadding: const EdgeInsets.symmetric(vertical: 10),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(9),
                                  ),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(9),
                                    borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          // Department dropdown
                          Builder(
                            builder: (context) {
                              final deptOptions = _departmentOptions;
                              final effectiveDept = _departmentFilter == 'all'
                                  ? 'all'
                                  : (deptOptions.firstWhere(
                                      (d) => d.toLowerCase() == _departmentFilter.toLowerCase(),
                                      orElse: () => 'all',
                                    ));
                              return SizedBox(
                                width: 170,
                                height: 38,
                                child: DropdownButtonFormField<String>(
                                  key: ValueKey('val_dept_$effectiveDept'),
                                  initialValue: effectiveDept,
                                  isExpanded: true,
                                  onChanged: (v) => setState(() {
                                    _departmentFilter = v ?? 'all';
                                    _currentPage = 1;
                                  }),
                                  style: HygTypography.tableBody,
                                  decoration: InputDecoration(
                                    filled: true,
                                    fillColor: HygColors.background,
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 8,
                                    ),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(9),
                                    ),
                                    enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(9),
                                      borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                                    ),
                                  ),
                                  items: [
                                    const DropdownMenuItem(
                                      value: 'all',
                                      child: Text('All Departments', overflow: TextOverflow.ellipsis),
                                    ),
                                    ...deptOptions.map(
                                      (dept) => DropdownMenuItem(
                                        value: dept,
                                        child: Text(dept, overflow: TextOverflow.ellipsis),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                          const SizedBox(width: 10),
                          // Store dropdown
                          Builder(
                            builder: (context) {
                              final storeOptions = _storeOptions;
                              final effectiveStore = _storeFilter == 'all'
                                  ? 'all'
                                  : (storeOptions.firstWhere(
                                      (s) => s.toLowerCase() == _storeFilter.toLowerCase(),
                                      orElse: () => 'all',
                                    ));
                              return SizedBox(
                                width: 170,
                                height: 38,
                                child: DropdownButtonFormField<String>(
                                  key: ValueKey('val_store_$effectiveStore'),
                                  initialValue: effectiveStore,
                                  isExpanded: true,
                                  onChanged: (v) => setState(() {
                                    _storeFilter = v ?? 'all';
                                    _currentPage = 1;
                                  }),
                                  style: HygTypography.tableBody,
                                  decoration: InputDecoration(
                                    filled: true,
                                    fillColor: HygColors.background,
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 8,
                                    ),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(9),
                                    ),
                                    enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(9),
                                      borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                                    ),
                                  ),
                                  items: [
                                    const DropdownMenuItem(
                                      value: 'all',
                                      child: Text('All Stores', overflow: TextOverflow.ellipsis),
                                    ),
                                    ...storeOptions.map(
                                      (store) => DropdownMenuItem(
                                        value: store,
                                        child: Text(store, overflow: TextOverflow.ellipsis),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                          const SizedBox(width: 10),
                          if (_tabController.index == 0) ...[
                            // Transaction Type dropdown
                            SizedBox(
                              width: 155,
                              height: 38,
                              child: DropdownButtonFormField<String>(
                                key: ValueKey('val_tx_$_txTypeFilter'),
                                initialValue: _txTypeFilter,
                                isExpanded: true,
                                onChanged: (v) => setState(() {
                                  _txTypeFilter = v ?? 'all';
                                  _currentPage = 1;
                                }),
                                style: HygTypography.tableBody,
                                decoration: InputDecoration(
                                  filled: true,
                                  fillColor: HygColors.background,
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 8,
                                  ),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(9),
                                  ),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(9),
                                    borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                                  ),
                                ),
                                items: const [
                                  DropdownMenuItem(
                                    value: 'all',
                                    child: Text('All Types', overflow: TextOverflow.ellipsis),
                                  ),
                                  DropdownMenuItem(
                                    value: 'OT',
                                    child: Text('OT', overflow: TextOverflow.ellipsis),
                                  ),
                                  DropdownMenuItem(
                                    value: 'UT',
                                    child: Text('UT', overflow: TextOverflow.ellipsis),
                                  ),
                                  DropdownMenuItem(
                                    value: 'Offset',
                                    child: Text('Offset', overflow: TextOverflow.ellipsis),
                                  ),
                                  DropdownMenuItem(
                                    value: 'Use Offset',
                                    child: Text('Use Offset', overflow: TextOverflow.ellipsis),
                                  ),
                                  DropdownMenuItem(
                                    value: 'FIO',
                                    child: Text('FIO', overflow: TextOverflow.ellipsis),
                                  ),
                                  DropdownMenuItem(
                                    value: 'OB',
                                    child: Text('OB', overflow: TextOverflow.ellipsis),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                          ],
                          if (_tabController.index == 1) ...[
                            // Leave Category dropdown
                            Builder(
                              builder: (context) {
                                final catOptions = _leaveCategoryOptions;
                                final effectiveCat = _leaveCategoryFilter == 'all'
                                    ? 'all'
                                    : (catOptions.firstWhere(
                                        (c) => c.toLowerCase() == _leaveCategoryFilter.toLowerCase(),
                                        orElse: () => 'all',
                                      ));
                                return SizedBox(
                                  width: 170,
                                  height: 38,
                                  child: DropdownButtonFormField<String>(
                                    key: ValueKey('val_leave_cat_$effectiveCat'),
                                    initialValue: effectiveCat,
                                    isExpanded: true,
                                    onChanged: (v) => setState(() {
                                      _leaveCategoryFilter = v ?? 'all';
                                      _currentPage = 1;
                                    }),
                                    style: HygTypography.tableBody,
                                    decoration: InputDecoration(
                                      filled: true,
                                      fillColor: HygColors.background,
                                      contentPadding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 8,
                                      ),
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(9),
                                      ),
                                      enabledBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(9),
                                        borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                                      ),
                                    ),
                                    items: [
                                      const DropdownMenuItem(
                                        value: 'all',
                                        child: Text('All Categories', overflow: TextOverflow.ellipsis),
                                      ),
                                      ...catOptions.map(
                                        (cat) => DropdownMenuItem(
                                          value: cat,
                                          child: Text(cat, overflow: TextOverflow.ellipsis),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                            const SizedBox(width: 10),
                          ],
                          // Submitted date range filter
                          const Icon(Icons.date_range, size: 16, color: Color(0xFF64748B)),
                          const SizedBox(width: 6),
                          Text('Submitted:',
                              style: HygTypography.tableHeader
                                  .copyWith(color: const Color(0xFF64748B))),
                          const SizedBox(width: 8),
                          _DateRangePill(
                            dateFrom: _dateFrom,
                            dateTo: _dateTo,
                            onPick: () async {
                              final result = await showDateRangePicker(
                                context: context,
                                firstDate: DateTime(2020),
                                lastDate: DateTime(2035),
                                initialDateRange: _dateFrom != null && _dateTo != null
                                    ? DateTimeRange(start: _dateFrom!, end: _dateTo!)
                                    : null,
                                builder: (context, child) {
                                  return Theme(
                                    data: Theme.of(context).copyWith(
                                      colorScheme: const ColorScheme.light(
                                        primary: Color(0xFF1E40AF),
                                        onPrimary: Colors.white,
                                        surface: Colors.white,
                                        onSurface: HygColors.ink,
                                      ),
                                    ),
                                    child: UnconstrainedBox(
                                      child: Container(
                                        width: 400,
                                        height: 520,
                                        decoration: BoxDecoration(
                                          color: Colors.white,
                                          borderRadius: BorderRadius.circular(16),
                                          boxShadow: [
                                            BoxShadow(
                                              color: Colors.black.withValues(alpha: 0.18),
                                              blurRadius: 20,
                                              offset: const Offset(0, 8),
                                            ),
                                          ],
                                        ),
                                        child: ClipRRect(
                                          borderRadius: BorderRadius.circular(16),
                                          child: child ?? const SizedBox.shrink(),
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              );
                              if (result != null) {
                                setState(() {
                                  _dateFrom = result.start;
                                  _dateTo = result.end;
                                  _currentPage = 1;
                                });
                              }
                            },
                          ),
                          if (_dateFrom != null || _dateTo != null) ...[
                            const SizedBox(width: 8),
                            GestureDetector(
                              onTap: () => setState(() {
                                _dateFrom = null;
                                _dateTo = null;
                                _currentPage = 1;
                              }),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFEE2E2),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: const Text(
                                  'Clear dates',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFFB91C1C),
                                  ),
                                ),
                              ),
                            ),
                          ],
                          if (_departmentFilter != 'all' ||
                              _storeFilter != 'all' ||
                              (_tabController.index == 0 && _txTypeFilter != 'all') ||
                              (_tabController.index == 1 && _leaveCategoryFilter != 'all')) ...[
                            const SizedBox(width: 8),
                            GestureDetector(
                              onTap: () => setState(() {
                                _departmentFilter = 'all';
                                _storeFilter = 'all';
                                _txTypeFilter = 'all';
                                _leaveCategoryFilter = 'all';
                                _currentPage = 1;
                              }),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFEFF6FF),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: const Color(0xFFBFDBFE)),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: const [
                                    Icon(Icons.close, size: 12, color: Color(0xFF1D4ED8)),
                                    SizedBox(width: 4),
                                    Text(
                                      'Reset filters',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: Color(0xFF1D4ED8),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(width: 14),
                          SizedBox(
                            height: 34,
                            child: ElevatedButton.icon(
                              onPressed: _downloadExcel,
                              icon: const Icon(Icons.download, size: 16),
                              label: const Text('Download Excel'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF166534),
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                padding: const EdgeInsets.symmetric(horizontal: 14),
                                textStyle: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 14),

                    if (_isLoading)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 40),
                        child: Center(
                          child: CircularProgressIndicator(color: HygColors.gold),
                        ),
                      )
                    else if (allFilteredItems.isEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 10, 18, 26),
                        child: EmployeesStateMessage(
                          icon: Icons.fact_check_outlined,
                          title: 'No validated requests found',
                          message: _searchQuery.isNotEmpty ||
                                  _departmentFilter != 'all' ||
                                  _storeFilter != 'all' ||
                                  _txTypeFilter != 'all' ||
                                  _leaveCategoryFilter != 'all' ||
                                  _dateFrom != null ||
                                  _dateTo != null
                              ? 'Try adjusting your search or date filters.'
                              : 'No requests have been validated in this category yet.',
                        ),
                      )
                    else ...[
                      _RequestsTable(
                        items: paginatedItems,
                        category: switch (tabIndex) {
                          0 => AdminRequestCategory.esarf,
                          1 => AdminRequestCategory.leave,
                          2 => AdminRequestCategory.travelOrder,
                          _ => AdminRequestCategory.perk,
                        },
                        showDelete: false,
                        showReassign: false,
                        canEditApprovalAndProof: widget.canEditApprovalAndProof,
                        onDelete: (_) {},
                        onReassign: (_, __) {},
                        onValidate: _validateRequest,
                        isValidatedScreen: true,
                      ),

                      // Pagination Footer Bar
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
                        child: EmployeePagination(
                          currentPage: safePage - 1,
                          pageCount: effectiveTotalPages,
                          totalEmployees: totalItems,
                          employeesPerPage: _pageSize,
                          itemLabel: 'validated requests',
                          onPageSelected: (page) => setState(() => _currentPage = page + 1),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RequestProofCardItem extends StatefulWidget {
  const _RequestProofCardItem({
    required this.proofUrl,
    this.photoIndex,
    this.totalPhotos,
    this.allProofs,
    this.title,
    this.proofTime,
    this.proofLocation,
    this.proofId,
    this.proofSource,
    this.employeeName,
    this.employeeId,
    this.storeName,
    this.department,
    this.onRemove,
  });

  final String proofUrl;
  final int? photoIndex;
  final int? totalPhotos;
  final List<RequestProofItem>? allProofs;
  final String? title;
  final String? proofTime;
  final String? proofLocation;
  final String? proofId;
  final String? proofSource;
  final String? employeeName;
  final String? employeeId;
  final String? storeName;
  final String? department;
  final void Function()? onRemove;

  @override
  State<_RequestProofCardItem> createState() => _RequestProofCardItemState();
}

class _RequestProofCardItemState extends State<_RequestProofCardItem> {
  late String _displayLocation;
  late String _currentUrl;

  @override
  void initState() {
    super.initState();
    _displayLocation = widget.proofLocation ?? '';
    _currentUrl = widget.proofUrl;
    _resolveLocationAndUrl();
  }

  void _resolveLocationAndUrl() async {
    final currentProofItem = (widget.allProofs != null &&
            widget.photoIndex != null &&
            widget.photoIndex! >= 0 &&
            widget.photoIndex! < widget.allProofs!.length)
        ? widget.allProofs![widget.photoIndex!]
        : null;

    final isGallery = currentProofItem?.isGallery ??
        (widget.proofSource?.toLowerCase().trim() == 'gallery' ||
            (widget.proofTime == null &&
                widget.proofLocation == null &&
                widget.proofId == null &&
                widget.proofSource != 'camera' &&
                widget.proofSource != 'photo_proof'));

    if (isGallery) return;

    final hasRawCoords = _displayLocation.contains('Lat:') || _displayLocation.contains('Lon:');
    final isBase64 = _currentUrl.trim().startsWith('data:image/');

    try {
      final client = Supabase.instance.client;
      Map<String, dynamic>? row;

      if (widget.proofId != null && widget.proofId!.isNotEmpty && !widget.proofId!.startsWith('proof_')) {
        final res = await client.from('photo_proofs').select('*').eq('id', widget.proofId!).maybeSingle();
        if (res != null) row = res;
      }

      if (row == null && widget.proofTime != null && widget.proofTime!.isNotEmpty) {
        var q = client.from('photo_proofs').select('*').eq('timestamp', widget.proofTime!);
        if (widget.employeeId != null && RegExp(r'^[0-9a-f-]{36}$', caseSensitive: false).hasMatch(widget.employeeId!)) {
          q = q.eq('employee_id', widget.employeeId!);
        }
        final res = await q.limit(1).maybeSingle();
        if (res != null) row = res;
      }

      if (row != null && mounted) {
        final cloudLoc = row['location_text']?.toString().trim() ?? '';
        final cloudUrl = row['drive_web_view_link']?.toString().trim() ?? row['photo_url']?.toString().trim() ?? '';
        if (cloudLoc.isNotEmpty && !cloudLoc.startsWith('Lat:') && !cloudLoc.contains('Lon:')) {
          setState(() {
            _displayLocation = cloudLoc;
            if (cloudUrl.isNotEmpty) _currentUrl = cloudUrl;
          });
          return;
        } else if (cloudUrl.isNotEmpty && isBase64) {
          setState(() {
            _currentUrl = cloudUrl;
          });
        }
      }

      if (hasRawCoords) {
        final match = RegExp(r'Lat:\s*([0-9.-]+)[,\s]+Lon:\s*([0-9.-]+)', caseSensitive: false).firstMatch(_displayLocation);
        if (match != null) {
          final lat = double.tryParse(match.group(1) ?? '');
          final lon = double.tryParse(match.group(2) ?? '');
          if (lat != null && lon != null) {
            final addr = await _RequestDetailModal.reverseGeocodeCoordinates(lat, lon);
            if (addr != null && addr.isNotEmpty && mounted) {
              setState(() {
                _displayLocation = addr;
              });
            }
          }
        }
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final directUrl = _RequestDetailModal._getDirectProofImageUrl(_currentUrl);

    final currentProofItem = (widget.allProofs != null &&
            widget.photoIndex != null &&
            widget.photoIndex! >= 0 &&
            widget.photoIndex! < widget.allProofs!.length)
        ? widget.allProofs![widget.photoIndex!]
        : null;

    final isGallery = currentProofItem?.isGallery ??
        (widget.proofSource?.toLowerCase().trim() == 'gallery' ||
            (widget.proofTime == null &&
                widget.proofLocation == null &&
                widget.proofId == null &&
                widget.proofSource != 'camera' &&
                widget.proofSource != 'photo_proof'));

    final isMulti = widget.totalPhotos != null && widget.totalPhotos! > 1;
    final photoBadgeLabel = isMulti ? 'Photo #${(widget.photoIndex ?? 0) + 1}' : 'Photo Proof';

    String timeBadgeText;
    if (isGallery) {
      timeBadgeText = isMulti ? 'Photo #${(widget.photoIndex ?? 0) + 1} • Uploaded from Gallery' : 'Uploaded from Gallery';
    } else {
      timeBadgeText = isMulti ? 'Photo #${(widget.photoIndex ?? 0) + 1} Attached' : 'Photo Proof Attached';
      if (widget.proofTime != null && widget.proofTime!.trim().isNotEmpty) {
        try {
          final dt = DateTime.parse(widget.proofTime!.trim());
          final ph = dt.toUtc().add(const Duration(hours: 8));
          const months = ['Jan.', 'Feb.', 'Mar.', 'Apr.', 'May', 'Jun.', 'Jul.', 'Aug.', 'Sept.', 'Oct.', 'Nov.', 'Dec.'];
          final m = months[ph.month - 1];
          final d = ph.day.toString().padLeft(2, '0');
          final y = ph.year;
          final hour12 = ph.hour == 0 ? 12 : (ph.hour > 12 ? ph.hour - 12 : ph.hour);
          final min = ph.minute.toString().padLeft(2, '0');
          final ampm = ph.hour >= 12 ? 'PM' : 'AM';
          timeBadgeText = '$m $d, $y • $hour12:$min $ampm';
        } catch (_) {}
      }
    }

    final locationSubtitle = (!isGallery && _displayLocation.trim().isNotEmpty)
        ? _displayLocation.trim()
        : '';

    return Padding(
      padding: EdgeInsets.only(top: isMulti && (widget.photoIndex ?? 0) > 0 ? 4 : 6, bottom: 2),
      child: InkWell(
        onTap: () => _RequestDetailModal._showProofPreviewDialog(
          context,
          _currentUrl,
          title: widget.title,
          proofTime: isGallery ? null : widget.proofTime,
          proofLocation: isGallery ? null : _displayLocation,
          proofId: isGallery ? null : widget.proofId,
          proofSource: isGallery ? 'gallery' : widget.proofSource,
          employeeName: widget.employeeName,
          employeeId: widget.employeeId,
          storeName: widget.storeName,
          department: widget.department,
          allProofs: widget.allProofs,
          initialIndex: widget.photoIndex ?? 0,
        ),
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: const Color(0xFFCBD5E1)),
          ),
          child: Row(
            children: [
              // Thumbnail Box
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: Container(
                  width: 44,
                  height: 44,
                  color: const Color(0xFFE2E8F0),
                  child: _RequestDetailModal._buildProofImageWidget(
                    directUrl,
                    fit: BoxFit.cover,
                    loadingBuilder: (context, child, loadingProgress) {
                      if (loadingProgress == null) return child;
                      return const Center(
                        child: SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF0284C7)),
                        ),
                      );
                    },
                    errorBuilder: (context, error, stackTrace) {
                      return const Center(
                        child: Icon(Icons.photo_camera_outlined, size: 20, color: Color(0xFF64748B)),
                      );
                    },
                  ),
                ),
              ),
              const SizedBox(width: 10),
              // Meta Info
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        if (isMulti) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            margin: const EdgeInsets.only(right: 6),
                            decoration: BoxDecoration(
                              color: const Color(0xFF0F172A),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.image_outlined, size: 11, color: Color(0xFF38BDF8)),
                                const SizedBox(width: 4),
                                Text(
                                  photoBadgeLabel,
                                  style: const TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        Flexible(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFFEFF6FF),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.photo_camera_outlined, size: 12, color: Color(0xFF2563EB)),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    timeBadgeText,
                                    style: const TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF1E40AF),
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    if (locationSubtitle.isNotEmpty) ...[
                      Row(
                        children: [
                          const Icon(Icons.location_on_outlined, size: 11, color: Color(0xFF64748B)),
                          const SizedBox(width: 3),
                          Expanded(
                            child: Text(
                              locationSubtitle,
                              style: const TextStyle(
                                fontSize: 11,
                                color: Color(0xFF64748B),
                                fontWeight: FontWeight.w500,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ] else ...[
                      const Text(
                        'Click to inspect full photo proof',
                        style: TextStyle(
                          fontSize: 11,
                          color: Color(0xFF64748B),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              // Action Button
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: const Color(0xFFCBD5E1)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.visibility_outlined, size: 14, color: Color(0xFF0284C7)),
                    const SizedBox(width: 4),
                    const Text(
                      'View Proof',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0284C7),
                      ),
                    ),
                  ],
                ),
              ),
              if (widget.onRemove != null) ...[
                const SizedBox(width: 4),
                IconButton(
                  tooltip: 'Remove photo proof',
                  onPressed: widget.onRemove,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                  icon: const Icon(Icons.close, size: 16, color: Color(0xFFB91C1C)),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> _persistAdminProofOnRequest(
  AdminRequestItem item,
  String proofUrl,
  String? proofTime,
  String? proofLocation,
  String? proofId,
) async {
  final currentReason = (item.rawRow['reason'] ?? item.reason ?? item.remarks ?? '').toString();
  final tags = StringBuffer(' [Proof: $proofUrl] [ProofSource: admin_attached]');
  if (proofTime != null && proofTime.trim().isNotEmpty) tags.write(' [ProofTime: ${proofTime.trim()}]');
  if (proofLocation != null && proofLocation.trim().isNotEmpty) {
    tags.write(' [ProofLoc: ${proofLocation.trim().replaceAll(RegExp(r'[\[\]]'), '')}]');
  }

  if (proofId != null && proofId.trim().isNotEmpty) tags.write(' [ProofId: ${proofId.trim()}]');

  final updatedReason = '${currentReason.trim()}$tags'.trim();
  final result = await AdminRequestsService.updateRequestData(
    requestId: item.requestId,
    isPerk: false,
    reason: updatedReason,
  );
  if (result.toLowerCase().startsWith('failed')) throw Exception(result);
  item.rawRow['reason'] = updatedReason;
  item.rawRow['remarks'] = updatedReason;
}

void _showAttachPhotoProofDialog(BuildContext context, AdminRequestItem item, {required ValueChanged<RequestProofItem> onSaved}) {
  showDialog(
    context: context,
    builder: (_) => _AttachPhotoProofDialog(item: item, onSaved: onSaved),
  );
}

class _AttachPhotoProofDialog extends StatefulWidget {
  const _AttachPhotoProofDialog({required this.item, required this.onSaved});
  final AdminRequestItem item;
  final ValueChanged<RequestProofItem> onSaved;

  @override
  State<_AttachPhotoProofDialog> createState() => _AttachPhotoProofDialogState();
}

class _AttachPhotoProofDialogState extends State<_AttachPhotoProofDialog> {
  late final Future<List<_PhotoProofRecord>> _systemProofs;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _systemProofs = _loadSystemProofs();
  }

  String _norm(String value) => value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();

  Future<List<_PhotoProofRecord>> _loadSystemProofs() async {
    final response = await Supabase.instance.client.from('photo_proofs').select('*').order('timestamp', ascending: false).limit(500);
    final id = (widget.item.employeeId ?? '').trim();
    final name = _norm(widget.item.employeeName ?? '');
    return (response as List<dynamic>)
        .whereType<Map<String, dynamic>>()
        .map(_PhotoProofRecord.fromMap)
        .where((p) => (id.isNotEmpty && p.employeeId.trim() == id) || (name.isNotEmpty && _norm(p.employeeName) == name))
        .toList(growable: false);
  }

  Future<void> _saveSystemProof(_PhotoProofRecord proof) async {
    final url = proof.resolvedPhotoUrl;
    if (url.isEmpty) return;
    setState(() { _saving = true; _error = null; });
    try {
      await _persistAdminProofOnRequest(widget.item, url, proof.timestamp, proof.locationText, proof.id);
      widget.onSaved(RequestProofItem(
        proofUrl: url,
        proofTime: proof.timestamp,
        proofLocation: proof.locationText,
        proofId: proof.id,
        proofSource: 'admin_attached',
      ));
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) setState(() { _saving = false; _error = e.toString().replaceFirst('Exception: ', ''); });
    }
  }

  Future<void> _saveCustomFile() async {
    setState(() { _saving = true; _error = null; });
    try {
      final result = await FilePicker.pickFiles(type: FileType.image, withData: true);
      if (result == null || result.files.isEmpty) { if (mounted) setState(() => _saving = false); return; }
      final file = result.files.single;
      final bytes = file.bytes ?? (file.path != null ? await File(file.path!).readAsBytes() : null);
      if (bytes == null || bytes.isEmpty) throw Exception('The selected image could not be read.');
      final now = DateTime.now();
      final timestamp = now.toUtc().toIso8601String();
      final ext = p.extension(file.name).replaceFirst('.', '').toLowerCase();
      final safeName = (widget.item.employeeName ?? 'employee').replaceAll(RegExp(r'[^a-zA-Z0-9_-]+'), '_');
      final path = 'admin/$safeName/${DateTime.now().millisecondsSinceEpoch}.${ext.isEmpty ? 'jpg' : ext}';
      final storage = Supabase.instance.client.storage.from('photo-proof-attachments');
      await storage.uploadBinary(path, bytes, fileOptions: FileOptions(upsert: true, contentType: ext == 'png' ? 'image/png' : 'image/jpeg', cacheControl: '3600'));
      final url = storage.getPublicUrl(path);
      await Supabase.instance.client.from('photo_proofs').insert({
        'employee_id': null,
        'employee_name': widget.item.employeeName ?? 'Employee',
        'store_name': widget.item.storeName,
        'timestamp': timestamp,
        'time_digits': '${now.hour == 0 ? 12 : (now.hour > 12 ? now.hour - 12 : now.hour)}:${now.minute.toString().padLeft(2, '0')}',
        'time_period': now.hour >= 12 ? 'PM' : 'AM',
        'date_formatted': '${const ['Jan.', 'Feb.', 'Mar.', 'Apr.', 'May', 'Jun.', 'Jul.', 'Aug.', 'Sept.', 'Oct.', 'Nov.', 'Dec.'][now.month - 1]} ${now.day.toString().padLeft(2, '0')}, ${now.year}',
        'day_formatted': const ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'][now.weekday % 7],
        'location_text': 'Attached by admin',
        'photo_url': url,
      });
      await _persistAdminProofOnRequest(widget.item, url, timestamp, 'Attached by admin', null);
      widget.onSaved(RequestProofItem(
        proofUrl: url,
        proofTime: timestamp,
        proofLocation: 'Attached by admin',
        proofSource: 'admin_attached',
      ));
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) setState(() { _saving = false; _error = e.toString().replaceFirst('Exception: ', ''); });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Attach photo proof'),
      content: SizedBox(
        width: 700,
        height: 470,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Select a system photo proof for ${widget.item.employeeName ?? 'this employee'}, or choose a custom image file.', style: const TextStyle(fontSize: 13, color: Color(0xFF475569))),
            const SizedBox(height: 12),
            const Text('Photo proofs in the system', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: HygColors.ink)),
            const SizedBox(height: 8),
            Expanded(
              child: FutureBuilder<List<_PhotoProofRecord>>(
                future: _systemProofs,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
                  if (snapshot.hasError) return const Center(child: Text('Unable to load system photo proofs.'));
                  final proofs = snapshot.data ?? const <_PhotoProofRecord>[];
                  if (proofs.isEmpty) return const Center(child: Text('No existing photo proofs found for this employee.'));
                  return GridView.builder(
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 4, crossAxisSpacing: 10, mainAxisSpacing: 10, childAspectRatio: .82),
                    itemCount: proofs.length,
                    itemBuilder: (context, index) {
                      final proof = proofs[index];
                      return InkWell(
                        onTap: _saving ? null : () => _saveSystemProof(proof),
                        child: Container(
                          decoration: BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFFE2E8F0))),
                          clipBehavior: Clip.antiAlias,
                          child: Column(children: [
                            Expanded(child: Image.network(_RequestDetailModal._getDirectProofImageUrl(proof.resolvedPhotoUrl), fit: BoxFit.cover, width: double.infinity, errorBuilder: (_, __, ___) => const Icon(Icons.broken_image_outlined, color: Color(0xFF94A3B8)))),
                            Padding(padding: const EdgeInsets.all(7), child: Text(proof.formattedTimeLabel, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: HygColors.ink))),
                          ]),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
            if (_error != null) Text(_error!, style: const TextStyle(fontSize: 12, color: Color(0xFFB91C1C))),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.of(context).pop(), child: const Text('Cancel')),
        FilledButton.icon(onPressed: _saving ? null : _saveCustomFile, icon: const Icon(Icons.upload_file_outlined, size: 16), label: Text(_saving ? 'Saving...' : 'Custom file')),
      ],
    );
  }
}

class _RequestProofPreviewDialog extends StatefulWidget {
  final String rawUrl;
  final String? title;
  final String? proofTime;
  final String? proofLocation;
  final String? proofId;
  final String? proofSource;
  final String? employeeName;
  final String? employeeId;
  final String? storeName;
  final String? department;
  final List<RequestProofItem>? allProofs;
  final int initialIndex;

  const _RequestProofPreviewDialog({
    super.key,
    required this.rawUrl,
    this.title,
    this.proofTime,
    this.proofLocation,
    this.proofId,
    this.proofSource,
    this.employeeName,
    this.employeeId,
    this.storeName,
    this.department,
    this.allProofs,
    this.initialIndex = 0,
  });

  @override
  State<_RequestProofPreviewDialog> createState() => _RequestProofPreviewDialogState();
}

class _RequestProofPreviewDialogState extends State<_RequestProofPreviewDialog> {
  late int _currentIndex;
  late _PhotoProofRecord _currentRecord;
  bool? _isBurnedWatermark;
  bool? _manualOverlayOverride;
  ImageStream? _imageStream;
  ImageStreamListener? _listener;

  @override
  void initState() {
    super.initState();
    _currentIndex = (widget.allProofs != null && widget.initialIndex >= 0 && widget.initialIndex < widget.allProofs!.length)
        ? widget.initialIndex
        : 0;
    _setupCurrentProof();
  }

  bool get isCurrentGallery {
    final currentProof = (widget.allProofs != null &&
            _currentIndex >= 0 &&
            _currentIndex < widget.allProofs!.length)
        ? widget.allProofs![_currentIndex]
        : null;
    return currentProof?.isGallery ??
        (widget.proofSource == 'gallery' ||
            (widget.proofTime == null &&
                widget.proofLocation == null &&
                widget.proofId == null &&
                widget.proofSource != 'camera' &&
                widget.proofSource != 'photo_proof'));
  }

  void _setupCurrentProof() {
    final currentProof = (widget.allProofs != null &&
            _currentIndex >= 0 &&
            _currentIndex < widget.allProofs!.length)
        ? widget.allProofs![_currentIndex]
        : null;

    final isGallery = isCurrentGallery;
    final activeUrl = currentProof?.proofUrl ?? widget.rawUrl;
    final activeTime = isGallery ? null : (currentProof?.proofTime ?? widget.proofTime);
    final activeLoc = isGallery ? null : (currentProof?.proofLocation ?? widget.proofLocation);
    final activeId = isGallery ? null : (currentProof?.proofId ?? widget.proofId);

    final driveId = _RequestDetailModal._extractDriveFileId(activeUrl) ?? '';
    _currentRecord = _PhotoProofRecord(
      id: activeId ?? '',
      photoUrl: activeUrl,
      timestamp: activeTime ?? '',
      timeDigits: '',
      timePeriod: '',
      dateFormatted: '',
      dayFormatted: '',
      locationText: activeLoc ?? '',
      employeeName: widget.employeeName ?? '',
      employeeId: widget.employeeId ?? '',
      storeName: widget.storeName ?? '',
      driveFileId: driveId,
      driveWebViewLink: activeUrl,
    );

    if (!isGallery) {
      _loadFromCloud();
      _checkImageWatermark();
    } else {
      _isBurnedWatermark = false;
      _manualOverlayOverride = false;
    }
  }

  void _switchProof(int newIndex) {
    if (widget.allProofs == null) return;
    if (newIndex < 0 || newIndex >= widget.allProofs!.length) return;
    setState(() {
      _currentIndex = newIndex;
      _isBurnedWatermark = null;
      _manualOverlayOverride = null;
    });
    _setupCurrentProof();
  }

  void _loadFromCloud() async {
    final proofId = _currentRecord.id;
    final driveId = _currentRecord.driveFileId;
    try {
      final client = Supabase.instance.client;
      Map<String, dynamic>? row;
      if (proofId.isNotEmpty && !proofId.startsWith('proof_')) {
        final res = await client
            .from('photo_proofs')
            .select('*')
            .eq('id', proofId)
            .maybeSingle();
        if (res != null) row = res;
      }
      if (row == null && driveId.isNotEmpty) {
        final res = await client
            .from('photo_proofs')
            .select('*')
            .or('drive_file_id.eq.$driveId,drive_web_view_link.ilike.%$driveId%,photo_url.ilike.%$driveId%')
            .limit(1)
            .maybeSingle();
        if (res != null) row = res;
      }
      if (row == null && _currentRecord.timestamp.isNotEmpty) {
        var query = client.from('photo_proofs').select('*').eq('timestamp', _currentRecord.timestamp);
        final empId = _currentRecord.employeeId.isNotEmpty ? _currentRecord.employeeId : (widget.employeeId ?? '');
        if (empId.isNotEmpty && RegExp(r'^[0-9a-f-]{36}$', caseSensitive: false).hasMatch(empId)) {
          query = query.eq('employee_id', empId);
        }
        final res = await query.limit(1).maybeSingle();
        if (res != null) row = res;
      }
      if (row != null && mounted) {
        final cloudRecord = _PhotoProofRecord.fromMap(row);
        var resolvedLoc = cloudRecord.locationText.isNotEmpty ? cloudRecord.locationText : _currentRecord.locationText;
        if (resolvedLoc.contains('Lat:') || resolvedLoc.contains('Lon:')) {
          final lat = cloudRecord.latitude ?? _currentRecord.latitude;
          final lon = cloudRecord.longitude ?? _currentRecord.longitude;
          if (lat != null && lon != null) {
            final geo = await _RequestDetailModal.reverseGeocodeCoordinates(lat, lon);
            if (geo != null && geo.isNotEmpty) resolvedLoc = geo;
          }
        }
        setState(() {
          _currentRecord = _PhotoProofRecord(
            id: cloudRecord.id.isNotEmpty ? cloudRecord.id : _currentRecord.id,
            photoUrl: cloudRecord.photoUrl.isNotEmpty ? cloudRecord.photoUrl : _currentRecord.photoUrl,
            timestamp: cloudRecord.timestamp.isNotEmpty ? cloudRecord.timestamp : _currentRecord.timestamp,
            timeDigits: cloudRecord.timeDigits.isNotEmpty ? cloudRecord.timeDigits : _currentRecord.timeDigits,
            timePeriod: cloudRecord.timePeriod.isNotEmpty ? cloudRecord.timePeriod : _currentRecord.timePeriod,
            dateFormatted: cloudRecord.dateFormatted.isNotEmpty ? cloudRecord.dateFormatted : _currentRecord.dateFormatted,
            dayFormatted: cloudRecord.dayFormatted.isNotEmpty ? cloudRecord.dayFormatted : _currentRecord.dayFormatted,
            locationText: resolvedLoc,
            employeeName: cloudRecord.employeeName.isNotEmpty ? cloudRecord.employeeName : _currentRecord.employeeName,
            employeeId: cloudRecord.employeeId.isNotEmpty ? cloudRecord.employeeId : _currentRecord.employeeId,
            storeName: cloudRecord.storeName.isNotEmpty ? cloudRecord.storeName : _currentRecord.storeName,
            driveFileId: cloudRecord.driveFileId.isNotEmpty ? cloudRecord.driveFileId : _currentRecord.driveFileId,
            driveWebViewLink: cloudRecord.driveWebViewLink.isNotEmpty ? cloudRecord.driveWebViewLink : _currentRecord.driveWebViewLink,
            latitude: cloudRecord.latitude ?? _currentRecord.latitude,
            longitude: cloudRecord.longitude ?? _currentRecord.longitude,
          );
        });
      } else if (mounted) {
        var currentLoc = _currentRecord.locationText;
        if (currentLoc.contains('Lat:') || currentLoc.contains('Lon:')) {
          final match = RegExp(r'Lat:\s*([0-9.-]+)[,\s]+Lon:\s*([0-9.-]+)', caseSensitive: false).firstMatch(currentLoc);
          if (match != null) {
            final lat = double.tryParse(match.group(1) ?? '');
            final lon = double.tryParse(match.group(2) ?? '');
            if (lat != null && lon != null) {
              final geo = await _RequestDetailModal.reverseGeocodeCoordinates(lat, lon);
              if (geo != null && geo.isNotEmpty && mounted) {
                setState(() {
                  _currentRecord = _PhotoProofRecord(
                    id: _currentRecord.id,
                    photoUrl: _currentRecord.photoUrl,
                    timestamp: _currentRecord.timestamp,
                    timeDigits: _currentRecord.timeDigits,
                    timePeriod: _currentRecord.timePeriod,
                    dateFormatted: _currentRecord.dateFormatted,
                    dayFormatted: _currentRecord.dayFormatted,
                    locationText: geo,
                    employeeName: _currentRecord.employeeName,
                    employeeId: _currentRecord.employeeId,
                    storeName: _currentRecord.storeName,
                    driveFileId: _currentRecord.driveFileId,
                    driveWebViewLink: _currentRecord.driveWebViewLink,
                    latitude: lat,
                    longitude: lon,
                  );
                });
              }
            }
          }
        }
      }
    } catch (e) {
      debugPrint('[RequestProofPreview] Supabase fetch exception: $e');
    }
  }

  void _checkImageWatermark() {
    final directUrl = _RequestDetailModal._getDirectProofImageUrl(_currentRecord.photoUrl);
    if (directUrl.isEmpty) return;
    try {
      final ImageProvider provider = directUrl.startsWith('data:image/')
          ? MemoryImage(base64Decode(directUrl.indexOf(',') != -1 ? directUrl.substring(directUrl.indexOf(',') + 1) : directUrl))
          : NetworkImage(directUrl) as ImageProvider;
      if (_imageStream != null && _listener != null) {
        _imageStream!.removeListener(_listener!);
      }
      _imageStream = provider.resolve(ImageConfiguration.empty);
      _listener = ImageStreamListener(
        (ImageInfo info, bool synchronousCall) {
          if (!mounted) return;
          final w = info.image.width;
          final burned = w > 0 && w <= 720;
          if (synchronousCall) {
            _isBurnedWatermark = burned;
          } else {
            setState(() {
              _isBurnedWatermark = burned;
            });
          }
        },
        onError: (_, __) {},
      );
      _imageStream!.addListener(_listener!);
    } catch (_) {}
  }

  @override
  void dispose() {
    if (_imageStream != null && _listener != null) {
      _imageStream!.removeListener(_listener!);
    }
    super.dispose();
  }

  bool get showOverlay {
    if (isCurrentGallery) return false;
    return _manualOverlayOverride ??
        (_isBurnedWatermark == null ? true : !_isBurnedWatermark!);
  }

  @override
  Widget build(BuildContext context) {
    final directUrl = _RequestDetailModal._getDirectProofImageUrl(
      _currentRecord.resolvedPhotoUrl.isNotEmpty ? _currentRecord.resolvedPhotoUrl : widget.rawUrl,
    );
    final hasDetails = !isCurrentGallery &&
        (_currentRecord.displayTimeDigits.isNotEmpty ||
            _currentRecord.displayLocationText.isNotEmpty ||
            _currentRecord.displayDateFormatted.isNotEmpty);

    final deptDisplay = [
      if (widget.department != null && widget.department!.isNotEmpty) widget.department,
      if (widget.storeName != null &&
          widget.storeName!.isNotEmpty &&
          widget.storeName != widget.department)
        widget.storeName,
    ].join(' • ');

    final headerSubtitle = [
      if (!isCurrentGallery && _currentRecord.formattedTimeLabel.isNotEmpty) _currentRecord.formattedTimeLabel,
      if (isCurrentGallery) 'Uploaded from Gallery',
      if (_currentRecord.employeeName.isNotEmpty) _currentRecord.employeeName,
      if (deptDisplay.isNotEmpty && _currentRecord.employeeName.isEmpty) deptDisplay,
    ].join(' • ');

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
      child: Container(
        width: 720,
        constraints: const BoxConstraints(maxHeight: 820),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: const [
            BoxShadow(
              color: Color(0x33000000),
              blurRadius: 24,
              offset: Offset(0, 10),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header Bar
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              decoration: const BoxDecoration(
                color: Color(0xFF0F172A),
                borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0284C7).withValues(alpha: 0.25),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(Icons.photo_camera_outlined, color: Color(0xFF38BDF8), size: 18),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          (widget.allProofs != null && widget.allProofs!.length > 1)
                              ? ((widget.title != null && widget.title!.contains('#'))
                                  ? widget.title!.replaceAll(RegExp(r'Photo Proof\s*#\d+', caseSensitive: false), 'Photo Proof #${_currentIndex + 1}')
                                  : '${widget.title ?? "Attached Photo Proof"} • Photo #${_currentIndex + 1}')
                              : (widget.title ?? 'Attached Photo Proof'),
                          style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (headerSubtitle.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            headerSubtitle,
                            style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11.5, fontWeight: FontWeight.w500),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (widget.allProofs != null && widget.allProofs!.length > 1) ...[
                    Container(
                      margin: const EdgeInsets.only(right: 8),
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.chevron_left, color: Colors.white, size: 20),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                            tooltip: 'Previous Photo',
                            onPressed: _currentIndex > 0 ? () => _switchProof(_currentIndex - 1) : null,
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            child: Text(
                              '${_currentIndex + 1}/${widget.allProofs!.length}',
                              style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.chevron_right, color: Colors.white, size: 20),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                            tooltip: 'Next Photo',
                            onPressed: _currentIndex < widget.allProofs!.length - 1 ? () => _switchProof(_currentIndex + 1) : null,
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (hasDetails) ...[
                    IconButton(
                      icon: Icon(
                        showOverlay ? Icons.layers : Icons.layers_outlined,
                        color: showOverlay ? const Color(0xFF38BDF8) : Colors.white70,
                        size: 20,
                      ),
                      tooltip: showOverlay ? 'Hide Details Overlay' : 'Show Details Overlay',
                      onPressed: () {
                        setState(() {
                          _manualOverlayOverride = !showOverlay;
                        });
                      },
                    ),
                  ],
                  IconButton(
                    icon: const Icon(Icons.open_in_new, color: Colors.white70, size: 18),
                    tooltip: 'Open in Browser',
                    onPressed: () => _RequestDetailModal._launchUrlInBrowser(_currentRecord.photoUrl),
                  ),
                  IconButton(
                    icon: const Icon(Icons.copy, color: Colors.white70, size: 18),
                    tooltip: 'Copy Link',
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: _currentRecord.photoUrl));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Proof URL copied to clipboard'),
                          duration: Duration(seconds: 2),
                        ),
                      );
                    },
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white70, size: 20),
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),

            // Image Preview Area with InteractiveViewer & Photo Proof Details Overlay
            Flexible(
              child: Container(
                color: const Color(0xFF020617),
                constraints: const BoxConstraints(minHeight: 280, maxHeight: 580),
                child: Stack(
                  fit: StackFit.passthrough,
                  children: [
                    Center(
                      child: InteractiveViewer(
                        panEnabled: true,
                        boundaryMargin: const EdgeInsets.all(20),
                        minScale: 0.8,
                        maxScale: 4.0,
                        child: _RequestDetailModal._buildProofImageWidget(
                          directUrl,
                          fit: BoxFit.contain,
                          loadingBuilder: (context, child, loadingProgress) {
                            if (loadingProgress == null) return child;
                            final total = loadingProgress.expectedTotalBytes;
                            final current = loadingProgress.cumulativeBytesLoaded;
                            return Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const CircularProgressIndicator(color: Color(0xFF0284C7)),
                                  const SizedBox(height: 12),
                                  Text(
                                    total != null
                                        ? 'Loading proof: ${(current / total * 100).toInt()}%'
                                        : 'Loading photo proof...',
                                    style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 12),
                                  ),
                                ],
                              ),
                            );
                          },
                          errorBuilder: (context, error, stackTrace) {
                            return Padding(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.broken_image_outlined, color: Color(0xFF94A3B8), size: 48),
                                  const SizedBox(height: 12),
                                  const Text(
                                    'Unable to preview image directly in-app.',
                                    style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                                  ),
                                  const SizedBox(height: 6),
                                  const Text(
                                    'The image may be hosted on an external drive or require browser authentication.',
                                    style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12),
                                    textAlign: TextAlign.center,
                                  ),
                                  const SizedBox(height: 16),
                                  ElevatedButton.icon(
                                    onPressed: () => _RequestDetailModal._launchUrlInBrowser(widget.rawUrl),
                                    icon: const Icon(Icons.open_in_new, size: 16),
                                    label: const Text('Open Photo Proof in Browser'),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFF0284C7),
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                    ),

                    // Smart Proof Details Watermark Overlay Banner (Bottom of Photo Area)
                    if (hasDetails && showOverlay)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: IgnorePointer(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Colors.transparent,
                                  Colors.black.withValues(alpha: 0.82),
                                ],
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                // Time digits & period + divider + Date & Day
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    Text.rich(
                                      TextSpan(
                                        children: [
                                          TextSpan(
                                            text: _currentRecord.displayTimeDigits,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 26,
                                              fontWeight: FontWeight.w300,
                                              letterSpacing: -0.5,
                                              height: 1.0,
                                              shadows: [
                                                Shadow(color: Colors.black, blurRadius: 4, offset: Offset(1, 1)),
                                              ],
                                            ),
                                          ),
                                          TextSpan(
                                            text: ' ${_currentRecord.displayTimePeriod}',
                                            style: const TextStyle(
                                              color: Color(0xFFFACC15),
                                              fontSize: 15,
                                              fontWeight: FontWeight.w800,
                                              letterSpacing: 0.2,
                                              height: 1.0,
                                              shadows: [
                                                Shadow(color: Colors.black, blurRadius: 4, offset: Offset(1, 1)),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Container(
                                      margin: const EdgeInsets.symmetric(horizontal: 10),
                                      width: 1.5,
                                      height: 24,
                                      color: Colors.white.withValues(alpha: 0.65),
                                    ),
                                    Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          _currentRecord.displayDateFormatted,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w600,
                                            height: 1.1,
                                            shadows: [
                                              Shadow(color: Colors.black, blurRadius: 3, offset: Offset(1, 1)),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(height: 1.5),
                                        Text(
                                          _currentRecord.displayDayFormatted,
                                          style: TextStyle(
                                            color: Colors.white.withValues(alpha: 0.95),
                                            fontSize: 11,
                                            fontWeight: FontWeight.w500,
                                            height: 1.1,
                                            shadows: [
                                              Shadow(color: Colors.black, blurRadius: 3, offset: Offset(1, 1)),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                                if (_currentRecord.displayLocationText.isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      const Icon(Icons.location_on, size: 13, color: Color(0xFF38BDF8)),
                                      const SizedBox(width: 4),
                                      Expanded(
                                        child: Text(
                                          _currentRecord.displayLocationText,
                                          style: const TextStyle(
                                            color: Color(0xFFF1F5F9),
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w500,
                                            height: 1.3,
                                            shadows: [
                                              Shadow(color: Colors.black, blurRadius: 4, offset: Offset(1, 1)),
                                            ],
                                          ),
                                          maxLines: 3,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),

            // Location Strip below photo (if location is available)
            if (!isCurrentGallery && _currentRecord.displayLocationText.isNotEmpty)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: const BoxDecoration(
                  color: Color(0xFFF1F5F9),
                  border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.location_on_outlined, size: 16, color: Color(0xFF0284C7)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _currentRecord.displayLocationText,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: Color(0xFF334155),
                          fontWeight: FontWeight.w500,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),

            // Footer Bar
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: const BoxDecoration(
                color: Color(0xFFF8FAFC),
                borderRadius: BorderRadius.vertical(bottom: Radius.circular(16)),
                border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.rawUrl.startsWith('data:image/')
                          ? (_currentRecord.driveWebViewLink.isNotEmpty && _currentRecord.driveWebViewLink.startsWith('http')
                              ? _currentRecord.driveWebViewLink
                              : (_currentRecord.photoUrl.isNotEmpty && _currentRecord.photoUrl.startsWith('http')
                                  ? _currentRecord.photoUrl
                                  : 'Attached Photo Proof (Offline Image)'))
                          : widget.rawUrl,
                      style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 12),
                  OutlinedButton.icon(
                    onPressed: () => _RequestDetailModal._launchUrlInBrowser(widget.rawUrl),
                    icon: const Icon(Icons.open_in_new, size: 14),
                    label: const Text('Open in Browser', style: TextStyle(fontSize: 12)),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF0F172A),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0F172A),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    ),
                    child: const Text('Close', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
