part of '../main.dart';

class EmployeesHeader extends StatelessWidget {
  const EmployeesHeader({
    this.onAddEmployee,
    this.onRefresh,
    this.isRefreshing = false,
    this.onExportEmployees,
    this.isExporting = false,
    super.key,
  });

  final VoidCallback? onAddEmployee;
  final VoidCallback? onRefresh;
  final bool isRefreshing;
  final VoidCallback? onExportEmployees;
  final bool isExporting;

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
            Icons.group_outlined,
            color: HygColors.goldStrong,
            size: 42,
          ),
          const SizedBox(width: 14),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Employees', style: HygTypography.pageTitle),
                SizedBox(height: 3),
                Text(
                  'Manage employee records and quickly find team members.',
                  style: HygTypography.body,
                ),
              ],
            ),
          ),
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
            const SizedBox(width: 12),
          ],
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(150, 44),
              foregroundColor: HygColors.ink,
              side: const BorderSide(color: HygColors.border),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: isExporting ? null : onExportEmployees,
            icon: isExporting
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.file_download_outlined, size: 18),
            label: Text(isExporting ? 'Exporting...' : 'Export Employees'),
          ),
          if (onAddEmployee != null) ...[
            const SizedBox(width: 12),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                minimumSize: const Size(136, 44),
                backgroundColor: HygColors.gold,
                foregroundColor: HygColors.ink,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: onAddEmployee,
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Add Employee'),
            ),
          ],
        ],
      ),
    );
  }
}

class EmployeeExportService {
  static String _dateTag(DateTime value) {
    return '${value.year}${value.month.toString().padLeft(2, '0')}${value.day.toString().padLeft(2, '0')}';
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
          outArchive.addFile(
            ArchiveFile(file.name, fixedBytes.length, fixedBytes),
          );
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

  static Future<void> exportToExcel({
    required BuildContext context,
    required List<EmployeePreview> employees,
  }) async {
    if (employees.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No employees found to export.'),
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }

    final excel = Excel.createExcel();
    final defaultSheet = excel.getDefaultSheet()!;
    const sheetName = 'Employees';
    excel.rename(defaultSheet, sheetName);
    final sheet = excel.sheets[sheetName]!;

    final headerStyle = CellStyle(
      bold: true,
      fontColorHex: ExcelColor.white,
      backgroundColorHex: ExcelColor.fromHexString('#071426'),
      fontFamily: 'Segoe UI',
      fontSize: 11,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final dataStyle = CellStyle(
      fontFamily: 'Segoe UI',
      fontSize: 10,
      fontColorHex: ExcelColor.fromHexString('#1E293B'),
      horizontalAlign: HorizontalAlign.Left,
      verticalAlign: VerticalAlign.Center,
    );
    final dataStyleStripe = CellStyle(
      fontFamily: 'Segoe UI',
      fontSize: 10,
      fontColorHex: ExcelColor.fromHexString('#1E293B'),
      backgroundColorHex: ExcelColor.fromHexString('#F8FAFC'),
      horizontalAlign: HorizontalAlign.Left,
      verticalAlign: VerticalAlign.Center,
    );
    final centerStyle = CellStyle(
      fontFamily: 'Segoe UI',
      fontSize: 10,
      fontColorHex: ExcelColor.fromHexString('#1E293B'),
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final centerStyleStripe = CellStyle(
      fontFamily: 'Segoe UI',
      fontSize: 10,
      fontColorHex: ExcelColor.fromHexString('#1E293B'),
      backgroundColorHex: ExcelColor.fromHexString('#F8FAFC'),
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );

    const headers = [
      'Employee No',
      'Full Name',
      'First Name',
      'Middle Name',
      'Last Name',
      'Suffix',
      'Company',
      'Department',
      'Position',
      'Employment Status',
      'Email',
      'Contact Number',
      'Date Hired',
      'Birth Date',
    ];

    final minColWidths = <double>[16, 26, 18, 18, 18, 10, 24, 22, 24, 18, 28, 18, 16, 16];
    final maxColLengths = List<int>.generate(headers.length, (c) => headers[c].length + 4);

    for (var c = 0; c < headers.length; c++) {
      excel.updateCell(
        sheetName,
        CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 0),
        TextCellValue(headers[c]),
        cellStyle: headerStyle,
      );
    }
    sheet.setRowHeight(0, 26);

    for (var r = 0; r < employees.length; r++) {
      final emp = employees[r];
      final isStripe = r.isOdd;
      final statusDisplay = emp.status.trim().isEmpty ? 'ACTIVE' : emp.status.trim().toUpperCase();
      final hiredDisplay = emp.rawHiredDate?.trim().isNotEmpty == true
          ? emp.rawHiredDate!.trim()
          : (emp.hired.trim().isNotEmpty ? emp.hired.trim() : '-');
      final birthDisplay = emp.rawBirthDate?.trim().isNotEmpty == true
          ? emp.rawBirthDate!.trim()
          : '-';

      final values = [
        emp.idNumber == 'None' ? '' : emp.idNumber,
        emp.name,
        emp.firstName ?? '',
        emp.middleName ?? '',
        emp.lastName ?? '',
        emp.suffix ?? '',
        emp.companyName.isEmpty ? emp.company : emp.companyName,
        emp.departmentName,
        emp.positionName,
        statusDisplay,
        emp.email ?? '',
        emp.phone ?? '',
        hiredDisplay,
        birthDisplay,
      ];

      for (var c = 0; c < values.length; c++) {
        final val = values[c];
        if (val.length + 4 > maxColLengths[c]) {
          maxColLengths[c] = val.length + 4;
        }

        final isCentered = c == 0 || c == 5 || c == 9 || c == 11 || c == 12 || c == 13;
        excel.updateCell(
          sheetName,
          CellIndex.indexByColumnRow(columnIndex: c, rowIndex: r + 1),
          TextCellValue(val),
          cellStyle: isCentered
              ? (isStripe ? centerStyleStripe : centerStyle)
              : (isStripe ? dataStyleStripe : dataStyle),
        );
      }
      sheet.setRowHeight(r + 1, 21);
    }

    for (var c = 0; c < headers.length; c++) {
      double width = maxColLengths[c].toDouble();
      if (width < minColWidths[c]) width = minColWidths[c];
      if (width > 45.0) width = 45.0;
      sheet.setColumnWidth(c, width);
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

    final fileBytes = Uint8List.fromList(_postProcessExcelBytes(encodedBytes));
    final defaultFileName = 'Employees_${_dateTag(DateTime.now())}.xlsx';
    final savePath = await FilePicker.saveFile(
      dialogTitle: 'Save Employees Excel file',
      fileName: defaultFileName,
      type: FileType.custom,
      allowedExtensions: ['xlsx'],
      bytes: fileBytes,
    );

    if (!context.mounted || savePath == null) return;

    try {
      if (!await File(savePath).exists()) {
        await File(savePath).writeAsBytes(fileBytes);
      }
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Exported ${employees.length} employees to: $savePath'),
          backgroundColor: const Color(0xFF166534),
          duration: const Duration(seconds: 8),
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
          content: Text('Failed to save file: $e'),
          backgroundColor: const Color(0xFFB91C1C),
          duration: const Duration(seconds: 3),
        ),
      );
    }
  }
}

class AddEmployeeProfileModal extends StatefulWidget {
  const AddEmployeeProfileModal({
    this.employee,
    this.readOnly = false,
    super.key,
  });

  final EmployeePreview? employee;
  final bool readOnly;

  @override
  State<AddEmployeeProfileModal> createState() =>
      _AddEmployeeProfileModalState();
}

class _AddEmployeeProfileModalState extends State<AddEmployeeProfileModal> {
  final _firstNameController = TextEditingController();
  final _middleNameController = TextEditingController();
  final _lastNameController = TextEditingController();
  final _suffixController = TextEditingController();
  final _idNumberController = TextEditingController();
  final _birthDateController = TextEditingController();
  final _ageController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _otherPhoneController = TextEditingController();
  final _zipCodeController = TextEditingController();
  final _socialMediaTypeController = TextEditingController();
  final _socialMediaDetailController = TextEditingController();
  final _presentAddressController = TextEditingController();
  final _permanentAddressController = TextEditingController();
  final _dateHiredController = TextEditingController();
  final _reasonOfInactivityController = TextEditingController();
  final _dateInactiveController = TextEditingController();
  final _religionController = TextEditingController();
  final _heightController = TextEditingController();
  final _heightCmController = TextEditingController();
  final _weightController = TextEditingController();
  final _weightKgController = TextEditingController();
  final _bmiController = TextEditingController();
  final _bmiClassificationController = TextEditingController();
  final _tinController = TextEditingController();
  final _sssController = TextEditingController();
  final _pagibigController = TextEditingController();
  final _philhealthController = TextEditingController();
  final _accountNoController = TextEditingController();
  final _emergencyContactController = TextEditingController();
  final _emergencyContactNoController = TextEditingController();
  final _elementarySchoolController = TextEditingController();
  final _elementaryYearController = TextEditingController();
  final _secondarySchoolController = TextEditingController();
  final _secondaryYearController = TextEditingController();
  final _collegeSchoolController = TextEditingController();
  final _collegeYearController = TextEditingController();
  final _collegeCourseController = TextEditingController();
  final _yearGraduatedController = TextEditingController();
  final _fatherNameController = TextEditingController();
  final _fatherOccupationController = TextEditingController();
  final _motherMaidenNameController = TextEditingController();
  final _motherOccupationController = TextEditingController();
  final _numberOfSiblingsController = TextEditingController();
  final _birthOrderController = TextEditingController();
  final _spouseNameController = TextEditingController();
  final _spouseOccupationController = TextEditingController();
  final _spouseContactController = TextEditingController();
  final _childrenNamesController = TextEditingController();
  final _childrenCountController = TextEditingController();
  late final List<TextEditingController> _childNameControllers;
  late final List<TextEditingController> _childBirthdayControllers;
  late final List<TextEditingController> _childAgeControllers;
  Uint8List? _photoBytes;
  String? _photoFileName;
  String? _existingPhotoUrl;
  String _gender = 'Select';
  String _civilStatus = 'Select';
  String _company = 'Select';
  String _department = 'Select';
  String _store = 'Select';
  String _position = 'Select';
  String _employeeType = 'Probationary';
  String _employmentStatus = 'pending';
  String _payrollClass = 'Rank and File';
  String _bankType = 'BDO';
  String _scheduleStart = '09:00 AM';
  String _scheduleEnd = '06:00 PM';
  String _dayOffDay = 'Sunday';
  static const _maxChildRows = 6;
  var _companyOptions = <String>[];
  var _departmentOptions = <String>[];
  var _stores = <StorePreview>[];
  var _additionalStores = <String>[];
  var _additionalRoleAssignments = <EmployeeRoleAssignment>[];
  String? _draftRoleCompany;
  String? _draftRoleDepartment;
  String? _draftRolePosition;
  var _positionOptions = <String>[];
  String? _companyLoadError;
  String? _departmentLoadError;
  String? _storeLoadError;
  String? _positionLoadError;
  bool _isLoadingCompanyOptions = true;
  bool _isLoadingDepartmentOptions = true;
  bool _isLoadingStoreOptions = true;
  bool _isLoadingPositionOptions = true;
  bool _isLoadingProfileDetails = false;
  String? _profileLoadError;
  bool _isSaving = false;
  bool _isSeedingBodyMetrics = false;
  String? _formError;

  static final List<String> _timeOptions = List<String>.generate(48, (index) {
    final hour24 = index ~/ 2;
    final minute = index.isEven ? 0 : 30;
    final period = hour24 >= 12 ? 'PM' : 'AM';
    final hour12Raw = hour24 % 12;
    final hour12 = hour12Raw == 0 ? 12 : hour12Raw;
    return '${hour12.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')} $period';
  });

  @override
  void initState() {
    super.initState();
    if (widget.employee != null) {
      _isLoadingProfileDetails = true;
    }
    _childNameControllers = List.generate(
      _maxChildRows,
      (_) => TextEditingController(),
    );
    _childBirthdayControllers = List.generate(
      _maxChildRows,
      (_) => TextEditingController(),
    );
    _childAgeControllers = List.generate(
      _maxChildRows,
      (_) => TextEditingController(),
    );
    _heightCmController.addListener(_syncBodyMetrics);
    _weightKgController.addListener(_syncBodyMetrics);
    _birthDateController.addListener(() {
      _updateAgeFromBirthDate(_birthDateController.text);
    });
    for (final controller in _childNameControllers) {
      controller.addListener(_syncChildrenFields);
    }
    for (var i = 0; i < _childBirthdayControllers.length; i += 1) {
      _childBirthdayControllers[i].addListener(() {
        _updateChildAge(i);
        _syncChildrenFields();
      });
    }
    _seedEmployeeFields();
    _seedBodyMetricFields();
    _seedChildFields();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) {
        return;
      }
      await Future.wait([
        _loadCompanyOptions(),
        _loadDepartmentOptions(),
        _loadStoreOptions(),
        _loadPositionOptions(),
        if (widget.employee != null) _loadEmployeeProfileForEdit(),
      ]);
    });
  }

  @override
  void dispose() {
    _firstNameController.dispose();
    _middleNameController.dispose();
    _lastNameController.dispose();
    _suffixController.dispose();
    _idNumberController.dispose();
    _birthDateController.dispose();
    _ageController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _otherPhoneController.dispose();
    _zipCodeController.dispose();
    _socialMediaTypeController.dispose();
    _socialMediaDetailController.dispose();
    _presentAddressController.dispose();
    _permanentAddressController.dispose();
    _dateHiredController.dispose();
    _religionController.dispose();
    _heightController.dispose();
    _heightCmController.dispose();
    _weightController.dispose();
    _weightKgController.dispose();
    _bmiController.dispose();
    _bmiClassificationController.dispose();
    _tinController.dispose();
    _sssController.dispose();
    _pagibigController.dispose();
    _philhealthController.dispose();
    _accountNoController.dispose();
    _emergencyContactController.dispose();
    _emergencyContactNoController.dispose();
    _elementarySchoolController.dispose();
    _elementaryYearController.dispose();
    _secondarySchoolController.dispose();
    _secondaryYearController.dispose();
    _collegeSchoolController.dispose();
    _collegeYearController.dispose();
    _collegeCourseController.dispose();
    _yearGraduatedController.dispose();
    _fatherNameController.dispose();
    _fatherOccupationController.dispose();
    _motherMaidenNameController.dispose();
    _motherOccupationController.dispose();
    _numberOfSiblingsController.dispose();
    _birthOrderController.dispose();
    _spouseNameController.dispose();
    _spouseOccupationController.dispose();
    _spouseContactController.dispose();
    _childrenNamesController.dispose();
    _childrenCountController.dispose();
    for (final controller in _childNameControllers) {
      controller.dispose();
    }
    for (final controller in _childBirthdayControllers) {
      controller.dispose();
    }
    for (final controller in _childAgeControllers) {
      controller.dispose();
    }
    super.dispose();
  }

  void _seedEmployeeFields() {
    final employee = widget.employee;
    if (employee == null) {
      return;
    }

    final hasStructuredName =
        (employee.firstName != null && employee.firstName!.trim().isNotEmpty) ||
        (employee.lastName != null && employee.lastName!.trim().isNotEmpty);

    if (hasStructuredName) {
      _firstNameController.text = employee.firstName ?? '';
      _middleNameController.text = employee.middleName ?? '';
      _lastNameController.text = employee.lastName ?? '';
      _suffixController.text = employee.suffix ?? '';
    } else {
      final nameParts = employee.name
          .trim()
          .split(RegExp(r'\s+'))
          .where((part) => part.isNotEmpty)
          .toList();
      if (nameParts.isNotEmpty) {
        _firstNameController.text = nameParts.first;
      }
      if (nameParts.length > 2) {
        _middleNameController.text = nameParts
            .sublist(1, nameParts.length - 1)
            .join(' ');
      }
      if (nameParts.length > 1) {
        _lastNameController.text = nameParts.last;
      }
    }

    _emailController.text = employee.email?.trim() ?? '';
    _phoneController.text = employee.phone?.trim() ?? '';
    _idNumberController.text = employee.idNumber == 'None'
        ? ''
        : employee.idNumber;
    _dateHiredController.text = _formatLoadedDate(employee.rawHiredDate) ??
        (employee.hired == '-' ? '' : employee.hired);
    _existingPhotoUrl = employee.photoUrl?.trim();
    _updateAgeFromBirthDate(_birthDateController.text);
    _updateEmployeeTypeFromDateHired(_dateHiredController.text);

    if (employee.companyName.trim().isNotEmpty && employee.companyName != '-') {
      _company = employee.companyName.trim();
    }
    if (employee.positionName.trim().isNotEmpty &&
        employee.positionName != '-') {
      _position = employee.positionName.trim();
    }
    if (employee.departmentName.trim().isNotEmpty &&
        employee.departmentName != '-') {
      _department = employee.departmentName.trim();
    }
    if (employee.status.trim().isNotEmpty) {
      _employmentStatus = employee.status.trim().toLowerCase();
    }
  }

  Future<void> _pickEmployeePhoto() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['jpg', 'jpeg', 'png'],
      allowMultiple: false,
      withData: true,
    );

    final file = result?.files.single;
    if (file == null) {
      return;
    }

    Uint8List? bytes = file.bytes;
    if (bytes == null && file.path != null) {
      bytes = await File(file.path!).readAsBytes();
    }
    if (bytes == null) {
      return;
    }

    setState(() {
      _photoBytes = bytes;
      _photoFileName = file.name;
      _existingPhotoUrl = null;
    });
  }

  Future<void> _loadEmployeeProfileForEdit() async {
    final employee = widget.employee;
    if (employee == null) {
      return;
    }

    setState(() {
      _isLoadingProfileDetails = true;
      _profileLoadError = null;
    });

    try {
      final details = await EmployeeDirectoryService.loadEmployeeProfile(
        employee.id,
      );
      if (!mounted) {
        return;
      }
      if (details != null) {
        _applyProfileDetails(details);
        setState(() {
          _isLoadingProfileDetails = false;
        });
      } else {
        setState(() {
          _isLoadingProfileDetails = false;
          _profileLoadError =
              'Could not load complete profile details from the database. Saving is disabled to protect existing records.';
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoadingProfileDetails = false;
        _profileLoadError =
            'Failed to load full profile details: $e. Saving is disabled to protect existing records.';
      });
    }
  }

  void _applyProfileDetails(EmployeeProfileDetails details) {
    setState(() {
      _firstNameController.text =
          details.firstName ?? _firstNameController.text;
      _middleNameController.text = details.middleName ?? '';
      _lastNameController.text = details.lastName ?? _lastNameController.text;
      _suffixController.text = details.suffix ?? '';
      if (details.idNumber != null && details.idNumber!.isNotEmpty) {
        _idNumberController.text =
            details.idNumber == 'None' ? '' : details.idNumber!;
      }
      _birthDateController.text = _formatLoadedDate(details.birthDate) ?? '';
      _emailController.text = details.email ?? '';
      _phoneController.text = details.phone ?? '';
      _otherPhoneController.text = details.otherPhone ?? '';
      _zipCodeController.text = details.zipCode ?? '';
      _socialMediaTypeController.text = details.socialMediaType ?? '';
      _socialMediaDetailController.text = details.socialMediaDetail ?? '';
      _presentAddressController.text = details.presentAddress ?? '';
      _permanentAddressController.text = details.permanentAddress ?? '';
      if (details.dateHired != null && details.dateHired!.trim().isNotEmpty) {
        _dateHiredController.text =
            _formatLoadedDate(details.dateHired) ?? _dateHiredController.text;
      }
      _reasonOfInactivityController.text = details.reasonOfInactivity ?? '';
      _dateInactiveController.text = details.dateInactive ?? '';
      if (_employmentStatus.toLowerCase() == 'inactive' &&
          _dateInactiveController.text.trim().isEmpty) {
        _dateInactiveController.text = _todayFormatted;
      }
      _religionController.text = details.religion ?? '';
      _heightController.text = details.height ?? '';
      _weightController.text = details.weight ?? '';
      _tinController.text = details.tin ?? '';
      _sssController.text = details.sss ?? '';
      _pagibigController.text = details.pagibig ?? '';
      _philhealthController.text = details.philhealth ?? '';
      _accountNoController.text = details.accountNo ?? '';
      _emergencyContactController.text = details.emergencyContact ?? '';
      _emergencyContactNoController.text = details.emergencyContactNo ?? '';
      _elementarySchoolController.text = details.elementarySchool ?? '';
      _elementaryYearController.text = details.elementaryYear ?? '';
      _secondarySchoolController.text = details.secondarySchool ?? '';
      _secondaryYearController.text = details.secondaryYear ?? '';
      _collegeSchoolController.text = details.collegeSchool ?? '';
      _collegeYearController.text = details.collegeYear ?? '';
      _collegeCourseController.text = details.collegeCourse ?? '';
      _yearGraduatedController.text = details.yearGraduated ?? '';
      _fatherNameController.text = details.fatherName ?? '';
      _fatherOccupationController.text = details.fatherOccupation ?? '';
      _motherMaidenNameController.text = details.motherMaidenName ?? '';
      _motherOccupationController.text = details.motherOccupation ?? '';
      _numberOfSiblingsController.text = details.numberOfSiblings ?? '';
      _birthOrderController.text = details.birthOrder ?? '';
      _spouseNameController.text = details.spouseName ?? '';
      _spouseOccupationController.text = details.spouseOccupation ?? '';
      _spouseContactController.text = details.spouseContact ?? '';
      _childrenNamesController.text = details.childrenNames ?? '';
      _childrenCountController.text = details.childrenCount ?? '';
      _seedBodyMetricFields();
      _seedChildFields();

      if (details.gender != null && details.gender!.isNotEmpty) {
        _gender = details.gender!;
      }
      if (details.civilStatus != null && details.civilStatus!.isNotEmpty) {
        _civilStatus = details.civilStatus!;
      }
      if (details.companyName != null && details.companyName!.isNotEmpty) {
        _company = _resolveLoadedOption(details.companyName!, _companyOptions);
      }
      if (details.departmentName != null &&
          details.departmentName!.isNotEmpty) {
        _department = _resolveLoadedOption(
          details.departmentName!,
          _departmentOptions,
        );
      }
      if (details.storeName != null && details.storeName!.isNotEmpty) {
        _store = _resolveLoadedOption(details.storeName!, _storeOptions);
      }
      _additionalStores = List<String>.from(details.additionalStores);
      _additionalRoleAssignments = List<EmployeeRoleAssignment>.from(
        details.additionalRoleAssignments,
      );
      if (details.positionName != null && details.positionName!.isNotEmpty) {
        _position = _resolveLoadedOption(
          details.positionName!,
          _positionOptions,
        );
      }
      if (details.employeeType != null && details.employeeType!.isNotEmpty) {
        _employeeType = details.employeeType!;
      }
      if (details.employmentStatus != null &&
          details.employmentStatus!.isNotEmpty) {
        _employmentStatus = details.employmentStatus!.toLowerCase();
      }
      if (details.payrollClass != null && details.payrollClass!.isNotEmpty) {
        _payrollClass = details.payrollClass!;
      }
      if (details.bankType != null && details.bankType!.isNotEmpty) {
        _bankType = details.bankType!;
      }
      if (details.dayOffDay != null && details.dayOffDay!.isNotEmpty) {
        _dayOffDay = details.dayOffDay!;
      }
      if (details.schedule != null && details.schedule!.isNotEmpty) {
        final parsed = _parseScheduleRange(details.schedule!);
        _scheduleStart = parsed.$1;
        _scheduleEnd = parsed.$2;
      }
    });

    _updateAgeFromBirthDate(_birthDateController.text);
    _updateEmployeeTypeFromDateHired(_dateHiredController.text);
  }

  void _updateAgeFromBirthDate(String dateText) {
    final parsed = _parseDate(dateText, required: false);
    if (parsed == null) {
      _ageController.text = '';
      return;
    }
    final birthDate = DateTime.tryParse(parsed);
    if (birthDate == null) {
      _ageController.text = '';
      return;
    }
    final now = DateTime.now();
    var age = now.year - birthDate.year;
    final hasBirthdayPassed =
        now.month > birthDate.month ||
        (now.month == birthDate.month && now.day >= birthDate.day);
    if (!hasBirthdayPassed) {
      age -= 1;
    }
    _ageController.text = age < 0 ? '' : age.toString();
  }

  void _updateEmployeeTypeFromDateHired(String dateText) {
    final currentType = _employeeType.trim().toLowerCase();
    if (currentType != 'probationary' && currentType != 'trainee') return;

    final parsed = _parseDate(dateText, required: false);
    if (parsed == null) return;
    final hiredDate = DateTime.tryParse(parsed);
    if (hiredDate == null) return;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    // 6 months anniversary
    final totalMonths6 = hiredDate.month + 6;
    final targetYear6 = hiredDate.year + (totalMonths6 - 1) ~/ 12;
    final targetMonth6 = ((totalMonths6 - 1) % 12) + 1;
    final daysInTargetMonth6 = DateTime(targetYear6, targetMonth6 + 1, 0).day;
    final targetDay6 =
        hiredDate.day > daysInTargetMonth6 ? daysInTargetMonth6 : hiredDate.day;
    final sixMonthsAnniversary = DateTime(
      targetYear6,
      targetMonth6,
      targetDay6,
    );

    // 1 month anniversary
    final totalMonths1 = hiredDate.month + 1;
    final targetYear1 = hiredDate.year + (totalMonths1 - 1) ~/ 12;
    final targetMonth1 = ((totalMonths1 - 1) % 12) + 1;
    final daysInTargetMonth1 = DateTime(targetYear1, targetMonth1 + 1, 0).day;
    final targetDay1 =
        hiredDate.day > daysInTargetMonth1 ? daysInTargetMonth1 : hiredDate.day;
    final oneMonthAnniversary = DateTime(
      targetYear1,
      targetMonth1,
      targetDay1,
    );

    if (!today.isBefore(sixMonthsAnniversary)) {
      setState(() {
        _employeeType = 'Regular';
      });
    } else if (currentType == 'trainee' &&
        !today.isBefore(oneMonthAnniversary)) {
      setState(() {
        _employeeType = 'Probationary';
      });
    }
  }

  String get _todayFormatted {
    final now = DateTime.now();
    return '${now.month.toString().padLeft(2, '0')}/${now.day.toString().padLeft(2, '0')}/${now.year}';
  }

  Future<void> _selectDateField(
    TextEditingController controller, {
    DateTime? firstDate,
    DateTime? lastDate,
    VoidCallback? onDateSelected,
  }) async {
    DateTime initialDate = DateTime.now();
    final currentText = controller.text.trim();
    final parsedStr = _parseDate(currentText, required: false);
    if (parsedStr != null) {
      final parsedDate = DateTime.tryParse(parsedStr);
      if (parsedDate != null) {
        initialDate = parsedDate;
      }
    }

    final minDate = firstDate ?? DateTime(1900);
    final maxDate = lastDate ?? DateTime(2100);

    if (initialDate.isBefore(minDate)) initialDate = minDate;
    if (initialDate.isAfter(maxDate)) initialDate = maxDate;

    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: minDate,
      lastDate: maxDate,
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: HygColors.goldStrong,
              onPrimary: HygColors.ink,
              surface: Colors.white,
              onSurface: HygColors.ink,
            ),
            dialogBackgroundColor: Colors.white,
          ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      final formatted =
          '${picked.month.toString().padLeft(2, '0')}/${picked.day.toString().padLeft(2, '0')}/${picked.year}';
      controller.text = formatted;
      onDateSelected?.call();
    }
  }

  void _seedBodyMetricFields() {
    _isSeedingBodyMetrics = true;
    try {
      final height = _parseHeightCm(_heightController.text);
      final weight = _parseWeightKg(_weightController.text);
      _heightCmController.text = height;
      _weightKgController.text = weight;
    } finally {
      _isSeedingBodyMetrics = false;
    }
    _syncBodyMetrics();
  }

  void _syncBodyMetrics() {
    if (_isSeedingBodyMetrics) {
      return;
    }
    final heightCm = double.tryParse(_heightCmController.text.trim()) ?? 0;
    final weightKg = double.tryParse(_weightKgController.text.trim()) ?? 0;
    _heightController.text = heightCm > 0
        ? '${heightCm.toStringAsFixed(heightCm.truncateToDouble() == heightCm ? 0 : 1)} cm'
        : '';
    _weightController.text = weightKg > 0
        ? '${weightKg.toStringAsFixed(weightKg.truncateToDouble() == weightKg ? 0 : 1)} kg'
        : '';
    if (heightCm <= 0 || weightKg <= 0) {
      _bmiController.text = '';
      _bmiClassificationController.text = '';
      return;
    }
    final meters = heightCm / 100;
    final bmi = weightKg / (meters * meters);
    _bmiController.text = bmi.toStringAsFixed(1);
    _bmiClassificationController.text = _bmiClassification(bmi);
  }

  void _seedChildFields() {
    final children = _parseChildren(_childrenNamesController.text);
    for (var i = 0; i < _maxChildRows; i += 1) {
      _childNameControllers[i].text = i < children.length ? children[i].$1 : '';
      _childBirthdayControllers[i].text = i < children.length
          ? children[i].$2
          : '';
      _updateChildAge(i);
    }
    _syncChildrenFields();
  }

  void _updateChildAge(int index) {
    final parsed = _parseDate(
      _childBirthdayControllers[index].text,
      required: false,
    );
    if (parsed == null) {
      _childAgeControllers[index].text = '';
      return;
    }
    final date = DateTime.tryParse(parsed);
    if (date == null) {
      _childAgeControllers[index].text = '';
      return;
    }
    final now = DateTime.now();
    var age = now.year - date.year;
    final passed =
        now.month > date.month ||
        (now.month == date.month && now.day >= date.day);
    if (!passed) age -= 1;
    _childAgeControllers[index].text = age < 0 ? '' : age.toString();
  }

  void _syncChildrenFields() {
    final lines = <String>[];
    for (var i = 0; i < _maxChildRows; i += 1) {
      final name = _childNameControllers[i].text.trim();
      final birthday = _childBirthdayControllers[i].text.trim();
      final age = _childAgeControllers[i].text.trim();
      if (name.isEmpty && birthday.isEmpty) continue;
      lines.add('$name | $birthday | Age $age'.trim());
    }
    _childrenNamesController.text = lines.join('\n');
    _childrenCountController.text = lines.length.toString();
  }

  String _parseHeightCm(String value) {
    final lower = value.toLowerCase();
    final cmMatch = RegExp(
      r'(\d+(?:\.\d+)?)\s*(?:cm|centimeter|centimeters)',
    ).firstMatch(lower);
    if (cmMatch != null) {
      final heightCm = double.tryParse(cmMatch.group(1) ?? '') ?? 0;
      return heightCm > 0
          ? heightCm.toStringAsFixed(
              heightCm.truncateToDouble() == heightCm ? 0 : 1,
            )
          : '';
    }
    final feetMatch = RegExp(
      r"(\d+(?:\.\d+)?)\s*(?:ft|feet|'|f)",
    ).firstMatch(lower);
    final inchMatch = RegExp(
      r'(\d+(?:\.\d+)?)\s*(?:in|inch|inches|")',
    ).firstMatch(lower);
    if (feetMatch != null || inchMatch != null) {
      final feet = double.tryParse(feetMatch?.group(1) ?? '') ?? 0;
      final inches = double.tryParse(inchMatch?.group(1) ?? '') ?? 0;
      final totalInches = (feet * 12) + inches;
      final heightCm = totalInches * 2.54;
      return heightCm > 0
          ? heightCm.toStringAsFixed(
              heightCm.truncateToDouble() == heightCm ? 0 : 1,
            )
          : '';
    }
    final numeric = double.tryParse(lower.replaceAll(RegExp(r'[^0-9.]'), ''));
    if (numeric == null || numeric <= 0) return '';
    return numeric.toStringAsFixed(
      numeric.truncateToDouble() == numeric ? 0 : 1,
    );
  }

  String _parseWeightKg(String value) {
    final numeric = double.tryParse(value.replaceAll(RegExp(r'[^0-9.]'), ''));
    if (numeric == null || numeric <= 0) return '';
    return numeric.toStringAsFixed(
      numeric.truncateToDouble() == numeric ? 0 : 1,
    );
  }

  List<(String, String)> _parseChildren(String value) {
    return value
        .split(RegExp(r'[\n,;]+'))
        .map((line) {
          final parts = line.split('|').map((part) => part.trim()).toList();
          if (parts.isEmpty || parts.first.isEmpty) return null;
          final birthday = parts.length > 1 ? parts[1] : '';
          return (parts.first, birthday);
        })
        .whereType<(String, String)>()
        .take(_maxChildRows)
        .toList();
  }

  String _bmiClassification(double bmi) {
    if (bmi < 18.5) return 'Underweight';
    if (bmi < 25) return 'Normal';
    if (bmi < 30) return 'Overweight';
    return 'Obese';
  }

  Future<void> _loadCompanyOptions() async {
    setState(() {
      _isLoadingCompanyOptions = true;
      _companyLoadError = null;
    });

    try {
      final companies = await CompanyDirectoryService.loadCompanies();
      if (!mounted) return;

      final activeNames =
          companies
              .where((company) => company.status.toLowerCase() == 'active')
              .map((company) => company.name.trim())
              .where((name) => name.isNotEmpty)
              .toSet()
              .toList()
            ..sort();

      final names = activeNames.isNotEmpty
          ? activeNames
          : (companies
              .map((company) => company.name.trim())
              .where((name) => name.isNotEmpty)
              .toSet()
              .toList()
            ..sort());

      setState(() {
        _companyOptions = names;
        if (names.length == 1 && (_company == 'Select' || _company.isEmpty)) {
          _company = names.first;
        } else {
          _company = _resolveLoadedOption(_company, names);
        }
        _isLoadingCompanyOptions = false;
        if (names.isEmpty) {
          _companyLoadError = 'No companies found or assigned to your HR account.';
        }
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _companyLoadError = error.toString().replaceFirst('Exception: ', '');
        _isLoadingCompanyOptions = false;
      });
    }
  }

  Future<void> _loadDepartmentOptions() async {
    setState(() {
      _isLoadingDepartmentOptions = true;
      _departmentLoadError = null;
    });

    try {
      final departments = await DepartmentDirectoryService.loadDepartments();
      if (!mounted) return;

      final names =
          departments
              .map((department) => department.name.trim())
              .where((name) => name.isNotEmpty)
              .toSet()
              .toList()
            ..sort();

      setState(() {
        _departmentOptions = names;
        _department = _resolveLoadedOption(_department, names);
        _isLoadingDepartmentOptions = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _departmentLoadError = error.toString().replaceFirst('Exception: ', '');
        _isLoadingDepartmentOptions = false;
      });
    }
  }

  Future<void> _loadPositionOptions() async {
    setState(() {
      _isLoadingPositionOptions = true;
      _positionLoadError = null;
    });

    try {
      final positions = await PositionDirectoryService.loadPositions();
      if (!mounted) return;

      final names =
          positions
              .map((position) => position.name.trim())
              .where((name) => name.isNotEmpty)
              .toSet()
              .toList()
            ..sort();

      setState(() {
        _positionOptions = names;
        _position = _resolveLoadedOption(_position, names);
        _isLoadingPositionOptions = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _positionLoadError = error.toString().replaceFirst('Exception: ', '');
        _isLoadingPositionOptions = false;
      });
    }
  }

  Future<void> _loadStoreOptions() async {
    setState(() {
      _isLoadingStoreOptions = true;
      _storeLoadError = null;
    });
    try {
      final stores = await StoreDirectoryService.loadStores();
      if (!mounted) return;
      setState(() {
        _stores = stores;
        _store = _resolveLoadedOption(_store, _storeOptions);
        _isLoadingStoreOptions = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _storeLoadError = error.toString().replaceFirst('Exception: ', '');
        _isLoadingStoreOptions = false;
      });
    }
  }

  List<String> get _storeOptions {
    final allNames =
        _stores
            .map((store) => store.name.trim())
            .where((name) => name.isNotEmpty)
            .toSet()
            .toList()
          ..sort();

    if (_company == 'Select') {
      return ['Select', ...allNames];
    }

    final matchingNames =
        _stores
            .where(
              (store) =>
                  _normalizeOption(store.companyName) ==
                  _normalizeOption(_company),
            )
            .map((store) => store.name.trim())
            .where((name) => name.isNotEmpty)
            .toSet()
            .toList()
          ..sort();

    final names = matchingNames.isNotEmpty ? matchingNames : allNames;
    return ['Select', ...names];
  }

  void _selectCompany(String value) {
    setState(() {
      _company = value;
      if (!_storeOptions.any(
        (store) => _normalizeOption(store) == _normalizeOption(_store),
      )) {
        _store = 'Select';
      }
      _additionalStores.removeWhere(
        (s) => !_storeOptions.any((opt) => _normalizeOption(opt) == _normalizeOption(s)),
      );
    });
  }

  void _selectStore(String value) {
    setState(() {
      _store = value;
      _additionalStores.removeWhere(
        (s) => _normalizeOption(s) == _normalizeOption(value),
      );
      if (_company == 'Select' && value != 'Select') {
        for (final store in _stores) {
          if (_normalizeOption(store.name) == _normalizeOption(value)) {
            if (store.companyName.trim().isNotEmpty) {
              final matchingCompany = _companyOptions.firstWhere(
                (c) =>
                    _normalizeOption(c) == _normalizeOption(store.companyName),
                orElse: () => '',
              );
              if (matchingCompany.isNotEmpty) {
                _company = matchingCompany;
              }
            }
            break;
          }
        }
      }
    });
  }

  bool get _isOperationsDepartment {
    return _normalizeOption(_department) == _normalizeOption('Operations');
  }

  List<String> get _availableAdditionalStoreOptions {
    final normalizedPrimary = _normalizeOption(_store);
    final normalizedAdditional = _additionalStores.map(_normalizeOption).toSet();
    final seen = <String>{};
    final options = <String>[];
    for (final name in _storeOptions) {
      final norm = _normalizeOption(name);
      if (norm.isNotEmpty &&
          norm != _normalizeOption('Select') &&
          norm != _normalizeOption('N/A') &&
          norm != normalizedPrimary &&
          !normalizedAdditional.contains(norm) &&
          seen.add(norm)) {
        options.add(name);
      }
    }
    return options;
  }

  String _resolveLoadedOption(String currentValue, List<String> options) {
    final normalizedCurrent = _normalizeOption(currentValue);
    if (normalizedCurrent.isEmpty ||
        normalizedCurrent == _normalizeOption('Select')) {
      if (options.length == 1) {
        return options.first;
      }
      return 'Select';
    }

    for (final option in options) {
      if (_normalizeOption(option) == normalizedCurrent) {
        return option;
      }
    }

    return currentValue;
  }

  String _normalizeOption(String value) {
    return value.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();
  }

  Future<void> _saveEmployee() async {
    if (_isLoadingProfileDetails) {
      setState(() => _formError = 'Please wait for employee details to finish loading.');
      return;
    }
    if (_profileLoadError != null) {
      setState(() => _formError = 'Cannot save because employee profile details failed to load. Please click Retry.');
      return;
    }

    final payload = _employeePayload();
    if (payload == null) {
      return;
    }

    if (widget.employee != null) {
      final confirmed = await _confirmEmployeeUpdate();
      if (confirmed != true) {
        return;
      }
    }

    setState(() {
      _isSaving = true;
      _formError = null;
    });

    try {
      String? employeeId;
      if (widget.employee == null) {
        final createdId = await EmployeeDirectoryService.createEmployee(
          payload,
        );
        employeeId = createdId.trim();
      } else {
        await EmployeeDirectoryService.updateEmployee(
          id: widget.employee!.id,
          payload: payload,
        );
        employeeId = widget.employee!.id;
      }

      if (_photoBytes != null && _looksLikeUuid(employeeId)) {
        final uploadedPhotoUrl =
            await EmployeeDirectoryService.uploadEmployeePhoto(
              employeeId: employeeId,
              bytes: _photoBytes!,
              fileName: _photoFileName ?? 'employee_photo.jpg',
            );
        await EmployeeDirectoryService.setEmployeePhotoUrl(
          employeeId: employeeId,
          photoUrl: uploadedPhotoUrl,
        );
      }

      if (!mounted) {
        return;
      }
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _formError = _employeeSaveErrorMessage(error);
        _isSaving = false;
      });
    }
  }

  String _employeeSaveErrorMessage(Object error) {
    final message = error.toString().replaceFirst('Exception: ', '');

    if (error is StorageException ||
        message.contains('StorageException') ||
        message.contains('Bucket not found') ||
        message.contains('bucket')) {
      return 'Only employees can update or upload profile picture.';
    }

    if (message.contains('hr_set_employee_status')) {
      return 'Employee status update function is missing. Apply migration 0158_hr_employee_status_update_fix.sql, then retry.';
    }

    if (message.contains('create_employee_profile_with_store') ||
        message.contains('create_employee_profile')) {
      return 'Employee create function is missing or outdated. Apply the latest employee profile migrations, then retry.';
    }

    if (message.contains('hr_update_employee_profile')) {
      return 'Employee update function is outdated. Apply migration 0158_hr_employee_status_update_fix.sql, then retry.';
    }

    if (message.contains('time_schedule') || message.contains('day_off')) {
      return 'Employee profile schedule/day-off columns are missing. Apply migration 0060_fix_employee_profile_schedule_columns.sql, then retry.';
    }

    if (message.contains('PGRST202')) {
      return 'A required Supabase RPC function is missing or outdated. Apply migration 0158_hr_employee_status_update_fix.sql, then retry.';
    }

    return message;
  }

  bool _looksLikeUuid(String value) {
    return RegExp(
      r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
    ).hasMatch(value.trim());
  }

  Future<bool?> _confirmEmployeeUpdate() {
    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: const Text('Update employee?'),
        content: Text(
          'Are you sure you want to update ${_firstNameController.text.trim()} ${_lastNameController.text.trim()}?',
          style: HygTypography.tableBody,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: HygColors.gold,
              foregroundColor: HygColors.ink,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Yes, Update'),
          ),
        ],
      ),
    );
  }

  EmployeeProfilePayload? _employeePayload() {
    _syncBodyMetrics();
    _syncChildrenFields();
    final isEditing = widget.employee != null;
    final firstName = _firstNameController.text.trim();
    final lastName = _lastNameController.text.trim();
    final phone = _phoneController.text.trim();
    final dateHired = _parseDate(
      _dateHiredController.text,
      required: !isEditing,
    );
    final birthDate = _parseDate(_birthDateController.text, required: false);

    if (firstName.isEmpty || lastName.isEmpty) {
      setState(() => _formError = 'First name and last name are required.');
      return null;
    }
    if (!isEditing && phone.isEmpty) {
      setState(() => _formError = 'Phone number is required.');
      return null;
    }
    if (!isEditing &&
        (_company == 'Select' ||
            _department == 'Select' ||
            _store == 'Select' ||
            _position == 'Select')) {
      setState(
        () => _formError =
            'Company, department, store, and position are required.',
      );
      return null;
    }
    if (!isEditing && dateHired == null) {
      setState(() => _formError = 'Date hired must be a valid date.');
      return null;
    }

    return EmployeeProfilePayload(
      firstName: firstName,
      middleName: _middleNameController.text.trim(),
      lastName: lastName,
      suffix: _suffixController.text.trim(),
      birthDate: birthDate,
      gender: _selectedValue(_gender),
      civilStatus: _selectedValue(_civilStatus),
      phone: phone.isEmpty ? null : phone,
      email: _emailController.text.trim(),
      company: _selectedValue(_company),
      department: _selectedValue(_department),
      store: _selectedValue(_store),
      additionalStores: _isOperationsDepartment ? _additionalStores : const [],
      additionalRoleAssignments: _effectiveAdditionalRoleAssignments(),
      position: _selectedValue(_position),
      dateHired: dateHired,
      employeeType: _employeeType,
      employmentStatus: _employmentStatus,
      schedule: '$_scheduleStart - $_scheduleEnd',
      dayOffDay: _dayOffDay,
      reasonOfInactivity: _reasonOfInactivityController.text.trim(),
      dateInactive: _dateInactiveController.text.trim(),
      payrollClass: _payrollClass,
      tin: _tinController.text.trim(),
      sss: _sssController.text.trim(),
      pagibig: _pagibigController.text.trim(),
      philhealth: _philhealthController.text.trim(),
      bankType: _bankType,
      accountNo: _accountNoController.text.trim(),
      presentAddress: _presentAddressController.text.trim(),
      emergencyContact: _emergencyContactController.text.trim(),
      emergencyContactNo: _emergencyContactNoController.text.trim(),
      zipCode: _zipCodeController.text.trim(),
      socialMediaType: _socialMediaTypeController.text.trim(),
      socialMediaDetail: _socialMediaDetailController.text.trim(),
      otherPhone: _otherPhoneController.text.trim(),
      permanentAddress: _permanentAddressController.text.trim(),
      religion: _religionController.text.trim(),
      height: _heightController.text.trim(),
      weight: _weightController.text.trim(),
      elementarySchool: _elementarySchoolController.text.trim(),
      elementaryYear: _elementaryYearController.text.trim(),
      secondarySchool: _secondarySchoolController.text.trim(),
      secondaryYear: _secondaryYearController.text.trim(),
      collegeSchool: _collegeSchoolController.text.trim(),
      collegeYear: _collegeYearController.text.trim(),
      collegeCourse: _collegeCourseController.text.trim(),
      yearGraduated: _yearGraduatedController.text.trim(),
      fatherName: _fatherNameController.text.trim(),
      fatherOccupation: _fatherOccupationController.text.trim(),
      motherMaidenName: _motherMaidenNameController.text.trim(),
      motherOccupation: _motherOccupationController.text.trim(),
      numberOfSiblings: _numberOfSiblingsController.text.trim(),
      birthOrder: _birthOrderController.text.trim(),
      spouseName: _spouseNameController.text.trim(),
      spouseOccupation: _spouseOccupationController.text.trim(),
      spouseContact: _spouseContactController.text.trim(),
      childrenNames: _childrenNamesController.text.trim(),
      childrenCount: _childrenCountController.text.trim(),
    );
  }

  String? _selectedValue(String value) {
    return value == 'Select' ? null : value;
  }

  String? _formatLoadedDate(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final trimmed = raw.trim();
    final parsed = DateTime.tryParse(trimmed);
    if (parsed != null) {
      return '${parsed.month.toString().padLeft(2, '0')}/${parsed.day.toString().padLeft(2, '0')}/${parsed.year}';
    }
    return trimmed;
  }

  String? _parseDate(String value, {bool required = true}) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      return required ? null : null;
    }

    final directDate = DateTime.tryParse(trimmed);
    if (directDate != null) {
      return _dateOnly(directDate);
    }

    final slashParts = trimmed.split('/');
    if (slashParts.length == 3) {
      final month = int.tryParse(slashParts[0]);
      final day = int.tryParse(slashParts[1]);
      final year = int.tryParse(slashParts[2]);
      if (month != null && day != null && year != null) {
        final parsed = DateTime.tryParse(
          '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}',
        );
        if (parsed != null &&
            parsed.month == month &&
            parsed.day == day &&
            parsed.year == year) {
          return _dateOnly(parsed);
        }
      }
    }

    return null;
  }

  String _dateOnly(DateTime date) {
    return '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  }

  (String, String) _parseScheduleRange(String value) {
    final normalized = value.trim();
    if (normalized.isEmpty) {
      return (_scheduleStart, _scheduleEnd);
    }

    final parts = normalized.split('-');
    if (parts.length < 2) {
      return (_scheduleStart, _scheduleEnd);
    }

    final start = parts.first.trim().toUpperCase();
    final end = parts.sublist(1).join('-').trim().toUpperCase();
    final startOption = _timeOptions.firstWhere(
      (option) => option.toUpperCase() == start,
      orElse: () => _scheduleStart,
    );
    final endOption = _timeOptions.firstWhere(
      (option) => option.toUpperCase() == end,
      orElse: () => _scheduleEnd,
    );
    return (startOption, endOption);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: HygColors.background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleSpacing: 0,
        leading: IconButton(
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.close, color: HygColors.ink),
        ),
        title: Text(
          widget.readOnly
              ? 'Employee Details'
              : widget.employee == null
              ? 'Add Employee'
              : 'Edit Employee',
          style: HygTypography.pageTitle,
        ),
        actions: [
          if (widget.readOnly)
            OutlinedButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Close'),
            )
          else ...[
            OutlinedButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
            const SizedBox(width: 10),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: HygColors.gold,
                foregroundColor: HygColors.ink,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: (_isSaving || _isLoadingProfileDetails || _profileLoadError != null)
                  ? null
                  : _saveEmployee,
              icon: (_isSaving || _isLoadingProfileDetails)
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save_outlined, size: 18),
              label: Text(
                _isSaving
                    ? 'Saving...'
                    : _isLoadingProfileDetails
                    ? 'Loading Profile...'
                    : widget.employee == null
                    ? 'Save Employee'
                    : 'Update Employee',
              ),
            ),
          ],
          const SizedBox(width: 18),
        ],
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: HygColors.border),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
        child: IgnorePointer(
          ignoring: widget.readOnly,
          child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1500),
            child: Column(
              children: [
                if (_formError != null) ...[
                  FormErrorBanner(message: _formError!),
                  const FormSectionGap(),
                ],
                if (_profileLoadError != null) ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF2F2),
                      border: Border.all(color: const Color(0xFFF87171)),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.warning_amber_rounded, color: Color(0xFFDC2626), size: 20),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _profileLoadError!,
                            style: HygTypography.body.copyWith(color: const Color(0xFFB91C1C), fontSize: 13),
                          ),
                        ),
                        TextButton.icon(
                          onPressed: _loadEmployeeProfileForEdit,
                          icon: const Icon(Icons.refresh, size: 16),
                          label: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                  const FormSectionGap(),
                ] else if (_isLoadingProfileDetails) ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEFF6FF),
                      border: Border.all(color: const Color(0xFF93C5FD)),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          'Loading complete employee profile from database...',
                          style: HygTypography.body.copyWith(color: const Color(0xFF1D4ED8), fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                  const FormSectionGap(),
                ],
                ProfileFormSection(
                  title: 'Personal Information',
                  icon: Icons.person_outline,
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final isCompact = constraints.maxWidth < 900;
                      final fields = ModalFieldGrid(
                        children: [
                          ModalTextField(
                            label: 'First Name',
                            required: true,
                            controller: _firstNameController,
                          ),
                          ModalTextField(
                            label: 'Middle Name',
                            controller: _middleNameController,
                          ),
                          ModalTextField(
                            label: 'Last Name',
                            required: true,
                            controller: _lastNameController,
                          ),
                          ModalTextField(
                            label: 'Suffix',
                            hint: 'E.G. JR, SR',
                            controller: _suffixController,
                          ),
                          ModalTextField(
                            label: 'Birth Date',
                            required: true,
                            hint: 'mm/dd/yyyy',
                            trailingIcon: Icons.calendar_today,
                            controller: _birthDateController,
                            onTap: () => _selectDateField(
                              _birthDateController,
                              lastDate: DateTime.now(),
                              onDateSelected: () {
                                _updateAgeFromBirthDate(
                                  _birthDateController.text,
                                );
                              },
                            ),
                          ),
                          ModalTextField(
                            label: 'Age',
                            hint: 'Auto',
                            controller: _ageController,
                          ),
                          ModalSelectField(
                            label: 'Gender',
                            required: true,
                            value: _gender,
                            options: const [
                              'Select',
                              'Male',
                              'Female',
                              'Other',
                            ],
                            onChanged: (value) =>
                                setState(() => _gender = value),
                          ),
                          ModalSelectField(
                            label: 'Civil Status',
                            required: true,
                            value: _civilStatus,
                            options: const [
                              'Select',
                              'Single',
                              'Married',
                              'Separated',
                              'Widowed',
                            ],
                            onChanged: (value) =>
                                setState(() => _civilStatus = value),
                          ),
                          ModalTextField(
                            label: 'Religion',
                            hint: 'e.g. Catholic',
                            controller: _religionController,
                          ),
                          ModalTextField(
                            label: 'Height CM',
                            controller: _heightCmController,
                          ),
                          ModalTextField(
                            label: 'Weight KG',
                            controller: _weightKgController,
                          ),
                          ModalTextField(
                            label: 'BMI',
                            hint: 'Auto',
                            controller: _bmiController,
                            readOnly: true,
                          ),
                          ModalTextField(
                            label: 'BMI Classification',
                            hint: 'Auto',
                            controller: _bmiClassificationController,
                            readOnly: true,
                          ),
                          ModalTextField(
                            label: 'ID Number',
                            controller: _idNumberController,
                            readOnly: true,
                          ),
                        ],
                      );

                      if (isCompact) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            PhotoUploadBox(
                              photoBytes: _photoBytes,
                              existingPhotoUrl: _existingPhotoUrl,
                              selectedFileName: _photoFileName,
                              onPickPhoto: _pickEmployeePhoto,
                            ),
                            const SizedBox(height: 18),
                            fields,
                          ],
                        );
                      }

                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          PhotoUploadBox(
                            photoBytes: _photoBytes,
                            existingPhotoUrl: _existingPhotoUrl,
                            selectedFileName: _photoFileName,
                            onPickPhoto: _pickEmployeePhoto,
                          ),
                          const SizedBox(width: 22),
                          Expanded(child: fields),
                        ],
                      );
                    },
                  ),
                ),
                const FormSectionGap(),
                ProfileFormSection(
                  title: 'Contact & Address',
                  icon: Icons.contact_mail_outlined,
                  child: Column(
                    children: [
                      ModalFieldGrid(
                        columns: 3,
                        children: [
                          ModalTextField(
                            label: 'Email Address',
                            required: true,
                            hint: 'employee@company.com',
                            controller: _emailController,
                          ),
                          ModalTextField(
                            label: 'Phone Number',
                            required: true,
                            hint: '+63 900 000 0000',
                            controller: _phoneController,
                          ),
                          ModalTextField(
                            label: 'Other Phone No.',
                            hint: '+63 900 000 0000',
                            controller: _otherPhoneController,
                          ),
                          ModalTextField(
                            label: 'Zip Code',
                            controller: _zipCodeController,
                          ),
                          ModalTextField(
                            label: 'Social Media Type',
                            hint: 'Facebook, Instagram, LinkedIn',
                            controller: _socialMediaTypeController,
                          ),
                          ModalTextField(
                            label: 'Social Media Detail',
                            hint: 'Profile link or username',
                            controller: _socialMediaDetailController,
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      ModalFieldGrid(
                        columns: 2,
                        children: [
                          ModalTextField(
                            label: 'Present Address',
                            required: true,
                            maxLines: 3,
                            controller: _presentAddressController,
                          ),
                          ModalTextField(
                            label: 'Permanent Address',
                            maxLines: 3,
                            controller: _permanentAddressController,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const FormSectionGap(),
                ProfileFormSection(
                  title: 'Employment Details',
                  icon: Icons.badge_outlined,
                  highlight:
                      widget.employee != null &&
                      _employmentStatus.toLowerCase() == 'pending',
                  highlightColor: const Color(0xFFDC2626),
                  highlightBackground: const Color(0xFFFEF2F2),
                  child: Column(
                    children: [
                      if (widget.employee != null &&
                          _employmentStatus.toLowerCase() == 'pending') ...[
                        Container(
                          width: double.infinity,
                          margin: const EdgeInsets.only(bottom: 14),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFEE2E2),
                            border: Border.all(color: const Color(0xFFEF4444)),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            'HR review section: verify and update employment status before finalizing profile details.',
                            style: HygTypography.tableBody.copyWith(
                              color: const Color(0xFF991B1B),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                      ModalFieldGrid(
                        columns: 4,
                        children: [
                          ModalSelectField(
                            label: 'Company',
                            required: true,
                            value: _company,
                            options: ['Select', ..._companyOptions],
                            supportingText: _isLoadingCompanyOptions
                                ? 'Loading companies from database...'
                                : _companyLoadError,
                            supportingColor: _companyLoadError == null
                                ? HygColors.muted
                                : const Color(0xFFDC2626),
                            onChanged: _selectCompany,
                          ),
                          ModalSelectField(
                            label: 'Department',
                            required: true,
                            value: _department,
                            options: ['Select', ..._departmentOptions],
                            supportingText: _isLoadingDepartmentOptions
                                ? 'Loading departments from database...'
                                : _departmentLoadError,
                            supportingColor: _departmentLoadError == null
                                ? HygColors.muted
                                : const Color(0xFFDC2626),
                            onChanged: (value) =>
                                setState(() => _department = value),
                          ),
                          ModalSelectField(
                            label: 'Store',
                            required: true,
                            value: _store,
                            options: _storeOptions,
                            supportingText: _isLoadingStoreOptions
                                ? 'Loading stores from database...'
                                : _storeLoadError,
                            supportingColor: _storeLoadError == null
                                ? HygColors.muted
                                : const Color(0xFFDC2626),
                            onChanged: _selectStore,
                          ),
                          ModalSelectField(
                            label: 'Position',
                            required: true,
                            value: _position,
                            options: ['Select', ..._positionOptions],
                            supportingText: _isLoadingPositionOptions
                                ? 'Loading positions from database...'
                                : _positionLoadError,
                            supportingColor: _positionLoadError == null
                                ? HygColors.muted
                                : const Color(0xFFDC2626),
                            onChanged: (value) =>
                                setState(() => _position = value),
                          ),
                          ModalTextField(
                            label: 'Date Hired',
                            required: true,
                            hint: 'mm/dd/yyyy',
                            trailingIcon: Icons.calendar_today,
                            controller: _dateHiredController,
                            onTap: () => _selectDateField(
                              _dateHiredController,
                              onDateSelected: () {
                                _updateEmployeeTypeFromDateHired(_dateHiredController.text);
                              },
                            ),
                          ),
                          ModalSelectField(
                            label: 'Employee Type',
                            value: _employeeType,
                            options: const [
                              'Regular',
                              'Part-Time',
                              'Probationary',
                              'Seasonal',
                              'Trainee',
                            ],
                            onChanged: (value) =>
                                setState(() => _employeeType = value),
                          ),
                          ModalSelectField(
                            label: 'Status',
                            value: _employmentStatus,
                            options: const ['pending', 'active', 'inactive'],
                            onChanged: (value) => setState(() {
                              _employmentStatus = value;
                              if (value == 'inactive') {
                                if (_dateInactiveController.text.trim().isEmpty) {
                                  _dateInactiveController.text = _todayFormatted;
                                }
                              }
                            }),
                          ),
                          ModalSelectField(
                            label: 'Payroll Class',
                            value: _payrollClass,
                            options: const [
                              'Rank and File',
                              'Admin',
                              'Managerial',
                            ],
                            onChanged: (value) =>
                                setState(() => _payrollClass = value),
                          ),
                          ScheduleRangeField(
                            label: 'Schedule',
                            startTime: _scheduleStart,
                            endTime: _scheduleEnd,
                            options: _timeOptions,
                            onStartChanged: (value) =>
                                setState(() => _scheduleStart = value),
                            onEndChanged: (value) =>
                                setState(() => _scheduleEnd = value),
                          ),
                          ModalMultiSelectField(
                            label: 'Day Off Day',
                            value: _dayOffDay,
                            options: const [
                              'Monday',
                              'Tuesday',
                              'Wednesday',
                              'Thursday',
                              'Friday',
                              'Saturday',
                              'Sunday',
                            ],
                            onChanged: (value) =>
                                setState(() => _dayOffDay = value),
                          ),
                          ModalTextField(
                            label: 'Reason of Inactivity',
                            hint: 'Reason why employee is inactive or banned',
                            controller: _reasonOfInactivityController,
                          ),
                          ModalTextField(
                            label: 'Date Inactive',
                            hint: 'mm/dd/yyyy',
                            trailingIcon: Icons.calendar_today,
                            controller: _dateInactiveController,
                            onTap: () => _selectDateField(_dateInactiveController),
                          ),
                        ],
                      ),
                      if (_isOperationsDepartment) ...[
                        const SizedBox(height: 14),
                        _buildMultiStoreAssignmentSection(),
                      ],
                      const SizedBox(height: 14),
                      _buildAdditionalRoleAssignmentsSection(),
                    ],
                  ),
                ),
                const FormSectionGap(),
                ProfileFormSection(
                  title: 'Government & Bank Information',
                  icon: Icons.account_balance_outlined,
                  child: Column(
                    children: [
                      ModalFieldGrid(
                        columns: 4,
                        children: [
                          ModalTextField(
                            label: 'TIN No.',
                            controller: _tinController,
                          ),
                          ModalTextField(
                            label: 'SSS No.',
                            controller: _sssController,
                          ),
                          ModalTextField(
                            label: 'Pag-IBIG No.',
                            controller: _pagibigController,
                          ),
                          ModalTextField(
                            label: 'PhilHealth No.',
                            controller: _philhealthController,
                          ),
                          ModalSelectField(
                            label: 'Bank Type',
                            value: _bankType,
                            options: const [
                              'BDO',
                              'BPI',
                              'Metrobank',
                              'LandBank',
                              'Security Bank',
                              'UnionBank',
                              'Other',
                            ],
                            onChanged: (value) =>
                                setState(() => _bankType = value),
                          ),
                          ModalTextField(
                            label: 'Account No.',
                            controller: _accountNoController,
                          ),
                          ModalTextField(
                            label: 'Emergency Contact',
                            controller: _emergencyContactController,
                          ),
                          ModalTextField(
                            label: 'Emergency Contact No.',
                            controller: _emergencyContactNoController,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const FormSectionGap(),
                ProfileFormSection(
                  title: 'Education History',
                  icon: Icons.school_outlined,
                  child: Column(
                    children: [
                      ModalFieldGrid(
                        columns: 4,
                        children: [
                          ModalTextField(
                            label: 'Elementary School',
                            controller: _elementarySchoolController,
                          ),
                          ModalTextField(
                            label: 'Elementary Year',
                            controller: _elementaryYearController,
                          ),
                          ModalTextField(
                            label: 'Secondary School',
                            controller: _secondarySchoolController,
                          ),
                          ModalTextField(
                            label: 'Secondary Year',
                            controller: _secondaryYearController,
                          ),
                          ModalTextField(
                            label: 'College School',
                            controller: _collegeSchoolController,
                          ),
                          ModalTextField(
                            label: 'College Year',
                            controller: _collegeYearController,
                          ),
                          ModalTextField(
                            label: 'College Course',
                            controller: _collegeCourseController,
                          ),
                          ModalTextField(
                            label: 'Year Graduated',
                            controller: _yearGraduatedController,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const FormSectionGap(),
                ProfileFormSection(
                  title: 'Family Background',
                  icon: Icons.family_restroom_outlined,
                  child: Column(
                    children: [
                      ModalFieldGrid(
                        columns: 4,
                        children: [
                          ModalTextField(
                            label: 'Father Name',
                            controller: _fatherNameController,
                          ),
                          ModalTextField(
                            label: 'Father Occupation',
                            controller: _fatherOccupationController,
                          ),
                          ModalTextField(
                            label: 'Mother Maiden Name',
                            controller: _motherMaidenNameController,
                          ),
                          ModalTextField(
                            label: 'Mother Occupation',
                            controller: _motherOccupationController,
                          ),
                          ModalTextField(
                            label: 'Number of Siblings',
                            controller: _numberOfSiblingsController,
                          ),
                          ModalTextField(
                            label: 'Birth Order',
                            controller: _birthOrderController,
                          ),
                          ModalTextField(
                            label: 'Spouse Name',
                            controller: _spouseNameController,
                          ),
                          ModalTextField(
                            label: 'Spouse Occupation',
                            controller: _spouseOccupationController,
                          ),
                          ModalTextField(
                            label: 'Spouse Contact',
                            controller: _spouseContactController,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const FormSectionGap(),
                ProfileFormSection(
                  title: 'Children',
                  icon: Icons.child_care_outlined,
                  child: ChildrenProfileRows(
                    nameControllers: _childNameControllers,
                    birthdayControllers: _childBirthdayControllers,
                    ageControllers: _childAgeControllers,
                    onBirthdayTap: (index) => _selectDateField(
                      _childBirthdayControllers[index],
                      lastDate: DateTime.now(),
                      onDateSelected: () {
                        _updateChildAge(index);
                        _syncChildrenFields();
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        ),
      ),
    );
  }

  List<EmployeeRoleAssignment> _effectiveAdditionalRoleAssignments() {
    final result = List<EmployeeRoleAssignment>.from(_additionalRoleAssignments);
    if (_draftRoleCompany != null &&
        _draftRoleDepartment != null &&
        _draftRolePosition != null) {
      final draft = EmployeeRoleAssignment(
        companyName: _draftRoleCompany!,
        departmentName: _draftRoleDepartment!,
        positionName: _draftRolePosition!,
      );
      final matchesPrimary =
          _normalizeOption(_company) == _normalizeOption(draft.companyName) &&
          _normalizeOption(_department) == _normalizeOption(draft.departmentName) &&
          _normalizeOption(_position) == _normalizeOption(draft.positionName);
      final alreadyAdded = result.any(
        (r) =>
            _normalizeOption(r.companyName) == _normalizeOption(draft.companyName) &&
            _normalizeOption(r.departmentName) == _normalizeOption(draft.departmentName) &&
            _normalizeOption(r.positionName) == _normalizeOption(draft.positionName),
      );
      if (!matchesPrimary && !alreadyAdded) {
        result.add(draft);
      }
    }
    return result;
  }

  Widget _buildAdditionalRoleAssignmentsSection() {
    final companies = _companyOptions
        .where((e) => _normalizeOption(e) != 'select')
        .toList();
    final departments = _departmentOptions
        .where((e) => _normalizeOption(e) != 'select')
        .toList();
    final positions = _positionOptions
        .where((e) => _normalizeOption(e) != 'select')
        .toList();

    final canAdd =
        _draftRoleCompany != null &&
        _draftRoleDepartment != null &&
        _draftRolePosition != null;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.work_outline_rounded,
                  size: 16,
                  color: Color(0xFF2563EB),
                ),
              ),
              const SizedBox(width: 8),
              const Text(
                'Additional Role Assignments (Dual / Multi-Department)',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF1E293B),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: _additionalRoleAssignments.isNotEmpty
                      ? const Color(0xFFDBEAFE)
                      : const Color(0xFFE2E8F0),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${_additionalRoleAssignments.length} additional',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: _additionalRoleAssignments.isNotEmpty
                        ? const Color(0xFF1D4ED8)
                        : const Color(0xFF64748B),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Optional: Assign additional company, department, and position roles so this employee also appears as an approver in those departments.',
            style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600),
          ),
          const SizedBox(height: 10),
          if (_additionalRoleAssignments.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(
                'No additional role assignments yet.',
                style: TextStyle(
                  fontSize: 12,
                  fontStyle: FontStyle.italic,
                  color: Colors.grey.shade500,
                ),
              ),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _additionalRoleAssignments.map((role) {
                return Chip(
                  avatar: const Icon(
                    Icons.badge_outlined,
                    size: 15,
                    color: Color(0xFF1E40AF),
                  ),
                  label: Text(
                    '${role.positionName} · ${role.departmentName} (${role.companyName})',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: Color(0xFF1E3A8A),
                    ),
                  ),
                  backgroundColor: const Color(0xFFEFF6FF),
                  side: const BorderSide(color: Color(0xFFBFDBFE)),
                  deleteIcon: const Icon(Icons.close, size: 14),
                  deleteIconColor: const Color(0xFF1E40AF),
                  onDeleted: () {
                    setState(() {
                      _additionalRoleAssignments.remove(role);
                    });
                  },
                );
              }).toList(),
            ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _buildRoleDropdown(
                  hint: 'Company',
                  value: companies.contains(_draftRoleCompany)
                      ? _draftRoleCompany
                      : null,
                  items: companies,
                  onChanged: (v) => setState(() => _draftRoleCompany = v),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildRoleDropdown(
                  hint: 'Department',
                  value: departments.contains(_draftRoleDepartment)
                      ? _draftRoleDepartment
                      : null,
                  items: departments,
                  onChanged: (v) => setState(() => _draftRoleDepartment = v),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildRoleDropdown(
                  hint: 'Position',
                  value: positions.contains(_draftRolePosition)
                      ? _draftRolePosition
                      : null,
                  items: positions,
                  onChanged: (v) => setState(() => _draftRolePosition = v),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                height: 40,
                child: OutlinedButton.icon(
                  onPressed: canAdd
                      ? () {
                          final next = EmployeeRoleAssignment(
                            companyName: _draftRoleCompany!,
                            departmentName: _draftRoleDepartment!,
                            positionName: _draftRolePosition!,
                          );
                          final matchesPrimary =
                              _normalizeOption(_company) ==
                                  _normalizeOption(next.companyName) &&
                              _normalizeOption(_department) ==
                                  _normalizeOption(next.departmentName) &&
                              _normalizeOption(_position) ==
                                  _normalizeOption(next.positionName);
                          final alreadyAdded = _additionalRoleAssignments.any(
                            (r) =>
                                _normalizeOption(r.companyName) ==
                                    _normalizeOption(next.companyName) &&
                                _normalizeOption(r.departmentName) ==
                                    _normalizeOption(next.departmentName) &&
                                _normalizeOption(r.positionName) ==
                                    _normalizeOption(next.positionName),
                          );
                          if (!matchesPrimary && !alreadyAdded) {
                            setState(() {
                              _additionalRoleAssignments.add(next);
                              _draftRoleCompany = null;
                              _draftRoleDepartment = null;
                              _draftRolePosition = null;
                            });
                          }
                        }
                      : null,
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('Add Role'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF1E40AF),
                    side: const BorderSide(color: Color(0xFFBFDBFE)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRoleDropdown({
    required String hint,
    required String? value,
    required List<String> items,
    required ValueChanged<String?> onChanged,
  }) {
    return InputDecorator(
      decoration: InputDecoration(
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
        ),
        filled: true,
        fillColor: Colors.white,
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: value,
          hint: Text(
            hint,
            style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
          ),
          isDense: true,
          isExpanded: true,
          style: const TextStyle(fontSize: 12, color: Color(0xFF0F172A)),
          items: items
              .map(
                (item) => DropdownMenuItem<String>(
                  value: item,
                  child: Text(item, overflow: TextOverflow.ellipsis),
                ),
              )
              .toList(),
          onChanged: onChanged,
        ),
      ),
    );
  }

  Widget _buildMultiStoreAssignmentSection() {
    final available = _availableAdditionalStoreOptions;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.store_mall_directory_outlined,
                  size: 16,
                  color: Color(0xFF2563EB),
                ),
              ),
              const SizedBox(width: 8),
              const Text(
                'Multi-Store Assignments (Operations)',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF1E293B),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: _additionalStores.isNotEmpty
                      ? const Color(0xFFDBEAFE)
                      : const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${_additionalStores.length} additional',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: _additionalStores.isNotEmpty
                        ? const Color(0xFF1D4ED8)
                        : const Color(0xFF64748B),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Assign this Store Manager or Assistant Store Manager to 2 or more stores. They will automatically be the approver for requests from these stores and reflect in Approval Routes.',
            style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
          ),
          const SizedBox(height: 10),
          if (_additionalStores.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(
                'No additional stores assigned yet. Select a store from the dropdown below to assign.',
                style: TextStyle(
                  fontSize: 12,
                  fontStyle: FontStyle.italic,
                  color: Colors.grey.shade500,
                ),
              ),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _additionalStores.map((storeName) {
                return Chip(
                  avatar: const Icon(
                    Icons.storefront_outlined,
                    size: 15,
                    color: Color(0xFF1E40AF),
                  ),
                  label: Text(
                    storeName,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: Color(0xFF1E3A8A),
                    ),
                  ),
                  backgroundColor: const Color(0xFFEFF6FF),
                  side: const BorderSide(color: Color(0xFFBFDBFE)),
                  deleteIcon: const Icon(Icons.close, size: 14),
                  deleteIconColor: const Color(0xFF1E40AF),
                  onDeleted: () {
                    setState(() {
                      _additionalStores.removeWhere(
                        (s) => _normalizeOption(s) == _normalizeOption(storeName),
                      );
                    });
                  },
                );
              }).toList(),
            ),
          const SizedBox(height: 10),
          if (available.isNotEmpty)
            Row(
              children: [
                Expanded(
                  child: InputDecorator(
                    decoration: InputDecoration(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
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
                        borderSide: const BorderSide(color: Color(0xFF2563EB), width: 1.5),
                      ),
                      filled: true,
                      fillColor: Colors.white,
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        key: ValueKey('additional_store_picker_${_additionalStores.length}_${_additionalStores.join(",")}'),
                        value: null,
                        hint: const Text(
                          '+ Add another store assignment...',
                          style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                        ),
                        isDense: true,
                        isExpanded: true,
                        icon: const Icon(
                          Icons.keyboard_arrow_down,
                          color: Color(0xFF334155),
                        ),
                        items: available.map((store) {
                          return DropdownMenuItem<String>(
                            value: store,
                            child: Text(
                              store,
                              style: const TextStyle(fontSize: 13),
                            ),
                          );
                        }).toList(),
                        onChanged: (selected) {
                          if (selected != null && selected.isNotEmpty) {
                            setState(() {
                              if (!_additionalStores.any((s) => _normalizeOption(s) == _normalizeOption(selected))) {
                                _additionalStores.add(selected);
                              }
                            });
                          }
                        },
                      ),
                    ),
                  ),
                ),
              ],
            )
          else
            const Text(
              'All stores for this company have been assigned or selected.',
              style: TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
            ),
        ],
      ),
    );
  }
}

class FormSectionGap extends StatelessWidget {
  const FormSectionGap({super.key});

  @override
  Widget build(BuildContext context) => const SizedBox(height: 14);
}

class FormErrorBanner extends StatelessWidget {
  const FormErrorBanner({required this.message, super.key});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFFEE2E2),
        border: Border.all(color: const Color(0xFFFCA5A5)),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: Color(0xFFB91C1C), size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: HygTypography.tableBody.copyWith(
                color: const Color(0xFF991B1B),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class ProfileFormSection extends StatelessWidget {
  const ProfileFormSection({
    required this.title,
    required this.child,
    required this.icon,
    this.highlight = false,
    this.highlightColor = const Color(0xFFDC2626),
    this.highlightBackground = Colors.white,
    super.key,
  });

  final String title;
  final Widget child;
  final IconData icon;
  final bool highlight;
  final Color highlightColor;
  final Color highlightBackground;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: highlight ? highlightBackground : Colors.white,
        border: Border.all(
          color: highlight ? highlightColor : HygColors.border,
          width: highlight ? 2 : 1,
        ),
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.025),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(icon, color: HygColors.goldStrong, size: 18),
              ),
              const SizedBox(width: 10),
              Text(
                title,
                style: HygTypography.pageTitle.copyWith(fontSize: 17),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(height: 1, color: HygColors.border),
          const SizedBox(height: 16),
          child,
        ],
      ),
    );
  }
}

class PhotoUploadBox extends StatelessWidget {
  const PhotoUploadBox({
    required this.onPickPhoto,
    this.photoBytes,
    this.existingPhotoUrl,
    this.selectedFileName,
    super.key,
  });

  final VoidCallback onPickPhoto;
  final Uint8List? photoBytes;
  final String? existingPhotoUrl;
  final String? selectedFileName;

  @override
  Widget build(BuildContext context) {
    final normalizedUrl = existingPhotoUrl?.trim();
    return SizedBox(
      width: 138,
      child: Column(
        children: [
          Container(
            height: 138,
            decoration: BoxDecoration(
              color: HygColors.background,
              border: Border.all(color: const Color(0xFFCBD5E1), width: 1.2),
              borderRadius: BorderRadius.circular(10),
            ),
            clipBehavior: Clip.antiAlias,
            child: photoBytes != null
                ? Image.memory(photoBytes!, fit: BoxFit.cover)
                : (normalizedUrl != null && normalizedUrl.isNotEmpty
                      ? Image.network(
                          normalizedUrl,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) {
                            return const Center(
                              child: Icon(
                                Icons.image_outlined,
                                color: Color(0xFF94A3B8),
                                size: 36,
                              ),
                            );
                          },
                        )
                      : const Center(
                          child: Icon(
                            Icons.image_outlined,
                            color: Color(0xFF94A3B8),
                            size: 36,
                          ),
                        )),
          ),
          const SizedBox(height: 10),
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(38),
              foregroundColor: const Color(0xFF475569),
              side: const BorderSide(color: Color(0xFFCBD5E1)),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            onPressed: onPickPhoto,
            child: const Text('Choose Photo'),
          ),
          const SizedBox(height: 5),
          Text(
            selectedFileName ?? 'JPG, PNG. Max 10MB.',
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

class ModalFieldGrid extends StatelessWidget {
  const ModalFieldGrid({required this.children, this.columns = 4, super.key});

  final List<Widget> children;
  final int columns;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final effectiveColumns = constraints.maxWidth < 720 ? 2 : columns;
        final spacing = 12.0;
        final itemWidth =
            (constraints.maxWidth - (spacing * (effectiveColumns - 1))) /
            effectiveColumns;

        return Wrap(
          spacing: spacing,
          runSpacing: 14,
          children: children
              .map((child) => SizedBox(width: itemWidth, child: child))
              .toList(),
        );
      },
    );
  }
}

class ChildrenProfileRows extends StatelessWidget {
  const ChildrenProfileRows({
    required this.nameControllers,
    required this.birthdayControllers,
    required this.ageControllers,
    this.onBirthdayTap,
    super.key,
  });

  final List<TextEditingController> nameControllers;
  final List<TextEditingController> birthdayControllers;
  final List<TextEditingController> ageControllers;
  final void Function(int index)? onBirthdayTap;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isCompact = constraints.maxWidth < 760;
        return Column(
          children: List.generate(nameControllers.length, (index) {
            final nameField = ModalTextField(
              label: 'Child ${index + 1} Name',
              controller: nameControllers[index],
            );
            final birthdayField = ModalTextField(
              label: 'Birthday',
              hint: 'mm/dd/yyyy',
              trailingIcon: Icons.calendar_today,
              controller: birthdayControllers[index],
              onTap: onBirthdayTap == null ? null : () => onBirthdayTap!(index),
            );
            final ageField = ModalTextField(
              label: 'Age',
              hint: 'Auto',
              controller: ageControllers[index],
              readOnly: true,
            );
            final row = [
              Expanded(flex: 3, child: nameField),
              const SizedBox(width: 12),
              Expanded(flex: 2, child: birthdayField),
              const SizedBox(width: 12),
              Expanded(child: ageField),
            ];
            final compactRow = [
              nameField,
              const SizedBox(height: 10),
              birthdayField,
              const SizedBox(height: 10),
              ageField,
            ];
            return Padding(
              padding: EdgeInsets.only(
                bottom: index == nameControllers.length - 1 ? 0 : 14,
              ),
              child: isCompact
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: compactRow,
                    )
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: row,
                    ),
            );
          }),
        );
      },
    );
  }
}

class ModalTextField extends StatelessWidget {
  const ModalTextField({
    required this.label,
    this.controller,
    this.hint = '',
    this.required = false,
    this.maxLines = 1,
    this.trailingIcon,
    this.readOnly = false,
    this.obscureText = false,
    this.onTap,
    this.onTrailingIconPressed,
    this.suffixIcon,
    super.key,
  });

  final String label;
  final TextEditingController? controller;
  final String hint;
  final bool required;
  final int maxLines;
  final IconData? trailingIcon;
  final bool readOnly;
  final bool obscureText;
  final VoidCallback? onTap;
  final VoidCallback? onTrailingIconPressed;
  final Widget? suffixIcon;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FieldLabel(label: label, required: required),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          readOnly: readOnly,
          obscureText: obscureText,
          maxLines: maxLines,
          minLines: maxLines > 1 ? maxLines : null,
          onTap: onTap,
          style: HygTypography.input,
          decoration: modalInputDecoration(
            hint: hint,
            trailingIcon: trailingIcon,
            onTrailingIconPressed: onTrailingIconPressed ?? onTap,
            suffixIcon: suffixIcon,
          ),
        ),
      ],
    );
  }
}

class ModalSelectField extends StatelessWidget {
  const ModalSelectField({
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.required = false,
    this.supportingText,
    this.supportingColor,
    super.key,
  });

  final String label;
  final String value;
  final List<String> options;
  final ValueChanged<String> onChanged;
  final bool required;
  final String? supportingText;
  final Color? supportingColor;

  @override
  Widget build(BuildContext context) {
    final effectiveOptions = <String>[];
    for (final option in options) {
      final alreadyAdded = effectiveOptions.any(
        (existingOption) =>
            _normalizeSelectOption(existingOption) ==
            _normalizeSelectOption(option),
      );
      if (!alreadyAdded) {
        effectiveOptions.add(option);
      }
    }
    final matchingValue = effectiveOptions.where(
      (option) =>
          _normalizeSelectOption(option) == _normalizeSelectOption(value),
    );
    final selectedValue = matchingValue.isEmpty ? value : matchingValue.first;

    if (value.trim().isNotEmpty && matchingValue.isEmpty) {
      final selectIndex = effectiveOptions.indexOf('Select');
      effectiveOptions.insert(selectIndex == -1 ? 0 : selectIndex + 1, value);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FieldLabel(label: label, required: required),
        const SizedBox(height: 6),
        DropdownButtonFormField<String>(
          key: ValueKey(selectedValue),
          initialValue: selectedValue,
          isExpanded: true,
          decoration: modalInputDecoration(),
          style: HygTypography.input,
          dropdownColor: Colors.white,
          icon: const Icon(Icons.keyboard_arrow_down, color: Color(0xFF334155)),
          items: effectiveOptions
              .map(
                (option) => DropdownMenuItem<String>(
                  value: option,
                  child: Text(option, overflow: TextOverflow.ellipsis),
                ),
              )
              .toList(),
          onChanged: (value) {
            if (value != null) {
              onChanged(value);
            }
          },
        ),
        if (supportingText != null && supportingText!.trim().isNotEmpty) ...[
          const SizedBox(height: 5),
          Text(
            supportingText!,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: HygTypography.tableMuted.copyWith(
              color: supportingColor ?? HygColors.muted,
            ),
          ),
        ],
      ],
    );
  }

  String _normalizeSelectOption(String option) {
    return option.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();
  }
}

class ModalMultiSelectField extends StatefulWidget {
  const ModalMultiSelectField({
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.required = false,
    this.supportingText,
    this.supportingColor,
    super.key,
  });

  final String label;
  final String value;
  final List<String> options;
  final ValueChanged<String> onChanged;
  final bool required;
  final String? supportingText;
  final Color? supportingColor;

  @override
  State<ModalMultiSelectField> createState() => _ModalMultiSelectFieldState();
}

class _ModalMultiSelectFieldState extends State<ModalMultiSelectField> {
  void _showSelectionDialog() {
    final currentSelected = widget.value
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty && e != 'Select')
        .toList();

    showDialog(
      context: context,
      builder: (context) {
        final selected = List<String>.from(currentSelected);
        return StatefulBuilder(
          builder: (context, setStateDialog) {
            return AlertDialog(
              backgroundColor: Colors.white,
              title: Text(
                'Select ${widget.label}',
                style: HygTypography.pageTitle.copyWith(fontSize: 18),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: widget.options.map((option) {
                    return Material(
                      color: Colors.transparent,
                      child: CheckboxListTile(
                        title: Text(option, style: HygTypography.body),
                        value: selected.contains(option),
                        activeColor: HygColors.goldStrong,
                        checkColor: HygColors.ink,
                        controlAffinity: ListTileControlAffinity.leading,
                        contentPadding: EdgeInsets.zero,
                        onChanged: (bool? checked) {
                          setStateDialog(() {
                            if (checked == true) {
                              if (!selected.contains(option)) {
                                selected.add(option);
                              }
                            } else {
                              selected.remove(option);
                            }
                          });
                        },
                      ),
                    );
                  }).toList(),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text(
                    'Cancel',
                    style: TextStyle(color: HygColors.muted),
                  ),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: HygColors.goldStrong,
                    foregroundColor: HygColors.ink,
                  ),
                  onPressed: () {
                    final newValue = selected.isEmpty
                        ? 'Select'
                        : selected.join(', ');
                    widget.onChanged(newValue);
                    Navigator.of(context).pop();
                  },
                  child: const Text('Confirm'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final displayValue = widget.value.trim().isEmpty ? 'Select' : widget.value;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FieldLabel(label: widget.label, required: widget.required),
        const SizedBox(height: 6),
        InkWell(
          onTap: _showSelectionDialog,
          borderRadius: BorderRadius.circular(9),
          child: InputDecorator(
            decoration: modalInputDecoration(
              trailingIcon: Icons.keyboard_arrow_down,
            ),
            child: Text(
              displayValue,
              style: HygTypography.input,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
        if (widget.supportingText != null &&
            widget.supportingText!.trim().isNotEmpty) ...[
          const SizedBox(height: 5),
          Text(
            widget.supportingText!,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: HygTypography.tableMuted.copyWith(
              color: widget.supportingColor ?? HygColors.muted,
            ),
          ),
        ],
      ],
    );
  }
}

class ScheduleRangeField extends StatelessWidget {
  const ScheduleRangeField({
    required this.label,
    required this.startTime,
    required this.endTime,
    required this.options,
    required this.onStartChanged,
    required this.onEndChanged,
    super.key,
  });

  final String label;
  final String startTime;
  final String endTime;
  final List<String> options;
  final ValueChanged<String> onStartChanged;
  final ValueChanged<String> onEndChanged;

  @override
  Widget build(BuildContext context) {
    final schedulePreview = '$startTime - $endTime';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FieldLabel(label: label),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                key: ValueKey(
                  options.contains(startTime) ? startTime : options.first,
                ),
                initialValue:
                    options.contains(startTime) ? startTime : options.first,
                isExpanded: true,
                decoration: modalInputDecoration(hint: 'Start time'),
                style: HygTypography.input,
                dropdownColor: Colors.white,
                icon: const Icon(
                  Icons.keyboard_arrow_down,
                  color: Color(0xFF334155),
                ),
                items: options
                    .map(
                      (option) => DropdownMenuItem<String>(
                        value: option,
                        child: Text(option, overflow: TextOverflow.ellipsis),
                      ),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value != null) {
                    onStartChanged(value);
                  }
                },
              ),
            ),
            const SizedBox(width: 8),
            const Text('to', style: HygTypography.tableMuted),
            const SizedBox(width: 8),
            Expanded(
              child: DropdownButtonFormField<String>(
                key: ValueKey(
                  options.contains(endTime) ? endTime : options.first,
                ),
                initialValue:
                    options.contains(endTime) ? endTime : options.first,
                isExpanded: true,
                decoration: modalInputDecoration(hint: 'End time'),
                style: HygTypography.input,
                dropdownColor: Colors.white,
                icon: const Icon(
                  Icons.keyboard_arrow_down,
                  color: Color(0xFF334155),
                ),
                items: options
                    .map(
                      (option) => DropdownMenuItem<String>(
                        value: option,
                        child: Text(option, overflow: TextOverflow.ellipsis),
                      ),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value != null) {
                    onEndChanged(value);
                  }
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 5),
        Text(
          'Saved format: $schedulePreview',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: HygTypography.tableMuted.copyWith(color: HygColors.muted),
        ),
      ],
    );
  }
}

class FieldLabel extends StatelessWidget {
  const FieldLabel({required this.label, this.required = false, super.key});

  final String label;
  final bool required;

  @override
  Widget build(BuildContext context) {
    return RichText(
      text: TextSpan(
        style: HygTypography.fieldLabel,
        children: [
          TextSpan(text: label),
          if (required)
            const TextSpan(
              text: ' *',
              style: TextStyle(color: Color(0xFFDC2626)),
            ),
        ],
      ),
    );
  }
}

InputDecoration modalInputDecoration({
  String hint = '',
  IconData? trailingIcon,
  VoidCallback? onTrailingIconPressed,
  Widget? suffixIcon,
}) {
  Widget? effectiveSuffixIcon = suffixIcon;
  if (effectiveSuffixIcon == null && trailingIcon != null) {
    final iconWidget = Icon(trailingIcon, size: 18, color: HygColors.ink);
    if (onTrailingIconPressed != null) {
      effectiveSuffixIcon = IconButton(
        icon: iconWidget,
        onPressed: onTrailingIconPressed,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
        splashRadius: 18,
      );
    } else {
      effectiveSuffixIcon = iconWidget;
    }
  }

  return InputDecoration(
    hintText: hint,
    hintStyle: HygTypography.input.copyWith(color: const Color(0xFF6B7280)),
    suffixIcon: effectiveSuffixIcon,
    filled: true,
    fillColor: Colors.white,
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(9)),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(9),
      borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(9),
      borderSide: const BorderSide(color: HygColors.goldStrong, width: 1.5),
    ),
  );
}

class EmployeesPanel extends StatefulWidget {
  const EmployeesPanel({
    required this.employees,
    required this.isLoading,
    required this.error,
    required this.onRefresh,
    required this.onEditEmployee,
    required this.onDeleteEmployee,
    this.readOnly = false,
    super.key,
  });

  final List<EmployeePreview> employees;
  final bool isLoading;
  final String? error;
  final VoidCallback onRefresh;
  final ValueChanged<EmployeePreview> onEditEmployee;
  final ValueChanged<EmployeePreview> onDeleteEmployee;
  final bool readOnly;

  @override
  State<EmployeesPanel> createState() => _EmployeesPanelState();
}

class _EmployeesPanelState extends State<EmployeesPanel> {
  static const _employeesPerPage = 15;
  static const _allStatuses = 'All Statuses';
  static const _allCompanies = 'All Companies';

  static const _defaultSort = 'Default Order';
  static const _sortOldestFirst = 'Oldest to Newest';
  static const _sortNewestFirst = 'Newest to Oldest';
  static const _sortOptions = [_defaultSort, _sortOldestFirst, _sortNewestFirst];

  var _currentPage = 0;
  var _statusFilter = _allStatuses;
  var _companyFilter = _allCompanies;
  var _sortOrder = _defaultSort;
  late final TextEditingController _searchController;
  late final TextEditingController _yearsController;

  int get _pageCount =>
      (_filteredEmployees.length / _employeesPerPage).ceil().clamp(1, 999999);

  List<EmployeePreview> get _visibleEmployees {
    final start = _currentPage * _employeesPerPage;
    final end = math.min(start + _employeesPerPage, _filteredEmployees.length);
    return _filteredEmployees.sublist(start, end);
  }

  List<EmployeePreview> get _filteredEmployees {
    final query = _normalize(_searchController.text);
    final status = _normalize(_statusFilter);
    final company = _normalize(_companyFilter);
    final yearsText = _yearsController.text.trim();
    final targetYears = yearsText.isEmpty ? null : int.tryParse(yearsText);

    final filtered = widget.employees
        .where((employee) {
          final matchesSearch =
              query.isEmpty ||
              [
                employee.name,
                employee.email ?? '',
                employee.phone ?? '',
                employee.idNumber,
                employee.companyName,
                employee.departmentName,
                employee.positionName,
                employee.roleDepartment,
                employee.status,
              ].any((value) => _normalize(value).contains(query));

          final matchesStatus =
              _statusFilter == _allStatuses ||
              _normalize(employee.status) == status;

          final matchesCompany =
              _companyFilter == _allCompanies ||
              _normalize(employee.companyName) == company;

          final matchesYears =
              targetYears == null || employee.yearsOfService == targetYears;

          return matchesSearch && matchesStatus && matchesCompany && matchesYears;
        })
        .toList();

    if (_sortOrder == _sortOldestFirst || _sortOrder == _sortNewestFirst) {
      final ascending = _sortOrder == _sortOldestFirst;
      filtered.sort((a, b) {
        final da = _hiredDateForSort(a);
        final db = _hiredDateForSort(b);
        if (da == null && db == null) return 0;
        if (da == null) return 1;
        if (db == null) return -1;
        return ascending ? da.compareTo(db) : db.compareTo(da);
      });
    }

    return filtered;
  }

  static DateTime? _hiredDateForSort(EmployeePreview employee) {
    final raw = (employee.rawHiredDate?.trim().isNotEmpty == true)
        ? employee.rawHiredDate!.trim()
        : employee.hired.trim();
    if (raw.isNotEmpty && raw != '-' && raw != '—') {
      final parsed = DateTime.tryParse(raw);
      if (parsed != null) return parsed;
    }
    return employee.createdAt;
  }

  List<String> get _statusOptions {
    final statuses =
        widget.employees
            .map((employee) => employee.status.trim())
            .where((status) => status.isNotEmpty)
            .toSet()
            .toList()
          ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return [_allStatuses, ...statuses];
  }

  List<String> get _companyOptions {
    final companies =
        widget.employees
            .map((employee) => employee.companyName.trim())
            .where((company) => company.isNotEmpty && company != '-')
            .toSet()
            .toList()
          ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return [_allCompanies, ...companies];
  }

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController();
    _searchController.addListener(_handleFilterChanged);
    _yearsController = TextEditingController();
    _yearsController.addListener(_handleFilterChanged);
  }

  @override
  void dispose() {
    _searchController
      ..removeListener(_handleFilterChanged)
      ..dispose();
    _yearsController
      ..removeListener(_handleFilterChanged)
      ..dispose();
    super.dispose();
  }

  void _handleFilterChanged() {
    setState(() => _currentPage = 0);
  }

  @override
  void didUpdateWidget(covariant EmployeesPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_statusOptions.contains(_statusFilter)) {
      _statusFilter = _allStatuses;
    }
    if (!_companyOptions.contains(_companyFilter)) {
      _companyFilter = _allCompanies;
    }
    if (_currentPage >= _pageCount) {
      _currentPage = _pageCount - 1;
    }
  }

  void _goToPage(int page) {
    final nextPage = page.clamp(0, _pageCount - 1);
    if (nextPage == _currentPage) {
      return;
    }
    setState(() => _currentPage = nextPage);
  }

  void _resetFilters() {
    setState(() {
      _statusFilter = _allStatuses;
      _companyFilter = _allCompanies;
      _sortOrder = _defaultSort;
      _currentPage = 0;
    });
    _searchController.clear();
    _yearsController.clear();
  }

  static String _normalize(String value) => value.trim().toLowerCase();

  @override
  Widget build(BuildContext context) {
    final filteredEmployees = _filteredEmployees;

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
                flex: 3,
                child: _EmployeeSearchField(
                  controller: _searchController,
                  icon: Icons.search_rounded,
                  hint: 'Search name, email, department, or position',
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: _EmployeeFilterDropdown(
                  value: _statusFilter,
                  options: _statusOptions,
                  onChanged: (value) => setState(() {
                    _statusFilter = value ?? _allStatuses;
                    _currentPage = 0;
                  }),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: _EmployeeFilterDropdown(
                  value: _companyFilter,
                  options: _companyOptions,
                  onChanged: (value) => setState(() {
                    _companyFilter = value ?? _allCompanies;
                    _currentPage = 0;
                  }),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: _EmployeeFilterDropdown(
                  value: _sortOrder,
                  options: _sortOptions,
                  onChanged: (value) => setState(() {
                    _sortOrder = value ?? _defaultSort;
                    _currentPage = 0;
                  }),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: _EmployeeSearchField(
                  controller: _yearsController,
                  icon: Icons.work_history_outlined,
                  hint: 'Filter years of service',
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  suffixText: 'yrs',
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          if (widget.isLoading) ...[
            const EmployeeTableHeader(),
            const SizedBox(height: 8),
            const EmployeesStateMessage(
              icon: Icons.sync,
              title: 'Loading employees',
              message: 'Getting employee records from Supabase.',
            ),
          ] else if (widget.error != null) ...[
            const EmployeeTableHeader(),
            const SizedBox(height: 8),
            EmployeesStateMessage(
              icon: Icons.warning_amber_rounded,
              title: 'Could not load employees',
              message: widget.error!,
              actionLabel: 'Retry',
              onAction: widget.onRefresh,
            ),
          ] else if (filteredEmployees.isEmpty) ...[
            const EmployeeTableHeader(),
            const SizedBox(height: 8),
            EmployeesStateMessage(
              icon: Icons.group_off_outlined,
              title: 'No employees found',
              message: widget.employees.isEmpty
                  ? 'No employee records are available for this HR view yet.'
                  : 'No employees match the selected filters.',
              actionLabel: widget.employees.isEmpty ? 'Refresh' : 'Reset',
              onAction: widget.employees.isEmpty
                  ? widget.onRefresh
                  : _resetFilters,
            ),
          ] else ...[
            _StickyEmployeeTable(
              employees: _visibleEmployees,
              onEditEmployee: widget.onEditEmployee,
              onDeleteEmployee: widget.onDeleteEmployee,
              readOnly: widget.readOnly,
            ),
            const SizedBox(height: 14),
            EmployeePagination(
              currentPage: _currentPage,
              pageCount: _pageCount,
              totalEmployees: filteredEmployees.length,
              employeesPerPage: _employeesPerPage,
              onPageSelected: _goToPage,
            ),
          ],
        ],
      ),
    );
  }
}

class _StickyEmployeeTable extends StatefulWidget {
  const _StickyEmployeeTable({
    required this.employees,
    required this.onEditEmployee,
    required this.onDeleteEmployee,
    this.readOnly = false,
  });

  final List<EmployeePreview> employees;
  final ValueChanged<EmployeePreview> onEditEmployee;
  final ValueChanged<EmployeePreview> onDeleteEmployee;
  final bool readOnly;

  @override
  State<_StickyEmployeeTable> createState() => _StickyEmployeeTableState();
}

class _StickyEmployeeTableState extends State<_StickyEmployeeTable> {
  static const double _kMinTableWidth = 1240.0;
  static const double _kFloatingBarHeight = 20.0;
  static const double _kViewportBottomClearance = 10.0;
  static const double _kBottomDockInset = 4.0;

  late final ScrollController _scrollController;
  late final ScrollController _floatingScrollController;
  bool _isSyncingScroll = false;

  ScrollableState? _ancestorScrollable;
  ScrollPosition? _ancestorPosition;
  final ValueNotifier<double> _floatingBarY = ValueNotifier<double>(0.0);
  final ValueNotifier<bool> _isFloatingBarVisible = ValueNotifier<bool>(false);

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController()..addListener(_onTableScroll);
    _floatingScrollController = ScrollController()..addListener(_onFloatingScroll);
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
  void didUpdateWidget(covariant _StickyEmployeeTable oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.employees != widget.employees) {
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
    if (tableRenderObject is! RenderBox ||
        !tableRenderObject.hasSize ||
        !tableRenderObject.attached) {
      return;
    }

    final scrollable = _ancestorScrollable ?? Scrollable.maybeOf(context);
    final viewportRenderObject = scrollable?.context.findRenderObject();
    if (viewportRenderObject is! RenderBox ||
        !viewportRenderObject.hasSize ||
        !viewportRenderObject.attached) {
      final fallbackY = math.max(
        0.0,
        tableRenderObject.size.height - _kFloatingBarHeight - _kBottomDockInset,
      );
      if (_floatingBarY.value != fallbackY) _floatingBarY.value = fallbackY;
      if (!_isFloatingBarVisible.value) _isFloatingBarVisible.value = true;
      return;
    }

    final tableGlobal = tableRenderObject.localToGlobal(Offset.zero);
    final viewportGlobal = viewportRenderObject.localToGlobal(Offset.zero);

    final topInViewport = tableGlobal.dy - viewportGlobal.dy;
    final tableHeight = tableRenderObject.size.height;
    final bottomInViewport = topInViewport + tableHeight;
    final viewportHeight = viewportRenderObject.size.height;

    final isTableVisible =
        topInViewport < (viewportHeight - _kFloatingBarHeight) &&
        bottomInViewport > (_kFloatingBarHeight + 20.0);

    if (!isTableVisible) {
      if (_isFloatingBarVisible.value) _isFloatingBarVisible.value = false;
      return;
    }

    final visibleBottom = math.min(
      bottomInViewport,
      viewportHeight - _kViewportBottomClearance,
    );
    double localY = visibleBottom - topInViewport - _kFloatingBarHeight;
    final maxLocalY = math.max(
      0.0,
      tableHeight - _kFloatingBarHeight - _kBottomDockInset,
    );
    localY = localY.clamp(0.0, maxLocalY);

    if ((_floatingBarY.value - localY).abs() > 0.5) {
      _floatingBarY.value = localY;
    }
    if (!_isFloatingBarVisible.value) {
      _isFloatingBarVisible.value = true;
    }
  }

  Widget _buildFloatingScrollbar(double availableWidth, double tableWidth) {
    return Tooltip(
      message: 'Drag or click to scroll table horizontally',
      waitDuration: const Duration(milliseconds: 700),
      child: Container(
        width: availableWidth,
        height: _kFloatingBarHeight,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.95),
          borderRadius: BorderRadius.circular(_kFloatingBarHeight / 2),
          border: Border.all(color: const Color(0xFFCBD5E1), width: 1),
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
                  width: tableWidth,
                  height: _kFloatingBarHeight - 6,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = constraints.maxWidth;
        final tableWidth = math.max(availableWidth, _kMinTableWidth);
        final needsHorizontalScroll = tableWidth > availableWidth + 0.5;

        WidgetsBinding.instance.addPostFrameCallback((_) {
          _updateFloatingPosition();
        });

        return Stack(
          clipBehavior: Clip.none,
          children: [
            Padding(
              padding: EdgeInsets.only(
                bottom: needsHorizontalScroll ? _kFloatingBarHeight + 8 : 0,
              ),
              child: ScrollConfiguration(
                behavior: ScrollConfiguration.of(context).copyWith(
                  scrollbars: false,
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
                  physics: const ClampingScrollPhysics(),
                  child: SizedBox(
                    width: tableWidth,
                    child: Column(
                      children: [
                        const EmployeeTableHeader(),
                        const SizedBox(height: 8),
                        ...widget.employees.map(
                          (employee) => EmployeeRow(
                            employee: employee,
                            onEdit: () => widget.onEditEmployee(employee),
                            onDelete: () => widget.onDeleteEmployee(employee),
                            readOnly: widget.readOnly,
                          ),
                        ),
                      ],
                    ),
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
                        child: _buildFloatingScrollbar(availableWidth, tableWidth),
                      );
                    },
                  );
                },
              ),
          ],
        );
      },
    );
  }
}

class _EmployeeSearchField extends StatelessWidget {
  const _EmployeeSearchField({
    required this.controller,
    required this.hint,
    this.icon,
    this.keyboardType,
    this.inputFormatters,
    this.suffixText,
  });

  final TextEditingController controller;
  final String hint;
  final IconData? icon;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final String? suffixText;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      child: TextField(
        controller: controller,
        keyboardType: keyboardType,
        inputFormatters: inputFormatters,
        style: HygTypography.body.copyWith(color: HygColors.ink),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: HygTypography.body.copyWith(
            color: const Color(0xFF475569),
          ),
          suffixText: suffixText,
          suffixStyle: HygTypography.body.copyWith(
            color: const Color(0xFF64748B),
          ),
          prefixIcon: icon == null
              ? null
              : Icon(icon, color: const Color(0xFF64748B), size: 18),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 13,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: HygColors.border),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: HygColors.border),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: HygColors.goldStrong),
          ),
        ),
      ),
    );
  }
}

class _EmployeeFilterDropdown extends StatelessWidget {
  const _EmployeeFilterDropdown({
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final String value;
  final List<String> options;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      child: DropdownButtonFormField<String>(
        key: ValueKey(options.contains(value) ? value : options.first),
        initialValue: options.contains(value) ? value : options.first,
        isExpanded: true,
        dropdownColor: Colors.white,
        icon: const Icon(Icons.keyboard_arrow_down, color: Color(0xFF334155)),
        style: HygTypography.body.copyWith(color: Colors.black),
        decoration: InputDecoration(
          filled: true,
          fillColor: Colors.white,
          contentPadding: const EdgeInsets.symmetric(horizontal: 14),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: HygColors.border),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: HygColors.border),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: HygColors.goldStrong),
          ),
        ),
        items: options
            .map(
              (option) => DropdownMenuItem<String>(
                value: option,
                child: Text(option, overflow: TextOverflow.ellipsis),
              ),
            )
            .toList(growable: false),
        onChanged: onChanged,
      ),
    );
  }
}

class _EmployeeFilterIconButton extends StatelessWidget {
  const _EmployeeFilterIconButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.filled = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: 44,
      child: IconButton(
        tooltip: tooltip,
        style: IconButton.styleFrom(
          backgroundColor: filled ? HygColors.gold : Colors.white,
          foregroundColor: HygColors.ink,
          side: BorderSide(color: filled ? HygColors.gold : Colors.black),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
        onPressed: onPressed,
        icon: Icon(icon, size: 20),
      ),
    );
  }
}

class EmployeePagination extends StatelessWidget {
  const EmployeePagination({
    required this.currentPage,
    required this.pageCount,
    required this.totalEmployees,
    required this.employeesPerPage,
    required this.onPageSelected,
    this.itemLabel = 'employees',
    this.backgroundColor,
    this.borderColor = const Color(0xFFCBD5E1),
    super.key,
  });

  final int currentPage;
  final int pageCount;
  final int totalEmployees;
  final int employeesPerPage;
  final ValueChanged<int> onPageSelected;
  final String itemLabel;
  final Color? backgroundColor;
  final Color borderColor;

  List<int> get _visiblePages {
    final firstPage = math.max(
      0,
      math.min(currentPage - 2, math.max(0, pageCount - 5)),
    );
    return List.generate(math.min(5, pageCount), (index) => firstPage + index);
  }

  @override
  Widget build(BuildContext context) {
    final firstEmployee = currentPage * employeesPerPage + 1;
    final lastEmployee = math.min(
      firstEmployee + employeesPerPage - 1,
      totalEmployees,
    );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: backgroundColor,
        border: Border.all(color: borderColor),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Showing $firstEmployee-$lastEmployee of $totalEmployees $itemLabel',
              style: HygTypography.body.copyWith(
                color: HygColors.ink,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          _YellowPageButton(
            icon: Icons.chevron_left,
            tooltip: 'Previous page',
            onPressed: currentPage == 0
                ? null
                : () => onPageSelected(currentPage - 1),
          ),
          const SizedBox(width: 6),
          ..._visiblePages.expand(
            (page) => [
              _YellowPageButton(
                label: '${page + 1}',
                isSelected: page == currentPage,
                onPressed: () => onPageSelected(page),
              ),
              const SizedBox(width: 6),
            ],
          ),
          _YellowPageButton(
            icon: Icons.chevron_right,
            tooltip: 'Next page',
            onPressed: currentPage == pageCount - 1
                ? null
                : () => onPageSelected(currentPage + 1),
          ),
        ],
      ),
    );
  }
}

class _YellowPageButton extends StatelessWidget {
  const _YellowPageButton({
    this.label,
    this.icon,
    this.tooltip,
    this.isSelected = false,
    this.onPressed,
  });

  final String? label;
  final IconData? icon;
  final String? tooltip;
  final bool isSelected;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: 34,
      child: FilledButton(
        style: FilledButton.styleFrom(
          padding: EdgeInsets.zero,
          backgroundColor: isSelected ? HygColors.goldStrong : Colors.white,
          disabledBackgroundColor: const Color(0xFFF8FAFC),
          foregroundColor: HygColors.ink,
          disabledForegroundColor: const Color(0xFF94A3B8),
          side: BorderSide(
            color: isSelected ? HygColors.goldStrong : HygColors.border,
          ),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
        onPressed: onPressed,
        child: icon == null
            ? Text(label!, style: const TextStyle(fontWeight: FontWeight.w800))
            : Tooltip(message: tooltip!, child: Icon(icon, size: 19)),
      ),
    );
  }
}

class EmployeeDeleteDialog extends StatefulWidget {
  const EmployeeDeleteDialog({required this.employee, super.key});

  final EmployeePreview employee;

  @override
  State<EmployeeDeleteDialog> createState() => _EmployeeDeleteDialogState();
}

class _EmployeeDeleteDialogState extends State<EmployeeDeleteDialog> {
  var _mode = EmployeeDeleteMode.soft;

  @override
  Widget build(BuildContext context) {
    final isHardDelete = _mode == EmployeeDeleteMode.hard;

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      title: const Text('Delete employee?'),
      content: SizedBox(
        width: 520,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Choose how to remove "${widget.employee.name}".',
              style: HygTypography.tableBody,
            ),
            const SizedBox(height: 14),
            RadioGroup<EmployeeDeleteMode>(
              groupValue: _mode,
              onChanged: (value) => setState(() => _mode = value!),
              child: const Column(
                children: [
                  Material(
                    color: Colors.transparent,
                    child: RadioListTile<EmployeeDeleteMode>(
                      value: EmployeeDeleteMode.soft,
                      title: Text('Soft delete'),
                      subtitle: Text(
                        'Set the employee to inactive and disable portal access. Records remain available for HR history.',
                      ),
                    ),
                  ),
                  Material(
                    color: Colors.transparent,
                    child: RadioListTile<EmployeeDeleteMode>(
                      value: EmployeeDeleteMode.hard,
                      title: Text('Hard delete'),
                      subtitle: Text(
                        'Permanently delete the login, profile, ESARF, leave, discount, and related employee data.',
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (isHardDelete) ...[
              const SizedBox(height: 8),
              Text(
                'Hard delete cannot be undone.',
                style: HygTypography.tableBody.copyWith(
                  color: const Color(0xFFDC2626),
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: isHardDelete
                ? const Color(0xFFDC2626)
                : const Color(0xFFF59E0B),
            foregroundColor: isHardDelete ? Colors.white : HygColors.ink,
          ),
          onPressed: () => Navigator.of(context).pop(_mode),
          icon: const Icon(Icons.delete_outline, size: 17),
          label: Text(isHardDelete ? 'Permanently Delete' : 'Set Inactive'),
        ),
      ],
    );
  }
}
