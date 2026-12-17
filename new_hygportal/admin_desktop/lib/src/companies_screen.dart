part of '../main.dart';

class CompaniesHeader extends StatelessWidget {
  const CompaniesHeader({required this.onAddCompany, super.key});

  final VoidCallback onAddCompany;

  @override
  Widget build(BuildContext context) {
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
            Icons.business_outlined,
            color: HygColors.goldStrong,
            size: 42,
          ),
          const SizedBox(width: 14),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Companies', style: HygTypography.pageTitle),
                SizedBox(height: 3),
                Text(
                  'View and manage partner companies and subsidiaries.',
                  style: HygTypography.body,
                ),
              ],
            ),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              minimumSize: const Size(136, 44),
              backgroundColor: HygColors.gold,
              foregroundColor: HygColors.ink,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: onAddCompany,
            icon: const Icon(Icons.business, size: 18),
            label: const Text('Add Company'),
          ),
        ],
      ),
    );
  }
}

class CompanyDialog extends StatefulWidget {
  const CompanyDialog({this.company, super.key});

  final CompanyPreview? company;

  @override
  State<CompanyDialog> createState() => _CompanyDialogState();
}

class _CompanyDialogState extends State<CompanyDialog> {
  final _nameController = TextEditingController();
  final _contactController = TextEditingController();
  final _addressController = TextEditingController();
  String? _logoPath;
  Uint8List? _logoBytes;
  String? _logoFileName;
  String? _existingLogoUrl;
  bool _removeExistingLogo = false;
  var _isSaving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.company != null) {
      _nameController.text = widget.company!.name;
      _contactController.text = widget.company!.contactNumber;
      _addressController.text = widget.company!.address;
      _existingLogoUrl = widget.company!.logoUrl;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _contactController.dispose();
    _addressController.dispose();
    super.dispose();
  }

  Future<void> _pickLogo() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['jpg', 'jpeg', 'png', 'webp'],
      allowMultiple: false,
      withData: true,
    );

    final file = result?.files.single;
    if (file == null) {
      return;
    }

    Uint8List? bytes = file.bytes;
    if (bytes == null && file.path != null) {
      try {
        bytes = await File(file.path!).readAsBytes();
      } catch (_) {}
    }

    if (bytes == null && file.path == null) {
      return;
    }

    setState(() {
      _logoPath = file.path;
      _logoBytes = bytes;
      _logoFileName = file.name;
      _removeExistingLogo = false;
    });
  }

  void _removeLogo() {
    setState(() {
      _logoPath = null;
      _logoBytes = null;
      _logoFileName = null;
      _existingLogoUrl = null;
      _removeExistingLogo = true;
    });
  }

  Future<void> _saveCompany() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Company name is required.');
      return;
    }

    setState(() {
      _isSaving = true;
      _error = null;
    });

    try {
      String logoUrl = _existingLogoUrl ?? '';
      if (_removeExistingLogo) {
        logoUrl = '';
      } else if (_logoBytes != null && _logoBytes!.isNotEmpty) {
        final slug = name.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_').toLowerCase();
        final companyKey = widget.company?.id ?? slug;
        try {
          logoUrl = await CompanyDirectoryService.uploadCompanyLogo(
            companyIdOrSlug: companyKey,
            bytes: _logoBytes!,
            fileName: _logoFileName ?? 'company_logo.png',
          );
        } catch (uploadErr) {
          debugPrint('Company logo storage upload failed: $uploadErr');
          final ext = EmployeeDirectoryService._fileExtension(_logoFileName ?? 'logo.png');
          logoUrl = 'data:image/$ext;base64,${base64Encode(_logoBytes!)}';
        }
      }

      if (widget.company == null) {
        await CompanyDirectoryService.createCompany(
          name: name,
          contactNumber: _contactController.text,
          address: _addressController.text,
          logoUrl: logoUrl,
        );
      } else {
        await CompanyDirectoryService.updateCompany(
          id: widget.company!.id,
          name: name,
          contactNumber: _contactController.text,
          address: _addressController.text,
          logoUrl: logoUrl,
        );
      }

      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString().replaceFirst('Exception: ', '');
        _isSaving = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.all(28),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      backgroundColor: HygColors.background,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF3C7),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.business,
                      color: HygColors.goldStrong,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Company Details',
                      style: HygTypography.pageTitle.copyWith(fontSize: 18),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: _isSaving
                        ? null
                        : () => Navigator.of(context).pop(false),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              const Divider(height: 1, color: HygColors.border),
              const SizedBox(height: 18),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CompanyLogoBox(
                    logoPath: _logoPath,
                    logoBytes: _logoBytes,
                    existingLogoUrl: _existingLogoUrl,
                    logoFileName: _logoFileName,
                    onPickLogo: _pickLogo,
                    onRemoveLogo: _removeLogo,
                  ),
                  const SizedBox(width: 24),
                  Expanded(
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: ModalTextField(
                                controller: _nameController,
                                label: 'Company Name',
                                required: true,
                                hint: 'e.g. CFI',
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: ModalTextField(
                                controller: _contactController,
                                label: 'Contact Number',
                                hint: '09xx xxx xxxx',
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        ModalTextField(
                          controller: _addressController,
                          label: 'Company Address',
                          hint: 'Full street, building name, city/municipality',
                          maxLines: 4,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (_error != null) ...[
                const SizedBox(height: 14),
                Text(
                  _error!,
                  style: HygTypography.body.copyWith(
                    color: const Color(0xFFDC2626),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
              const SizedBox(height: 22),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  SizedBox(
                    width: 150,
                    height: 46,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF6B7280),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      onPressed: _isSaving
                          ? null
                          : () => Navigator.of(context).pop(false),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  SizedBox(
                    width: 170,
                    height: 46,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF2563EB),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      onPressed: _isSaving ? null : _saveCompany,
                      child: Text(_isSaving ? 'Saving...' : 'Save Company'),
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
}

class CompanyLogoBox extends StatelessWidget {
  const CompanyLogoBox({
    required this.onPickLogo,
    this.logoPath,
    this.logoBytes,
    this.existingLogoUrl,
    this.logoFileName,
    this.onRemoveLogo,
    super.key,
  });

  final VoidCallback onPickLogo;
  final String? logoPath;
  final Uint8List? logoBytes;
  final String? existingLogoUrl;
  final String? logoFileName;
  final VoidCallback? onRemoveLogo;

  Widget _buildPlaceholder() {
    return const Center(
      child: Icon(
        Icons.business,
        color: Color(0xFF94A3B8),
        size: 46,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasNewFile = (logoBytes != null && logoBytes!.isNotEmpty) ||
        (logoPath != null && logoPath!.isNotEmpty);
    final hasExistingUrl =
        existingLogoUrl != null && existingLogoUrl!.trim().isNotEmpty;
    final hasImage = hasNewFile || hasExistingUrl;

    Widget imageContent;
    if (logoBytes != null && logoBytes!.isNotEmpty) {
      imageContent = Image.memory(
        logoBytes!,
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => _buildPlaceholder(),
      );
    } else if (logoPath != null && logoPath!.isNotEmpty) {
      imageContent = Image.file(
        File(logoPath!),
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => _buildPlaceholder(),
      );
    } else if (hasExistingUrl) {
      final url = existingLogoUrl!.trim();
      if (url.startsWith('data:image/')) {
        try {
          final commaIdx = url.indexOf(',');
          final base64Str =
              commaIdx != -1 ? url.substring(commaIdx + 1) : url;
          imageContent = Image.memory(
            base64Decode(base64Str),
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => _buildPlaceholder(),
          );
        } catch (_) {
          imageContent = _buildPlaceholder();
        }
      } else {
        imageContent = Image.network(
          url,
          fit: BoxFit.contain,
          errorBuilder: (_, __, ___) => _buildPlaceholder(),
          loadingBuilder: (context, child, loadingProgress) {
            if (loadingProgress == null) return child;
            return const Center(
              child: SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            );
          },
        );
      }
    } else {
      imageContent = _buildPlaceholder();
    }

    return SizedBox(
      width: 150,
      child: Column(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: onPickLogo,
            child: Container(
              height: 150,
              clipBehavior: Clip.antiAlias,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border.all(color: const Color(0xFFCBD5E1), width: 1.2),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Center(child: imageContent),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(38),
                    foregroundColor: const Color(0xFF475569),
                    side: const BorderSide(color: Color(0xFFCBD5E1)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  onPressed: onPickLogo,
                  child: Text(hasImage ? 'Change Logo' : 'Upload Logo'),
                ),
              ),
              if (hasImage && onRemoveLogo != null) ...[
                const SizedBox(width: 6),
                IconButton(
                  tooltip: 'Remove logo',
                  onPressed: onRemoveLogo,
                  icon: const Icon(
                    Icons.delete_outline,
                    color: Color(0xFFDC2626),
                    size: 20,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 6),
          Text(
            logoFileName ?? (hasExistingUrl ? 'Current logo' : 'JPG, PNG, WebP.'),
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: HygTypography.tableMuted.copyWith(
              color: const Color(0xFF64748B),
            ),
          ),
        ],
      ),
    );
  }
}

class CompanyAvatar extends StatelessWidget {
  const CompanyAvatar({
    required this.company,
    this.size = 38,
    super.key,
  });

  final CompanyPreview company;
  final double size;

  @override
  Widget build(BuildContext context) {
    final logoUrl = company.logoUrl?.trim() ?? '';

    Widget initialFallback() {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: const Color(0xFFFEF3C7),
          borderRadius: BorderRadius.circular(9),
        ),
        child: Center(
          child: Text(
            company.initials,
            textAlign: TextAlign.center,
            style: HygTypography.tablePrimary.copyWith(
              color: HygColors.goldStrong,
              fontSize: size > 40 ? 16 : 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      );
    }

    if (logoUrl.isEmpty) {
      return initialFallback();
    }

    Widget imageWidget;
    if (logoUrl.startsWith('data:image/')) {
      try {
        final commaIdx = logoUrl.indexOf(',');
        final base64Str =
            commaIdx != -1 ? logoUrl.substring(commaIdx + 1) : logoUrl;
        imageWidget = Image.memory(
          base64Decode(base64Str),
          fit: BoxFit.contain,
          errorBuilder: (_, __, ___) => initialFallback(),
        );
      } catch (_) {
        return initialFallback();
      }
    } else {
      imageWidget = Image.network(
        logoUrl,
        fit: BoxFit.contain,
        errorBuilder: (context, error, stackTrace) => initialFallback(),
        loadingBuilder: (context, child, loadingProgress) {
          if (loadingProgress == null) return child;
          return initialFallback();
        },
      );
    }

    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(3),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Center(child: imageWidget),
    );
  }
}

class CompaniesPanel extends StatefulWidget {
  const CompaniesPanel({
    required this.companies,
    required this.isLoading,
    required this.error,
    required this.onRefresh,
    required this.onDeleteCompany,
    required this.onEditCompany,
    super.key,
  });

  final List<CompanyPreview> companies;
  final bool isLoading;
  final String? error;
  final VoidCallback onRefresh;
  final ValueChanged<CompanyPreview> onDeleteCompany;
  final ValueChanged<CompanyPreview> onEditCompany;

  @override
  State<CompaniesPanel> createState() => _CompaniesPanelState();
}

class _CompaniesPanelState extends State<CompaniesPanel> {
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<CompanyPreview> get _filteredCompanies {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return widget.companies;
    return widget.companies.where((c) {
      return c.name.toLowerCase().contains(q) ||
          c.initials.toLowerCase().contains(q) ||
          c.contactNumber.toLowerCase().contains(q) ||
          c.address.toLowerCase().contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredCompanies;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: HygColors.border),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: TableSearchField(
                  controller: _searchController,
                  hint: 'Search company name, code, contact number, or address',
                  onChanged: (value) => setState(() => _query = value),
                  onClear: () {
                    _searchController.clear();
                    setState(() => _query = '');
                  },
                ),
              ),
              const SizedBox(width: 12),
              OutlinedButton.icon(
                onPressed: widget.isLoading ? null : widget.onRefresh,
                icon: Icon(
                  widget.isLoading ? Icons.sync : Icons.refresh_rounded,
                  size: 16,
                ),
                label: Text(widget.isLoading ? 'Refreshing...' : 'Refresh'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: HygColors.ink,
                  side: const BorderSide(color: HygColors.border),
                  minimumSize: const Size(0, 44),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          const CompanyTableHeader(),
          const SizedBox(height: 8),
          if (widget.isLoading)
            const EmployeesStateMessage(
              icon: Icons.sync,
              title: 'Loading companies',
              message: 'Getting company records from Supabase.',
            )
          else if (widget.error != null)
            EmployeesStateMessage(
              icon: Icons.warning_amber_rounded,
              title: 'Could not load companies',
              message: widget.error!,
              actionLabel: 'Retry',
              onAction: widget.onRefresh,
            )
          else if (widget.companies.isEmpty)
            EmployeesStateMessage(
              icon: Icons.business_outlined,
              title: 'No companies found',
              message: 'No company records are available yet.',
              actionLabel: 'Refresh',
              onAction: widget.onRefresh,
            )
          else if (filtered.isEmpty)
            EmployeesStateMessage(
              icon: Icons.search_off_rounded,
              title: 'No matching companies',
              message: 'Try adjusting your search query.',
              actionLabel: 'Clear search',
              onAction: () {
                _searchController.clear();
                setState(() => _query = '');
              },
            )
          else
            ...List.generate(
              filtered.length,
              (index) => CompanyTableRow(
                company: filtered[index],
                onDelete: () => widget.onDeleteCompany(filtered[index]),
                onEdit: () => widget.onEditCompany(filtered[index]),
              ),
            ),
        ],
      ),
    );
  }
}

class CompanyTableHeader extends StatelessWidget {
  const CompanyTableHeader({super.key});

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
          Expanded(flex: 3, child: HeaderLabel('COMPANY')),
          Expanded(flex: 2, child: HeaderLabel('CONTACT NUMBER')),
          Expanded(flex: 3, child: HeaderLabel('ADDRESS')),
          Expanded(child: HeaderLabel('STATUS')),
          SizedBox(
            width: 80,
            child: Icon(Icons.tune, size: 16, color: Color(0xFF475569)),
          ),
        ],
      ),
    );
  }
}

class CompanyTableRow extends StatelessWidget {
  const CompanyTableRow({
    required this.company,
    required this.onDelete,
    required this.onEdit,
    super.key,
  });

  final CompanyPreview company;
  final VoidCallback onDelete;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 66,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        border: Border.all(color: HygColors.border),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: Row(
              children: [
                CompanyAvatar(company: company),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    company.name,
                    overflow: TextOverflow.ellipsis,
                    style: HygTypography.tablePrimary,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            flex: 2,
            child: BodyCell(
              company.contactNumber.trim().isNotEmpty
                  ? company.contactNumber
                  : '-',
            ),
          ),
          Expanded(
            flex: 3,
            child: BodyCell(
              company.address.trim().isNotEmpty ? company.address : '-',
            ),
          ),
          Expanded(child: StatusPill(status: company.status)),
          SizedBox(
            width: 80,
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Edit company',
                  onPressed: onEdit,
                  icon: const Icon(
                    Icons.edit,
                    color: Color(0xFF2563EB),
                    size: 18,
                  ),
                ),
                IconButton(
                  tooltip: 'Delete company',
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

class CompanyDeleteDialog extends StatelessWidget {
  const CompanyDeleteDialog({required this.company, super.key});

  final CompanyPreview company;

  @override
  Widget build(BuildContext context) {
    return Dialog(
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
                          'Delete company?',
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
                                text: 'Are you sure you want to delete ',
                              ),
                              TextSpan(
                                text: '"${company.name}"',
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
                        'Companies with employee assignments cannot be deleted.',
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
              const DeleteDialogBullet(
                'The company will be removed only if it is not in use.',
              ),
              const SizedBox(height: 7),
              const DeleteDialogBullet(
                'Existing employee profiles and history remain unchanged.',
              ),
              const SizedBox(height: 7),
              const DeleteDialogBullet(
                'You can create the company again later if needed.',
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
                        onPressed: () => Navigator.of(context).pop(false),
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
                        onPressed: () => Navigator.of(context).pop(true),
                        icon: const Icon(Icons.delete_outline, size: 16),
                        label: const Text(
                          'Delete Company',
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
    );
  }
}
