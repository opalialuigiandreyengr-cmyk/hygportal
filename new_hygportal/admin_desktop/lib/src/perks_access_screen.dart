part of '../main.dart';

class PerksAccessScreen extends StatefulWidget {
  const PerksAccessScreen({
    this.session,
    super.key,
  });

  final AdminLoginSession? session;

  @override
  State<PerksAccessScreen> createState() => _PerksAccessScreenState();
}

class _PerksAccessScreenState extends State<PerksAccessScreen> {
  final TextEditingController _searchController = TextEditingController();
  List<PerksAccessRecord> _records = [];
  final Set<String> _selectedEmployeeIds = <String>{};
  PerkServiceSettings _serviceSettings = const PerkServiceSettings(
    isSuspended: false,
    reopenWindows: [],
  );
  bool _isLoading = true;
  bool _isSavingSchedule = false;
  bool _isBulkUpdating = false;
  String? _error;
  String _statusFilter = 'All'; // 'All', 'Blocked', 'Allowed'

  @override
  void initState() {
    super.initState();
    final cached = PerksAccessService.cachedRecords;
    final cachedSettings = PerksAccessService.cachedServiceSettings;
    if (cached != null) {
      _records = cached;
      if (cachedSettings != null) {
        _serviceSettings = cachedSettings;
      }
      _isLoading = false;
    }
    if (!PerksAccessService.hasValidCache || cachedSettings == null) {
      unawaited(_loadData());
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadData({bool forceRefresh = false}) async {
    if (_records.isEmpty && mounted) {
      setState(() {
        _isLoading = true;
        _error = null;
      });
    }
    try {
      final results = await Future.wait([
        PerksAccessService.loadEmployees(forceRefresh: forceRefresh),
        PerksAccessService.loadServiceSettings(forceRefresh: forceRefresh),
      ]);
      if (!mounted) return;
      setState(() {
        _records = results[0] as List<PerksAccessRecord>;
        _serviceSettings = results[1] as PerkServiceSettings;
        _isLoading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  List<PerksAccessRecord> get _filteredRecords {
    final query = _searchController.text.trim().toLowerCase();
    return _records.where((r) {
      if (_statusFilter == 'Blocked' && !r.isBlocked) return false;
      if (_statusFilter == 'Allowed' && r.isBlocked) return false;
      if (query.isEmpty) return true;
      return r.employeeName.toLowerCase().contains(query) ||
          r.employeeCode.toLowerCase().contains(query) ||
          r.departmentName.toLowerCase().contains(query) ||
          r.companyName.toLowerCase().contains(query);
    }).toList(growable: false);
  }

  String _formatYmd(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  Future<void> _saveServiceSettings(
    PerkServiceSettings next, {
    required String successMessage,
  }) async {
    final previous = _serviceSettings;
    setState(() {
      _serviceSettings = next;
      _isSavingSchedule = true;
    });
    try {
      final saved = await PerksAccessService.updateServiceSettings(
        isSuspended: next.isSuspended,
        reopenWindows: next.reopenWindows,
        performedBy: widget.session?.username,
      );
      if (!mounted) return;
      setState(() {
        _serviceSettings = saved;
        _isSavingSchedule = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(successMessage)),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _serviceSettings = previous;
        _isSavingSchedule = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFFDC2626),
          content: Text(e.toString().replaceFirst('Exception: ', '')),
        ),
      );
    }
  }

  Future<void> _toggleGlobalSuspension(bool suspend) async {
    final next = _serviceSettings.copyWith(isSuspended: suspend);
    await _saveServiceSettings(
      next,
      successMessage: suspend
          ? 'Product Charging & Discount is now suspended.'
          : 'Product Charging & Discount suspension lifted.',
    );
  }

  Future<void> _addReopenDateRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 1, 1, 1),
      lastDate: DateTime(now.year + 5, 12, 31),
      initialDateRange: DateTimeRange(
        start: now,
        end: now.add(const Duration(days: 2)),
      ),
      helpText: 'Select Reopen Date Range',
      saveText: 'Add Range',
    );
    if (picked == null) return;
    final newWindow = PerkReopenWindow(
      start: _formatYmd(picked.start),
      end: _formatYmd(picked.end),
    );
    final exists = _serviceSettings.reopenWindows.any(
      (w) => w.start == newWindow.start && w.end == newWindow.end,
    );
    if (exists) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('That reopen date range is already added.')),
      );
      return;
    }
    final updatedWindows = [..._serviceSettings.reopenWindows, newWindow]
      ..sort((a, b) => a.start.compareTo(b.start));
    await _saveServiceSettings(
      _serviceSettings.copyWith(reopenWindows: updatedWindows),
      successMessage: 'Added reopen window: ${newWindow.formatLabel()}.',
    );
  }

  Future<void> _removeReopenWindow(PerkReopenWindow target) async {
    final updatedWindows = _serviceSettings.reopenWindows
        .where((w) => !(w.start == target.start && w.end == target.end))
        .toList(growable: false);
    await _saveServiceSettings(
      _serviceSettings.copyWith(reopenWindows: updatedWindows),
      successMessage: 'Removed reopen window: ${target.formatLabel()}.',
    );
  }

  Future<void> _clearAllReopenWindows() async {
    await _saveServiceSettings(
      _serviceSettings.copyWith(reopenWindows: const []),
      successMessage: 'Cleared all temporary reopen date ranges.',
    );
  }

  Widget _buildGlobalScheduleCard() {
    final todayYmd = _formatYmd(DateTime.now());
    final isSuspended = _serviceSettings.isSuspended;
    final isLiftedToday = _serviceSettings.isLiftedForYmd(todayYmd);
    final windowsSummary = _serviceSettings.formatWindowsSummary();

    final Color badgeBg;
    final Color badgeText;
    final String badgeLabel;
    if (!isSuspended) {
      badgeBg = const Color(0xFFDCFCE7);
      badgeText = const Color(0xFF15803D);
      badgeLabel = 'Service Active';
    } else if (isLiftedToday) {
      badgeBg = const Color(0xFFDCFCE7);
      badgeText = const Color(0xFF15803D);
      badgeLabel = 'Temporarily Reopened';
    } else {
      badgeBg = const Color(0xFFFEE2E2);
      badgeText = const Color(0xFFB91C1C);
      badgeLabel = 'Service Suspended';
    }

    final String previewText;
    if (!isSuspended) {
      previewText =
          'No suspension banner shown. Employees can apply for Product Charging & Discount normally.';
    } else if (isLiftedToday) {
      previewText = windowsSummary.isNotEmpty
          ? 'Suspension Temporarily Lifted: Product Charging and Discount is temporarily open for $windowsSummary.'
          : 'Suspension Temporarily Lifted.';
    } else if (windowsSummary.isNotEmpty) {
      previewText =
          'Service On Hold: Product Charging & Discount is currently on hold and applications are disabled. It will temporarily resume on $windowsSummary.';
    } else {
      previewText =
          'Service On Hold: Product Charging & Discount is currently on hold and applications are disabled until further notice.';
    }

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isSuspended && !isLiftedToday
              ? const Color(0xFFFECACA)
              : HygColors.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: isSuspended && !isLiftedToday
                      ? const Color(0xFFFEE2E2)
                      : const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  isSuspended
                      ? Icons.event_busy_outlined
                      : Icons.event_available_outlined,
                  color: isSuspended && !isLiftedToday
                      ? const Color(0xFFDC2626)
                      : HygColors.goldStrong,
                  size: 20,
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
                          'Global Product Charging & Discount Suspension',
                          style: TextStyle(
                            fontFamily: HygTypography.headingFontFamily,
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                            color: HygColors.ink,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: badgeBg,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            badgeLabel,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: badgeText,
                            ),
                          ),
                        ),
                        if (_isSavingSchedule) ...[
                          const SizedBox(width: 10),
                          const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      'Suspend Product Charging & Discount across the mobile app and set temporary reopen date ranges.',
                      style: TextStyle(
                        fontFamily: HygTypography.bodyFontFamily,
                        fontSize: 12.5,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Row(
                children: [
                  Text(
                    isSuspended ? 'Suspended' : 'Active',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: isSuspended
                          ? const Color(0xFFB91C1C)
                          : const Color(0xFF15803D),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Switch(
                    value: isSuspended,
                    activeThumbColor: const Color(0xFFDC2626),
                    onChanged: _isSavingSchedule ? null : _toggleGlobalSuspension,
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(color: Color(0xFFE2E8F0), height: 1),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Temporary Reopen Date Ranges',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF334155),
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Apply Discount will automatically reopen during these dates and update the mobile banner.',
                      style: TextStyle(
                        fontSize: 12,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),
              if (_serviceSettings.reopenWindows.isNotEmpty) ...[
                TextButton(
                  onPressed: _isSavingSchedule ? null : _clearAllReopenWindows,
                  child: const Text('Clear All'),
                ),
                const SizedBox(width: 6),
              ],
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: HygColors.ink,
                  side: const BorderSide(color: HygColors.border),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: _isSavingSchedule ? null : _addReopenDateRange,
                icon: const Icon(Icons.date_range_outlined, size: 17),
                label: const Text('Add Reopen Date Range'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (_serviceSettings.reopenWindows.isEmpty)
            const Text(
              'No reopen date ranges configured.',
              style: TextStyle(
                fontSize: 12.5,
                fontStyle: FontStyle.italic,
                color: Color(0xFF94A3B8),
              ),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _serviceSettings.reopenWindows
                  .map(
                    (w) => Chip(
                      backgroundColor: const Color(0xFFF8FAFC),
                      side: const BorderSide(color: Color(0xFFCBD5E1)),
                      avatar: const Icon(
                        Icons.calendar_today_outlined,
                        size: 15,
                        color: Color(0xFF475569),
                      ),
                      label: Text(
                        w.formatLabel(),
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF1E293B),
                        ),
                      ),
                      deleteIcon: const Icon(Icons.close, size: 16),
                      onDeleted: _isSavingSchedule
                          ? null
                          : () => _removeReopenWindow(w),
                    ),
                  )
                  .toList(growable: false),
            ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: isSuspended && !isLiftedToday
                  ? const Color(0xFFFEF2F2)
                  : const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: isSuspended && !isLiftedToday
                    ? const Color(0xFFFECACA)
                    : const Color(0xFFE2E8F0),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.phone_android_outlined,
                  size: 16,
                  color: isSuspended && !isLiftedToday
                      ? const Color(0xFF991B1B)
                      : const Color(0xFF475569),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Mobile Banner Preview: $previewText',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: isSuspended && !isLiftedToday
                          ? const Color(0xFF991B1B)
                          : const Color(0xFF475569),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _toggleBlock(PerksAccessRecord record) async {
    if (record.isBlocked) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Lift Perks Block'),
          content: Text(
            'Restore Employee Charge (Credit) access for ${record.employeeName}?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF16A34A),
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Lift Block'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
      await _applyBlockChange(record, isBlocked: false, reason: record.reason);
      return;
    }

    final result = await _showBlockReasonDialog(
      subtitle: '${record.employeeName} (${record.companyName})',
    );
    if (result == null) return;
    await _applyBlockChange(record, isBlocked: true, reason: result);
  }

  Future<String?> _showBlockReasonDialog({required String subtitle}) async {
    final reasonController = TextEditingController(
      text: PerksAccessService.defaultBannerMessage,
    );
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Container(
          width: 480,
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEE2E2),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.block_outlined,
                      color: Color(0xFFDC2626),
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Block Perks Access',
                          style: TextStyle(
                            fontFamily: HygTypography.headingFontFamily,
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: HygColors.ink,
                          ),
                        ),
                        Text(
                          subtitle,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: HygTypography.bodyFontFamily,
                            fontSize: 12.5,
                            color: Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 20),
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const Divider(color: Color(0xFFE2E8F0), height: 1),
              const SizedBox(height: 16),
              const Text(
                'Mobile Banner Message',
                style: TextStyle(
                  fontFamily: HygTypography.bodyFontFamily,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF334155),
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Shown when the employee selects Employee Charge (Credit) in the mobile Apply Perks screen. Employee Discount (Cash) remains available unless globally suspended.',
                style: TextStyle(
                  fontFamily: HygTypography.bodyFontFamily,
                  fontSize: 12,
                  color: Color(0xFF64748B),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: reasonController,
                maxLines: 3,
                decoration: InputDecoration(
                  hintText: PerksAccessService.defaultBannerMessage,
                  filled: true,
                  fillColor: const Color(0xFFF8FAFC),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: HygColors.goldStrong),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 10),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFDC2626),
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () =>
                        Navigator.of(ctx).pop(reasonController.text.trim()),
                    icon: const Icon(Icons.block, size: 17),
                    label: const Text('Confirm Block'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    reasonController.dispose();
    return result;
  }

  void _toggleSelectAll(List<PerksAccessRecord> filtered) {
    final allSelected = filtered.isNotEmpty &&
        filtered.every((r) => _selectedEmployeeIds.contains(r.employeeId));
    setState(() {
      if (allSelected) {
        for (final r in filtered) {
          _selectedEmployeeIds.remove(r.employeeId);
        }
      } else {
        for (final r in filtered) {
          _selectedEmployeeIds.add(r.employeeId);
        }
      }
    });
  }

  Future<void> _bulkBlockSelected(List<PerksAccessRecord> toBlock) async {
    if (toBlock.isEmpty) return;
    final reason = await _showBlockReasonDialog(
      subtitle:
          '${toBlock.length} selected employee${toBlock.length == 1 ? '' : 's'}',
    );
    if (reason == null) return;
    await _applyBulkBlockChange(
      toBlock,
      isBlocked: true,
      reason: reason,
    );
  }

  Future<void> _bulkUnblockSelected(List<PerksAccessRecord> toUnblock) async {
    if (toUnblock.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Lift Perks Block'),
        content: Text(
          'Restore Employee Charge (Credit) access for ${toUnblock.length} selected employee${toUnblock.length == 1 ? '' : 's'}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF16A34A),
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Lift Block'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await _applyBulkBlockChange(
      toUnblock,
      isBlocked: false,
      reason: PerksAccessService.defaultBannerMessage,
    );
  }

  Future<void> _applyBulkBlockChange(
    List<PerksAccessRecord> targets, {
    required bool isBlocked,
    required String reason,
  }) async {
    if (targets.isEmpty) return;
    setState(() => _isBulkUpdating = true);
    final effectiveReason = reason.isNotEmpty
        ? reason
        : PerksAccessService.defaultBannerMessage;
    try {
      await Future.wait(
        targets.map(
          (record) => PerksAccessService.setEmployeeBlocked(
            employeeId: record.employeeId,
            isBlocked: isBlocked,
            reason: isBlocked ? effectiveReason : record.reason,
            performedBy: widget.session?.username,
          ),
        ),
      );
      if (!mounted) return;
      final targetIds = targets.map((r) => r.employeeId).toSet();
      setState(() {
        for (var i = 0; i < _records.length; i++) {
          if (!targetIds.contains(_records[i].employeeId)) continue;
          _records[i] = _records[i].copyWith(
            isBlocked: isBlocked,
            reason: isBlocked ? effectiveReason : _records[i].reason,
            blockedBy: isBlocked ? widget.session?.username : null,
            blockedAt: DateTime.now(),
          );
        }
        _selectedEmployeeIds.removeAll(targetIds);
        _isBulkUpdating = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isBlocked
                ? 'Blocked ${targets.length} employee${targets.length == 1 ? '' : 's'} from accessing Perks.'
                : 'Restored Perks access for ${targets.length} employee${targets.length == 1 ? '' : 's'}.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isBulkUpdating = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFFDC2626),
          content: Text(e.toString().replaceFirst('Exception: ', '')),
        ),
      );
    }
  }

  Future<void> _applyBlockChange(
    PerksAccessRecord record, {
    required bool isBlocked,
    required String reason,
  }) async {
    try {
      await PerksAccessService.setEmployeeBlocked(
        employeeId: record.employeeId,
        isBlocked: isBlocked,
        reason: reason,
        performedBy: widget.session?.username,
      );
      if (!mounted) return;
      setState(() {
        final idx = _records.indexWhere((r) => r.employeeId == record.employeeId);
        if (idx >= 0) {
          _records[idx] = _records[idx].copyWith(
            isBlocked: isBlocked,
            reason: reason.isNotEmpty
                ? reason
                : PerksAccessService.defaultBannerMessage,
            blockedBy: isBlocked ? widget.session?.username : null,
            blockedAt: DateTime.now(),
          );
        }
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isBlocked
                ? 'Blocked ${record.employeeName} from accessing Perks.'
                : 'Restored Perks access for ${record.employeeName}.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFFDC2626),
          content: Text(e.toString().replaceFirst('Exception: ', '')),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredRecords;
    final blockedCount = _records.where((r) => r.isBlocked).length;
    final allowedCount = _records.length - blockedCount;
    final allFilteredSelected = filtered.isNotEmpty &&
        filtered.every((r) => _selectedEmployeeIds.contains(r.employeeId));
    final anyFilteredSelected =
        filtered.any((r) => _selectedEmployeeIds.contains(r.employeeId));
    final selectedRecords = _records
        .where((r) => _selectedEmployeeIds.contains(r.employeeId))
        .toList(growable: false);
    final selectedToBlock =
        selectedRecords.where((r) => !r.isBlocked).toList(growable: false);
    final selectedToUnblock =
        selectedRecords.where((r) => r.isBlocked).toList(growable: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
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
                Icons.shield_outlined,
                color: HygColors.goldStrong,
                size: 40,
              ),
              const SizedBox(width: 14),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Perks Access Control',
                      style: TextStyle(
                        fontFamily: HygTypography.headingFontFamily,
                        fontFamilyFallback: HygTypography.headingFallbacks,
                        color: HygColors.ink,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    SizedBox(height: 3),
                    Text(
                      'Suspend Product Charging & Discount globally, or block specific Goldilocks employees from Employee Charging (Credit).',
                      style: TextStyle(
                        fontFamily: HygTypography.bodyFontFamily,
                        color: Color(0xFF64748B),
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(120, 44),
                  foregroundColor: HygColors.ink,
                  side: const BorderSide(color: HygColors.border),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: _isLoading ? null : () => _loadData(forceRefresh: true),
                icon: _isLoading
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.refresh, size: 18),
                label: Text(_isLoading ? 'Refreshing...' : 'Refresh'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _buildGlobalScheduleCard(),
        const SizedBox(height: 14),
        Row(
          children: [
            _buildStatCard(
              'Goldilocks Employees',
              '${_records.length}',
              Icons.groups_outlined,
              const Color(0xFF2563EB),
              const Color(0xFFEFF6FF),
            ),
            const SizedBox(width: 12),
            _buildStatCard(
              'Active Perks Access',
              '$allowedCount',
              Icons.check_circle_outline,
              const Color(0xFF16A34A),
              const Color(0xFFF0FDF4),
            ),
            const SizedBox(width: 12),
            _buildStatCard(
              'Blocked from Perks',
              '$blockedCount',
              Icons.block_outlined,
              const Color(0xFFDC2626),
              const Color(0xFFFEF2F2),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: HygColors.border),
                ),
                child: TextField(
                  controller: _searchController,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    hintText: 'Search Goldilocks employee, code, department, or company...',
                    hintStyle: TextStyle(color: Color(0xFF94A3B8), fontSize: 14),
                    prefixIcon: Icon(Icons.search, color: Color(0xFF94A3B8), size: 20),
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: HygColors.border),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: _statusFilter,
                  items: const [
                    DropdownMenuItem(value: 'All', child: Text('All Statuses')),
                    DropdownMenuItem(value: 'Blocked', child: Text('Blocked Only')),
                    DropdownMenuItem(value: 'Allowed', child: Text('Allowed Only')),
                  ],
                  onChanged: (val) {
                    if (val != null) setState(() => _statusFilter = val);
                  },
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: HygColors.border),
          ),
          child: _isLoading && _records.isEmpty
              ? const Padding(
                  padding: EdgeInsets.symmetric(vertical: 48),
                  child: Center(child: CircularProgressIndicator()),
                )
              : _error != null && _records.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 36),
                      child: Center(
                        child: Text(
                          'Unable to load Perks Access list: $_error',
                          style: const TextStyle(color: Color(0xFFDC2626)),
                        ),
                      ),
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          alignment: WrapAlignment.spaceBetween,
                          children: [
                            Text(
                              selectedRecords.isEmpty
                                  ? 'Employees (${filtered.length})'
                                  : 'Employees (${filtered.length}) • ${selectedRecords.length} selected',
                              style: const TextStyle(
                                fontFamily: HygTypography.headingFontFamily,
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: HygColors.ink,
                              ),
                            ),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (_isBulkUpdating) ...[
                                  const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                ],
                                OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: HygColors.ink,
                                    side: const BorderSide(
                                      color: HygColors.border,
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 8,
                                    ),
                                  ),
                                  onPressed: filtered.isEmpty || _isBulkUpdating
                                      ? null
                                      : () => _toggleSelectAll(filtered),
                                  icon: Icon(
                                    allFilteredSelected
                                        ? Icons.deselect
                                        : Icons.select_all,
                                    size: 16,
                                  ),
                                  label: Text(
                                    allFilteredSelected
                                        ? 'Deselect All'
                                        : 'Select All',
                                    style: const TextStyle(fontSize: 12.5),
                                  ),
                                ),
                                if (selectedRecords.isNotEmpty) ...[
                                  const SizedBox(width: 8),
                                  TextButton(
                                    onPressed: _isBulkUpdating
                                        ? null
                                        : () => setState(
                                              () => _selectedEmployeeIds.clear(),
                                            ),
                                    child: const Text(
                                      'Clear',
                                      style: TextStyle(fontSize: 12.5),
                                    ),
                                  ),
                                ],
                                if (selectedToUnblock.isNotEmpty) ...[
                                  const SizedBox(width: 8),
                                  OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: const Color(0xFF15803D),
                                      side: const BorderSide(
                                        color: Color(0xFF86EFAC),
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 8,
                                      ),
                                    ),
                                    onPressed: _isBulkUpdating
                                        ? null
                                        : () => _bulkUnblockSelected(
                                              selectedToUnblock,
                                            ),
                                    icon: const Icon(
                                      Icons.lock_open_outlined,
                                      size: 16,
                                    ),
                                    label: Text(
                                      'Lift Block (${selectedToUnblock.length})',
                                      style: const TextStyle(fontSize: 12.5),
                                    ),
                                  ),
                                ],
                                if (selectedToBlock.isNotEmpty) ...[
                                  const SizedBox(width: 8),
                                  ElevatedButton.icon(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFFDC2626),
                                      foregroundColor: Colors.white,
                                      elevation: 0,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 8,
                                      ),
                                    ),
                                    onPressed: _isBulkUpdating
                                        ? null
                                        : () => _bulkBlockSelected(
                                              selectedToBlock,
                                            ),
                                    icon: const Icon(Icons.block, size: 16),
                                    label: Text(
                                      'Block Selected (${selectedToBlock.length})',
                                      style: const TextStyle(fontSize: 12.5),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Container(
                          height: 40,
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          decoration: BoxDecoration(
                            color: HygColors.background,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 38,
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: Checkbox(
                                    tristate: true,
                                    value: allFilteredSelected
                                        ? true
                                        : (anyFilteredSelected ? null : false),
                                    onChanged: filtered.isEmpty || _isBulkUpdating
                                        ? null
                                        : (_) => _toggleSelectAll(filtered),
                                  ),
                                ),
                              ),
                              const Expanded(flex: 3, child: HeaderLabel('EMPLOYEE')),
                              const Expanded(flex: 2, child: HeaderLabel('COMPANY & DEPT')),
                              const Expanded(flex: 2, child: HeaderLabel('PERKS STATUS')),
                              const Expanded(flex: 3, child: HeaderLabel('HOLD MESSAGE')),
                              const SizedBox(
                                width: 136,
                                child: Align(
                                  alignment: Alignment.centerRight,
                                  child: HeaderLabel('ACTION'),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        if (filtered.isEmpty)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 36),
                            child: Center(
                              child: Text(
                                'No Goldilocks employees match your filter.',
                                style: TextStyle(color: Color(0xFF64748B)),
                              ),
                            ),
                          )
                        else
                          ...filtered.map((rec) => _buildRow(rec)),
                      ],
                    ),
        ),
      ],
    );
  }

  Widget _buildStatCard(
    String label,
    String value,
    IconData icon,
    Color color,
    Color bgColor,
  ) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: HygColors.border),
        ),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: bgColor,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: const TextStyle(
                    fontFamily: HygTypography.headingFontFamily,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: HygColors.ink,
                  ),
                ),
                Text(
                  label,
                  style: const TextStyle(
                    fontFamily: HygTypography.bodyFontFamily,
                    fontSize: 12,
                    color: Color(0xFF64748B),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRow(PerksAccessRecord rec) {
    final isSelected = _selectedEmployeeIds.contains(rec.employeeId);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: isSelected
            ? const Color(0xFFFEF9C3).withValues(alpha: 0.35)
            : (rec.isBlocked ? const Color(0xFFFFFBFB) : Colors.white),
        border: Border.all(
          color: isSelected
              ? HygColors.goldStrong
              : (rec.isBlocked ? const Color(0xFFFECACA) : HygColors.border),
        ),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 38,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Checkbox(
                value: isSelected,
                onChanged: _isBulkUpdating
                    ? null
                    : (checked) {
                        setState(() {
                          if (checked == true) {
                            _selectedEmployeeIds.add(rec.employeeId);
                          } else {
                            _selectedEmployeeIds.remove(rec.employeeId);
                          }
                        });
                      },
              ),
            ),
          ),
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  rec.employeeName,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: HygTypography.bodyFontFamily,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF0F172A),
                  ),
                ),
                if (rec.employeeCode.isNotEmpty)
                  Text(
                    rec.employeeCode,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: Color(0xFF64748B),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            flex: 2,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  rec.companyName,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF334155),
                  ),
                ),
                Text(
                  '${rec.departmentName} • ${rec.positionName}',
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: Color(0xFF64748B),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            flex: 2,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: rec.isBlocked
                      ? const Color(0xFFFEE2E2)
                      : const Color(0xFFDCFCE7),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  rec.isBlocked ? 'Blocked' : 'Allowed',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: rec.isBlocked
                        ? const Color(0xFFB91C1C)
                        : const Color(0xFF15803D),
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            flex: 3,
            child: Text(
              rec.isBlocked ? rec.reason : '—',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                color: Color(0xFF64748B),
              ),
            ),
          ),
          SizedBox(
            width: 136,
            child: Align(
              alignment: Alignment.centerRight,
              child: rec.isBlocked
                  ? OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF15803D),
                        side: const BorderSide(color: Color(0xFF86EFAC)),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                      ),
                      onPressed: () => _toggleBlock(rec),
                      icon: const Icon(Icons.lock_open_outlined, size: 16),
                      label: const Text('Lift Block', style: TextStyle(fontSize: 12.5)),
                    )
                  : ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFDC2626),
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                      ),
                      onPressed: () => _toggleBlock(rec),
                      icon: const Icon(Icons.block, size: 16),
                      label: const Text('Block Perks', style: TextStyle(fontSize: 12.5)),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
