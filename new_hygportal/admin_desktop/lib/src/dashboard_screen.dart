part of '../main.dart';

enum _CutoffPeriod { first, second }

class DashboardHeader extends StatelessWidget {
  const DashboardHeader({
    required this.onRefresh,
    this.isLoading = false,
    this.showRequests = true,
    super.key,
  });

  final VoidCallback onRefresh;
  final bool isLoading;
  final bool showRequests;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: HygColors.border),
      ),
      child: Wrap(
        spacing: 16,
        runSpacing: 12,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.dashboard_outlined,
                color: HygColors.goldStrong,
                size: 42,
              ),
              const SizedBox(width: 14),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Dashboard', style: HygTypography.pageTitle),
                  const SizedBox(height: 2),
                  Text(
                    showRequests
                        ? 'Employee population, tenure, department distribution, and operational requests.'
                        : 'Employee population, tenure, and department distribution.',
                    style: HygTypography.body.copyWith(fontSize: 13),
                  ),
                ],
              ),
            ],
          ),
          OutlinedButton.icon(
            onPressed: isLoading ? null : onRefresh,
            icon: Icon(
              isLoading ? Icons.sync : Icons.refresh_rounded,
              size: 16,
            ),
            label: Text(isLoading ? 'Refreshing...' : 'Refresh'),
            style: OutlinedButton.styleFrom(
              foregroundColor: HygColors.ink,
              side: const BorderSide(color: HygColors.border),
              minimumSize: const Size(0, 38),
              padding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 8,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CutoffSegmentedControl extends StatelessWidget {
  const _CutoffSegmentedControl({
    required this.selected,
    required this.onChanged,
  });

  final _CutoffPeriod selected;
  final ValueChanged<_CutoffPeriod> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: HygColors.background,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: HygColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildChip(_CutoffPeriod.first, '11–25'),
          _buildChip(_CutoffPeriod.second, '26–11'),
        ],
      ),
    );
  }

  Widget _buildChip(_CutoffPeriod value, String label) {
    final active = selected == value;
    return InkWell(
      onTap: () => onChanged(value),
      borderRadius: BorderRadius.circular(7),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: active ? HygColors.panel : Colors.transparent,
          borderRadius: BorderRadius.circular(7),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: HygTypography.bodyFontFamily,
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: active ? Colors.white : HygColors.muted,
          ),
        ),
      ),
    );
  }
}

class DashboardPanel extends StatefulWidget {
  const DashboardPanel({
    required this.requests,
    required this.employees,
    required this.users,
    required this.rewards,
    required this.stores,
    required this.departments,
    required this.isLoadingRequests,
    required this.isLoadingEmployees,
    required this.onRefreshAll,
    required this.onNavigateSection,
    required this.onOpenRequestsTab,
    this.showRedemptions = true,
    this.showRequests = true,
    super.key,
  });

  final List<AdminRequestItem> requests;
  final List<EmployeePreview> employees;
  final List<RegisteredUserPreview> users;
  final List<RewardItem> rewards;
  final List<StorePreview> stores;
  final List<DepartmentPreview> departments;
  final bool isLoadingRequests;
  final bool isLoadingEmployees;
  final VoidCallback onRefreshAll;
  final ValueChanged<HrSection> onNavigateSection;
  final ValueChanged<int> onOpenRequestsTab;
  final bool showRedemptions;
  final bool showRequests;

  @override
  State<DashboardPanel> createState() => _DashboardPanelState();
}

class _DashboardPanelState extends State<DashboardPanel> {
  late _CutoffPeriod _cutoff;
  List<RedemptionRequestRecord> _redemptions = [];
  bool _isLoadingRedemptions = false;

  @override
  void initState() {
    super.initState();
    final day = DateTime.now().day;
    _cutoff = (day >= 11 && day <= 25)
        ? _CutoffPeriod.first
        : _CutoffPeriod.second;
    if (widget.showRedemptions) {
      final cached = RewardRedemptionService.cachedRedemptions;
      if (RewardRedemptionService.hasValidCache && cached != null) {
        _redemptions = cached;
      } else {
        _loadRedemptions();
      }
    }
  }

  Future<void> _loadRedemptions({bool forceRefresh = false}) async {
    if (!widget.showRedemptions || !mounted) return;
    setState(() => _isLoadingRedemptions = true);
    try {
      final list = await RewardRedemptionService.loadRedemptions(
        forceRefresh: forceRefresh,
      );
      if (mounted) {
        setState(() {
          _redemptions = list;
          _isLoadingRedemptions = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isLoadingRedemptions = false);
      }
    }
  }

  void _handleRefreshAll() {
    widget.onRefreshAll();
    unawaited(_loadRedemptions(forceRefresh: true));
  }

  DateTime? _parseDate(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    return DateTime.tryParse(raw.trim());
  }

  ({DateTime start, DateTime end, String label}) _cutoffWindow() {
    final now = DateTime.now();
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    if (_cutoff == _CutoffPeriod.first) {
      final base = now.day >= 11
          ? DateTime(now.year, now.month, 1)
          : DateTime(now.year, now.month - 1, 1);
      final start = DateTime(base.year, base.month, 11);
      final end = DateTime(base.year, base.month, 25, 23, 59, 59);
      final label = '${months[start.month - 1]} 11–25';
      return (start: start, end: end, label: label);
    } else {
      final start = now.day >= 26
          ? DateTime(now.year, now.month, 26)
          : DateTime(now.year, now.month - 1, 26);
      final end = DateTime(start.year, start.month + 1, 11, 23, 59, 59);
      final label =
          '${months[start.month - 1]} 26 – ${months[end.month - 1]} 11';
      return (start: start, end: end, label: label);
    }
  }

  String _effectiveStatus(AdminRequestItem r) {
    final rawStatus = r.status.trim().toLowerCase();
    if (rawStatus == 'validated' ||
        rawStatus == 'rejected' ||
        rawStatus == 'cancelled') {
      return rawStatus;
    }
    if (r.isAutoApprovedBirthdayGrant) {
      return 'approved';
    }
    if (r.isPreApprovedStatus) {
      return r.hasAnyApprovedStep ? 'pre_approved' : 'pending';
    }
    return rawStatus;
  }

  bool _isPending(AdminRequestItem r) {
    final s = _effectiveStatus(r);
    return s == 'pending' ||
        s == 'for_approval' ||
        s == 'in_review' ||
        s == 'submitted';
  }

  bool _isApproved(AdminRequestItem r) {
    final s = _effectiveStatus(r);
    return s == 'approved' ||
        s == 'final_approved' ||
        s == 'completed' ||
        s == 'validated';
  }

  bool _isRejected(AdminRequestItem r) {
    final s = _effectiveStatus(r);
    return s == 'rejected' || s == 'declined' || s == 'cancelled';
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final totalEmployees = widget.employees.length;
    final activeEmployees = widget.employees
        .where((e) => e.status.trim().toLowerCase() == 'active')
        .length;
    final inactiveEmployees = totalEmployees - activeEmployees;

    final hires30d = widget.employees.where((e) {
      final hired = _parseDate(e.rawHiredDate ?? e.hired);
      return hired != null &&
          hired.isAfter(now.subtract(const Duration(days: 30)));
    }).length;
    final hires90d = widget.employees.where((e) {
      final hired = _parseDate(e.rawHiredDate ?? e.hired);
      return hired != null &&
          hired.isAfter(now.subtract(const Duration(days: 90)));
    }).length;

    final activePortalUsers =
        widget.users.where((u) => u.isActive && !u.isBanned).length;
    final portalAdoptionPct = activeEmployees == 0
        ? 0
        : ((activePortalUsers / activeEmployees) * 100).round().clamp(0, 100);

    final scopedRequests = widget.requests;
    final allPending = widget.requests.where(_isPending).toList();
    final scopedApproved = scopedRequests.where(_isApproved).length;
    final scopedRejected = scopedRequests.where(_isRejected).length;
    final scopedPending = scopedRequests.where(_isPending).length;

    final pendingRedemptions = _redemptions
        .where((r) => r.status.trim().toLowerCase() == 'pending')
        .toList();
    final pendingRedemptionPts = pendingRedemptions.fold<int>(
      0,
      (sum, r) => sum + r.pointsCost,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DashboardHeader(
          onRefresh: _handleRefreshAll,
          showRequests: widget.showRequests,
          isLoading: (widget.showRequests && widget.isLoadingRequests) ||
              widget.isLoadingEmployees ||
              _isLoadingRedemptions,
        ),
        const SizedBox(height: 16),

        // 1. Primary HR Population KPI Row
        LayoutBuilder(
          builder: (context, constraints) {
            final isNarrow = constraints.maxWidth < 900;
            final activePct = totalEmployees == 0
                ? 0
                : ((activeEmployees / totalEmployees) * 100).round();
            final cards = [
              _KpiCard(
                title: 'Total Workforce',
                value: '$totalEmployees',
                subtitle:
                    '$activeEmployees active ($activePct%) · $inactiveEmployees inactive',
                icon: Icons.groups_rounded,
                accentColor: const Color(0xFF0284C7),
                bgTint: const Color(0xFFE0F2FE),
                onTap: () => widget.onNavigateSection(HrSection.employees),
              ),
              _KpiCard(
                title: 'New Hires (30d)',
                value: '$hires30d',
                subtitle: '$hires90d hired in last 90 days',
                icon: Icons.person_add_alt_1_rounded,
                accentColor: const Color(0xFF059669),
                bgTint: const Color(0xFFD1FAE5),
                onTap: () => widget.onNavigateSection(HrSection.employees),
              ),
              _KpiCard(
                title: 'Active Portal Users',
                value: '$activePortalUsers',
                subtitle:
                    '${widget.users.length} registered · $portalAdoptionPct% of active staff',
                icon: Icons.verified_user_rounded,
                accentColor: const Color(0xFF7C3AED),
                bgTint: const Color(0xFFEDE9FE),
                onTap: () => widget.onNavigateSection(HrSection.users),
              ),
              if (widget.showRequests)
                _KpiCard(
                  title: 'Pending Requests',
                  value: '${allPending.length}',
                  subtitle: _pendingBreakdownText(allPending),
                  icon: Icons.pending_actions_rounded,
                  accentColor: const Color(0xFFD97706),
                  bgTint: const Color(0xFFFEF3C7),
                  onTap: () => widget.onNavigateSection(HrSection.requests),
                ),
            ];

            if (isNarrow) {
              return Wrap(
                spacing: 14,
                runSpacing: 14,
                children: cards
                    .map((c) => SizedBox(
                          width: (constraints.maxWidth - 14) / 2,
                          child: c,
                        ))
                    .toList(),
              );
            }
            return Row(
              children: [
                for (int i = 0; i < cards.length; i++) ...[
                  Expanded(child: cards[i]),
                  if (i < cards.length - 1) const SizedBox(width: 14),
                ],
              ],
            );
          },
        ),
        const SizedBox(height: 16),

        // 2. Primary HR Charts: Headcount by Department + Tenure & Status Mix
        LayoutBuilder(
          builder: (context, constraints) {
            final deptPopCard = _buildDepartmentPopulationBarCard();
            final tenureCard = _buildTenureDistributionCard(
              activeEmployees,
              inactiveEmployees,
            );
            if (constraints.maxWidth < 980) {
              return Column(
                children: [
                  deptPopCard,
                  const SizedBox(height: 14),
                  tenureCard,
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 3, child: deptPopCard),
                const SizedBox(width: 14),
                Expanded(flex: 2, child: tenureCard),
              ],
            );
          },
        ),
        const SizedBox(height: 16),

        // 3. Company Population + People Milestones & Redemptions
        LayoutBuilder(
          builder: (context, constraints) {
            final companyCard = _buildWorkforceBreakdownCard();
            final milestonesCard = _buildMilestonesAndRedemptionsCard(
              pendingRedemptions,
              pendingRedemptionPts,
            );
            if (constraints.maxWidth < 980) {
              return Column(
                children: [
                  companyCard,
                  const SizedBox(height: 14),
                  milestonesCard,
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 2, child: companyCard),
                const SizedBox(width: 14),
                Expanded(flex: 3, child: milestonesCard),
              ],
            );
          },
        ),
        if (widget.showRequests) ...[
          const SizedBox(height: 16),

          // 4. Requests Analytics Row: Request Trend (LineChart) + Category Mix (PieChart)
          LayoutBuilder(
            builder: (context, constraints) {
              final trendCard = _buildRequestTrendCard(scopedRequests);
              final mixCard = _buildCategoryMixCard(
                scopedRequests,
                scopedPending,
                scopedApproved,
                scopedRejected,
              );
              if (constraints.maxWidth < 980) {
                return Column(
                  children: [
                    trendCard,
                    const SizedBox(height: 14),
                    mixCard,
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 3, child: trendCard),
                  const SizedBox(width: 14),
                  Expanded(flex: 2, child: mixCard),
                ],
              );
            },
          ),
          const SizedBox(height: 16),

          // 5. Requests Operations Row: Top Departments by Requests + Oldest Pending Queue
          LayoutBuilder(
            builder: (context, constraints) {
              final deptBarCard = _buildTopDepartmentsBarCard(widget.requests);
              final queueCard = _buildPendingQueueCard(allPending);
              if (constraints.maxWidth < 980) {
                return Column(
                  children: [
                    deptBarCard,
                    const SizedBox(height: 14),
                    queueCard,
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 3, child: deptBarCard),
                  const SizedBox(width: 14),
                  Expanded(flex: 2, child: queueCard),
                ],
              );
            },
          ),
        ],
      ],
    );
  }

  String _pendingBreakdownText(List<AdminRequestItem> pending) {
    final esarf = pending.where((r) => r.category == AdminRequestCategory.esarf).length;
    final leave = pending.where((r) => r.category == AdminRequestCategory.leave).length;
    final to = pending.where((r) => r.category == AdminRequestCategory.travelOrder).length;
    final perk = pending.where((r) => r.category == AdminRequestCategory.perk).length;
    return 'ESARF $esarf · Leave $leave · TO $to · Perks $perk';
  }

  Widget _buildDepartmentPopulationBarCard() {
    final counts = <String, int>{};
    for (final e in widget.employees) {
      final dept = e.departmentName.trim();
      final key = (dept.isEmpty || dept == '-' || dept == '—')
          ? 'Unassigned'
          : dept;
      counts[key] = (counts[key] ?? 0) + 1;
    }

    final sorted = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final top = sorted.take(8).toList();
    final total = widget.employees.length;
    final maxVal = top.isEmpty ? 5.0 : math.max(5.0, top.first.value.toDouble());

    return _DashboardCard(
      title: 'Employee Population by Department',
      subtitle:
          'Top ${top.length} departments out of ${counts.length} · ${widget.stores.length} stores',
      trailing: TextButton(
        onPressed: () => widget.onNavigateSection(HrSection.employees),
        child: const Text('Directory →'),
      ),
      child: SizedBox(
        height: 230,
        child: top.isEmpty
            ? const Center(
                child: Text(
                  'No employee population data loaded',
                  style: TextStyle(color: HygColors.muted, fontSize: 13),
                ),
              )
            : BarChart(
                BarChartData(
                  maxY: maxVal * 1.15,
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    getDrawingHorizontalLine: (_) => const FlLine(
                      color: HygColors.border,
                      strokeWidth: 1,
                    ),
                  ),
                  borderData: FlBorderData(show: false),
                  barTouchData: BarTouchData(
                    touchTooltipData: BarTouchTooltipData(
                      getTooltipColor: (_) => HygColors.panel,
                      getTooltipItem: (group, groupIndex, rod, rodIndex) {
                        final entry = top[group.x];
                        final pct = total == 0
                            ? '0'
                            : ((entry.value / total) * 100).toStringAsFixed(1);
                        return BarTooltipItem(
                          '${entry.key}\n${entry.value} employees ($pct%)',
                          const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        );
                      },
                    ),
                  ),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 34,
                        getTitlesWidget: (val, _) => Text(
                          val.toInt().toString(),
                          style: const TextStyle(fontSize: 11, color: HygColors.muted),
                        ),
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 34,
                        getTitlesWidget: (val, _) {
                          final idx = val.toInt();
                          if (idx < 0 || idx >= top.length) {
                            return const SizedBox.shrink();
                          }
                          final name = top[idx].key;
                          final shortName = name.length > 9
                              ? '${name.substring(0, 8)}…'
                              : name;
                          return Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              shortName,
                              style: const TextStyle(
                                fontSize: 11,
                                color: HygColors.muted,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  barGroups: [
                    for (int i = 0; i < top.length; i++)
                      BarChartGroupData(
                        x: i,
                        barRods: [
                          BarChartRodData(
                            toY: top[i].value.toDouble(),
                            color: i == 0
                                ? const Color(0xFF0284C7)
                                : HygColors.panel,
                            width: 24,
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(6),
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

  Widget _buildTenureDistributionCard(int activeCount, int inactiveCount) {
    int under1 = 0;
    int yrs1to3 = 0;
    int yrs3to5 = 0;
    int yrs5Plus = 0;

    for (final e in widget.employees) {
      final y = e.yearsOfService;
      if (y == null) continue;
      if (y < 1) {
        under1++;
      } else if (y < 3) {
        yrs1to3++;
      } else if (y < 5) {
        yrs3to5++;
      } else {
        yrs5Plus++;
      }
    }

    final totalWithTenure = under1 + yrs1to3 + yrs3to5 + yrs5Plus;
    final slices = [
      (label: '< 1 year', count: under1, color: const Color(0xFF38BDF8)),
      (label: '1–2 years', count: yrs1to3, color: const Color(0xFF0284C7)),
      (label: '3–4 years', count: yrs3to5, color: const Color(0xFF7C3AED)),
      (label: '5+ years', count: yrs5Plus, color: const Color(0xFFF59E0B)),
    ];

    return _DashboardCard(
      title: 'Tenure & Employment Status',
      subtitle: 'Years of service across active & inactive staff',
      child: Column(
        children: [
          SizedBox(
            height: 175,
            child: totalWithTenure == 0
                ? const Center(
                    child: Text(
                      'No hire dates recorded',
                      style: TextStyle(color: HygColors.muted, fontSize: 13),
                    ),
                  )
                : Row(
                    children: [
                      Expanded(
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            PieChart(
                              PieChartData(
                                pieTouchData: PieTouchData(enabled: false),
                                sectionsSpace: 2,
                                centerSpaceRadius: 42,
                                sections: [
                                  for (int i = 0; i < slices.length; i++)
                                    PieChartSectionData(
                                      value: slices[i].count.toDouble(),
                                      color: slices[i].color,
                                      radius: 28,
                                      showTitle: false,
                                    ),
                                ],
                              ),
                            ),
                            Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '$totalWithTenure',
                                  style: HygTypography.pageTitle.copyWith(fontSize: 20),
                                ),
                                const Text(
                                  'Tracked',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: HygColors.muted,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final s in slices)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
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
                                  Text(
                                    '${s.label}: ',
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      color: HygColors.ink,
                                    ),
                                  ),
                                  Text(
                                    '${s.count}',
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: HygColors.ink,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
          ),
          const SizedBox(height: 12),
          const Divider(height: 1, color: HygColors.border),
          const SizedBox(height: 12),
          _StatusProgressBar(
            approved: activeCount,
            pending: 0,
            rejected: inactiveCount,
            approvedLabel: 'Active ($activeCount)',
            pendingLabel: '',
            rejectedLabel: 'Inactive ($inactiveCount)',
          ),
        ],
      ),
    );
  }

  Widget _buildRequestTrendCard(List<AdminRequestItem> requests) {
    const daysCount = 14;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final buckets = List.generate(
      daysCount,
      (i) => today.subtract(Duration(days: daysCount - 1 - i)),
    );

    final esarfSpots = <FlSpot>[];
    final leaveSpots = <FlSpot>[];
    final toSpots = <FlSpot>[];
    final perkSpots = <FlSpot>[];

    double maxY = 4;
    for (int i = 0; i < buckets.length; i++) {
      final day = buckets[i];
      int e = 0, l = 0, t = 0, p = 0;
      for (final r in requests) {
        final dt = _parseDate(r.submittedAt);
        if (dt == null) continue;
        final local = dt.toLocal();
        if (local.year == day.year &&
            local.month == day.month &&
            local.day == day.day) {
          switch (r.category) {
            case AdminRequestCategory.esarf:
              e++;
            case AdminRequestCategory.leave:
              l++;
            case AdminRequestCategory.travelOrder:
              t++;
            case AdminRequestCategory.perk:
              p++;
          }
        }
      }
      esarfSpots.add(FlSpot(i.toDouble(), e.toDouble()));
      leaveSpots.add(FlSpot(i.toDouble(), l.toDouble()));
      toSpots.add(FlSpot(i.toDouble(), t.toDouble()));
      perkSpots.add(FlSpot(i.toDouble(), p.toDouble()));
      maxY = math.max(maxY, math.max(math.max(e, l), math.max(t, p)).toDouble());
    }

    final yInterval = math.max(1.0, (maxY / 4).ceilToDouble());
    final chartMaxY = ((maxY + 1) / yInterval).ceil() * yInterval;

    return _DashboardCard(
      title: 'Request Submissions Trend',
      subtitle: 'Daily volume over the last $daysCount days by category',
      trailing: Wrap(
        spacing: 12,
        children: const [
          _LegendDot(color: Color(0xFF0284C7), label: 'ESARF'),
          _LegendDot(color: Color(0xFF10B981), label: 'Leave'),
          _LegendDot(color: Color(0xFFF59E0B), label: 'Travel'),
          _LegendDot(color: Color(0xFF8B5CF6), label: 'Perks'),
        ],
      ),
      child: SizedBox(
        height: 220,
        child: LineChart(
          LineChartData(
            minY: 0,
            maxY: chartMaxY,
            gridData: FlGridData(
              show: true,
              drawVerticalLine: false,
              horizontalInterval: yInterval,
              getDrawingHorizontalLine: (value) => const FlLine(
                color: HygColors.border,
                strokeWidth: 1,
              ),
            ),
            borderData: FlBorderData(show: false),
            titlesData: FlTitlesData(
              topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
              rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
              leftTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 32,
                  interval: yInterval,
                  getTitlesWidget: (val, meta) {
                    if (val % yInterval != 0) {
                      return const SizedBox.shrink();
                    }
                    return Text(
                      val.toInt().toString(),
                      style: const TextStyle(
                        fontSize: 11,
                        color: HygColors.muted,
                      ),
                    );
                  },
                ),
              ),
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  interval: daysCount > 7 ? 2 : 1,
                  getTitlesWidget: (val, meta) {
                    final idx = val.toInt();
                    if (idx < 0 || idx >= buckets.length) {
                      return const SizedBox.shrink();
                    }
                    final d = buckets[idx];
                    return Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        '${d.month}/${d.day}',
                        style: const TextStyle(
                          fontSize: 11,
                          color: HygColors.muted,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            lineTouchData: LineTouchData(
              touchTooltipData: LineTouchTooltipData(
                getTooltipColor: (_) => HygColors.panel,
                getTooltipItems: (touchedSpots) {
                  const labels = ['ESARF', 'Leave', 'Travel', 'Perks'];
                  return touchedSpots.map((spot) {
                    final name = spot.barIndex < labels.length
                        ? labels[spot.barIndex]
                        : '';
                    return LineTooltipItem(
                      '$name: ${spot.y.toInt()}',
                      const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    );
                  }).toList();
                },
              ),
            ),
            lineBarsData: [
              _lineSeries(esarfSpots, const Color(0xFF0284C7)),
              _lineSeries(leaveSpots, const Color(0xFF10B981)),
              _lineSeries(toSpots, const Color(0xFFF59E0B)),
              _lineSeries(perkSpots, const Color(0xFF8B5CF6)),
            ],
          ),
        ),
      ),
    );
  }

  LineChartBarData _lineSeries(List<FlSpot> spots, Color color) {
    return LineChartBarData(
      spots: spots,
      isCurved: true,
      preventCurveOverShooting: true,
      color: color,
      barWidth: 2.5,
      dotData: const FlDotData(show: false),
      belowBarData: BarAreaData(
        show: true,
        color: color.withValues(alpha: 0.08),
      ),
    );
  }

  Widget _buildCategoryMixCard(
    List<AdminRequestItem> requests,
    int pending,
    int approved,
    int rejected,
  ) {
    final esarf = requests.where((r) => r.category == AdminRequestCategory.esarf).length;
    final leave = requests.where((r) => r.category == AdminRequestCategory.leave).length;
    final to = requests.where((r) => r.category == AdminRequestCategory.travelOrder).length;
    final perk = requests.where((r) => r.category == AdminRequestCategory.perk).length;
    final total = requests.length;

    final slices = [
      (label: 'ESARF / Time', count: esarf, color: const Color(0xFF0284C7), tab: 0),
      (label: 'Leave', count: leave, color: const Color(0xFF10B981), tab: 1),
      (label: 'Travel Order', count: to, color: const Color(0xFFF59E0B), tab: 2),
      (label: 'Perks', count: perk, color: const Color(0xFF8B5CF6), tab: 3),
    ];

    return _DashboardCard(
      title: 'Request Mix & Status',
      subtitle: 'All submitted requests by category & status',
      child: Column(
        children: [
          SizedBox(
            height: 165,
            child: total == 0
                ? const Center(
                    child: Text(
                      'No requests in selected period',
                      style: TextStyle(color: HygColors.muted, fontSize: 13),
                    ),
                  )
                : Row(
                    children: [
                      Expanded(
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            PieChart(
                              PieChartData(
                                pieTouchData: PieTouchData(enabled: false),
                                sectionsSpace: 2,
                                centerSpaceRadius: 40,
                                sections: [
                                  for (int i = 0; i < slices.length; i++)
                                    PieChartSectionData(
                                      value: slices[i].count.toDouble(),
                                      color: slices[i].color,
                                      radius: 26,
                                      showTitle: false,
                                    ),
                                ],
                              ),
                            ),
                            Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '$total',
                                  style: HygTypography.pageTitle.copyWith(fontSize: 18),
                                ),
                                const Text(
                                  'Total',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: HygColors.muted,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final s in slices)
                            InkWell(
                              onTap: () => widget.onOpenRequestsTab(s.tab),
                              borderRadius: BorderRadius.circular(6),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 4,
                                  horizontal: 6,
                                ),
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
                                    Text(
                                      '${s.label}: ',
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        color: HygColors.ink,
                                      ),
                                    ),
                                    Text(
                                      '${s.count}',
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                        color: HygColors.ink,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
          ),
          const SizedBox(height: 10),
          const Divider(height: 1, color: HygColors.border),
          const SizedBox(height: 10),
          _StatusProgressBar(
            pending: pending,
            approved: approved,
            rejected: rejected,
          ),
        ],
      ),
    );
  }

  Widget _buildTopDepartmentsBarCard(List<AdminRequestItem> requests) {
    final window = _cutoffWindow();
    final counts = <String, int>{};
    for (final r in requests) {
      final dt = _parseDate(r.submittedAt)?.toLocal();
      if (dt == null || dt.isBefore(window.start) || dt.isAfter(window.end)) {
        continue;
      }
      final dept = (r.departmentName ?? '').trim();
      final key = dept.isEmpty ? 'Unassigned' : dept;
      counts[key] = (counts[key] ?? 0) + 1;
    }

    final sorted = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final top = sorted.take(6).toList();
    final maxVal = top.isEmpty ? 5.0 : math.max(5.0, top.first.value.toDouble());
    final yInterval = math.max(1.0, (maxVal / 4).ceilToDouble());
    final chartMaxY = ((maxVal * 1.1) / yInterval).ceil() * yInterval;

    final cutoffName =
        _cutoff == _CutoffPeriod.first ? '1st Cut-off' : '2nd Cut-off';

    return _DashboardCard(
      title: 'Top Departments by Requests',
      subtitle: '$cutoffName (${window.label})',
      trailing: _CutoffSegmentedControl(
        selected: _cutoff,
        onChanged: (next) => setState(() => _cutoff = next),
      ),
      child: SizedBox(
        height: 215,
        child: top.isEmpty
            ? const Center(
                child: Text(
                  'No department request data available',
                  style: TextStyle(color: HygColors.muted, fontSize: 13),
                ),
              )
            : BarChart(
                BarChartData(
                  maxY: chartMaxY,
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    horizontalInterval: yInterval,
                    getDrawingHorizontalLine: (_) => const FlLine(
                      color: HygColors.border,
                      strokeWidth: 1,
                    ),
                  ),
                  borderData: FlBorderData(show: false),
                  barTouchData: BarTouchData(
                    touchTooltipData: BarTouchTooltipData(
                      getTooltipColor: (_) => HygColors.panel,
                      getTooltipItem: (group, groupIndex, rod, rodIndex) {
                        final dept = top[group.x].key;
                        return BarTooltipItem(
                          '$dept\n${rod.toY.toInt()} requests',
                          const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        );
                      },
                    ),
                  ),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 36,
                        interval: yInterval,
                        getTitlesWidget: (val, _) {
                          if (val % yInterval != 0) {
                            return const SizedBox.shrink();
                          }
                          return Text(
                            val.toInt().toString(),
                            style: const TextStyle(fontSize: 11, color: HygColors.muted),
                          );
                        },
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 34,
                        getTitlesWidget: (val, _) {
                          final idx = val.toInt();
                          if (idx < 0 || idx >= top.length) {
                            return const SizedBox.shrink();
                          }
                          final name = top[idx].key;
                          final shortName = name.length > 10
                              ? '${name.substring(0, 9)}…'
                              : name;
                          return Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              shortName,
                              style: const TextStyle(
                                fontSize: 11,
                                color: HygColors.muted,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  barGroups: [
                    for (int i = 0; i < top.length; i++)
                      BarChartGroupData(
                        x: i,
                        barRods: [
                          BarChartRodData(
                            toY: top[i].value.toDouble(),
                            color: i == 0 ? HygColors.goldStrong : const Color(0xFF0F172A),
                            width: 22,
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(6),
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

  Widget _buildWorkforceBreakdownCard() {
    final companyCounts = <String, int>{};
    for (final e in widget.employees) {
      final comp = e.companyName.trim().isEmpty
          ? (e.company.trim().isEmpty ? 'Other' : e.company.trim())
          : e.companyName.trim();
      companyCounts[comp] = (companyCounts[comp] ?? 0) + 1;
    }
    final sorted = companyCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final top = sorted.take(5).toList();
    final total = widget.employees.length;

    return _DashboardCard(
      title: 'Population by Company',
      subtitle: '${companyCounts.length} companies · ${widget.departments.length} departments',
      trailing: TextButton(
        onPressed: () => widget.onNavigateSection(HrSection.employees),
        child: const Text('View Staff →'),
      ),
      child: top.isEmpty
          ? const SizedBox(
              height: 190,
              child: Center(
                child: Text(
                  'No employee data loaded',
                  style: TextStyle(color: HygColors.muted, fontSize: 13),
                ),
              ),
            )
          : Column(
              children: [
                for (int i = 0; i < top.length; i++) ...[
                  _HorizontalRatioRow(
                    label: top[i].key,
                    count: top[i].value,
                    total: total,
                    color: const Color(0xFF0284C7),
                  ),
                  if (i < top.length - 1) const SizedBox(height: 12),
                ],
              ],
            ),
    );
  }

  Widget _buildPendingQueueCard(List<AdminRequestItem> pending) {
    final sorted = pending
        .where((r) => r.category != AdminRequestCategory.perk)
        .toList()
      ..sort((a, b) {
        final da = _parseDate(a.submittedAt) ?? DateTime(2099);
        final db = _parseDate(b.submittedAt) ?? DateTime(2099);
        return da.compareTo(db);
      });
    final items = sorted.take(5).toList();

    return _DashboardCard(
      title: 'Oldest Pending Requests',
      subtitle: 'ESARF, Leave, and Travel Orders waiting longest for approval',
      trailing: TextButton(
        onPressed: () => widget.onNavigateSection(HrSection.requests),
        child: const Text('View All →'),
      ),
      child: items.isEmpty
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 28),
              child: Center(
                child: Text(
                  'All caught up — no pending requests!',
                  style: TextStyle(color: HygColors.muted, fontSize: 13),
                ),
              ),
            )
          : Column(
              children: [
                for (int i = 0; i < items.length; i++) ...[
                  _PendingRequestRow(
                    item: items[i],
                    ageLabel: _ageText(items[i].submittedAt),
                    onReview: () =>
                        widget.onOpenRequestsTab(_tabIndexFor(items[i].category)),
                  ),
                  if (i < items.length - 1)
                    const Divider(height: 1, color: HygColors.border),
                ],
              ],
            ),
    );
  }

  Widget _buildMilestonesAndRedemptionsCard(
    List<RedemptionRequestRecord> pendingRedemptions,
    int pendingRedemptionPts,
  ) {
    final now = DateTime.now();
    final birthdaysToday = widget.employees.where((e) {
      final bday = _parseDate(e.rawBirthDate);
      return bday != null && bday.month == now.month && bday.day == now.day;
    }).toList()
      ..sort((a, b) => a.name.compareTo(b.name));

    return _DashboardCard(
      title: widget.showRedemptions
          ? 'People Milestones & Reward Claims'
          : 'People Milestones',
      subtitle: widget.showRedemptions
          ? 'Birthdays today & pending reward redemptions ($pendingRedemptionPts pts)'
          : 'Employees celebrating their birthday today',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Birthdays Today',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: HygColors.ink,
                ),
              ),
              Text(
                '${birthdaysToday.length} ${birthdaysToday.length == 1 ? 'celebrant' : 'celebrants'}',
                style: const TextStyle(fontSize: 12, color: HygColors.muted),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (birthdaysToday.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'No birthdays today.',
                style: TextStyle(fontSize: 12.5, color: HygColors.muted),
              ),
            )
          else
            for (final emp in birthdaysToday.take(4))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    const Icon(Icons.cake_outlined,
                        size: 16, color: Color(0xFFEC4899)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        emp.name,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: HygColors.ink,
                        ),
                      ),
                    ),
                    if (emp.departmentName.isNotEmpty)
                      Text(
                        emp.departmentName,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: HygColors.muted,
                        ),
                      ),
                  ],
                ),
              ),
          if (widget.showRedemptions) ...[
            const SizedBox(height: 14),
            const Divider(height: 1, color: HygColors.border),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Pending Reward Claims (${pendingRedemptions.length})',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: HygColors.ink,
                  ),
                ),
                TextButton(
                  onPressed: () =>
                      widget.onNavigateSection(HrSection.redemptionRequests),
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(0, 28),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text('Review →'),
                ),
              ],
            ),
            const SizedBox(height: 6),
            if (pendingRedemptions.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  'No pending reward redemptions.',
                  style: TextStyle(fontSize: 12.5, color: HygColors.muted),
                ),
              )
            else
              for (final red in pendingRedemptions.take(3))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    children: [
                      const Icon(Icons.card_giftcard_outlined,
                          size: 16, color: Color(0xFF7C3AED)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${red.employeeName} · ${red.itemName}',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: HygColors.ink,
                          ),
                        ),
                      ),
                      Text(
                        '${red.pointsCost} pts',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF7C3AED),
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

  int _tabIndexFor(AdminRequestCategory cat) {
    switch (cat) {
      case AdminRequestCategory.esarf:
        return 0;
      case AdminRequestCategory.leave:
        return 1;
      case AdminRequestCategory.travelOrder:
        return 2;
      case AdminRequestCategory.perk:
        return 3;
    }
  }

  String _ageText(String? iso) {
    final dt = _parseDate(iso);
    if (dt == null) return '—';
    final diff = DateTime.now().difference(dt.toLocal());
    if (diff.inDays >= 1) return '${diff.inDays}d ago';
    if (diff.inHours >= 1) return '${diff.inHours}h ago';
    return 'Just now';
  }

  String _formatMonthDay(String? iso) {
    final dt = _parseDate(iso);
    if (dt == null) return '—';
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${months[dt.month - 1]} ${dt.day}';
  }
}

class _KpiCard extends StatelessWidget {
  const _KpiCard({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.icon,
    required this.accentColor,
    required this.bgTint,
    this.onTap,
  });

  final String title;
  final String value;
  final String subtitle;
  final IconData icon;
  final Color accentColor;
  final Color bgTint;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: HygColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    title,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: HygColors.muted,
                    ),
                  ),
                ),
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: bgTint,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(icon, color: accentColor, size: 18),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              value,
              style: HygTypography.cardTitle.copyWith(fontSize: 28),
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                color: HygColors.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DashboardCard extends StatelessWidget {
  const _DashboardCard({
    required this.title,
    required this.subtitle,
    required this.child,
    this.trailing,
  });

  final String title;
  final String subtitle;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: HygColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: HygTypography.pageTitle.copyWith(fontSize: 16),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: HygColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 16),
          child,
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(fontSize: 11.5, color: HygColors.muted),
        ),
      ],
    );
  }
}

class _StatusProgressBar extends StatelessWidget {
  const _StatusProgressBar({
    required this.pending,
    required this.approved,
    required this.rejected,
    this.approvedLabel,
    this.pendingLabel,
    this.rejectedLabel,
  });

  final int pending;
  final int approved;
  final int rejected;
  final String? approvedLabel;
  final String? pendingLabel;
  final String? rejectedLabel;

  @override
  Widget build(BuildContext context) {
    final total = pending + approved + rejected;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: SizedBox(
            height: 8,
            child: total == 0
                ? Container(color: HygColors.border)
                : Row(
                    children: [
                      if (approved > 0)
                        Expanded(
                          flex: approved,
                          child: Container(color: const Color(0xFF10B981)),
                        ),
                      if (pending > 0)
                        Expanded(
                          flex: pending,
                          child: Container(color: const Color(0xFFF59E0B)),
                        ),
                      if (rejected > 0)
                        Expanded(
                          flex: rejected,
                          child: Container(color: const Color(0xFFEF4444)),
                        ),
                    ],
                  ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _LegendDot(
              color: const Color(0xFF10B981),
              label: approvedLabel ?? 'Approved ($approved)',
            ),
            if ((pendingLabel ?? 'Pending ($pending)').isNotEmpty)
              _LegendDot(
                color: const Color(0xFFF59E0B),
                label: pendingLabel ?? 'Pending ($pending)',
              ),
            _LegendDot(
              color: const Color(0xFFEF4444),
              label: rejectedLabel ?? 'Rejected ($rejected)',
            ),
          ],
        ),
      ],
    );
  }
}

class _HorizontalRatioRow extends StatelessWidget {
  const _HorizontalRatioRow({
    required this.label,
    required this.count,
    required this.total,
    required this.color,
  });

  final String label;
  final int count;
  final int total;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final ratio = total == 0 ? 0.0 : (count / total).clamp(0.0, 1.0);
    final pct = total == 0 ? 0 : (ratio * 100).round();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: HygColors.ink,
                ),
              ),
            ),
            Text(
              '$count ($pct%)',
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: HygColors.ink,
              ),
            ),
          ],
        ),
        const SizedBox(height: 5),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: ratio,
            minHeight: 7,
            backgroundColor: HygColors.background,
            valueColor: AlwaysStoppedAnimation<Color>(color),
          ),
        ),
      ],
    );
  }
}

class _PendingRequestRow extends StatelessWidget {
  const _PendingRequestRow({
    required this.item,
    required this.ageLabel,
    required this.onReview,
  });

  final AdminRequestItem item;
  final String ageLabel;
  final VoidCallback onReview;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.employeeName ?? 'Unknown Employee',
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: HygColors.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${item.requestTypeName} · ${item.departmentName ?? 'General'}',
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    color: HygColors.muted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: const Color(0xFFFEF3C7),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              ageLabel,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: Color(0xFFB45309),
              ),
            ),
          ),
          const SizedBox(width: 10),
          TextButton(
            onPressed: onReview,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              minimumSize: const Size(0, 30),
            ),
            child: const Text('Review'),
          ),
        ],
      ),
    );
  }
}
