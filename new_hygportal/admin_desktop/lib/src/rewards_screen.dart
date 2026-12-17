part of '../main.dart';

class RewardsHeader extends StatelessWidget {
  const RewardsHeader({
    required this.onAddReward,
    this.onRefresh,
    this.isRefreshing = false,
    super.key,
  });
  final VoidCallback onAddReward;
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
            Icons.emoji_events_outlined,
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
                  'Rewards',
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
                  'Manage and add redeemable products and items.',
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
          const SizedBox(width: 16),
          if (onRefresh != null) ...[
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(120, 44),
                foregroundColor: HygColors.ink,
                side: const BorderSide(color: HygColors.border),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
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
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: onAddReward,
            icon: const Icon(Icons.add, size: 19, color: HygColors.ink),
            label: const Text(
              'Add Reward',
              style: TextStyle(
                fontFamily: HygTypography.bodyFontFamily,
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: HygColors.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class RewardsSearchBar extends StatelessWidget {
  const RewardsSearchBar({
    required this.controller,
    this.onChanged,
    this.selectedCategory = 'All Categories',
    this.categories = const [],
    this.onCategoryChanged,
    super.key,
  });

  final TextEditingController controller;
  final ValueChanged<String>? onChanged;
  final String selectedCategory;
  final List<String> categories;
  final ValueChanged<String?>? onCategoryChanged;

  @override
  Widget build(BuildContext context) {
    final catOptions = categories.isEmpty
        ? ['All Categories']
        : (categories.contains('All Categories')
            ? categories
            : ['All Categories', ...categories]);

    return Row(
      children: [
        Expanded(
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: HygColors.border),
            ),
            child: TextField(
              controller: controller,
              onChanged: onChanged,
              style: const TextStyle(
                fontFamily: HygTypography.bodyFontFamily,
                fontSize: 14,
                color: Color(0xFF1E293B),
              ),
              decoration: const InputDecoration(
                hintText: 'Search reward or product name...',
                hintStyle: TextStyle(
                  fontFamily: HygTypography.bodyFontFamily,
                  fontSize: 14,
                  color: Color(0xFF94A3B8),
                  fontWeight: FontWeight.w400,
                ),
                prefixIcon: Padding(
                  padding: EdgeInsets.only(left: 14, right: 10),
                  child: Icon(
                    Icons.search,
                    color: Color(0xFF94A3B8),
                    size: 20,
                  ),
                ),
                prefixIconConstraints: BoxConstraints(
                  minWidth: 44,
                  minHeight: 44,
                ),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              ),
            ),
          ),
        ),
        if (categories.isNotEmpty) ...[
          const SizedBox(width: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: HygColors.border),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.filter_list,
                  size: 18,
                  color: Color(0xFF64748B),
                ),
                const SizedBox(width: 8),
                DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: catOptions.contains(selectedCategory)
                        ? selectedCategory
                        : catOptions.first,
                    style: const TextStyle(
                      fontFamily: HygTypography.bodyFontFamily,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF1E293B),
                    ),
                    icon: const Icon(
                      Icons.keyboard_arrow_down,
                      color: Color(0xFF64748B),
                      size: 20,
                    ),
                    items: catOptions.map((cat) {
                      return DropdownMenuItem<String>(
                        value: cat,
                        child: Text(cat),
                      );
                    }).toList(),
                    onChanged: onCategoryChanged,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class RewardItem {
  RewardItem({
    required this.id,
    required this.productName,
    required this.stocks,
    required this.pointsValue,
    this.status = 'Active',
    this.imageUrl,
    this.companyIds = const [],
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  final String id;
  String productName;
  int stocks;
  int pointsValue;
  String status;
  String? imageUrl;
  List<String> companyIds;
  final DateTime createdAt;
}

Widget _buildRewardThumbnail(String? imageUrl, {double size = 32, double radius = 6}) {
  final trimmed = imageUrl?.trim();
  if (trimmed != null && trimmed.isNotEmpty) {
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Image.network(
          trimmed,
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: const Color(0xFFFEF3C7),
              borderRadius: BorderRadius.circular(radius),
            ),
            child: Icon(Icons.card_giftcard, color: HygColors.goldStrong, size: size * 0.56),
          ),
        ),
      );
    }
    final file = File(trimmed);
    if (file.existsSync()) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Image.file(
          file,
          width: size,
          height: size,
          fit: BoxFit.cover,
        ),
      );
    }
  }
  return Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: const Color(0xFFFEF3C7),
      borderRadius: BorderRadius.circular(radius),
    ),
    child: Icon(
      Icons.card_giftcard,
      color: HygColors.goldStrong,
      size: size * 0.56,
    ),
  );
}

class RewardCompanyTab {
  const RewardCompanyTab({
    required this.key,
    required this.label,
    required this.companyIds,
    this.isGoldilocks = false,
  });

  final String key;
  final String label;
  final List<String> companyIds;
  final bool isGoldilocks;
}

bool isGoldilocksCompanyName(String name) {
  final lower = name.toLowerCase();
  return lower.contains('goldilocks') ||
      lower.contains('hyg') ||
      lower.contains('chawnah') ||
      lower.contains('cake haven') ||
      lower.contains('fresh berry') ||
      lower.contains('cakes and occasions');
}

List<RewardCompanyTab> buildSuperAdminRewardTabs(List<CompanyPreview> companies) {
  final goldilocksIds = companies
      .where((c) => isGoldilocksCompanyName(c.name))
      .map((c) => c.id)
      .toList(growable: false);
  final otherCompanies = companies
      .where((c) => !isGoldilocksCompanyName(c.name))
      .toList()
    ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

  return [
    const RewardCompanyTab(
      key: 'all',
      label: 'All Companies',
      companyIds: [],
      isGoldilocks: true,
    ),
    if (goldilocksIds.isNotEmpty)
      RewardCompanyTab(
        key: 'goldilocks',
        label: 'Goldilocks',
        companyIds: goldilocksIds,
        isGoldilocks: true,
      ),
    ...otherCompanies.map(
      (c) => RewardCompanyTab(
        key: c.id,
        label: c.name,
        companyIds: [c.id],
        isGoldilocks: false,
      ),
    ),
  ];
}

class RewardsCompanyTabs extends StatelessWidget {
  const RewardsCompanyTabs({
    required this.tabs,
    required this.selectedKey,
    required this.rewards,
    required this.onSelected,
    super.key,
  });

  final List<RewardCompanyTab> tabs;
  final String selectedKey;
  final List<RewardItem> rewards;
  final ValueChanged<RewardCompanyTab> onSelected;

  int _countForTab(RewardCompanyTab tab) {
    if (tab.key == 'all') return rewards.length;
    if (tab.isGoldilocks) {
      final idSet = tab.companyIds.toSet();
      return rewards
          .where((r) =>
              r.companyIds.isEmpty || r.companyIds.any(idSet.contains))
          .length;
    }
    return rewards
        .where((r) => r.companyIds.any((id) => tab.companyIds.contains(id)))
        .length;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: HygColors.border),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: tabs.map((tab) {
            final isSelected = tab.key == selectedKey;
            final count = _countForTab(tab);
            return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: InkWell(
                onTap: () => onSelected(tab),
                borderRadius: BorderRadius.circular(9),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 140),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? HygColors.gold
                        : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(
                      color: isSelected
                          ? HygColors.goldStrong
                          : const Color(0xFFE2E8F0),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        tab.label,
                        style: TextStyle(
                          fontFamily: HygTypography.bodyFontFamily,
                          fontSize: 13,
                          fontWeight:
                              isSelected ? FontWeight.w700 : FontWeight.w600,
                          color: isSelected
                              ? HygColors.ink
                              : const Color(0xFF475569),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? Colors.white.withValues(alpha: 0.75)
                              : const Color(0xFFE2E8F0),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '$count',
                          style: TextStyle(
                            fontFamily: HygTypography.bodyFontFamily,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: isSelected
                                ? HygColors.ink
                                : const Color(0xFF475569),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }
}

class RewardsPanel extends StatelessWidget {
  const RewardsPanel({
    required this.rewards,
    required this.searchQuery,
    required this.onEditReward,
    required this.onDeleteReward,
    this.onToggleStatus,
    this.selectedCategory = 'All Categories',
    this.inventoryProducts = const [],
    this.companies = const [],
    this.showCompanyBadges = false,
    this.isLoading = false,
    this.onRefresh,
    super.key,
  });

  final List<RewardItem> rewards;
  final String searchQuery;
  final ValueChanged<RewardItem> onEditReward;
  final ValueChanged<RewardItem> onDeleteReward;
  final ValueChanged<RewardItem>? onToggleStatus;
  final String selectedCategory;
  final List<InventoryProductItem> inventoryProducts;
  final List<CompanyPreview> companies;
  final bool showCompanyBadges;
  final bool isLoading;
  final VoidCallback? onRefresh;

  String _companyBadgeLabel(RewardItem reward) {
    if (!showCompanyBadges || companies.isEmpty) return '';
    if (reward.companyIds.isEmpty) return 'Goldilocks';
    final matched = companies
        .where((c) => reward.companyIds.contains(c.id))
        .toList();
    if (matched.isEmpty) return '';
    if (matched.every((c) => isGoldilocksCompanyName(c.name))) {
      return 'Goldilocks';
    }
    return matched.map((c) => c.name).join(', ');
  }

  String _getCategoryForProduct(String productName) {
    final match = inventoryProducts.firstWhere(
      (p) => p.itemName.trim().toLowerCase() == productName.trim().toLowerCase(),
      orElse: () => const InventoryProductItem(id: 0, itemName: '', price: 0.0, category: 'Uncategorized'),
    );
    return match.category.isNotEmpty ? match.category : 'Uncategorized';
  }

  @override
  Widget build(BuildContext context) {
    final filtered = rewards.where((r) {
      final cat = _getCategoryForProduct(r.productName);
      if (searchQuery.trim().isNotEmpty) {
        final q = searchQuery.toLowerCase().trim();
        final matchesSearch = r.productName.toLowerCase().contains(q) ||
            cat.toLowerCase().contains(q);
        if (!matchesSearch) return false;
      }
      if (selectedCategory != 'All Categories' && selectedCategory.isNotEmpty) {
        if (cat.toLowerCase().trim() != selectedCategory.toLowerCase().trim()) {
          return false;
        }
      }
      return true;
    }).toList();

    if (rewards.isEmpty && isLoading) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 60, horizontal: 24),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: const Center(
          child: CircularProgressIndicator(),
        ),
      );
    }

    if (rewards.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 60, horizontal: 24),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: const BoxDecoration(
                color: Color(0xFFFEF3C7),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.emoji_events_outlined,
                color: HygColors.goldStrong,
                size: 32,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'No Rewards Added Yet',
              style: TextStyle(
                fontFamily: HygTypography.headingFontFamily,
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: HygColors.ink,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Create your first reward item or incentive for employee recognition.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: HygTypography.bodyFontFamily,
                fontSize: 13,
                color: Color(0xFF64748B),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      width: double.infinity,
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
            children: [
              Text(
                'Reward Items (${filtered.length})',
                style: const TextStyle(
                  fontFamily: HygTypography.headingFontFamily,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF0F172A),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const _RewardsTableHeader(),
          const SizedBox(height: 8),
          if (filtered.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 36),
              child: Center(
                child: Text(
                  'No rewards matching criteria',
                  style: const TextStyle(
                    fontFamily: HygTypography.bodyFontFamily,
                    color: Color(0xFF64748B),
                    fontSize: 14,
                  ),
                ),
              ),
            )
          else
            ...filtered.map(
              (item) => _RewardRow(
                reward: item,
                category: _getCategoryForProduct(item.productName),
                companyLabel: _companyBadgeLabel(item),
                onEdit: () => onEditReward(item),
                onDelete: () => onDeleteReward(item),
                onToggleStatus: onToggleStatus != null
                    ? () => onToggleStatus!(item)
                    : null,
              ),
            ),
        ],
      ),
    );
  }
}

class _RewardsTableHeader extends StatelessWidget {
  const _RewardsTableHeader();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: HygColors.background,
        borderRadius: BorderRadius.circular(10),
      ),
      child: const Row(
        children: [
          Expanded(flex: 4, child: HeaderLabel('PRODUCT / ITEM NAME')),
          Expanded(flex: 2, child: HeaderLabel('CATEGORY')),
          Expanded(flex: 2, child: HeaderLabel('STOCKS')),
          Expanded(flex: 2, child: HeaderLabel('POINTS VALUE')),
          Expanded(flex: 2, child: HeaderLabel('STATUS')),
          SizedBox(
            width: 128,
            child: Align(
              alignment: Alignment.centerRight,
              child: HeaderLabel('ACTIONS'),
            ),
          ),
        ],
      ),
    );
  }
}

class _RewardRow extends StatelessWidget {
  const _RewardRow({
    required this.reward,
    required this.category,
    this.companyLabel = '',
    required this.onEdit,
    required this.onDelete,
    this.onToggleStatus,
  });

  final RewardItem reward;
  final String category;
  final String companyLabel;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback? onToggleStatus;

  @override
  Widget build(BuildContext context) {
    final isOut = reward.stocks <= 0;
    final isActive = reward.status == 'Active';

    return Container(
      height: 56,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: HygColors.border),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 4,
            child: Row(
              children: [
                _buildRewardThumbnail(reward.imageUrl),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        reward.productName,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: HygTypography.bodyFontFamily,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                      if (companyLabel.isNotEmpty)
                        Text(
                          companyLabel,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: HygTypography.bodyFontFamily,
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: Color(0xFF64748B),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            flex: 2,
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEFF6FF),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: const Color(0xFFBFDBFE)),
                  ),
                  child: Text(
                    category,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: HygTypography.bodyFontFamily,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF1D4ED8),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            flex: 2,
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: isOut ? const Color(0xFFFEF2F2) : const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    isOut ? 'Out of Stock' : '${reward.stocks} pcs',
                    style: TextStyle(
                      fontFamily: HygTypography.bodyFontFamily,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: isOut ? const Color(0xFFDC2626) : const Color(0xFF334155),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            flex: 2,
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF3C7),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFFFDE68A)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.stars,
                        size: 14,
                        color: Color(0xFFD97706),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '${reward.pointsValue} PTS',
                        style: const TextStyle(
                          fontFamily: HygTypography.bodyFontFamily,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFFB45309),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            flex: 2,
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: isActive ? const Color(0xFFDCFCE7) : const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    reward.status,
                    style: TextStyle(
                      fontFamily: HygTypography.bodyFontFamily,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: isActive ? const Color(0xFF15803D) : const Color(0xFF64748B),
                    ),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            width: 128,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (onToggleStatus != null)
                  IconButton(
                    tooltip: isActive ? 'Deactivate reward' : 'Activate reward',
                    onPressed: onToggleStatus,
                    icon: Icon(
                      isActive ? Icons.toggle_on : Icons.toggle_off,
                      color: isActive
                          ? const Color(0xFF16A34A)
                          : const Color(0xFF94A3B8),
                      size: 24,
                    ),
                  ),
                IconButton(
                  tooltip: 'Edit reward',
                  onPressed: onEdit,
                  icon: const Icon(
                    Icons.edit_outlined,
                    color: Color(0xFF2563EB),
                    size: 18,
                  ),
                ),
                IconButton(
                  tooltip: 'Delete reward',
                  onPressed: onDelete,
                  icon: const Icon(
                    Icons.delete_outline,
                    color: Color(0xFFDC2626),
                    size: 18,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class AddRewardDialog extends StatefulWidget {
  const AddRewardDialog({
    this.reward,
    this.session,
    this.companies = const [],
    this.initialCompanyIds = const [],
    super.key,
  });

  final RewardItem? reward;
  final AdminLoginSession? session;
  final List<CompanyPreview> companies;
  final List<String> initialCompanyIds;

  @override
  State<AddRewardDialog> createState() => _AddRewardDialogState();
}

class _AddRewardDialogState extends State<AddRewardDialog> {
  final _productNameController = TextEditingController();
  final _stocksController = TextEditingController();
  final _pointsValueController = TextEditingController();
  String _selectedProduct = 'Select product';
  List<InventoryProductItem> _inventoryProducts = [];
  bool _isLoadingProducts = true;
  String? _selectedImagePath;
  bool _isUploadHovered = false;
  bool _isSubmitting = false;
  String? _error;
  late Set<String> _selectedCompanyIds;

  List<String> get _goldilocksCompanyIds => widget.companies
      .where((c) => isGoldilocksCompanyName(c.name))
      .map((c) => c.id)
      .toList(growable: false);

  List<CompanyPreview> get _otherCompanies => widget.companies
      .where((c) => !isGoldilocksCompanyName(c.name))
      .toList()
    ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

  bool get _isHr => widget.session?.isHr == true;

  bool get _isGoldilocksTarget {
    if (_isHr) {
      return widget.session?.username.toLowerCase() == 'hyg_hr' ||
          widget.companies.any((c) => isGoldilocksCompanyName(c.name));
    }
    if (_selectedCompanyIds.isEmpty) {
      return true;
    }
    final goldSet = _goldilocksCompanyIds.toSet();
    return _selectedCompanyIds.any(goldSet.contains);
  }

  @override
  void initState() {
    super.initState();
    final r = widget.reward;
    if (r != null && r.companyIds.isNotEmpty) {
      _selectedCompanyIds = r.companyIds.toSet();
    } else if (widget.initialCompanyIds.isNotEmpty) {
      _selectedCompanyIds = widget.initialCompanyIds.toSet();
    } else if (_isHr) {
      _selectedCompanyIds = widget.companies.map((c) => c.id).toSet();
    } else {
      _selectedCompanyIds = _goldilocksCompanyIds.toSet();
    }

    if (r != null) {
      _selectedProduct = r.productName;
      _productNameController.text = r.productName;
      _stocksController.text = r.stocks.toString();
      _pointsValueController.text = r.pointsValue.toString();
      _selectedImagePath = r.imageUrl;
    }
    if (_isGoldilocksTarget || widget.session?.isSuperAdmin == true) {
      _loadInventoryProducts();
    } else {
      _isLoadingProducts = false;
    }
  }

  Future<void> _pickRewardImage() async {
    try {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['png', 'jpg', 'jpeg', 'webp'],
        allowMultiple: false,
      );
      if (result != null && result.files.isNotEmpty && result.files.single.path != null) {
        setState(() {
          _selectedImagePath = result.files.single.path!;
        });
      }
    } catch (_) {}
  }

  Future<void> _loadInventoryProducts() async {
    try {
      final products = await InventoryProductsService.fetchStoreInventory();
      if (!mounted) return;
      setState(() {
        _inventoryProducts = products;
        _isLoadingProducts = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoadingProducts = false;
        _error = 'Unable to load store inventory.';
      });
    }
  }

  @override
  void dispose() {
    _productNameController.dispose();
    _stocksController.dispose();
    _pointsValueController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final productName = _isGoldilocksTarget
        ? _selectedProduct
        : _productNameController.text.trim();
    if (_isGoldilocksTarget && productName == 'Select product') {
      setState(() => _error = 'Please select a product.');
      return;
    }
    if (!_isGoldilocksTarget && productName.isEmpty) {
      setState(() => _error = 'Please enter a product name.');
      return;
    }
    if (widget.companies.isNotEmpty && _selectedCompanyIds.isEmpty) {
      setState(() => _error = 'Please select at least one company.');
      return;
    }
    final stocks = int.tryParse(_stocksController.text.trim());
    if (stocks == null) {
      setState(() => _error = 'Please enter a valid stocks number.');
      return;
    }
    final points = int.tryParse(_pointsValueController.text.trim());
    if (points == null) {
      setState(() => _error = 'Please enter a valid points value.');
      return;
    }

    if (_isSubmitting) return;
    setState(() {
      _error = null;
      _isSubmitting = true;
    });

    final targetCompanyIds = _selectedCompanyIds.toList(growable: false);

    try {
      RewardItem? result;
      if (widget.reward == null) {
        result = await RewardService.createReward(
          productName: productName,
          stocks: stocks,
          pointsValue: points,
          imageUrl: _selectedImagePath,
          companyIds: targetCompanyIds,
        );
      } else {
        result = await RewardService.updateReward(
          id: widget.reward!.id,
          productName: productName,
          stocks: stocks,
          pointsValue: points,
          status: widget.reward!.status,
          imageUrl: _selectedImagePath,
          companyIds: targetCompanyIds,
        );
      }

      if (!mounted) return;
      if (result != null) {
        Navigator.of(context).pop(result);
        return;
      }
    } catch (_) {}

    if (!mounted) return;
    final fallbackItem = RewardItem(
      id: widget.reward?.id ?? DateTime.now().millisecondsSinceEpoch.toString(),
      productName: productName,
      stocks: stocks,
      pointsValue: points,
      status: widget.reward?.status ?? 'Active',
      imageUrl: _selectedImagePath,
      companyIds: targetCompanyIds,
    );
    Navigator.of(context).pop(fallbackItem);
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      child: Container(
        width: 440,
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF3C7),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.emoji_events_outlined,
                    color: HygColors.goldStrong,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  widget.reward != null ? 'Edit Reward' : 'Add Reward',
                  style: const TextStyle(
                    fontFamily: HygTypography.headingFontFamily,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF0F172A),
                  ),
                ),
                const Spacer(),
                IconButton(
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  icon: const Icon(
                    Icons.close,
                    color: Color(0xFF334155),
                    size: 20,
                  ),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Divider(color: Color(0xFFE2E8F0), height: 1),
            const SizedBox(height: 20),
            if (_error != null) ...[
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF2F2),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFFCA5A5)),
                ),
                child: Text(
                  _error!,
                  style: const TextStyle(
                    color: Color(0xFFDC2626),
                    fontSize: 13,
                  ),
                ),
              ),
              const SizedBox(height: 14),
            ],
            if (!_isHr && widget.companies.isNotEmpty) ...[
              const Text(
                'Company',
                style: TextStyle(
                  fontFamily: HygTypography.bodyFontFamily,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: Color(0xFF475569),
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (_goldilocksCompanyIds.isNotEmpty)
                    FilterChip(
                      label: const Text('Goldilocks'),
                      selected: _goldilocksCompanyIds.any(_selectedCompanyIds.contains),
                      onSelected: (_) {
                        setState(() {
                          _selectedCompanyIds = _goldilocksCompanyIds.toSet();
                          _error = null;
                        });
                      },
                      selectedColor: const Color(0xFFFEF3C7),
                      checkmarkColor: HygColors.ink,
                    ),
                  ..._otherCompanies.map((company) {
                    final selected = _selectedCompanyIds.contains(company.id);
                    return FilterChip(
                      label: Text(company.name),
                      selected: selected,
                      onSelected: (value) {
                        setState(() {
                          final goldSet = _goldilocksCompanyIds.toSet();
                          _selectedCompanyIds.removeAll(goldSet);
                          if (value) {
                            _selectedCompanyIds.add(company.id);
                          } else {
                            _selectedCompanyIds.remove(company.id);
                          }
                          _error = null;
                        });
                      },
                      selectedColor: const Color(0xFFFEF3C7),
                      checkmarkColor: HygColors.ink,
                    );
                  }),
                ],
              ),
              const SizedBox(height: 16),
            ] else if (_isHr && !_isGoldilocksTarget && widget.companies.length > 1) ...[
              const Text(
                'Companies',
                style: TextStyle(
                  fontFamily: HygTypography.bodyFontFamily,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: Color(0xFF475569),
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: widget.companies.map((company) {
                  final selected = _selectedCompanyIds.contains(company.id);
                  return FilterChip(
                    label: Text(company.name),
                    selected: selected,
                    onSelected: (value) {
                      setState(() {
                        if (value) {
                          _selectedCompanyIds.add(company.id);
                        } else {
                          _selectedCompanyIds.remove(company.id);
                        }
                        _error = null;
                      });
                    },
                    selectedColor: const Color(0xFFFEF3C7),
                    checkmarkColor: HygColors.ink,
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),
            ],
            const Text(
              'Product Name',
              style: TextStyle(
                fontFamily: HygTypography.bodyFontFamily,
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: Color(0xFF475569),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: _isGoldilocksTarget
                      ? SearchableProductDropdown(
                          products: _inventoryProducts,
                          isLoading: _isLoadingProducts,
                          initialProduct: widget.reward?.productName,
                          onSelected: (selected) {
                            setState(() {
                              _selectedProduct = selected.itemName;
                              final pointsVal = selected.price.round();
                              _pointsValueController.text = pointsVal.toString();
                              _error = null;
                            });
                          },
                        )
                      : TextField(
                          controller: _productNameController,
                          onChanged: (_) {
                            if (_error != null) setState(() => _error = null);
                          },
                          decoration: InputDecoration(
                            hintText: 'Enter product name',
                            hintStyle: const TextStyle(color: Color(0xFF94A3B8)),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            filled: true,
                            fillColor: Colors.white,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8),
                              borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8),
                              borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8),
                              borderSide: const BorderSide(color: HygColors.goldStrong),
                            ),
                          ),
                        ),
                ),
                const SizedBox(width: 12),
                if (_selectedImagePath != null && _selectedImagePath!.trim().isNotEmpty)
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      InkWell(
                        onTap: _pickRewardImage,
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: HygColors.ink, width: 1.8),
                          ),
                          child: Center(
                            child: _buildRewardThumbnail(
                              _selectedImagePath,
                              size: 42,
                              radius: 8,
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        top: -4,
                        right: -4,
                        child: InkWell(
                          onTap: () => setState(() => _selectedImagePath = null),
                          child: Container(
                            padding: const EdgeInsets.all(2),
                            decoration: const BoxDecoration(
                              color: Color(0xFFEF4444),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.close, size: 11, color: Colors.white),
                          ),
                        ),
                      ),
                    ],
                  )
                else
                  MouseRegion(
                    onEnter: (_) => setState(() => _isUploadHovered = true),
                    onExit: (_) => setState(() => _isUploadHovered = false),
                    cursor: SystemMouseCursors.click,
                    child: InkWell(
                      onTap: _pickRewardImage,
                      borderRadius: BorderRadius.circular(10),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 150),
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: _isUploadHovered ? const Color(0xFFF1F5F9) : const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: _isUploadHovered ? HygColors.ink : const Color(0xFFCBD5E1),
                            width: _isUploadHovered ? 1.8 : 1.2,
                          ),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.add_photo_alternate_outlined,
                              size: 18,
                              color: _isUploadHovered ? HygColors.ink : const Color(0xFF64748B),
                            ),
                            Text(
                              'Image',
                              style: TextStyle(
                                fontSize: 8.5,
                                fontWeight: FontWeight.w600,
                                color: _isUploadHovered ? HygColors.ink : const Color(0xFF64748B),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Stocks',
                        style: TextStyle(
                          fontFamily: HygTypography.bodyFontFamily,
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: Color(0xFF475569),
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _stocksController,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        decoration: InputDecoration(
                          hintText: '0',
                          hintStyle: const TextStyle(color: Color(0xFF94A3B8)),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          filled: true,
                          fillColor: Colors.white,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: const BorderSide(color: HygColors.goldStrong),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Points Value',
                        style: TextStyle(
                          fontFamily: HygTypography.bodyFontFamily,
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: Color(0xFF475569),
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _pointsValueController,
                        readOnly: true,
                        decoration: InputDecoration(
                          hintText: '0',
                          hintStyle: const TextStyle(color: Color(0xFF94A3B8)),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          filled: true,
                          fillColor: const Color(0xFFF1F5F9),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 28),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    backgroundColor: const Color(0xFFE2E8F0),
                    foregroundColor: const Color(0xFF334155),
                    side: const BorderSide(color: Color(0xFFCBD5E1)),
                    padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text(
                    'Cancel',
                    style: TextStyle(
                      fontFamily: HygTypography.bodyFontFamily,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF334155),
                    ),
                  ),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: HygColors.gold,
                    foregroundColor: HygColors.ink,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  onPressed: _submit,
                  child: Text(
                    widget.reward != null ? 'Update Reward' : 'Add Reward',
                    style: const TextStyle(
                      fontFamily: HygTypography.bodyFontFamily,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: HygColors.ink,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class SearchableProductDropdown extends StatefulWidget {
  const SearchableProductDropdown({
    required this.products,
    required this.isLoading,
    required this.onSelected,
    this.initialProduct,
    super.key,
  });

  final List<InventoryProductItem> products;
  final bool isLoading;
  final ValueChanged<InventoryProductItem> onSelected;
  final String? initialProduct;

  @override
  State<SearchableProductDropdown> createState() =>
      _SearchableProductDropdownState();
}

class _SearchableProductDropdownState
    extends State<SearchableProductDropdown> {
  final _searchController = TextEditingController();
  final _layerLink = LayerLink();
  OverlayEntry? _overlayEntry;
  bool _isOpen = false;
  late String _selectedTitle;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialProduct?.trim() ?? '';
    _selectedTitle = initial.isNotEmpty ? initial : 'Select product';
  }

  @override
  void dispose() {
    _closeDropdown();
    _searchController.dispose();
    super.dispose();
  }

  void _toggleDropdown() {
    if (_isOpen) {
      _closeDropdown();
    } else {
      _openDropdown();
    }
  }

  void _openDropdown() {
    if (widget.isLoading) return;
    _overlayEntry = _createOverlayEntry();
    Overlay.of(context).insert(_overlayEntry!);
    setState(() => _isOpen = true);
  }

  void _closeDropdown() {
    _overlayEntry?.remove();
    _overlayEntry = null;
    if (mounted && _isOpen) {
      setState(() => _isOpen = false);
    }
  }

  OverlayEntry _createOverlayEntry() {
    final renderBox = context.findRenderObject() as RenderBox;
    final size = renderBox.size;

    return OverlayEntry(
      builder: (context) => Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _closeDropdown,
              child: const SizedBox.expand(),
            ),
          ),
          Positioned(
            width: size.width,
            child: CompositedTransformFollower(
              link: _layerLink,
              showWhenUnlinked: false,
              offset: Offset(0, size.height + 4),
              child: Material(
                elevation: 8,
                shadowColor: Colors.black26,
                borderRadius: BorderRadius.circular(8),
                color: Colors.white,
                child: Container(
                  constraints: const BoxConstraints(maxHeight: 240),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFCBD5E1)),
                  ),
                  child: _DropdownListContent(
                    products: widget.products,
                    searchController: _searchController,
                    onSelect: (item) {
                      setState(() {
                        _selectedTitle = item.itemName;
                      });
                      widget.onSelected(item);
                      _closeDropdown();
                    },
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return CompositedTransformTarget(
      link: _layerLink,
      child: InkWell(
        onTap: _toggleDropdown,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: _isOpen ? HygColors.goldStrong : const Color(0xFFCBD5E1),
              width: _isOpen ? 1.5 : 1.0,
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  _selectedTitle,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: HygTypography.bodyFontFamily,
                    fontSize: 14,
                    color: _selectedTitle == 'Select product'
                        ? const Color(0xFF94A3B8)
                        : const Color(0xFF1E293B),
                  ),
                ),
              ),
              widget.isLoading
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(
                      _isOpen ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
                      color: const Color(0xFF64748B),
                      size: 20,
                    ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DropdownListContent extends StatefulWidget {
  const _DropdownListContent({
    required this.products,
    required this.searchController,
    required this.onSelect,
  });

  final List<InventoryProductItem> products;
  final TextEditingController searchController;
  final ValueChanged<InventoryProductItem> onSelect;

  @override
  State<_DropdownListContent> createState() => _DropdownListContentState();
}

class _DropdownListContentState extends State<_DropdownListContent> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final filtered = widget.products.where((p) {
      if (_query.trim().isEmpty) return true;
      final q = _query.toLowerCase().trim();
      return p.itemName.toLowerCase().contains(q) ||
          p.category.toLowerCase().contains(q);
    }).toList();

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.all(8.0),
          child: SizedBox(
            height: 36,
            child: TextField(
              controller: widget.searchController,
              autofocus: true,
              onChanged: (val) => setState(() => _query = val),
              style: const TextStyle(
                fontFamily: HygTypography.bodyFontFamily,
                fontSize: 13,
              ),
              decoration: InputDecoration(
                hintText: 'Search product or category...',
                hintStyle: const TextStyle(
                  fontFamily: HygTypography.bodyFontFamily,
                  fontSize: 13,
                  color: Color(0xFF94A3B8),
                ),
                prefixIcon: const Icon(Icons.search, size: 18, color: Color(0xFF94A3B8)),
                contentPadding: const EdgeInsets.symmetric(vertical: 8),
                filled: true,
                fillColor: const Color(0xFFF8FAFC),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(6),
                  borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(6),
                  borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(6),
                  borderSide: const BorderSide(color: HygColors.goldStrong),
                ),
              ),
            ),
          ),
        ),
        const Divider(height: 1, color: Color(0xFFE2E8F0)),
        Flexible(
          child: filtered.isEmpty
              ? const Padding(
                  padding: EdgeInsets.all(12.0),
                  child: Text(
                    'No products found.',
                    style: TextStyle(
                      fontFamily: HygTypography.bodyFontFamily,
                      color: Color(0xFF94A3B8),
                      fontSize: 13,
                    ),
                  ),
                )
              : ListView.builder(
                  shrinkWrap: true,
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final item = filtered[index];
                    return InkWell(
                      onTap: () => widget.onSelect(item),
                      hoverColor: const Color(0xFFFEF3C7).withValues(alpha: 0.5),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                item.itemName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontFamily: HygTypography.bodyFontFamily,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                  color: Color(0xFF1E293B),
                                ),
                              ),
                            ),
                            if (item.category.isNotEmpty) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFEFF6FF),
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(color: const Color(0xFFBFDBFE)),
                                ),
                                child: Text(
                                  item.category,
                                  style: const TextStyle(
                                    fontFamily: HygTypography.bodyFontFamily,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF1D4ED8),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
