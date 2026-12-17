part of '../main.dart';

// ==========================================
// REWARDS & POINTS REPORTS SCREEN
// ==========================================

class ReportCategoryItem {
  const ReportCategoryItem({
    required this.keyId,
    required this.title,
    required this.description,
    required this.fileFormat,
    required this.icon,
    required this.color,
  });

  final String keyId;
  final String title;
  final String description;
  final String fileFormat;
  final IconData icon;
  final Color color;
}

class TransactionAuditRecord {
  const TransactionAuditRecord({
    required this.id,
    required this.timestamp,
    required this.type,
    required this.status,
    required this.employeeName,
    required this.department,
    required this.pointsDelta,
    required this.details,
    this.createdAt,
  });

  final String id;
  final String timestamp;
  final String type;
  final String status;
  final String employeeName;
  final String department;
  final int pointsDelta;
  final String details;
  final DateTime? createdAt;
}

class _DeptPointsSummary {
  const _DeptPointsSummary({
    required this.department,
    required this.totalPoints,
    required this.employeeCount,
    required this.color,
  });

  final String department;
  final int totalPoints;
  final int employeeCount;
  final Color color;
}

class _DonutSlice {
  const _DonutSlice({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final double value;
  final Color color;
}

class _RewardsReportsSnapshot {
  const _RewardsReportsSnapshot({
    required this.accounts,
    required this.transactions,
    required this.badges,
    required this.awardedHistory,
    required this.redemptions,
    required this.trainings,
    required this.fetchedAt,
  });

  final List<Map<String, dynamic>> accounts;
  final List<TransactionAuditRecord> transactions;
  final List<BadgeItem> badges;
  final List<AwardedBadgeRecord> awardedHistory;
  final List<RedemptionRequestRecord> redemptions;
  final List<TrainingItem> trainings;
  final DateTime fetchedAt;
}

class RewardsReportsScreen extends StatefulWidget {
  const RewardsReportsScreen({super.key});

  static void invalidateCache() => _RewardsReportsScreenState.invalidateCache();

  @override
  State<RewardsReportsScreen> createState() => _RewardsReportsScreenState();
}

class _RewardsReportsScreenState extends State<RewardsReportsScreen> {
  static _RewardsReportsSnapshot? _cachedSnapshot;
  static const Duration _cacheTtl = Duration(minutes: 5);

  static void invalidateCache() {
    _cachedSnapshot = null;
  }

  String _selectedTimeframe = 'All Time';
  String? _selectedDepartment;
  bool _isLoading = false;
  bool _isExporting = false;

  List<Map<String, dynamic>> _accounts = [];
  List<TransactionAuditRecord> _transactions = [];
  List<BadgeItem> _badges = [];
  List<AwardedBadgeRecord> _awardedHistory = [];
  List<RedemptionRequestRecord> _redemptions = [];
  List<TrainingItem> _trainings = [];

  static const List<Color> _deptPalette = [
    Color(0xFF2563EB),
    Color(0xFF16A34A),
    Color(0xFFD97706),
    Color(0xFF7C3AED),
    Color(0xFF0891B2),
    Color(0xFFDB2777),
    Color(0xFF4F46E5),
  ];

  final List<ReportCategoryItem> _reportCategories = const [
    ReportCategoryItem(
      keyId: 'points_distribution',
      title: 'Points Issuance & Distribution',
      description: 'Complete breakdown of points balances and transactions across employees.',
      fileFormat: 'Excel (.xlsx)',
      icon: Icons.account_balance_wallet_outlined,
      color: Color(0xFF2563EB),
    ),
    ReportCategoryItem(
      keyId: 'redemptions_audit',
      title: 'Redemption & Fulfillment Audit',
      description: 'Audit log of items redeemed, approval status, and points cost.',
      fileFormat: 'Excel (.xlsx)',
      icon: Icons.shopping_bag_outlined,
      color: Color(0xFFD97706),
    ),
    ReportCategoryItem(
      keyId: 'recognition_badges',
      title: 'Recognition & Badges Summary',
      description: 'Analytics on awarded badges, top recognized employees, and points granted.',
      fileFormat: 'Excel (.xlsx)',
      icon: Icons.workspace_premium_outlined,
      color: Color(0xFF16A34A),
    ),
    ReportCategoryItem(
      keyId: 'dept_leaderboard',
      title: 'Departmental Engagement Leaderboard',
      description: 'Active wallets, total points, and average points earned per department.',
      fileFormat: 'Excel (.xlsx)',
      icon: Icons.bar_chart_rounded,
      color: Color(0xFF7C3AED),
    ),
  ];

  @override
  void initState() {
    super.initState();
    final snap = _cachedSnapshot;
    if (snap != null) {
      _applySnapshot(snap);
      if (DateTime.now().difference(snap.fetchedAt) >= _cacheTtl) {
        _loadReportData();
      }
    } else {
      _loadReportData();
    }
  }

  void _applySnapshot(_RewardsReportsSnapshot snap) {
    _accounts = snap.accounts;
    _transactions = snap.transactions;
    _badges = snap.badges;
    _awardedHistory = snap.awardedHistory;
    _redemptions = snap.redemptions;
    _trainings = snap.trainings;
  }

  Future<void> _loadReportData({bool forceRefresh = false}) async {
    if (_accounts.isEmpty && _transactions.isEmpty && mounted) {
      setState(() => _isLoading = true);
    }

    try {
      final client = Supabase.instance.client;

      Future<List<Map<String, dynamic>>> fetchAccounts() async {
        try {
          final res = await client.rpc('admin_get_point_accounts');
          if (res is List) {
            return res
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList();
          }
        } catch (_) {}
        try {
          final res = await client
              .from('user_hyg_point_accounts')
              .select('id, user_profile_id, auth_user_id, employee_id, balance, updated_at');
          if (res is List) {
            return res
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList();
          }
        } catch (_) {}
        return [];
      }

      Future<List<Map<String, dynamic>>> fetchRawTransactions() async {
        final rawRows = <Map<String, dynamic>>[];
        try {
          final res = await client.rpc('admin_get_point_transactions');
          if (res is List) {
            for (final r in res) {
              if (r is Map) rawRows.add(Map<String, dynamic>.from(r));
            }
          }
        } catch (_) {}

        if (rawRows.isEmpty) {
          try {
            final res = await client
                .from('user_hyg_point_transactions')
                .select('id, account_id, user_profile_id, auth_user_id, employee_id, source, points, status, note, created_at')
                .order('created_at', ascending: false)
                .limit(200);
            if (res is List) {
              for (final r in res) {
                if (r is Map) rawRows.add(Map<String, dynamic>.from(r));
              }
            }
          } catch (_) {}
        }
        return rawRows;
      }

      final results = await Future.wait([
        fetchAccounts(),
        fetchRawTransactions(),
        BadgesDatabaseService.loadBadges(forceRefresh: forceRefresh),
        BadgesDatabaseService.loadAwardedHistory(forceRefresh: forceRefresh),
        RewardRedemptionService.loadRedemptions(forceRefresh: forceRefresh),
        TrainingsDatabaseService.loadTrainings(forceRefresh: forceRefresh),
        EmployeeDirectoryService.loadEmployees(forceRefresh: forceRefresh),
      ]);

      final rawAccounts = results[0] as List<Map<String, dynamic>>;
      final rawTxRows = results[1] as List<Map<String, dynamic>>;
      final employees = results[6] as List<EmployeePreview>;
      final empById = <String, EmployeePreview>{
        for (final e in employees) e.id.trim().toLowerCase(): e,
      };
      final empByEmail = <String, EmployeePreview>{
        for (final e in employees)
          if ((e.email ?? '').trim().isNotEmpty)
            e.email!.trim().toLowerCase(): e,
      };
      final empNamesLower = <String>{
        for (final e in employees)
          if (e.name.trim().isNotEmpty) e.name.trim().toLowerCase(),
      };

      final scopedRawAccounts = employees.isEmpty
          ? rawAccounts
          : rawAccounts.where((acc) {
              final empIdKey = (acc['employee_id']?.toString() ?? '').trim().toLowerCase();
              final emailKey = (acc['employee_email']?.toString() ?? '').trim().toLowerCase();
              if (empIdKey.isNotEmpty && empById.containsKey(empIdKey)) return true;
              if (emailKey.isNotEmpty && empByEmail.containsKey(emailKey)) return true;
              final nameKey = (acc['employee_name']?.toString() ?? '').trim().toLowerCase();
              if (nameKey.isNotEmpty && empNamesLower.contains(nameKey)) return true;
              return false;
            }).toList();

      final enrichedAccounts = scopedRawAccounts.map((acc) {
        final copy = Map<String, dynamic>.from(acc);
        final empIdKey = (copy['employee_id']?.toString() ?? '').trim().toLowerCase();
        final emailKey = (copy['employee_email']?.toString() ?? '').trim().toLowerCase();
        final match = empById[empIdKey] ?? empByEmail[emailKey];
        if (match != null) {
          final curDept = (copy['department_name']?.toString() ?? '').trim();
          if (curDept.isEmpty || curDept == 'General') {
            if (match.departmentName.trim().isNotEmpty && match.departmentName != '-') {
              copy['department_name'] = match.departmentName.trim();
            }
          }
          final curName = (copy['employee_name']?.toString() ?? '').trim();
          if (curName.isEmpty || curName == 'Employee') {
            copy['employee_name'] = match.name;
          }
          final curPos = (copy['position_name']?.toString() ?? '').trim();
          if (curPos.isEmpty || curPos == 'STAFF') {
            if (match.positionName.trim().isNotEmpty && match.positionName != '-') {
              copy['position_name'] = match.positionName.trim();
            }
          }
          final curComp = (copy['company_name']?.toString() ?? '').trim();
          if (curComp.isEmpty || curComp == 'HYG Corporate') {
            if (match.companyName.trim().isNotEmpty && match.companyName != '-') {
              copy['company_name'] = match.companyName.trim();
            }
          }
        }
        return copy;
      }).toList();

      final empNameMap = <String, String>{};
      final empDeptMap = <String, String>{};
      for (final e in employees) {
        final k = e.id.trim().toLowerCase();
        if (k.isNotEmpty) {
          empNameMap[k] = e.name;
          if (e.departmentName.trim().isNotEmpty && e.departmentName != '-') {
            empDeptMap[k] = e.departmentName.trim();
          }
        }
      }
      for (final acc in enrichedAccounts) {
        final name = (acc['employee_name']?.toString() ?? '').trim();
        final dept = (acc['department_name']?.toString() ?? '').trim();
        for (final keyField in ['id', 'employee_id', 'user_profile_id', 'auth_user_id']) {
          final k = (acc[keyField]?.toString() ?? '').trim().toLowerCase();
          if (k.isEmpty) continue;
          if (name.isNotEmpty && name != 'Employee') empNameMap.putIfAbsent(k, () => name);
          if (dept.isNotEmpty && dept != 'General') empDeptMap.putIfAbsent(k, () => dept);
        }
      }

      final scopedRawTxRows = employees.isEmpty
          ? rawTxRows
          : rawTxRows.where((tx) {
              for (final keyField in ['employee_id', 'user_profile_id', 'auth_user_id', 'account_id']) {
                final k = (tx[keyField]?.toString() ?? '').trim().toLowerCase();
                if (k.isNotEmpty && empNameMap.containsKey(k)) return true;
              }
              final empName = (tx['employee'] ?? tx['employee_name'] ?? '').toString().trim().toLowerCase();
              if (empName.isNotEmpty && empNamesLower.contains(empName)) return true;
              return false;
            }).toList();

      final mappedTransactions = scopedRawTxRows.map((tx) {
        final rawId = tx['id']?.toString() ?? '';
        final shortId = rawId.length >= 8
            ? 'TX-${rawId.substring(0, 8).toUpperCase()}'
            : (rawId.isNotEmpty ? rawId : 'TXN');

        final lookupKeys = [
          tx['employee_id']?.toString() ?? '',
          tx['user_profile_id']?.toString() ?? '',
          tx['auth_user_id']?.toString() ?? '',
          tx['account_id']?.toString() ?? '',
        ].map((v) => v.trim().toLowerCase()).where((v) => v.isNotEmpty);

        String resolvedEmp = (tx['employee'] ?? tx['employee_name'] ?? '').toString().trim();
        if (resolvedEmp.isEmpty || resolvedEmp == 'Employee') {
          for (final k in lookupKeys) {
            if (empNameMap.containsKey(k)) {
              resolvedEmp = empNameMap[k]!;
              break;
            }
          }
        }
        if (resolvedEmp.isEmpty) resolvedEmp = 'Employee';

        String resolvedDept = (tx['department'] ?? tx['department_name'] ?? '').toString().trim();
        if (resolvedDept.isEmpty || resolvedDept == 'General') {
          for (final k in lookupKeys) {
            if (empDeptMap.containsKey(k)) {
              resolvedDept = empDeptMap[k]!;
              break;
            }
          }
        }
        if (resolvedDept.isEmpty) resolvedDept = 'General';

        final source = (tx['source'] ?? '').toString().toLowerCase();
        final isRefund = source.contains('refund');
        final typeStr = tx['type']?.toString() ??
            (!isRefund && (source.contains('deduct') || source.contains('redemp'))
                ? 'Deducted'
                : 'Awarded');
        final rawPtsObj = tx['points'];
        final rawPts = rawPtsObj?.toString() ?? '0';
        final parsedNum = (rawPtsObj is num)
            ? rawPtsObj.round()
            : (num.tryParse(rawPts.trim())?.round() ??
                int.tryParse(rawPts.replaceAll(RegExp(r'[^0-9-]'), '')) ??
                0);
        final isDeduct = !isRefund &&
            (typeStr.toLowerCase().contains('deduct') ||
                source.contains('deduct') ||
                source.contains('redemp') ||
                rawPts.trim().startsWith('-'));
        final delta = isDeduct ? -parsedNum.abs() : parsedNum.abs();
        final status = (tx['status'] ?? 'released').toString().trim();
        final reason = (tx['reason'] ?? tx['note'] ?? tx['source'] ?? '—')
            .toString()
            .trim();
        final dateStr =
            (tx['date'] ?? tx['created_at'] ?? '').toString().trim();
        final dt = DateTime.tryParse(dateStr.replaceFirst(' ', 'T'));

        return TransactionAuditRecord(
          id: shortId,
          timestamp: dateStr.length >= 16 ? dateStr.substring(0, 16) : dateStr,
          type: typeStr,
          status: status.isEmpty
              ? 'Released'
              : '${status[0].toUpperCase()}${status.substring(1).toLowerCase()}',
          employeeName: resolvedEmp,
          department: resolvedDept,
          pointsDelta: delta,
          details: reason.isEmpty ? '—' : reason,
          createdAt: dt,
        );
      }).toList();

      final snap = _RewardsReportsSnapshot(
        accounts: enrichedAccounts,
        transactions: mappedTransactions,
        badges: results[2] as List<BadgeItem>,
        awardedHistory: results[3] as List<AwardedBadgeRecord>,
        redemptions: results[4] as List<RedemptionRequestRecord>,
        trainings: results[5] as List<TrainingItem>,
        fetchedAt: DateTime.now(),
      );

      _cachedSnapshot = snap;
      if (mounted) {
        setState(() {
          _applySnapshot(snap);
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('Error loading rewards reports data: $e');
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  DateTime? get _timeframeCutoff {
    final now = DateTime.now();
    return switch (_selectedTimeframe) {
      'This Month' => DateTime(now.year, now.month, 1),
      'Last 30 Days' => now.subtract(const Duration(days: 30)),
      'Year to Date' => DateTime(now.year, 1, 1),
      _ => null,
    };
  }

  List<TransactionAuditRecord> get _filteredTransactions {
    final cutoff = _timeframeCutoff;
    if (cutoff == null) return _transactions;
    return _transactions.where((t) {
      if (t.createdAt == null) return true;
      return !t.createdAt!.isBefore(cutoff);
    }).toList();
  }

  List<AwardedBadgeRecord> get _filteredAwardedHistory {
    final cutoff = _timeframeCutoff;
    if (cutoff == null) return _awardedHistory;
    return _awardedHistory.where((b) => !b.awardedAt.isBefore(cutoff)).toList();
  }

  List<_DeptPointsSummary> get _departmentSummaries {
    final Map<String, ({int pts, int count})> grouped = {};
    for (final acc in _accounts) {
      final rawDept = (acc['department_name'] ?? 'General').toString().trim();
      final dept = rawDept.isEmpty ? 'General' : rawDept;
      final bal = (num.tryParse(acc['balance']?.toString() ?? '0') ?? 0).toInt();
      final prev = grouped[dept];
      grouped[dept] = (
        pts: (prev?.pts ?? 0) + bal,
        count: (prev?.count ?? 0) + 1,
      );
    }

    final entries = grouped.entries.toList()
      ..sort((a, b) => b.value.pts.compareTo(a.value.pts));

    return entries.asMap().entries.map((entry) {
      final idx = entry.key;
      final e = entry.value;
      return _DeptPointsSummary(
        department: e.key,
        totalPoints: e.value.pts,
        employeeCount: e.value.count,
        color: _deptPalette[idx % _deptPalette.length],
      );
    }).toList();
  }

  String _fmtInt(int value) {
    if (value < 0) return '-${_fmtInt(value.abs())}';
    final s = value.toString();
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      final posFromEnd = s.length - i;
      buf.write(s[i]);
      if (posFromEnd > 1 && posFromEnd % 3 == 1) {
        buf.write(',');
      }
    }
    return buf.toString();
  }

  Future<void> _exportReport(String keyId, String title) async {
    if (_isExporting) return;
    setState(() => _isExporting = true);

    try {
      final excel = Excel.createExcel();
      final defaultSheet = excel.getDefaultSheet()!;

      final headerStyle = CellStyle(
        bold: true,
        fontColorHex: ExcelColor.white,
        backgroundColorHex: ExcelColor.fromHexString('#071426'),
        fontFamily: 'Segoe UI',
        fontSize: 11,
      );

      void writeSheet(
        String sheetName,
        List<String> headers,
        List<List<String>> rows,
      ) {
        final sheet = excel[sheetName];
        for (var c = 0; c < headers.length; c++) {
          final cell = sheet.cell(
            CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 0),
          );
          cell.value = TextCellValue(headers[c]);
          cell.cellStyle = headerStyle;
          sheet.setColumnWidth(c, 22);
        }
        for (var r = 0; r < rows.length; r++) {
          for (var c = 0; c < rows[r].length; c++) {
            sheet
                .cell(
                  CellIndex.indexByColumnRow(columnIndex: c, rowIndex: r + 1),
                )
                .value = TextCellValue(rows[r][c]);
          }
        }
      }

      if (keyId == 'points_distribution' || keyId == 'full_summary') {
        writeSheet(
          'Points Balances',
          ['Employee', 'Department', 'Position', 'Company', 'Balance (Pts)'],
          _accounts
              .map(
                (a) => [
                  (a['employee_name'] ?? 'Employee').toString(),
                  (a['department_name'] ?? 'General').toString(),
                  (a['position_name'] ?? '—').toString(),
                  (a['company_name'] ?? '—').toString(),
                  (num.tryParse(a['balance']?.toString() ?? '0') ?? 0)
                      .toInt()
                      .toString(),
                ],
              )
              .toList(),
        );
      }

      if (keyId == 'redemptions_audit' || keyId == 'full_summary') {
        writeSheet(
          'Redemptions',
          ['Employee', 'Department', 'Reward Item', 'Points Cost', 'Status', 'Date'],
          _redemptions
              .map(
                (r) => [
                  r.employeeName,
                  r.department,
                  r.itemName,
                  '${r.pointsCost}',
                  r.status,
                  r.dateRequested,
                ],
              )
              .toList(),
        );
      }

      if (keyId == 'recognition_badges' || keyId == 'full_summary') {
        writeSheet(
          'Awarded Badges',
          ['Employee', 'Department', 'Badge', 'Points', 'Awarded By', 'Date'],
          _filteredAwardedHistory
              .map(
                (b) => [
                  b.employeeName,
                  b.employeeDepartment,
                  b.badgeTitle,
                  '${b.pointsAwarded}',
                  b.awardedBy,
                  b.awardedAt.toIso8601String().substring(0, 10),
                ],
              )
              .toList(),
        );
      }

      if (keyId == 'dept_leaderboard' || keyId == 'full_summary') {
        final depts = _departmentSummaries;
        writeSheet(
          'Points by Department',
          ['Department', 'Employees', 'Total Points', 'Average Points'],
          depts
              .map(
                (d) => [
                  d.department,
                  '${d.employeeCount}',
                  '${d.totalPoints}',
                  d.employeeCount > 0
                      ? (d.totalPoints / d.employeeCount).toStringAsFixed(1)
                      : '0',
                ],
              )
              .toList(),
        );
      }

      if (excel.sheets.length > 1 && excel.sheets.containsKey(defaultSheet)) {
        excel.delete(defaultSheet);
      }

      final bytes = excel.encode();
      if (bytes == null) return;
      final fileBytes = Uint8List.fromList(bytes);
      final safeName = title.replaceAll(RegExp(r'[^a-zA-Z0-9_-]+'), '_');
      final now = DateTime.now();
      final tag =
          '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';

      final savePath = await FilePicker.saveFile(
        dialogTitle: 'Export $title',
        fileName: '${safeName}_$tag.xlsx',
        type: FileType.custom,
        allowedExtensions: ['xlsx'],
        bytes: fileBytes,
      );

      if (!mounted || savePath == null) return;
      if (!await File(savePath).exists()) {
        await File(savePath).writeAsBytes(fileBytes);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Exported "$title" to: $savePath'),
          backgroundColor: const Color(0xFF15803D),
          duration: const Duration(seconds: 4),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to export report: $e'),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final totalBalance = _accounts.fold<int>(
      0,
      (sum, a) => sum + (num.tryParse(a['balance']?.toString() ?? '0') ?? 0).toInt(),
    );
    final activeWallets = _accounts
        .where((a) => (num.tryParse(a['balance']?.toString() ?? '0') ?? 0) > 0)
        .length;

    final filteredTx = _filteredTransactions;
    final filteredBadges = _filteredAwardedHistory;
    final totalBadgePoints = filteredBadges.fold<int>(0, (s, b) => s + b.pointsAwarded);
    final approvedRedemptions = _redemptions.where((r) => r.status == 'Approved').toList();
    final totalRedeemedPts = approvedRedemptions.fold<int>(0, (s, r) => s + r.pointsCost);

    final deptSummaries = _departmentSummaries;
    final topDepts = deptSummaries.take(7).toList();

    final claimedTxPts = filteredTx
        .where((t) => t.pointsDelta > 0 && t.status.toLowerCase() == 'claimed')
        .fold<int>(0, (s, t) => s + t.pointsDelta);
    final releasedTxPts = filteredTx
        .where((t) => t.pointsDelta > 0 && t.status.toLowerCase() == 'released')
        .fold<int>(0, (s, t) => s + t.pointsDelta);
    final deductedTxPts = filteredTx
        .where((t) => t.pointsDelta < 0)
        .fold<int>(0, (s, t) => s + t.pointsDelta.abs());

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Header
        RewardsReportsHeader(
          onRefresh: () => _loadReportData(forceRefresh: true),
          isRefreshing: _isLoading,
          onExport: _isExporting
              ? null
              : () => _exportReport('full_summary', 'Full_Rewards_Report'),
        ),
        const SizedBox(height: 14),

        // Stat Cards Row (Live Data)
        Row(
          children: [
            Expanded(
              child: _buildStatCard(
                title: 'Total System Liability',
                value: '${_fmtInt(totalBalance)} Pts',
                subtext: '${_accounts.length} employee point accounts',
                icon: Icons.account_balance_rounded,
                iconColor: const Color(0xFF2563EB),
                iconBg: const Color(0xFFEFF6FF),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: _buildStatCard(
                title: 'Approved Redemptions',
                value: '${_fmtInt(totalRedeemedPts)} Pts',
                subtext: '${approvedRedemptions.length} approved • ${_redemptions.where((r) => r.status == 'Pending').length} pending',
                icon: Icons.shopping_bag_outlined,
                iconColor: const Color(0xFF16A34A),
                iconBg: const Color(0xFFDCFCE7),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: _buildStatCard(
                title: 'Badges & Trainings',
                value: '${filteredBadges.length} Awarded',
                subtext: '${_fmtInt(totalBadgePoints)} badge pts • ${_trainings.length} trainings',
                icon: Icons.workspace_premium_outlined,
                iconColor: const Color(0xFFD97706),
                iconBg: const Color(0xFFFEF3C7),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: _buildStatCard(
                title: 'Active Point Wallets',
                value: _accounts.isEmpty
                    ? '0%'
                    : '${((activeWallets / _accounts.length) * 100).toStringAsFixed(1)}%',
                subtext: '$activeWallets / ${_accounts.length} employees with points',
                icon: Icons.people_outline_rounded,
                iconColor: const Color(0xFF7C3AED),
                iconBg: const Color(0xFFF3E8FF),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Data Visualization Row 1: Points by Department Bar Chart + Transaction Breakdown Donut Chart
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Left: Points by Department Bar Graph
              Expanded(
                flex: 6,
                child: _buildPointsByDepartmentCard(topDepts, totalBalance),
              ),
              const SizedBox(width: 14),

              // Right: Points Flow & Status Donut Chart
              Expanded(
                flex: 4,
                child: _buildPointsFlowDonutCard(
                  claimedPts: claimedTxPts,
                  releasedPts: releasedTxPts,
                  deductedPts: deductedTxPts,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Data Visualization Row 2: Department Employees Breakdown + Top Awarded Badges
        _buildDepartmentEmployeesCard(deptSummaries),
        const SizedBox(height: 16),

        // Data Visualization Row 3: Top Awarded Badges + Recent Points Audit Trail
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Left: Top Awarded Badges Chart
            Expanded(
              flex: 4,
              child: _buildTopBadgesCard(filteredBadges),
            ),
            const SizedBox(width: 14),

            // Right: Live Recent Points Audit Trail
            Expanded(
              flex: 6,
              child: _buildAuditTrailCard(filteredTx),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Exportable Quick Reports Cards Section
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: HygColors.border),
            boxShadow: const [
              BoxShadow(
                color: Color(0x08000000),
                blurRadius: 8,
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Exportable Report Modules',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: HygColors.ink),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      border: Border.all(color: HygColors.border),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: _selectedTimeframe,
                        items: const ['All Time', 'This Month', 'Last 30 Days', 'Year to Date']
                            .map((t) => DropdownMenuItem(value: t, child: Text(t, style: const TextStyle(fontSize: 12))))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => _selectedTimeframe = v);
                        },
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  childAspectRatio: 2.8,
                  crossAxisSpacing: 14,
                  mainAxisSpacing: 14,
                ),
                itemCount: _reportCategories.length,
                itemBuilder: (ctx, index) {
                  final cat = _reportCategories[index];
                  return Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: HygColors.border),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: cat.color.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Icon(cat.icon, color: cat.color, size: 22),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                cat.title,
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: HygColors.ink),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                cat.description,
                                style: const TextStyle(fontSize: 11, color: Color(0xFF64748B), height: 1.2),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            side: BorderSide(color: cat.color),
                          ),
                          onPressed: _isExporting
                              ? null
                              : () => _exportReport(cat.keyId, cat.title),
                          icon: Icon(Icons.download, size: 14, color: cat.color),
                          label: Text(
                            cat.fileFormat,
                            style: TextStyle(fontSize: 11, color: cat.color, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPointsByDepartmentCard(
    List<_DeptPointsSummary> depts,
    int totalBalance,
  ) {
    final maxPts = depts.isEmpty
        ? 1
        : depts.map((d) => d.totalPoints).reduce(math.max).clamp(1, 99999999);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: HygColors.border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x08000000),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Points by Department',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: HygColors.ink),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Total active HYG points held per department',
                    style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                  ),
                ],
              ),
              if (totalBalance > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEFF6FF),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    '${_fmtInt(totalBalance)} Pts Total',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF1D4ED8),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 18),
          if (_isLoading && depts.isEmpty)
            const SizedBox(
              height: 190,
              child: Center(child: CircularProgressIndicator()),
            )
          else if (depts.isEmpty)
            const SizedBox(
              height: 190,
              child: Center(
                child: Text(
                  'No department points data available yet.',
                  style: TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
                ),
              ),
            )
          else ...[
            // Vertical Bar Graph
            Expanded(
              child: SizedBox(
                height: 256,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: depts.map((d) {
                    final ratio = d.totalPoints / maxPts;
                    final barHeight = math.max(10.0, 195.0 * ratio);
                    final shortDept = d.department.length > 13
                        ? '${d.department.substring(0, 12)}…'
                        : d.department;
                  return Expanded(
                    child: InkWell(
                      onTap: () => setState(() {
                        _selectedDepartment =
                            _selectedDepartment == d.department ? null : d.department;
                      }),
                      borderRadius: BorderRadius.circular(8),
                      child: Tooltip(
                        message:
                            '${d.department}\n${_fmtInt(d.totalPoints)} Pts (${d.employeeCount} employees)\nClick to filter employees below',
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                          decoration: BoxDecoration(
                            color: _selectedDepartment == d.department
                                ? d.color.withValues(alpha: 0.08)
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              Text(
                                _fmtInt(d.totalPoints),
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: d.color,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 4),
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 350),
                                width: 32,
                                height: barHeight,
                                decoration: BoxDecoration(
                                  color: d.color,
                                  borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(6),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                shortDept,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: _selectedDepartment == d.department
                                      ? FontWeight.w800
                                      : FontWeight.w600,
                                  color: _selectedDepartment == d.department
                                      ? d.color
                                      : const Color(0xFF475569),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPointsFlowDonutCard({
    required int claimedPts,
    required int releasedPts,
    required int deductedPts,
  }) {
    final total = claimedPts + releasedPts + deductedPts;
    final slices = <_DonutSlice>[
      _DonutSlice(
        label: 'Claimed Points',
        value: claimedPts.toDouble(),
        color: const Color(0xFF16A34A),
      ),
      _DonutSlice(
        label: 'Released (Unclaimed)',
        value: releasedPts.toDouble(),
        color: const Color(0xFF2563EB),
      ),
      _DonutSlice(
        label: 'Redeemed / Deducted',
        value: deductedPts.toDouble(),
        color: const Color(0xFFD97706),
      ),
    ];

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: HygColors.border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x08000000),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Points Activity Breakdown',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: HygColors.ink),
          ),
          const SizedBox(height: 2),
          Text(
            'Transaction volume ($_selectedTimeframe)',
            style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
          ),
          const SizedBox(height: 18),
          Center(
            child: SizedBox(
              width: 150,
              height: 150,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  CustomPaint(
                    size: const Size(150, 150),
                    painter: _DonutChartPainter(slices: slices),
                  ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _fmtInt(total),
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: HygColors.ink,
                        ),
                      ),
                      const Text(
                        'Total Pts',
                        style: TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          ...slices.map((s) {
            final pct = total > 0 ? (s.value / total) * 100 : 0.0;
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: s.color,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      s.label,
                      style: const TextStyle(fontSize: 12, color: Color(0xFF334155), fontWeight: FontWeight.w500),
                    ),
                  ),
                  Text(
                    '${_fmtInt(s.value.toInt())} (${pct.toStringAsFixed(0)}%)',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: HygColors.ink),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildDepartmentEmployeesCard(List<_DeptPointsSummary> depts) {
    final activeDept = (_selectedDepartment != null &&
            depts.any((d) => d.department == _selectedDepartment))
        ? _selectedDepartment
        : null;

    final filteredAccounts = _accounts.where((acc) {
      final rawDept = (acc['department_name'] ?? 'General').toString().trim();
      final dept = rawDept.isEmpty ? 'General' : rawDept;
      if (activeDept != null && dept != activeDept) return false;
      final bal = (num.tryParse(acc['balance']?.toString() ?? '0') ?? 0).toInt();
      return activeDept != null || bal > 0;
    }).toList()
      ..sort((a, b) {
        final ba = (num.tryParse(a['balance']?.toString() ?? '0') ?? 0).toInt();
        final bb = (num.tryParse(b['balance']?.toString() ?? '0') ?? 0).toInt();
        return bb.compareTo(ba);
      });

    final displayAccounts = filteredAccounts.take(12).toList();

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: HygColors.border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x08000000),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      activeDept != null
                          ? 'Employees in $activeDept'
                          : 'Top Employees by Points & Department',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: HygColors.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      activeDept != null
                          ? 'Showing ${filteredAccounts.length} employee(s) in $activeDept'
                          : 'Click any department bar above or chip below to inspect specific employees',
                      style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                    ),
                  ],
                ),
              ),
              if (depts.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    border: Border.all(color: HygColors.border),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String?>(
                      value: activeDept,
                      hint: const Text('All Departments', style: TextStyle(fontSize: 12)),
                      items: [
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text('All Departments', style: TextStyle(fontSize: 12)),
                        ),
                        ...depts.map(
                          (d) => DropdownMenuItem<String?>(
                            value: d.department,
                            child: Text(
                              '${d.department} (${_fmtInt(d.totalPoints)} Pts)',
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                        ),
                      ],
                      onChanged: (val) => setState(() => _selectedDepartment = val),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Container(
              decoration: BoxDecoration(
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(
                children: [
                  Container(
                    color: const Color(0xFFF8FAFC),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    child: const Row(
                      children: [
                        SizedBox(width: 36, child: Text('#', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Color(0xFF475569)))),
                        Expanded(flex: 3, child: Text('EMPLOYEE', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Color(0xFF475569)))),
                        Expanded(flex: 2, child: Text('DEPARTMENT', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Color(0xFF475569)))),
                        Expanded(flex: 2, child: Text('POSITION', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Color(0xFF475569)))),
                        SizedBox(width: 110, child: Align(alignment: Alignment.centerRight, child: Text('POINTS BALANCE', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Color(0xFF475569))))),
                      ],
                    ),
                  ),
                  const Divider(height: 1, color: Color(0xFFE2E8F0)),
                  if (displayAccounts.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(
                        child: Text(
                          'No employees with point accounts found for this department.',
                          style: TextStyle(fontSize: 12.5, color: Color(0xFF94A3B8)),
                        ),
                      ),
                    )
                  else
                    ...displayAccounts.asMap().entries.map((entry) {
                      final idx = entry.key;
                      final acc = entry.value;
                      final name = (acc['employee_name'] ?? 'Employee').toString();
                      final rawDept = (acc['department_name'] ?? 'General').toString().trim();
                      final dept = rawDept.isEmpty ? 'General' : rawDept;
                      final pos = (acc['position_name'] ?? '—').toString();
                      final bal = (num.tryParse(acc['balance']?.toString() ?? '0') ?? 0).toInt();

                      return Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: const BoxDecoration(
                          border: Border(bottom: BorderSide(color: Color(0xFFF1F5F9))),
                        ),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 36,
                              child: Text(
                                '${idx + 1}',
                                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Color(0xFF64748B)),
                              ),
                            ),
                            Expanded(
                              flex: 3,
                              child: Text(
                                name,
                                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: HygColors.ink),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            Expanded(
                              flex: 2,
                              child: Text(
                                dept,
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF2563EB)),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            Expanded(
                              flex: 2,
                              child: Text(
                                pos,
                                style: const TextStyle(fontSize: 12, color: Color(0xFF475569)),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            SizedBox(
                              width: 110,
                              child: Align(
                                alignment: Alignment.centerRight,
                                child: Text(
                                  '${_fmtInt(bal)} Pts',
                                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Color(0xFF16A34A)),
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopBadgesCard(List<AwardedBadgeRecord> history) {
    final Map<String, ({int count, int pts, Color color})> map = {};
    for (final b in history) {
      final prev = map[b.badgeTitle];
      map[b.badgeTitle] = (
        count: (prev?.count ?? 0) + 1,
        pts: (prev?.pts ?? 0) + b.pointsAwarded,
        color: b.badgeIconColor,
      );
    }

    final sorted = map.entries.toList()
      ..sort((a, b) => b.value.pts.compareTo(a.value.pts));
    final top = sorted.take(5).toList();
    final maxPts = top.isEmpty
        ? 1
        : top.map((e) => e.value.pts).reduce(math.max).clamp(1, 99999999);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: HygColors.border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x08000000),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Top Awarded Badges',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: HygColors.ink),
          ),
          const SizedBox(height: 2),
          const Text(
            'Most recognized badges by points distributed',
            style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
          ),
          const SizedBox(height: 16),
          if (top.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Center(
                child: Text(
                  'No badges awarded in this timeframe.',
                  style: TextStyle(fontSize: 12.5, color: Color(0xFF94A3B8)),
                ),
              ),
            )
          else
            ...top.map((e) {
              final pct = e.value.pts / maxPts;
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _buildDeptBar(
                  '${e.key} (${e.value.count}×)',
                  e.value.pts,
                  pct,
                  e.value.color,
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildAuditTrailCard(List<TransactionAuditRecord> transactions) {
    final recent = transactions.take(6).toList();

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: HygColors.border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x08000000),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Recent Point Transactions',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: HygColors.ink),
          ),
          const SizedBox(height: 2),
          const Text(
            'Live transaction log of points earned and redeemed (click a row for details)',
            style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Container(
              decoration: BoxDecoration(
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(
                children: [
                  Container(
                    color: const Color(0xFFF8FAFC),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    child: const Row(
                      children: [
                        SizedBox(width: 92, child: Text('TXN ID', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Color(0xFF475569)))),
                        Expanded(flex: 2, child: Text('Employee', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Color(0xFF475569)))),
                        SizedBox(width: 78, child: Text('Status', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Color(0xFF475569)))),
                        SizedBox(width: 82, child: Text('Delta', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Color(0xFF475569)))),
                      ],
                    ),
                  ),
                  const Divider(height: 1, color: Color(0xFFE2E8F0)),
                  if (recent.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(
                        child: Text(
                          'No point transactions found.',
                          style: TextStyle(fontSize: 12.5, color: Color(0xFF94A3B8)),
                        ),
                      ),
                    )
                  else
                    ...recent.map((txn) {
                      final isNegative = txn.pointsDelta < 0;
                      final isClaimed = txn.status.toLowerCase() == 'claimed';
                      return InkWell(
                        onTap: () => _showTransactionDetailsDialog(txn),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          decoration: const BoxDecoration(
                            border: Border(bottom: BorderSide(color: Color(0xFFF1F5F9))),
                          ),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 92,
                                child: Text(
                                  txn.id,
                                  style: const TextStyle(fontSize: 11, fontFamily: 'monospace', fontWeight: FontWeight.bold, color: Color(0xFF2563EB)),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              Expanded(
                                flex: 2,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      txn.employeeName,
                                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: HygColors.ink),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    Text(
                                      txn.details,
                                      style: const TextStyle(fontSize: 10.5, color: Color(0xFF64748B)),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                              SizedBox(
                                width: 78,
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: isClaimed ? const Color(0xFFDCFCE7) : const Color(0xFFE0F2FE),
                                      borderRadius: BorderRadius.circular(5),
                                    ),
                                    child: Text(
                                      txn.status,
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w700,
                                        color: isClaimed ? const Color(0xFF15803D) : const Color(0xFF0369A1),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: 82,
                                child: Text(
                                  '${isNegative ? "" : "+"}${_fmtInt(txn.pointsDelta)} Pts',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: isNegative ? const Color(0xFFDC2626) : const Color(0xFF16A34A),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showTransactionDetailsDialog(TransactionAuditRecord txn) {
    final isNegative = txn.pointsDelta < 0;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Row(
          children: [
            const Icon(Icons.receipt_long_outlined, color: Color(0xFF2563EB)),
            const SizedBox(width: 8),
            Text(
              txn.id,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ],
        ),
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _detailRow('Employee', txn.employeeName),
              _detailRow('Department', txn.department),
              _detailRow('Type', txn.type),
              _detailRow('Status', txn.status),
              _detailRow(
                'Points',
                '${isNegative ? "" : "+"}${_fmtInt(txn.pointsDelta)} Pts',
              ),
              _detailRow('Date', txn.timestamp.isNotEmpty ? txn.timestamp : '—'),
              _detailRow('Reason / Note', txn.details),
            ],
          ),
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0F172A),
              foregroundColor: Colors.white,
            ),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Widget _detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: const TextStyle(fontSize: 12, color: Color(0xFF64748B), fontWeight: FontWeight.w600),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 12.5, color: HygColors.ink, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDeptBar(String label, int points, double pct, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                label,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: HygColors.ink),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '${_fmtInt(points)} Pts (${(pct * 100).toStringAsFixed(0)}%)',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: color),
            ),
          ],
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: pct.clamp(0.0, 1.0),
            minHeight: 8,
            backgroundColor: const Color(0xFFE2E8F0),
            valueColor: AlwaysStoppedAnimation<Color>(color),
          ),
        ),
      ],
    );
  }

  Widget _buildStatCard({
    required String title,
    required String value,
    required String subtext,
    required IconData icon,
    required Color iconColor,
    required Color iconBg,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: HygColors.border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x08000000),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: iconBg, borderRadius: BorderRadius.circular(10)),
            child: Icon(icon, color: iconColor, size: 24),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontSize: 12, color: Color(0xFF64748B), fontWeight: FontWeight.w500)),
                const SizedBox(height: 2),
                Text(value, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: HygColors.ink)),
                const SizedBox(height: 2),
                Text(
                  subtext,
                  style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DonutChartPainter extends CustomPainter {
  const _DonutChartPainter({required this.slices});

  final List<_DonutSlice> slices;

  @override
  void paint(Canvas canvas, Size size) {
    final total = slices.fold<double>(0, (s, item) => s + item.value);
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2 - 10;
    const strokeWidth = 22.0;

    final trackPaint = Paint()
      ..color = const Color(0xFFF1F5F9)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawCircle(center, radius, trackPaint);

    if (total <= 0) return;

    var startAngle = -math.pi / 2;
    for (final slice in slices) {
      if (slice.value <= 0) continue;
      final sweep = (slice.value / total) * math.pi * 2;
      final paint = Paint()
        ..color = slice.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.butt;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        startAngle,
        sweep,
        false,
        paint,
      );
      startAngle += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutChartPainter oldDelegate) =>
      oldDelegate.slices != slices;
}

// ==========================================
// REWARDS REPORTS HEADER
// ==========================================
class RewardsReportsHeader extends StatelessWidget {
  const RewardsReportsHeader({
    this.onExport,
    this.onRefresh,
    this.isRefreshing = false,
    super.key,
  });

  final VoidCallback? onExport;
  final VoidCallback? onRefresh;
  final bool isRefreshing;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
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
            Icons.bar_chart_outlined,
            color: HygColors.goldStrong,
            size: 42,
          ),
          const SizedBox(width: 14),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Rewards & Points Reports',
                  style: TextStyle(
                    fontFamily: HygTypography.headingFontFamily,
                    fontFamilyFallback: HygTypography.headingFallbacks,
                    color: HygColors.ink,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                  ),
                ),
                SizedBox(height: 3),
                Text(
                  'Live analytics and exportable reports on points by department, redemptions, and badges.',
                  style: TextStyle(
                    fontFamily: HygTypography.bodyFontFamily,
                    fontFamilyFallback: HygTypography.fontFallbacks,
                    color: Color(0xFF64748B),
                    fontSize: 13,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
          if (onRefresh != null) ...[
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(116, 44),
                foregroundColor: HygColors.ink,
                side: const BorderSide(color: HygColors.border),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: isRefreshing ? null : onRefresh,
              icon: isRefreshing
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh, size: 18),
              label: Text(isRefreshing ? 'Refreshing...' : 'Refresh'),
            ),
            const SizedBox(width: 10),
          ],
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: HygColors.gold,
              foregroundColor: HygColors.ink,
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: onExport,
            icon: const Icon(Icons.download, size: 19, color: HygColors.ink),
            label: const Text('Export Report', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }
}
