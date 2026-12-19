part of '../main.dart';

enum EmployeeDeleteMode { soft, hard }

class EmployeePreview {
  const EmployeePreview({
    required this.id,
    required this.name,
    required this.initial,
    this.firstName,
    this.middleName,
    this.lastName,
    this.suffix,
    required this.email,
    required this.phone,
    required this.photoUrl,
    required this.idNumber,
    required this.company,
    required this.companyName,
    required this.departmentName,
    required this.positionName,
    required this.roleDepartment,
    required this.hired,
    required this.rawHiredDate,
    this.rawBirthDate,
    required this.createdAt,
    required this.status,
    required this.avatarColor,
  });

  final String id;
  final String name;
  final String initial;
  final String? firstName;
  final String? middleName;
  final String? lastName;
  final String? suffix;
  final String? email;
  final String? phone;
  final String? photoUrl;
  final String idNumber;
  final String company;
  final String companyName;
  final String departmentName;
  final String positionName;
  final String roleDepartment;
  final String hired;
  final String? rawHiredDate;
  final String? rawBirthDate;
  final DateTime? createdAt;
  final String status;
  final Color avatarColor;

  int? get yearsOfService {
    final raw = (rawHiredDate?.trim().isNotEmpty == true)
        ? rawHiredDate!.trim()
        : hired.trim();
    if (raw.isEmpty || raw == '-' || raw == '—') return null;

    final parsed = DateTime.tryParse(raw);
    if (parsed == null) return null;

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final start = DateTime(parsed.year, parsed.month, parsed.day);
    if (start.isAfter(today)) return null;

    int years = today.year - start.year;
    int months = today.month - start.month;
    int days = today.day - start.day;

    if (days < 0) {
      months -= 1;
    }
    if (months < 0) {
      years -= 1;
    }
    return years < 0 ? 0 : years;
  }

  String get employmentDuration {
    final raw = (rawHiredDate?.trim().isNotEmpty == true)
        ? rawHiredDate!.trim()
        : hired.trim();
    if (raw.isEmpty || raw == '-' || raw == '—') return '—';

    final parsed = DateTime.tryParse(raw);
    if (parsed == null) return '—';

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final start = DateTime(parsed.year, parsed.month, parsed.day);
    if (start.isAfter(today)) return '—';

    int years = today.year - start.year;
    int months = today.month - start.month;
    int days = today.day - start.day;

    if (days < 0) {
      final prevMonthDays = DateTime(today.year, today.month, 0).day;
      days += prevMonthDays;
      months -= 1;
    }
    if (months < 0) {
      months += 12;
      years -= 1;
    }

    if (years > 0 && months > 0) {
      return '$years ${years == 1 ? 'yr' : 'yrs'} $months ${months == 1 ? 'mo' : 'mos'}';
    }
    if (years > 0) {
      return '$years ${years == 1 ? 'yr' : 'yrs'}';
    }
    if (months > 0) {
      return '$months ${months == 1 ? 'mo' : 'mos'}';
    }
    return '$days ${days == 1 ? 'day' : 'days'}';
  }
}

class EmployeeRoleAssignment {
  const EmployeeRoleAssignment({
    required this.companyName,
    required this.departmentName,
    required this.positionName,
  });

  final String companyName;
  final String departmentName;
  final String positionName;

  Map<String, dynamic> toJson() => {
    'company_name': companyName,
    'department_name': departmentName,
    'position_name': positionName,
  };
}

class EmployeeProfilePayload {
  const EmployeeProfilePayload({
    required this.firstName,
    required this.middleName,
    required this.lastName,
    required this.suffix,
    required this.birthDate,
    required this.gender,
    required this.civilStatus,
    required this.phone,
    required this.email,
    required this.company,
    required this.department,
    required this.store,
    this.additionalStores = const [],
    this.additionalRoleAssignments = const [],
    required this.position,
    required this.dateHired,
    required this.employeeType,
    required this.employmentStatus,
    required this.schedule,
    required this.dayOffDay,
    required this.reasonOfInactivity,
    required this.dateInactive,
    required this.payrollClass,
    required this.tin,
    required this.sss,
    required this.pagibig,
    required this.philhealth,
    required this.bankType,
    required this.accountNo,
    required this.presentAddress,
    required this.emergencyContact,
    required this.emergencyContactNo,
    required this.zipCode,
    required this.socialMediaType,
    required this.socialMediaDetail,
    required this.otherPhone,
    required this.permanentAddress,
    required this.religion,
    required this.height,
    required this.weight,
    required this.elementarySchool,
    required this.elementaryYear,
    required this.secondarySchool,
    required this.secondaryYear,
    required this.collegeSchool,
    required this.collegeYear,
    required this.collegeCourse,
    required this.yearGraduated,
    required this.fatherName,
    required this.fatherOccupation,
    required this.motherMaidenName,
    required this.motherOccupation,
    required this.numberOfSiblings,
    required this.birthOrder,
    required this.spouseName,
    required this.spouseOccupation,
    required this.spouseContact,
    required this.childrenNames,
    required this.childrenCount,
  });

  final String firstName;
  final String middleName;
  final String lastName;
  final String suffix;
  final String? birthDate;
  final String? gender;
  final String? civilStatus;
  final String? phone;
  final String email;
  final String? company;
  final String? department;
  final String? store;
  final List<String> additionalStores;
  final List<EmployeeRoleAssignment> additionalRoleAssignments;
  final String? position;
  final String? dateHired;
  final String employeeType;
  final String employmentStatus;
  final String schedule;
  final String dayOffDay;
  final String reasonOfInactivity;
  final String dateInactive;
  final String payrollClass;
  final String tin;
  final String sss;
  final String pagibig;
  final String philhealth;
  final String bankType;
  final String accountNo;
  final String presentAddress;
  final String emergencyContact;
  final String emergencyContactNo;
  final String zipCode;
  final String socialMediaType;
  final String socialMediaDetail;
  final String otherPhone;
  final String permanentAddress;
  final String religion;
  final String height;
  final String weight;
  final String elementarySchool;
  final String elementaryYear;
  final String secondarySchool;
  final String secondaryYear;
  final String collegeSchool;
  final String collegeYear;
  final String collegeCourse;
  final String yearGraduated;
  final String fatherName;
  final String fatherOccupation;
  final String motherMaidenName;
  final String motherOccupation;
  final String numberOfSiblings;
  final String birthOrder;
  final String spouseName;
  final String spouseOccupation;
  final String spouseContact;
  final String childrenNames;
  final String childrenCount;
}

class EmployeeProfileDetails {
  const EmployeeProfileDetails({
    this.idNumber,
    this.firstName,
    this.middleName,
    this.lastName,
    this.suffix,
    this.birthDate,
    this.gender,
    this.civilStatus,
    this.email,
    this.phone,
    this.zipCode,
    this.socialMediaType,
    this.socialMediaDetail,
    this.otherPhone,
    this.presentAddress,
    this.permanentAddress,
    this.dateHired,
    this.religion,
    this.height,
    this.weight,
    this.employeeType,
    this.employmentStatus,
    this.schedule,
    this.dayOffDay,
    this.reasonOfInactivity,
    this.dateInactive,
    this.payrollClass,
    this.bankType,
    this.companyName,
    this.departmentName,
    this.storeName,
    this.additionalStores = const [],
    this.additionalRoleAssignments = const [],
    this.positionName,
    this.tin,
    this.sss,
    this.pagibig,
    this.philhealth,
    this.accountNo,
    this.emergencyContact,
    this.emergencyContactNo,
    this.elementarySchool,
    this.elementaryYear,
    this.secondarySchool,
    this.secondaryYear,
    this.collegeSchool,
    this.collegeYear,
    this.collegeCourse,
    this.yearGraduated,
    this.fatherName,
    this.fatherOccupation,
    this.motherMaidenName,
    this.motherOccupation,
    this.numberOfSiblings,
    this.birthOrder,
    this.spouseName,
    this.spouseOccupation,
    this.spouseContact,
    this.childrenNames,
    this.childrenCount,
  });

  final String? idNumber;
  final String? firstName;
  final String? middleName;
  final String? lastName;
  final String? suffix;
  final String? birthDate;
  final String? gender;
  final String? civilStatus;
  final String? email;
  final String? phone;
  final String? zipCode;
  final String? socialMediaType;
  final String? socialMediaDetail;
  final String? otherPhone;
  final String? presentAddress;
  final String? permanentAddress;
  final String? dateHired;
  final String? religion;
  final String? height;
  final String? weight;
  final String? employeeType;
  final String? employmentStatus;
  final String? schedule;
  final String? dayOffDay;
  final String? reasonOfInactivity;
  final String? dateInactive;
  final String? payrollClass;
  final String? bankType;
  final String? companyName;
  final String? departmentName;
  final String? storeName;
  final List<String> additionalStores;
  final List<EmployeeRoleAssignment> additionalRoleAssignments;
  final String? positionName;
  final String? tin;
  final String? sss;
  final String? pagibig;
  final String? philhealth;
  final String? accountNo;
  final String? emergencyContact;
  final String? emergencyContactNo;
  final String? elementarySchool;
  final String? elementaryYear;
  final String? secondarySchool;
  final String? secondaryYear;
  final String? collegeSchool;
  final String? collegeYear;
  final String? collegeCourse;
  final String? yearGraduated;
  final String? fatherName;
  final String? fatherOccupation;
  final String? motherMaidenName;
  final String? motherOccupation;
  final String? numberOfSiblings;
  final String? birthOrder;
  final String? spouseName;
  final String? spouseOccupation;
  final String? spouseContact;
  final String? childrenNames;
  final String? childrenCount;
}

class CompanyPreview {
  const CompanyPreview({
    required this.id,
    required this.name,
    required this.initials,
    this.logoUrl,
    required this.contactNumber,
    required this.address,
    required this.status,
  });

  final String id;
  final String name;
  final String initials;
  final String? logoUrl;
  final String contactNumber;
  final String address;
  final String status;
}

class DepartmentPreview {
  const DepartmentPreview({
    required this.id,
    required this.name,
    required this.employeeCount,
    required this.created,
    required this.updated,
  });

  final String id;
  final String name;
  final int employeeCount;
  final String created;
  final String updated;
}

class PositionPreview {
  const PositionPreview({
    required this.id,
    required this.name,
    required this.authorityLevel,
    required this.employeeCount,
    required this.created,
    required this.updated,
  });

  final String id;
  final String name;
  final int authorityLevel;
  final int employeeCount;
  final String created;
  final String updated;
}

class DepartmentPositionCatalogPreview {
  const DepartmentPositionCatalogPreview({
    required this.departmentId,
    required this.departmentName,
    required this.positionId,
    required this.positionName,
    required this.authorityLevel,
    required this.employeeCount,
  });

  final String departmentId;
  final String departmentName;
  final String? positionId;
  final String? positionName;
  final int? authorityLevel;
  final int employeeCount;
}

class AdminPositionCatalogPreview {
  const AdminPositionCatalogPreview({
    required this.positionId,
    required this.positionName,
    required this.employeeCount,
  });

  final String positionId;
  final String positionName;
  final int employeeCount;
}

class RegisteredUserPreview {
  const RegisteredUserPreview({
    required this.userProfileId,
    required this.authUserId,
    required this.username,
    required this.email,
    required this.appRole,
    required this.isActive,
    required this.isBanned,
    required this.employeeId,
    required this.employeeNo,
    required this.fullName,
    required this.photoUrl,
    required this.employmentStatus,
    required this.leaveCreditDays,
    required this.leaveUsedDays,
    required this.leaveRemainingDays,
    this.offsetBalanceHours,
    required this.registeredAt,
    this.rawRegisteredAt,
    required this.emailConfirmedAt,
    required this.lastSignInAt,
  });

  final String userProfileId;
  final String authUserId;
  final String username;
  final String email;
  final String appRole;
  final bool isActive;
  final bool isBanned;
  final String? employeeId;
  final String employeeNo;
  final String fullName;
  final String? photoUrl;
  final String employmentStatus;
  final double? leaveCreditDays;
  final double? leaveUsedDays;
  final double? leaveRemainingDays;
  final double? offsetBalanceHours;
  final String registeredAt;
  final String? rawRegisteredAt;
  final String emailConfirmedAt;
  final String lastSignInAt;
}

class BalanceTransactionRecord {
  const BalanceTransactionRecord({
    required this.id,
    this.userProfileId,
    required this.employeeId,
    required this.employeeNo,
    required this.fullName,
    required this.username,
    this.photoUrl,
    required this.balanceType,
    required this.category,
    required this.title,
    required this.subtitle,
    required this.amount,
    required this.unit,
    this.balanceAfter,
    this.reason,
    this.actorName,
    this.requestId,
    this.requestStatus,
    required this.createdAt,
    this.dateFrom,
    this.dateTo,
    this.sourceTable,
  });

  final String id;
  final String? userProfileId;
  final String employeeId;
  final String employeeNo;
  final String fullName;
  final String username;
  final String? photoUrl;
  final String balanceType; // 'leave' or 'offset'
  final String category; // 'earn', 'allocation', 'deduction', 'use', 'refund'
  final String title;
  final String subtitle;
  final double amount; // signed: + or -
  final String unit; // 'days' or 'hours'
  final double? balanceAfter;
  final String? reason;
  final String? actorName;
  final String? requestId;
  final String? requestStatus;
  final DateTime createdAt;
  final String? dateFrom;
  final String? dateTo;
  final String? sourceTable;

  bool get isLeave => balanceType == 'leave';
  bool get isOffset => balanceType == 'offset';
  bool get isDeduction => amount < 0 || category == 'deduction' || category == 'use';
}

class StorePreview {
  const StorePreview({
    required this.id,
    required this.name,
    required this.companyName,
    required this.clusterName,
    required this.employeeCount,
    required this.created,
    required this.updated,
  });

  final String id;
  final String name;
  final String companyName;
  final String clusterName;
  final int employeeCount;
  final String created;
  final String updated;
}

class ClusterPreview {
  const ClusterPreview({
    required this.id,
    required this.name,
    required this.companyName,
    required this.storeCount,
    required this.storeNames,
    required this.created,
    required this.updated,
  });

  final String id;
  final String name;
  final String companyName;
  final int storeCount;
  final String storeNames;
  final String created;
  final String updated;
}

class AreaPreview {
  const AreaPreview({
    required this.id,
    required this.name,
    required this.clusterCount,
    required this.storeCount,
    required this.clusterNames,
    required this.created,
    required this.updated,
  });

  final String id;
  final String name;
  final int clusterCount;
  final int storeCount;
  final String clusterNames;
  final String created;
  final String updated;
}

class AuthorityCandidatePreview {
  const AuthorityCandidatePreview({
    required this.employeeId,
    required this.employeeNo,
    required this.fullName,
    required this.positionId,
    required this.positionName,
    required this.positionLevel,
    required this.functionId,
    required this.functionName,
    required this.areaId,
    required this.areaName,
    required this.clusterId,
    required this.clusterName,
    required this.storeId,
    required this.storeName,
    required this.companyName,
    required this.departmentId,
    required this.departmentName,
    required this.currentAuthorityLevel,
  });

  final String employeeId;
  final String employeeNo;
  final String fullName;
  final String positionId;
  final String positionName;
  final int? positionLevel;
  final String functionId;
  final String functionName;
  final String? areaId;
  final String areaName;
  final String? clusterId;
  final String clusterName;
  final String? storeId;
  final String storeName;
  final String companyName;
  final String? departmentId;
  final String departmentName;
  final int? currentAuthorityLevel;
}

class StoreRouteScopePreview {
  const StoreRouteScopePreview({
    required this.departmentId,
    required this.departmentName,
    required this.storeId,
    required this.storeName,
    required this.areaId,
    required this.areaName,
    required this.clusterId,
    required this.clusterName,
    required this.routeApprovers,
  });

  final String? departmentId;
  final String departmentName;
  final String storeId;
  final String storeName;
  final String? areaId;
  final String areaName;
  final String? clusterId;
  final String clusterName;
  final Map<int, List<String>> routeApprovers;
}

class AdminPositionAuthorityPreview {
  const AdminPositionAuthorityPreview({
    required this.positionId,
    required this.positionName,
    required this.authorityLevel,
    required this.employeeCount,
  });

  final String positionId;
  final String positionName;
  final int? authorityLevel;
  final int employeeCount;

  AdminPositionAuthorityPreview copyWith({int? authorityLevel}) {
    return AdminPositionAuthorityPreview(
      positionId: positionId,
      positionName: positionName,
      authorityLevel: authorityLevel ?? this.authorityLevel,
      employeeCount: employeeCount,
    );
  }
}

class DepartmentLadderPreview {
  const DepartmentLadderPreview({
    required this.departmentId,
    required this.departmentName,
    required this.routeLevels,
    required this.routeRoles,
  });

  final String departmentId;
  final String departmentName;
  final List<int> routeLevels;
  final Map<int, DepartmentRouteRole> routeRoles;
}

class DepartmentRouteRole {
  const DepartmentRouteRole({
    required this.positionId,
    required this.positionName,
  });

  final String positionId;
  final String positionName;
}

class DepartmentLadderUpdate {
  const DepartmentLadderUpdate({required this.levels, required this.roles});

  final List<int> levels;
  final Map<int, String> roles;
}

enum AdminRequestCategory { esarf, leave, travelOrder, perk }

class AdminRequestItem {
  AdminRequestItem({
    required this.requestId,
    required this.requestTypeCode,
    required this.requestTypeName,
    required this.status,
    required this.submittedAt,
    required this.finalApprovedAt,
    required this.rejectedAt,
    required this.rejectedReason,
    required this.employeeId,
    required this.employeeNo,
    required this.employeeName,
    required this.employeePhoto,
    required this.departmentName,
    required this.positionName,
    required this.companyName,
    required this.storeName,
    required this.dateFrom,
    required this.dateTo,
    required this.timeFrom,
    required this.timeTo,
    required this.timeSchedule,
    required this.dayOff,
    required this.payrollClass,
    required this.transactionType,
    required this.totalHours,
    required this.leaveType,
    required this.leaveCategory,
    required this.leaveCredits,
    required this.startDate,
    required this.endDate,
    required this.totalDays,
    required this.paidDays,
    required this.unpaidDays,
    required this.reason,
    required this.perkApprovalCode,
    required this.perkAmount,
    required this.perkDiscountAmount,
    required this.perkFinalAmount,
    required this.perkBenefit,
    required this.perkProductName,
    required this.perkQuantity,
    required this.approvalSummary,
    this.entries = const [],
    this.rawRow = const {},
    this.remarks,
  });

  final String requestId;
  final String requestTypeCode;
  final String requestTypeName;
  final String status;
  final String? submittedAt;
  final String? finalApprovedAt;
  final String? rejectedAt;
  final String? rejectedReason;
  final String? employeeId;
  final String? employeeNo;
  final String? employeeName;
  final String? employeePhoto;
  final String? departmentName;
  final String? positionName;
  final String? companyName;
  final String? storeName;
  final String? dateFrom;
  final String? dateTo;
  final String? timeFrom;
  final String? timeTo;
  final String? timeSchedule;
  final String? dayOff;
  final String? payrollClass;
  final String? transactionType;
  final double? totalHours;
  final String? leaveType;
  final String? leaveCategory;
  double? leaveCredits;
  String? userProfileId;
  final String? startDate;
  final String? endDate;
  final double? totalDays;
  final double? paidDays;
  final double? unpaidDays;
  final String? reason;
  final String? perkApprovalCode;
  final double? perkAmount;
  final double? perkDiscountAmount;
  final double? perkFinalAmount;
  final String? perkBenefit;
  final String? perkProductName;
  final int? perkQuantity;
  final List<Map<String, dynamic>> approvalSummary;
  List<EsarfEntryItem> entries;
  final Map<String, dynamic> rawRow;
  final String? remarks;

  AdminRequestCategory get category {
    if (isAutoApprovedBirthdayGrant) {
      return AdminRequestCategory.leave;
    }
    final code = requestTypeCode.trim().toLowerCase();
    final name = requestTypeName.trim().toLowerCase();
    final trans = (transactionType ?? '').trim().toLowerCase();
    if (code == 'travel_order' ||
        code == 'travel' ||
        code == 'official_travel' ||
        code == 'official_travel_order' ||
        code == 'to' ||
        name.contains('travel order') ||
        name.contains('official travel') ||
        trans.contains('travel order') ||
        trans.contains('official travel')) {
      return AdminRequestCategory.travelOrder;
    }
    if (code == 'discount' ||
        code == 'charge' ||
        code.contains('perk') ||
        code.contains('discount') ||
        code.contains('charge') ||
        name.contains('perk') ||
        name.contains('discount') ||
        name.contains('charge') ||
        (perkApprovalCode != null && perkApprovalCode!.trim().isNotEmpty) ||
        perkAmount != null ||
        (perkProductName != null && perkProductName!.trim().isNotEmpty) ||
        (perkBenefit != null && perkBenefit!.trim().isNotEmpty)) {
      return AdminRequestCategory.perk;
    }
    if (code.contains('leave') ||
        code.contains('vl') ||
        code.contains('sl') ||
        code.contains('sil') ||
        code.contains('bl') ||
        code.contains('spl') ||
        code.contains('pl') ||
        code.contains('ml') ||
        name.contains('leave')) {
      return AdminRequestCategory.leave;
    }
    return AdminRequestCategory.esarf;
  }

  bool get isOffsetRequest {
    final code = requestTypeCode.trim().toLowerCase();
    final name = requestTypeName.trim().toLowerCase();
    final tx = (transactionType ?? '').trim().toLowerCase();
    final r = (reason ?? '').trim().toLowerCase();
    return code.contains('offset') ||
        name.contains('offset') ||
        tx.contains('offset') ||
        r.contains('offset');
  }

  DateTime? get submittedDateTime {
    final raw = submittedAt?.trim();
    if (raw != null && raw.isNotEmpty) {
      final parsed = DateTime.tryParse(raw);
      if (parsed != null) return parsed;
    }
    final df = dateFrom?.trim();
    if (df != null && df.isNotEmpty) {
      final parsed = DateTime.tryParse(df);
      if (parsed != null) return parsed;
    }
    final sd = startDate?.trim();
    if (sd != null && sd.isNotEmpty) {
      final parsed = DateTime.tryParse(sd);
      if (parsed != null) return parsed;
    }
    final fa = finalApprovedAt?.trim();
    if (fa != null && fa.isNotEmpty) {
      final parsed = DateTime.tryParse(fa);
      if (parsed != null) return parsed;
    }
    return null;
  }

  /// Official Travel Order reference number formatted as TO-YYYY-MMDD.
  /// YYYY is the year and MMDD is the month and day the request was submitted.
  String get travelOrderNo {
    DateTime? dt = submittedDateTime;
    if (dt != null) {
      if (dt.isUtc) {
        dt = dt.toLocal();
      }
    } else {
      dt = DateTime.now();
    }
    final year = dt.year.toString().padLeft(4, '0');
    final mm = dt.month.toString().padLeft(2, '0');
    final dd = dt.day.toString().padLeft(2, '0');
    return 'TO-$year-$mm$dd';
  }

  bool get isAutoApprovedBirthdayGrant {
    final cat = (leaveCategory ?? '').trim().toLowerCase();
    final r = (reason ?? '').trim().toLowerCase();
    final rm = (remarks ?? '').trim().toLowerCase();
    final reqId = requestId.trim();

    final isBirthdayCat = cat == 'birthday leave grant' ||
        cat == 'birthday leave' ||
        cat.contains('birthday');

    final isSingleDayOrApproved = totalDays == 1 ||
        (paidDays == 1 && (unpaidDays ?? 0) == 0) ||
        status.toLowerCase() == 'approved';

    return reqId.startsWith('bday_leave_') ||
        (isBirthdayCat && isSingleDayOrApproved) ||
        r == 'auto-approved birthday leave grant' ||
        r.contains('birthday leave grant') ||
        rm.contains('birthday leave grant') ||
        (approvalSummary.isNotEmpty &&
            ((approvalSummary.first['approver_name'] ?? '').toString().trim() ==
                    'HYG Portal System' ||
                (approvalSummary.first['name'] ?? '').toString().trim() ==
                    'HYG Portal System'));
  }

  bool get isAppliedForPassedDays {
    final sub = submittedDateTime;
    if (sub == null) return false;

    try {
      final subPh = sub.isUtc ? sub.add(const Duration(hours: 8)) : sub;
      final subDateStr =
          '${subPh.year.toString().padLeft(4, '0')}-${subPh.month.toString().padLeft(2, '0')}-${subPh.day.toString().padLeft(2, '0')}';
      final subMins = subPh.hour * 60 + subPh.minute;

      // If we have entries, check if all OT entries were for passed dates/times
      final otEntries = entries.where((e) {
        final tx = (e.transactionType ?? '').toLowerCase();
        return tx.contains('ot') || tx.contains('overtime');
      }).toList();

      if (otEntries.isNotEmpty) {
        final anyScheduledInFuture = otEntries.any((e) {
          final df = (e.dateFrom ?? '').trim();
          if (df.isEmpty) return false;
          if (df.compareTo(subDateStr) > 0) return true; // Scheduled in future
          if (df == subDateStr && e.timeFrom != null && e.timeFrom!.trim().isNotEmpty) {
            final parts = e.timeFrom!.trim().split(':');
            final tfHour = int.tryParse(parts[0]) ?? 0;
            final tfMin = parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0;
            return (tfHour * 60 + tfMin) > subMins; // Scheduled later today
          }
          return false;
        });
        return !anyScheduledInFuture;
      }

      final df = (dateFrom ?? '').trim();
      if (df.isEmpty) return false;
      if (df.compareTo(subDateStr) < 0) {
        return true; // Applied on a date AFTER the request date
      }
      if (df == subDateStr && timeFrom != null && timeFrom!.trim().isNotEmpty) {
        final parts = timeFrom!.trim().split(':');
        final tfHour = int.tryParse(parts[0]) ?? 0;
        final tfMin = parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0;
        if (subMins >= (tfHour * 60 + tfMin)) {
          return true; // Applied after OT start time
        }
      }
    } catch (_) {}
    return false;
  }

  bool get isScheduledOtOrOffset {
    if (category != AdminRequestCategory.esarf) return false;

    final tx = (transactionType ?? '').trim().toLowerCase();
    final code = requestTypeCode.trim().toLowerCase();
    final name = requestTypeName.trim().toLowerCase();

    // Pure non-OT/Offset regular ESARF transactions can NEVER be scheduled OT or offset
    final isFio = tx.contains('fio') || tx.contains('punch');
    final isOb = tx.contains('ob') || tx.contains('official business');
    final isUt = tx.contains('undertime') || tx == 'ut';
    final isCs = tx.contains('change of schedule') || tx == 'cs';

    if ((isFio || isOb || isUt || isCs) && !tx.contains('offset') && tx != 'ot' && tx != 'overtime') {
      return false;
    }

    // Offset requests (excluding use_offset)
    if (code == 'use_offset' || tx.contains('use_offset') || tx.contains('use offset')) {
      return false;
    }
    if (code == 'offset_earn' || tx.contains('offset') || name.contains('offset')) {
      return true;
    }

    // Overtime
    if (tx == 'ot' ||
        tx == 'overtime' ||
        tx.contains('pre-approval') ||
        tx.contains('pre_approval') ||
        tx.contains('pre-approved') ||
        tx.contains('pre_approved') ||
        ((tx.contains('overtime') || tx.startsWith('ot ')) && !isFio && !isOb && !isUt && !isCs)) {
      return true;
    }

    return false;
  }

  bool get isShiftOrDatePassed {
    try {
      final nowUtc = DateTime.now().toUtc();
      final nowPh = nowUtc.add(const Duration(hours: 8));
      final todayStr =
          '${nowPh.year.toString().padLeft(4, '0')}-${nowPh.month.toString().padLeft(2, '0')}-${nowPh.day.toString().padLeft(2, '0')}';
      final nowMins = nowPh.hour * 60 + nowPh.minute;

      final df = (dateFrom ?? '').trim();
      if (df.isNotEmpty) {
        if (df.compareTo(todayStr) < 0) return true; // Date is in the past
        if (df == todayStr) {
          final tt = (timeTo ?? '').trim();
          if (tt.isNotEmpty) {
            final parts = tt.split(':');
            final h = int.tryParse(parts[0]) ?? 0;
            final m = parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0;
            if (nowMins >= (h * 60 + m)) return true; // Shift has ended
          } else {
            final tf = (timeFrom ?? '').trim();
            if (tf.isNotEmpty) {
              final parts = tf.split(':');
              final h = int.tryParse(parts[0]) ?? 0;
              final m = parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0;
              if (nowMins >= (h * 60 + m)) return true; // Shift has started
            }
          }
        }
      }

      if (entries.isNotEmpty) {
        final anyEntryPassed = entries.any((e) {
          final edf = (e.dateFrom ?? '').trim();
          if (edf.isEmpty) return false;
          if (edf.compareTo(todayStr) < 0) return true;
          if (edf == todayStr) {
            final ett = (e.timeTo ?? '').trim();
            if (ett.isNotEmpty) {
              final parts = ett.split(':');
              final h = int.tryParse(parts[0]) ?? 0;
              final m = parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0;
              return nowMins >= (h * 60 + m);
            }
            final etf = (e.timeFrom ?? '').trim();
            if (etf.isNotEmpty) {
              final parts = etf.split(':');
              final h = int.tryParse(parts[0]) ?? 0;
              final m = parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0;
              return nowMins >= (h * 60 + m);
            }
          }
          return false;
        });
        if (anyEntryPassed) return true;
      }
    } catch (_) {}
    return false;
  }

  bool get isPreApprovedStatus {
    final s = status.toLowerCase().trim();
    if (s == 'rejected' || s == 'cancelled' || s == 'validated' || s == 'approved') {
      return false;
    }

    // Pre-approved status is strictly for scheduled OT or Offset only
    if (!isScheduledOtOrOffset) {
      return false;
    }

    // If explicitly marked as pre_approved in database
    if (s == 'pre_approved' || s == 'pre-approved') {
      return true;
    }

    // If any approval step has already been rejected
    final hasStepRejected = approvalSummary.any(
      (a) => (a['status'] ?? '').toString().toLowerCase().trim() == 'rejected',
    );
    if (hasStepRejected) {
      return false;
    }

    // If explicitly submitted as OT for Pre-Approval
    final txLower = (transactionType ?? '').trim().toLowerCase();
    if (txLower.contains('pre-approval') || txLower.contains('pre_approval')) {
      return true;
    }

    // If request contains an Event or Activity (e.g. DYC, Caibiran Grand Opening)
    final r = (reason ?? '').trim().toLowerCase();
    if (RegExp(r'(?:^|[\s\[(])(event|activity):', caseSensitive: false).hasMatch(r)) {
      return true;
    }
    if (entries.any((e) {
      final er = (e.reason ?? '').trim().toLowerCase();
      final en = (e.eventName ?? '').trim();
      return en.isNotEmpty || RegExp(r'(?:^|[\s\[(])(event|activity):', caseSensitive: false).hasMatch(er);
    })) {
      return true;
    }

    // If applied ahead of time relative to submittedAt
    if (submittedAt != null && submittedAt!.isNotEmpty && dateFrom != null && dateFrom!.isNotEmpty) {
      try {
        final subDt = DateTime.parse(submittedAt!).toUtc().add(const Duration(hours: 8));
        final subDateStr =
            '${subDt.year.toString().padLeft(4, '0')}-${subDt.month.toString().padLeft(2, '0')}-${subDt.day.toString().padLeft(2, '0')}';
        final df = dateFrom!.trim();
        if (df.compareTo(subDateStr) > 0) return true;
        if (df == subDateStr) {
          final subMins = subDt.hour * 60 + subDt.minute;
          if (timeTo != null && timeTo!.isNotEmpty) {
            final parts = timeTo!.trim().split(':');
            final h = int.tryParse(parts[0]) ?? 0;
            final m = parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0;
            if ((h * 60 + m) >= subMins) return true;
          }
          if (timeFrom != null && timeFrom!.isNotEmpty) {
            final parts = timeFrom!.trim().split(':');
            final h = int.tryParse(parts[0]) ?? 0;
            final m = parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0;
            if ((h * 60 + m) >= subMins) return true;
          }
        }
      } catch (_) {}
    }

    return false;
  }

  bool get hasAnyApprovedStep => approvalSummary.any(
        (a) => (a['status'] ?? '').toString().toLowerCase().trim() == 'approved',
      );

  String get statusLabel {
    final s = status.toLowerCase().trim();
    if (s == 'validated') return 'Validated';
    if (s == 'rejected') return 'Rejected';
    if (s == 'cancelled') return 'Cancelled';
    if (isAutoApprovedBirthdayGrant) {
      return 'Approved';
    }
    if (isPreApprovedStatus || s == 'pre_approved' || s == 'pre-approved') {
      return hasAnyApprovedStep ? 'Pre-approved' : 'Pending';
    }
    if (s == 'pending') return 'Pending';
    if (s == 'approved') return 'Approved';
    if (s == 'needs_admin_review') return 'Needs Review';
    return status;
  }

  String get approverNames {
    if (isAutoApprovedBirthdayGrant) {
      return 'HYG Portal System';
    }
    if (approvalSummary.isEmpty) return '—';
    final names = approvalSummary
        .map(
          (entry) =>
              (entry['approver_name'] ?? entry['name'] ?? '').toString().trim(),
        )
        .where((name) => name.isNotEmpty)
        .toList(growable: false);
    if (names.isEmpty) return '—';
    return names.join(', ');
  }

  String get approverDetail {
    if (isAutoApprovedBirthdayGrant) {
      return 'HYG Portal System (Auto-Approved)';
    }
    if (approvalSummary.isEmpty) return 'No approvals recorded.';
    return approvalSummary
        .map((entry) {
          final posName = entry['approver_position_name']?.toString();
          final fallbackPosLevel = PositionDirectoryService.lookupAuthorityLevel(posName);
          final rawLevel = entry['position_level'] ??
              fallbackPosLevel ??
              entry['approver_level'] ??
              entry['level'] ??
              entry['required_level'] ??
              entry['route_level'];
          String level = '?';
          if (rawLevel != null) {
            String s = rawLevel.toString().trim();
            if (s.toLowerCase().startsWith('level')) {
              s = s.substring(5).trim();
            } else if (s.toUpperCase().startsWith('L')) {
              s = s.substring(1).trim();
            }
            if (s.isNotEmpty) {
              level = s;
            }
          }
          final name = (entry['approver_name'] ?? entry['name'] ?? 'Unknown')
              .toString()
              .trim();
          final status = (entry['status'] ?? 'pending').toString().trim();
          if (name.toLowerCase() == 'hyg portal system' ||
              name.toLowerCase().contains('email code')) {
            return '$name ($status)';
          }
          return 'L$level: $name ($status)';
        })
        .join('\n');
  }

  List<RequestProofItem> get proofs {
    final list = <RequestProofItem>[];
    for (final e in entries) {
      list.addAll(e.proofs);
    }
    if (list.isNotEmpty) return list;

    final rawReason = reason ?? remarks ?? '';
    return RequestProofItem.parseProofsFromText(rawReason, rawRow: rawRow);
  }

  String? get proofUrl {
    final all = proofs;
    if (all.isNotEmpty) return all.first.proofUrl;
    final direct = rawRow['proof_url'] ?? rawRow['attachment_url'] ?? rawRow['photo_url'];
    if (direct != null && direct.toString().trim().isNotEmpty) {
      return direct.toString().trim();
    }
    return null;
  }

  String? get proofTime {
    final all = proofs;
    if (all.isNotEmpty) {
      if (all.first.isGallery) return null;
      return all.first.proofTime;
    }
    final rawSource = rawRow['proof_source']?.toString().toLowerCase().trim();
    if (rawSource == 'gallery') return null;
    final direct = rawRow['proof_time'] ?? rawRow['timestamp'];
    if (direct != null && direct.toString().trim().isNotEmpty) return direct.toString().trim();
    return null;
  }

  String? get proofLocation {
    final all = proofs;
    if (all.isNotEmpty) {
      if (all.first.isGallery) return null;
      return all.first.proofLocation;
    }
    final rawSource = rawRow['proof_source']?.toString().toLowerCase().trim();
    if (rawSource == 'gallery') return null;
    final direct = rawRow['proof_location'] ?? rawRow['location_text'];
    if (direct != null && direct.toString().trim().isNotEmpty) return direct.toString().trim();
    return null;
  }

  String? get proofId {
    final all = proofs;
    if (all.isNotEmpty) {
      if (all.first.isGallery) return null;
      return all.first.proofId;
    }
    final rawSource = rawRow['proof_source']?.toString().toLowerCase().trim();
    if (rawSource == 'gallery') return null;
    final direct = rawRow['proof_id'] ?? rawRow['photo_proof_id'];
    if (direct != null && direct.toString().trim().isNotEmpty) return direct.toString().trim();
    return null;
  }

  String? get proofSource {
    final all = proofs;
    if (all.isNotEmpty) return all.first.proofSource;
    return rawRow['proof_source']?.toString() ?? rawRow['source']?.toString();
  }

  bool get isGallery {
    final all = proofs;
    if (all.isNotEmpty) return all.every((p) => p.isGallery);
    final src = proofSource?.toLowerCase().trim();
    if (src == 'gallery') return true;
    if (proofTime == null && proofLocation == null && proofId == null && src != 'camera' && src != 'photo_proof') {
      return true;
    }
    return false;
  }

  String? get department => departmentName;

  String get cleanReasonText {
    final r = reason ?? remarks ?? '';
    String cleaned = r
        .replaceAll(RegExp(r'\[Orig(?:inal)?(?:[_\s]*Hours)?:\s*[^\]]+\]', caseSensitive: false), '')
        .replaceAll(RegExp(r'\[Adjustment[_\s]*Reason:\s*[^\]]+\]', caseSensitive: false), '')
        .replaceAll(RegExp(r'\[Actual:\s*[\d.]+\s*hrs?\]', caseSensitive: false), '')
        .replaceAll(RegExp(r'\[Proof:\s*[^Suggested\]]+\]', caseSensitive: false), '')
        .replaceAll(RegExp(r'\[Proof:\s*([^\]]+)\]', caseSensitive: false), '')
        .replaceAll(RegExp(r'\[ProofTime:\s*([^\]]+)\]', caseSensitive: false), '')
        .replaceAll(RegExp(r'\[ProofLoc(?:ation)?:\s*([^\]]+)\]', caseSensitive: false), '')
        .replaceAll(RegExp(r'\[ProofId:\s*([^\]]+)\]', caseSensitive: false), '')
        .replaceAll(RegExp(r'\[ProofSource:\s*([^\]]+)\]', caseSensitive: false), '')
        .replaceAll(RegExp(r'\[OffsetSourceId:\s*[^\]]+\]', caseSensitive: false), '')
        .replaceAll(RegExp(r'\[OffsetSourceTxId:\s*[^\]]+\]', caseSensitive: false), '')
        .replaceAll(RegExp(r'\[OffsetSource:\s*[^\]]+\]', caseSensitive: false), '')
        .replaceAll(RegExp(r'\[OffsetSourceReason:\s*[^\]]+\]', caseSensitive: false), '')
        .replaceAll(RegExp(r'\[Break:\s*[^\]]+\]', caseSensitive: false), '')
        .replaceAll(RegExp(r'\[(?:PreApproved|Scheduled)\]\s*', caseSensitive: false), '')
        .replaceAll('[REJECTED]', '')
        .replaceAll('[APPROVED]', '')
        .replaceAll(RegExp(r'[ \t]{2,}'), ' ')
        .trim();

    final eventMatch = RegExp(r'\[Event:\s*([^\]]+)\]', caseSensitive: false).firstMatch(cleaned);
    if (eventMatch != null) {
      final evTitle = eventMatch.group(1)?.trim() ?? '';
      cleaned = cleaned.replaceAll(eventMatch.group(0)!, '').replaceAll(RegExp(r'[ \t]{2,}'), ' ').trim();
      if (!cleaned.toLowerCase().contains(evTitle.toLowerCase())) {
        cleaned = cleaned.isEmpty ? 'Event: $evTitle' : '$cleaned (Event: $evTitle)';
      }
    }
    return cleaned;
  }

  String? get offsetSourceLabel {
    final r = reason ?? remarks ?? '';
    return RegExp(r'\[OffsetSource:\s*([^\]]+)\]', caseSensitive: false)
        .firstMatch(r)
        ?.group(1)
        ?.trim();
  }

  String? get offsetSourceReason {
    final r = reason ?? remarks ?? '';
    return RegExp(r'\[OffsetSourceReason:\s*([^\]]+)\]', caseSensitive: false)
        .firstMatch(r)
        ?.group(1)
        ?.trim();
  }

  String? get origHours {
    final direct = rawRow['orig_hours']?.toString() ?? rawRow['original_hours']?.toString();
    if (direct != null && direct.trim().isNotEmpty) return direct.trim();
    final r = reason ?? remarks ?? '';
    final match = RegExp(r'\[Orig(?:inal)?(?:[_\s]*Hours)?:\s*([^\]]+)\]', caseSensitive: false).firstMatch(r);
    if (match != null) return match.group(1)?.trim();
    for (final e in entries) {
      if (e.origHours != null && e.origHours!.isNotEmpty) return e.origHours;
    }
    return null;
  }

  String? get actualHours {
    final direct = rawRow['actual_hours']?.toString();
    if (direct != null && direct.trim().isNotEmpty) return direct.trim();
    final r = reason ?? remarks ?? '';
    final match = RegExp(r'\[Actual:\s*([\d.]+)\s*hrs?\]', caseSensitive: false).firstMatch(r);
    if (match != null) return match.group(1)?.trim();
    for (final e in entries) {
      if (e.actualHours != null && e.actualHours!.isNotEmpty) return e.actualHours;
    }
    return null;
  }

  String? get adjustmentReason {
    final direct = rawRow['adjustment_reason']?.toString();
    if (direct != null && direct.trim().isNotEmpty) return direct.trim();
    final r = reason ?? remarks ?? '';
    final match = RegExp(r'\[Adjustment[_\s]*Reason:\s*([^\]]+)\]', caseSensitive: false).firstMatch(r);
    if (match != null) return match.group(1)?.trim();
    for (final e in entries) {
      if (e.adjustmentReason != null && e.adjustmentReason!.isNotEmpty) return e.adjustmentReason;
    }
    return null;
  }

  String? get breakTime {
    final r = reason ?? remarks ?? '';
    final breakMatch = RegExp(r'\[Break:\s*([^\]]+)\]', caseSensitive: false).firstMatch(r);
    if (breakMatch != null) {
      final inner = breakMatch.group(1)?.trim() ?? '';
      if (inner.isNotEmpty) {
        final parts = inner.split(RegExp(r'\s*(?:-|to)\s*', caseSensitive: false));
        if (parts.length == 2) {
          final f = _format12HourTime(parts[0].trim());
          final t = _format12HourTime(parts[1].trim());
          if (f.isNotEmpty && t.isNotEmpty) {
            return '$f - $t';
          }
        }
        final formatted = _format12HourTime(inner);
        return formatted.isNotEmpty ? formatted : inner;
      }
    }
    final bf = rawRow['break_from']?.toString()?.trim();
    final bt = rawRow['break_to']?.toString()?.trim();
    if (bf != null && bt != null && bf.isNotEmpty && bt.isNotEmpty) {
      final f = _format12HourTime(bf);
      final t = _format12HourTime(bt);
      return (f.isNotEmpty && t.isNotEmpty) ? '$f - $t' : '$bf - $bt';
    }
    final directBt = rawRow['break_time']?.toString()?.trim();
    if (directBt != null && directBt.isNotEmpty) {
      final formatted = _format12HourTime(directBt);
      return formatted.isNotEmpty ? formatted : directBt;
    }
    return null;
  }

  String? get breakFrom {
    final r = reason ?? remarks ?? '';
    final breakMatch = RegExp(r'\[Break:\s*([^\]]+)\]', caseSensitive: false).firstMatch(r);
    if (breakMatch != null) {
      final inner = breakMatch.group(1)?.trim() ?? '';
      final parts = inner.split(RegExp(r'\s*(?:-|to)\s*', caseSensitive: false));
      if (parts.isNotEmpty && parts[0].trim().isNotEmpty) {
        final f = _format12HourTime(parts[0].trim());
        return f.isNotEmpty ? f : parts[0].trim();
      }
    }
    final bf = rawRow['break_from']?.toString()?.trim();
    if (bf != null && bf.isNotEmpty) {
      final f = _format12HourTime(bf);
      return f.isNotEmpty ? f : bf;
    }
    return null;
  }

  String? get breakTo {
    final r = reason ?? remarks ?? '';
    final breakMatch = RegExp(r'\[Break:\s*([^\]]+)\]', caseSensitive: false).firstMatch(r);
    if (breakMatch != null) {
      final inner = breakMatch.group(1)?.trim() ?? '';
      final parts = inner.split(RegExp(r'\s*(?:-|to)\s*', caseSensitive: false));
      if (parts.length >= 2 && parts[1].trim().isNotEmpty) {
        final t = _format12HourTime(parts[1].trim());
        return t.isNotEmpty ? t : parts[1].trim();
      }
    }
    final bt = rawRow['break_to']?.toString()?.trim();
    if (bt != null && bt.isNotEmpty) {
      final t = _format12HourTime(bt);
      return t.isNotEmpty ? t : bt;
    }
    return null;
  }

  String get breakTimeText {
    final bt = breakTime;
    if (bt != null && bt.trim().isNotEmpty) {
      return bt.trim();
    }
    final bf = breakFrom;
    final bto = breakTo;
    if (bf != null && bto != null && bf.isNotEmpty && bto.isNotEmpty) {
      return '$bf - $bto';
    }
    return '';
  }


  factory AdminRequestItem.fromRow(Map<String, dynamic> row) {
    final approvalRaw = row['approval_summary'];
    List<Map<String, dynamic>> approvalList = const [];
    if (approvalRaw is List) {
      approvalList = approvalRaw
          .whereType<Map<String, dynamic>>()
          .map((rawStep) {
            final rawPosName = rawStep['approver_position_name']?.toString();
            final fallbackPosLevel = PositionDirectoryService.lookupAuthorityLevel(rawPosName);
            final resolvedLevel = rawStep['position_level'] ?? fallbackPosLevel;
            if (resolvedLevel != null) {
              final copy = Map<String, dynamic>.from(rawStep);
              copy['position_level'] = resolvedLevel;
              copy['approver_level'] = resolvedLevel;
              copy['level'] = resolvedLevel;
              return copy;
            }
            return rawStep;
          })
          .toList(growable: false);
    }

    final parsedEntries = EsarfEntryItem.parseEsarfEntriesFromReason(row);

    return AdminRequestItem(
      requestId: row['request_id']?.toString() ?? '',
      requestTypeCode: row['request_type_code']?.toString() ?? '',
      requestTypeName: row['request_type_name']?.toString() ?? '',
      status: row['status']?.toString() ?? 'pending',
      submittedAt: row['submitted_at']?.toString(),
      finalApprovedAt: row['final_approved_at']?.toString(),
      rejectedAt: row['rejected_at']?.toString(),
      rejectedReason: row['rejected_reason']?.toString(),
      employeeId: row['employee_id']?.toString(),
      employeeNo: row['employee_no']?.toString(),
      employeeName: row['employee_name']?.toString(),
      employeePhoto: row['employee_photo']?.toString(),
      departmentName: row['department_name']?.toString(),
      positionName: row['position_name']?.toString(),
      companyName: row['company_name']?.toString(),
      storeName: row['store_name']?.toString(),
      dateFrom: row['date_from']?.toString(),
      dateTo: row['date_to']?.toString(),
      timeFrom: row['time_from']?.toString(),
      timeTo: row['time_to']?.toString(),
      timeSchedule: row['time_schedule']?.toString(),
      dayOff: row['day_off']?.toString(),
      payrollClass: row['payroll_class']?.toString(),
      transactionType: row['transaction_type']?.toString(),
      totalHours: _parseDouble(row['total_hours']),
      leaveType: row['leave_type']?.toString(),
      leaveCategory: row['leave_category']?.toString(),
      leaveCredits: _parseDouble(row['leave_credits']) ?? _parseDouble(row['leave_credit_days']),
      startDate: row['start_date']?.toString(),
      endDate: row['end_date']?.toString(),
      totalDays: _parseDouble(row['total_days']),
      paidDays: _parseDouble(row['paid_days']),
      unpaidDays: _parseDouble(row['unpaid_days']),
      reason: row['reason']?.toString(),
      perkApprovalCode: row['perk_approval_code']?.toString(),
      perkAmount: _parseDouble(row['perk_amount']),
      perkDiscountAmount: _parseDouble(row['perk_discount_amount']),
      perkFinalAmount: _parseDouble(row['perk_final_amount']),
      perkBenefit: row['perk_benefit']?.toString(),
      perkProductName: row['perk_product_name']?.toString(),
      perkQuantity: _parseInt(row['perk_quantity']),
      approvalSummary: approvalList,
      entries: parsedEntries,
      rawRow: row,
      remarks: row['remarks']?.toString() ?? row['reason']?.toString(),
    );
  }

  static double? _parseDouble(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString());
  }

  static int? _parseInt(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    return int.tryParse(value.toString());
  }
}

class RequestProofItem {
  final String proofUrl;
  final String? proofTime;
  final String? proofLocation;
  final String? proofId;
  final String? proofSource;

  const RequestProofItem({
    required this.proofUrl,
    this.proofTime,
    this.proofLocation,
    this.proofId,
    this.proofSource,
  });

  bool get isGallery {
    final src = proofSource?.toLowerCase().trim();
    if (src == 'gallery') return true;
    if (proofTime == null && proofLocation == null && proofId == null && src != 'camera' && src != 'photo_proof') {
      return true;
    }
    return false;
  }

  static List<RequestProofItem> parseProofsFromText(String? rawReason, {Map<String, dynamic>? rawRow}) {
    final List<RequestProofItem> list = [];
    final text = rawReason ?? '';

    if (text.isNotEmpty) {
      final allProofMatches = RegExp(r'\[Proof:\s*([^\]]+)\]', caseSensitive: false).allMatches(text).toList();

      for (int i = 0; i < allProofMatches.length; i++) {
        final currentMatch = allProofMatches[i];
        final url = currentMatch.group(1)?.trim();
        if (url == null || url.isEmpty) continue;

        final startIndex = currentMatch.end;
        final nextIndex = (i + 1 < allProofMatches.length)
            ? allProofMatches[i + 1].start
            : text.length;
        final segment = text.substring(startIndex, nextIndex);

        final sourceMatch = RegExp(r'\[ProofSource:\s*([^\]]+)\]', caseSensitive: false).firstMatch(segment);
        final timeMatch = RegExp(r'\[ProofTime:\s*([^\]]+)\]', caseSensitive: false).firstMatch(segment);
        final locMatch = RegExp(r'\[ProofLoc(?:ation)?:\s*([^\]]+)\]', caseSensitive: false).firstMatch(segment);
        final idMatch = RegExp(r'\[ProofId:\s*([^\]]+)\]', caseSensitive: false).firstMatch(segment);

        final rawSource = sourceMatch?.group(1)?.trim().toLowerCase();
        final isExplicitGallery = rawSource == 'gallery' || RegExp(r'\[ProofSource:\s*gallery\]', caseSensitive: false).hasMatch(segment);
        final hasCameraDetails = (timeMatch != null || locMatch != null || idMatch != null);
        final isGallery = isExplicitGallery || (!hasCameraDetails && rawSource != 'camera' && rawSource != 'photo_proof');

        final time = isGallery ? null : timeMatch?.group(1)?.trim();
        final loc = isGallery ? null : locMatch?.group(1)?.trim();
        final id = isGallery ? null : idMatch?.group(1)?.trim();
        final source = isGallery ? 'gallery' : (rawSource ?? 'photo_proof');

        list.add(RequestProofItem(
          proofUrl: url,
          proofTime: (time != null && time.isNotEmpty) ? time : null,
          proofLocation: (loc != null && loc.isNotEmpty) ? loc : null,
          proofId: (id != null && id.isNotEmpty) ? id : null,
          proofSource: source,
        ));
      }
    }

    if (list.isEmpty && rawRow != null) {
      final directUrl = rawRow['proof_url'] ?? rawRow['attachment_url'] ?? rawRow['photo_url'];
      if (directUrl != null && directUrl.toString().trim().isNotEmpty) {
        final rawSource = (rawRow['proof_source'] ?? rawRow['source'])?.toString().trim().toLowerCase();
        final directTime = rawRow['proof_time'] ?? rawRow['timestamp'];
        final directLoc = rawRow['proof_location'] ?? rawRow['location_text'];
        final directId = rawRow['proof_id'] ?? rawRow['photo_proof_id'];

        final isExplicitGallery = rawSource == 'gallery';
        final hasCameraDetails = (directTime != null && directTime.toString().trim().isNotEmpty) ||
            (directLoc != null && directLoc.toString().trim().isNotEmpty) ||
            (directId != null && directId.toString().trim().isNotEmpty);
        final isGallery = isExplicitGallery || (!hasCameraDetails && rawSource != 'camera' && rawSource != 'photo_proof');

        final time = isGallery ? null : (directTime?.toString().trim().isNotEmpty == true ? directTime.toString().trim() : null);
        final loc = isGallery ? null : (directLoc?.toString().trim().isNotEmpty == true ? directLoc.toString().trim() : null);
        final id = isGallery ? null : (directId?.toString().trim().isNotEmpty == true ? directId.toString().trim() : null);
        final source = isGallery ? 'gallery' : (rawSource ?? 'photo_proof');

        list.add(RequestProofItem(
          proofUrl: directUrl.toString().trim(),
          proofTime: time,
          proofLocation: loc,
          proofId: id,
          proofSource: source,
        ));
      }
    }

    return list;
  }
}

class EsarfEntryItem {
  EsarfEntryItem({
    this.id,
    this.requestId,
    this.dateFrom,
    this.dateTo,
    this.timeFrom,
    this.timeTo,
    this.timeSchedule,
    this.dayOff,
    this.payrollClass,
    this.transactionType,
    this.totalHours,
    this.reason,
    this.status,
    this.proofUrl,
    this.proofTime,
    this.proofLocation,
    this.proofId,
    this.proofSource,
    this.actualHours,
    String? origHours,
    String? adjustmentReason,
    this.breakTime,
    this.breakFrom,
    this.breakTo,
    this.offsetSourceLabel,
    this.offsetSourceReason,
    this.proofs = const [],
  }) : _origHours = origHours,
       _adjustmentReason = adjustmentReason;

  final String? id;
  final String? requestId;
  final String? dateFrom;
  final String? dateTo;
  final String? timeFrom;
  final String? timeTo;
  final String? timeSchedule;
  final String? dayOff;
  final String? payrollClass;
  final String? transactionType;
  final double? totalHours;
  final String? reason;
  final String? status;
  final String? proofUrl;
  final String? proofTime;
  final String? proofLocation;
  final String? proofId;
  final String? proofSource;
  final String? actualHours;
  final String? _origHours;
  final String? _adjustmentReason;

  String? get origHours {
    if (_origHours != null && _origHours!.trim().isNotEmpty) return _origHours!.trim();
    final r = reason ?? '';
    return RegExp(r'\[Orig(?:inal)?(?:[_\s]*Hours)?:\s*([^\]]+)\]', caseSensitive: false).firstMatch(r)?.group(1)?.trim();
  }

  String? get adjustmentReason {
    if (_adjustmentReason != null && _adjustmentReason!.trim().isNotEmpty) return _adjustmentReason!.trim();
    final r = reason ?? '';
    return RegExp(r'\[Adjustment[_\s]*Reason:\s*([^\]]+)\]', caseSensitive: false).firstMatch(r)?.group(1)?.trim();
  }

  final String? breakTime;
  final String? breakFrom;
  final String? breakTo;
  final String? offsetSourceLabel;
  final String? offsetSourceReason;
  final List<RequestProofItem> proofs;

  String? get eventName {
    final r = reason ?? '';
    final eventMatch = RegExp(r'\[Event:\s*([^\]]+)\]', caseSensitive: false).firstMatch(r);
    if (eventMatch != null) {
      return eventMatch.group(1)?.trim();
    }
    final prefixMatch = RegExp(r'(?:^|[\s\[(])(?:event|activity):\s*([^,;\]\)\n]+)', caseSensitive: false).firstMatch(r);
    if (prefixMatch != null) {
      return prefixMatch.group(1)?.trim();
    }
    return null;
  }

  bool get isGallery {
    if (proofs.isNotEmpty) {
      return proofs.every((p) => p.isGallery);
    }
    final s = proofSource?.toLowerCase().trim();
    if (s == 'gallery') return true;
    if (proofTime == null && proofLocation == null && proofId == null && s != 'camera' && s != 'photo_proof') {
      return true;
    }
    return false;
  }

  String get txAbbr {
    final t = transactionType ?? '';
    if (t.toUpperCase().contains('OVERTIME') || t.toUpperCase() == 'OT') return 'OT';
    if (t.toUpperCase().contains('OFFICIAL BUSINESS') || t.toUpperCase() == 'OB') return 'OB';
    if (t.toUpperCase().contains('FAILURE TO PUNCH') || t.toUpperCase() == 'FIO') return 'FIO';
    if (t.toUpperCase().contains('UNDERTIME') || t.toUpperCase() == 'UT') return 'UT';
    if (t.toUpperCase().contains('REST DAY') || t.toUpperCase() == 'RD') return 'RD';
    return t.isNotEmpty ? t : 'ESARF';
  }
  String get datesText => dateFrom ?? '';
  String get timesText => _formatTimeRange(timeFrom, timeTo);
  String get dayOffText => dayOff ?? '';
  String get timeScheduleText => timeSchedule ?? '';
  String get breakTimeText {
    if (breakTime != null && breakTime!.trim().isNotEmpty) {
      final formatted = _format12HourTime(breakTime!.trim());
      return formatted.isNotEmpty ? formatted : breakTime!.trim();
    }
    if (breakFrom != null && breakTo != null && breakFrom!.trim().isNotEmpty && breakTo!.trim().isNotEmpty) {
      final f = _format12HourTime(breakFrom!);
      final t = _format12HourTime(breakTo!);
      return (f.isNotEmpty && t.isNotEmpty) ? '$f - $t' : '$breakFrom - $breakTo';
    }
    return '';
  }
  String get cleanReasonText {
    final r = reason ?? '';
    String cleaned = r
        .replaceAll(RegExp(r'\[Orig(?:inal)?(?:[_\s]*Hours)?:\s*[^\]]+\]', caseSensitive: false), '')
        .replaceAll(RegExp(r'\[Adjustment[_\s]*Reason:\s*[^\]]+\]', caseSensitive: false), '')
        .replaceAll(RegExp(r'\[Actual:\s*[\d.]+\s*hrs?\]', caseSensitive: false), '')
        .replaceAll(RegExp(r'\[Proof:\s*[^Suggested\]]+\]', caseSensitive: false), '')
        .replaceAll(RegExp(r'\[Proof:\s*([^\]]+)\]', caseSensitive: false), '')
        .replaceAll(RegExp(r'\[ProofTime:\s*([^\]]+)\]', caseSensitive: false), '')
        .replaceAll(RegExp(r'\[ProofLoc(?:ation)?:\s*([^\]]+)\]', caseSensitive: false), '')
        .replaceAll(RegExp(r'\[ProofId:\s*([^\]]+)\]', caseSensitive: false), '')
        .replaceAll(RegExp(r'\[ProofSource:\s*([^\]]+)\]', caseSensitive: false), '')
        .replaceAll(RegExp(r'\[OffsetSourceId:\s*[^\]]+\]', caseSensitive: false), '')
        .replaceAll(RegExp(r'\[OffsetSourceTxId:\s*[^\]]+\]', caseSensitive: false), '')
        .replaceAll(RegExp(r'\[OffsetSource:\s*[^\]]+\]', caseSensitive: false), '')
        .replaceAll(RegExp(r'\[OffsetSourceReason:\s*[^\]]+\]', caseSensitive: false), '')
        .replaceAll(RegExp(r'\[Break:\s*[^\]]+\]', caseSensitive: false), '')
        .replaceAll(RegExp(r'\[(?:PreApproved|Scheduled)\]\s*', caseSensitive: false), '')
        .replaceAll('[REJECTED]', '')
        .replaceAll('[APPROVED]', '')
        .replaceAll(RegExp(r'[ \t]{2,}'), ' ')
        .trim();

    final eventMatch = RegExp(r'\[Event:\s*([^\]]+)\]', caseSensitive: false).firstMatch(cleaned);
    if (eventMatch != null) {
      final evTitle = eventMatch.group(1)?.trim() ?? '';
      cleaned = cleaned.replaceAll(eventMatch.group(0)!, '').replaceAll(RegExp(r'[ \t]{2,}'), ' ').trim();
      if (!cleaned.toLowerCase().contains(evTitle.toLowerCase())) {
        cleaned = cleaned.isEmpty ? 'Event: $evTitle' : '$cleaned (Event: $evTitle)';
      }
    }
    return cleaned;
  }
  bool get isRejected => (status ?? '').toLowerCase() == 'rejected';

  factory EsarfEntryItem.fromRow(Map<String, dynamic> row) {
    final rawReason = row['reason']?.toString() ?? '';
    final entryProofs = RequestProofItem.parseProofsFromText(rawReason, rawRow: row);

    final isFirstGallery = entryProofs.isNotEmpty
        ? entryProofs.first.isGallery
        : (row['proof_source']?.toString().toLowerCase().trim() == 'gallery');

    final proofUrl = entryProofs.isNotEmpty
        ? entryProofs.first.proofUrl
        : (row['proof_url']?.toString() ??
            row['attachment_url']?.toString() ??
            row['photo_url']?.toString());

    final proofTime = entryProofs.isNotEmpty
        ? entryProofs.first.proofTime
        : (isFirstGallery ? null : row['proof_time']?.toString());

    final proofLocation = entryProofs.isNotEmpty
        ? entryProofs.first.proofLocation
        : (isFirstGallery ? null : (row['proof_location']?.toString() ?? row['location_text']?.toString()));

    final proofId = entryProofs.isNotEmpty
        ? entryProofs.first.proofId
        : (isFirstGallery ? null : (row['proof_id']?.toString() ?? row['photo_proof_id']?.toString()));

    final proofSource = entryProofs.isNotEmpty
        ? entryProofs.first.proofSource
        : (isFirstGallery ? 'gallery' : (row['proof_source']?.toString() ?? 'photo_proof'));

    final origMatch = RegExp(r'\[Orig(?:inal)?(?:[_\s]*Hours)?:\s*([^\]]+)\]', caseSensitive: false).firstMatch(rawReason);
    final origHours = origMatch?.group(1)?.trim() ?? row['orig_hours']?.toString() ?? row['original_hours']?.toString();

    final adjMatch = RegExp(r'\[Adjustment[_\s]*Reason:\s*([^\]]+)\]', caseSensitive: false).firstMatch(rawReason);
    final adjustmentReason = adjMatch?.group(1)?.trim() ?? row['adjustment_reason']?.toString();

    final actualMatch = RegExp(r'\[Actual:\s*([\d.]+)\s*hrs?\]', caseSensitive: false).firstMatch(rawReason);
    final actualHours = actualMatch?.group(1)?.trim();

    String? rowBreakFrom;
    String? rowBreakTo;
    String? rowBreakTime;

    final breakMatch = RegExp(r'\[Break:\s*([^\]]+)\]', caseSensitive: false).firstMatch(rawReason);
    if (breakMatch != null) {
      final inner = breakMatch.group(1)?.trim() ?? '';
      final parts = inner.split(RegExp(r'\s*(?:-|to)\s*', caseSensitive: false));
      if (parts.length == 2) {
        rowBreakFrom = parts[0].trim();
        rowBreakTo = parts[1].trim();
        final f = _format12HourTime(rowBreakFrom);
        final t = _format12HourTime(rowBreakTo);
        rowBreakTime = (f.isNotEmpty && t.isNotEmpty) ? '$f - $t' : '$rowBreakFrom - $rowBreakTo';
      } else if (inner.isNotEmpty) {
        rowBreakTime = _format12HourTime(inner).isNotEmpty ? _format12HourTime(inner) : inner;
      }
    }

    if (rowBreakFrom == null || rowBreakTo == null) {
      final bf = row['break_from']?.toString()?.trim();
      final bt = row['break_to']?.toString()?.trim();
      if (bf != null && bt != null && bf.isNotEmpty && bt.isNotEmpty) {
        rowBreakFrom ??= bf;
        rowBreakTo ??= bt;
        final f = _format12HourTime(bf);
        final t = _format12HourTime(bt);
        rowBreakTime ??= (f.isNotEmpty && t.isNotEmpty) ? '$f - $t' : '$bf - $bt';
      }
    }

    if (rowBreakTime == null) {
      final directBt = row['break_time']?.toString()?.trim();
      if (directBt != null && directBt.isNotEmpty) {
        rowBreakTime = _format12HourTime(directBt).isNotEmpty ? _format12HourTime(directBt) : directBt;
      }
    }

    final entryOffsetSourceLabel = RegExp(r'\[OffsetSource:\s*([^\]]+)\]', caseSensitive: false)
        .firstMatch(rawReason)
        ?.group(1)
        ?.trim();
    final entryOffsetSourceReason = RegExp(r'\[OffsetSourceReason:\s*([^\]]+)\]', caseSensitive: false)
        .firstMatch(rawReason)
        ?.group(1)
        ?.trim();

    final cleanReason = rawReason
        .replaceAll(RegExp(r'\[Orig(?:inal)?(?:[_\s]*Hours)?:\s*[^\]]+\]', caseSensitive: false), '')
        .replaceAll(RegExp(r'\[Adjustment[_\s]*Reason:\s*[^\]]+\]', caseSensitive: false), '')
        .replaceAll(RegExp(r'\[Actual:\s*[\d.]+\s*hrs?\]', caseSensitive: false), '')
        .replaceAll(RegExp(r'\[Proof:\s*[^Suggested\]]+\]', caseSensitive: false), '')
        .replaceAll(RegExp(r'\[Proof:\s*([^\]]+)\]', caseSensitive: false), '')
        .replaceAll(RegExp(r'\[ProofTime:\s*([^\]]+)\]', caseSensitive: false), '')
        .replaceAll(RegExp(r'\[ProofLoc(?:ation)?:\s*([^\]]+)\]', caseSensitive: false), '')
        .replaceAll(RegExp(r'\[ProofId:\s*([^\]]+)\]', caseSensitive: false), '')
        .replaceAll(RegExp(r'\[ProofSource:\s*([^\]]+)\]', caseSensitive: false), '')
        .replaceAll(RegExp(r'\[OffsetSourceId:\s*[^\]]+\]', caseSensitive: false), '')
        .replaceAll(RegExp(r'\[OffsetSourceTxId:\s*[^\]]+\]', caseSensitive: false), '')
        .replaceAll(RegExp(r'\[OffsetSource:\s*[^\]]+\]', caseSensitive: false), '')
        .replaceAll(RegExp(r'\[OffsetSourceReason:\s*[^\]]+\]', caseSensitive: false), '')
        .replaceAll(RegExp(r'\[Break:\s*[^\]]+\]', caseSensitive: false), '')
        .replaceAll(RegExp(r'\[(?:PreApproved|Scheduled)\]\s*', caseSensitive: false), '')
        .replaceAll('[REJECTED]', '')
        .replaceAll('[APPROVED]', '')
        .replaceAll(RegExp(r'[ \t]{2,}'), ' ')
        .trim();

    return EsarfEntryItem(
      id: row['id']?.toString(),
      requestId: row['request_id']?.toString(),
      dateFrom: row['date_from']?.toString(),
      dateTo: row['date_to']?.toString(),
      timeFrom: row['time_from']?.toString(),
      timeTo: row['time_to']?.toString(),
      timeSchedule: row['time_schedule']?.toString(),
      dayOff: row['day_off']?.toString(),
      payrollClass: row['payroll_class']?.toString(),
      transactionType: row['transaction_type']?.toString(),
      totalHours: AdminRequestItem._parseDouble(row['total_hours']),
      reason: cleanReason.isNotEmpty ? cleanReason : null,
      status: row['entry_status']?.toString() ?? row['status']?.toString(),
      proofUrl: (proofUrl != null && proofUrl.isNotEmpty) ? proofUrl : null,
      proofTime: (proofTime != null && proofTime.isNotEmpty) ? proofTime : null,
      proofLocation: (proofLocation != null && proofLocation.isNotEmpty) ? proofLocation : null,
      proofId: (proofId != null && proofId.isNotEmpty) ? proofId : null,
      proofSource: proofSource,
      actualHours: (actualHours != null && actualHours.isNotEmpty) ? actualHours : null,
      origHours: (origHours != null && origHours.isNotEmpty) ? origHours : null,
      adjustmentReason: (adjustmentReason != null && adjustmentReason.isNotEmpty) ? adjustmentReason : null,
      breakTime: rowBreakTime,
      breakFrom: rowBreakFrom,
      breakTo: rowBreakTo,
      offsetSourceLabel: entryOffsetSourceLabel,
      offsetSourceReason: entryOffsetSourceReason,
      proofs: entryProofs,
    );
  }

  static List<EsarfEntryItem> parseEsarfEntriesFromReason(Map<String, dynamic> row) {
    final rawReason = row['reason']?.toString() ?? '';
    final defaultEntry = EsarfEntryItem.fromRow(row);

    if (!rawReason.contains('[Entry ')) {
      return [defaultEntry];
    }

    final blocks = rawReason.split(RegExp(r'\[Entry\s+')).where((b) => b.trim().isNotEmpty).toList();
    if (blocks.isEmpty) {
      return [defaultEntry];
    }

    final parsedEntries = <EsarfEntryItem>[];
    for (int idx = 0; idx < blocks.length; idx++) {
      final block = blocks[idx];
      final fullText = '[Entry ${block.trim()}';
      final match = RegExp(r'^\[Entry\s+(\d+)\]\s*\(([^)]+)\)\s*(.*?)\s*\(([^)]+)\):\s*([\s\S]*)$').firstMatch(fullText);

      if (match != null) {
        final entryNum = int.tryParse(match.group(1) ?? '') ?? (idx + 1);
        final transactionLabel = match.group(2)?.trim();
        final dateTimeChunk = match.group(3)?.trim() ?? '';
        final hoursStr = (match.group(4) ?? '').replaceAll(RegExp(r'[^\d.]'), '').trim();
        final reasonText = match.group(5)?.trim() ?? '';

        String dateStr = '';
        String timeFromStr = '';
        String timeToStr = '';

        final chunkParts = dateTimeChunk.split(RegExp(r'\s+'));
        if (chunkParts.isNotEmpty) {
          dateStr = chunkParts[0];
          if (chunkParts.length >= 2) {
            final timeRest = chunkParts.sublist(1).join(' ');
            final timeSplit = timeRest.split(RegExp(r'\s*-\s*'));
            if (timeSplit.length >= 2) {
              timeFromStr = timeSplit[0].trim();
              timeToStr = timeSplit[1].trim();
            } else {
              timeFromStr = timeRest.trim();
            }
          }
        }

        String formattedDate = dateStr;
        if (dateStr.contains('/')) {
          final parts = dateStr.split('/');
          if (parts.length == 3 && parts[2].length == 4) {
            formattedDate = '${parts[2]}-${parts[0].padLeft(2, "0")}-${parts[1].padLeft(2, "0")}';
          }
        }

        final hrsVal = double.tryParse(hoursStr);

        final entryProofs = RequestProofItem.parseProofsFromText(reasonText);
        final effectiveProofs = entryProofs.isNotEmpty ? entryProofs : defaultEntry.proofs;

        final isEntryGallery = effectiveProofs.isNotEmpty
            ? effectiveProofs.first.isGallery
            : defaultEntry.proofSource == 'gallery';

        final entryProofUrl = effectiveProofs.isNotEmpty ? effectiveProofs.first.proofUrl : defaultEntry.proofUrl;
        final entryProofTime = effectiveProofs.isNotEmpty
            ? effectiveProofs.first.proofTime
            : (isEntryGallery ? null : defaultEntry.proofTime);
        final entryProofLocation = effectiveProofs.isNotEmpty
            ? effectiveProofs.first.proofLocation
            : (isEntryGallery ? null : defaultEntry.proofLocation);
        final entryProofId = effectiveProofs.isNotEmpty
            ? effectiveProofs.first.proofId
            : (isEntryGallery ? null : defaultEntry.proofId);
        final entryProofSource = effectiveProofs.isNotEmpty
            ? effectiveProofs.first.proofSource
            : defaultEntry.proofSource;

        final origMatch = RegExp(r'\[Orig(?:inal)?(?:[_\s]*Hours)?:\s*([^\]]+)\]', caseSensitive: false).firstMatch(reasonText);
        final entryOrigHours = origMatch?.group(1)?.trim() ?? defaultEntry.origHours;

        final adjMatch = RegExp(r'\[Adjustment[_\s]*Reason:\s*([^\]]+)\]', caseSensitive: false).firstMatch(reasonText);
        final entryAdjReason = adjMatch?.group(1)?.trim() ?? defaultEntry.adjustmentReason;

        final actualMatch = RegExp(r'\[Actual:\s*([\d.]+)\s*hrs?\]', caseSensitive: false).firstMatch(reasonText);
        final entryActualHours = actualMatch?.group(1)?.trim() ?? defaultEntry.actualHours;

        String? entryBreakFrom;
        String? entryBreakTo;
        String? entryBreakTime;

        final breakMatch = RegExp(r'\[Break:\s*([^\]]+)\]', caseSensitive: false).firstMatch(reasonText);
        if (breakMatch != null) {
          final inner = breakMatch.group(1)?.trim() ?? '';
          final parts = inner.split(RegExp(r'\s*(?:-|to)\s*', caseSensitive: false));
          if (parts.length == 2) {
            entryBreakFrom = parts[0].trim();
            entryBreakTo = parts[1].trim();
            final f = _format12HourTime(entryBreakFrom);
            final t = _format12HourTime(entryBreakTo);
            entryBreakTime = (f.isNotEmpty && t.isNotEmpty) ? '$f - $t' : '$entryBreakFrom - $entryBreakTo';
          } else if (inner.isNotEmpty) {
            entryBreakTime = _format12HourTime(inner).isNotEmpty ? _format12HourTime(inner) : inner;
          }
        }
        entryBreakFrom ??= defaultEntry.breakFrom;
        entryBreakTo ??= defaultEntry.breakTo;
        entryBreakTime ??= defaultEntry.breakTime;

        final isEntryRejected = fullText.contains('[REJECTED]') || fullText.toLowerCase().contains('status: rejected');
        final isEntryApproved = fullText.contains('[APPROVED]');
        final entryOffsetSourceLabel = RegExp(r'\[OffsetSource:\s*([^\]]+)\]', caseSensitive: false)
            .firstMatch(reasonText)
            ?.group(1)
            ?.trim();
        final entryOffsetSourceReason = RegExp(r'\[OffsetSourceReason:\s*([^\]]+)\]', caseSensitive: false)
            .firstMatch(reasonText)
            ?.group(1)
            ?.trim();
        final cleanReasonText = reasonText
            .replaceAll(RegExp(r'\[Orig(?:inal)?(?:[_\s]*Hours)?:\s*[^\]]+\]', caseSensitive: false), '')
            .replaceAll(RegExp(r'\[Adjustment[_\s]*Reason:\s*[^\]]+\]', caseSensitive: false), '')
            .replaceAll(RegExp(r'\[Actual:\s*[\d.]+\s*hrs?\]', caseSensitive: false), '')
            .replaceAll(RegExp(r'\[Proof:\s*[^Suggested\]]+\]', caseSensitive: false), '')
            .replaceAll(RegExp(r'\[Proof:\s*([^\]]+)\]', caseSensitive: false), '')
            .replaceAll(RegExp(r'\[ProofTime:\s*([^\]]+)\]', caseSensitive: false), '')
            .replaceAll(RegExp(r'\[ProofLoc(?:ation)?:\s*([^\]]+)\]', caseSensitive: false), '')
            .replaceAll(RegExp(r'\[ProofId:\s*([^\]]+)\]', caseSensitive: false), '')
            .replaceAll(RegExp(r'\[ProofSource:\s*([^\]]+)\]', caseSensitive: false), '')
            .replaceAll(RegExp(r'\[OffsetSourceId:\s*[^\]]+\]', caseSensitive: false), '')
            .replaceAll(RegExp(r'\[OffsetSourceTxId:\s*[^\]]+\]', caseSensitive: false), '')
            .replaceAll(RegExp(r'\[OffsetSource:\s*[^\]]+\]', caseSensitive: false), '')
            .replaceAll(RegExp(r'\[OffsetSourceReason:\s*[^\]]+\]', caseSensitive: false), '')
            .replaceAll(RegExp(r'\[Break:\s*[^\]]+\]', caseSensitive: false), '')
            .replaceAll(RegExp(r'\[(?:PreApproved|Scheduled)\]\s*', caseSensitive: false), '')
            .replaceAll('[REJECTED]', '')
            .replaceAll('[APPROVED]', '')
            .replaceAll(RegExp(r'[ \t]{2,}'), ' ')
            .trim();

        final parentStatus = (defaultEntry.status ?? '').toLowerCase().trim();
        final entryStatus = isEntryRejected
            ? 'rejected'
            : (parentStatus == 'validated'
                ? 'validated'
                : (isEntryApproved ? 'approved' : (defaultEntry.status ?? 'pending')));

        parsedEntries.add(
          EsarfEntryItem(
            id: '${row['request_id']}_$entryNum',
            requestId: row['request_id']?.toString(),
            dateFrom: formattedDate.isNotEmpty ? formattedDate : defaultEntry.dateFrom,
            dateTo: formattedDate.isNotEmpty ? formattedDate : defaultEntry.dateTo,
            timeFrom: timeFromStr.isNotEmpty ? timeFromStr : defaultEntry.timeFrom,
            timeTo: timeToStr.isNotEmpty ? timeToStr : defaultEntry.timeTo,
            timeSchedule: defaultEntry.timeSchedule,
            dayOff: defaultEntry.dayOff,
            payrollClass: defaultEntry.payrollClass,
            transactionType: transactionLabel ?? defaultEntry.transactionType,
            totalHours: hrsVal ?? defaultEntry.totalHours,
            reason: cleanReasonText.isNotEmpty ? cleanReasonText : null,
            status: entryStatus,
            proofUrl: (entryProofUrl != null && entryProofUrl.isNotEmpty) ? entryProofUrl : null,
            proofTime: (entryProofTime != null && entryProofTime.isNotEmpty) ? entryProofTime : null,
            proofLocation: (entryProofLocation != null && entryProofLocation.isNotEmpty) ? entryProofLocation : null,
            proofId: (entryProofId != null && entryProofId.isNotEmpty) ? entryProofId : null,
            proofSource: entryProofSource,
            actualHours: (entryActualHours != null && entryActualHours.isNotEmpty) ? entryActualHours : null,
            origHours: (entryOrigHours != null && entryOrigHours.isNotEmpty) ? entryOrigHours : null,
            adjustmentReason: (entryAdjReason != null && entryAdjReason.isNotEmpty) ? entryAdjReason : null,
            breakTime: entryBreakTime,
            breakFrom: entryBreakFrom,
            breakTo: entryBreakTo,
            offsetSourceLabel: entryOffsetSourceLabel,
            offsetSourceReason: entryOffsetSourceReason,
            proofs: effectiveProofs,
          ),
        );
      }
    }

    return parsedEntries.isNotEmpty ? parsedEntries : [defaultEntry];
  }

  static String buildUpdatedReasonText({
    required String? currentReason,
    required List<EsarfEntryItem> entries,
    required Map<int, double> updatedHoursMap,
  }) {
    String text = currentReason ?? '';
    if (text.isEmpty || !text.contains('[Entry ')) return text;

    for (int i = 0; i < entries.length; i++) {
      final entryNum = i + 1;
      final newHours = updatedHoursMap[i];
      if (newHours != null) {
        final formattedHours = newHours == newHours.roundToDouble()
            ? '${newHours.toInt()}.00'
            : newHours.toStringAsFixed(2);

        // Replace hours in pattern: [Entry X] (Transaction) Date Time (Y.YY hrs): Reason
        final entryRegex = RegExp(
          r'(\[Entry\s+' + RegExp.escape(entryNum.toString()) + r'\][^\n]*?\()([0-9.]+\s*hrs?\))',
          caseSensitive: false,
        );
        if (text.contains(entryRegex)) {
          text = text.replaceAllMapped(entryRegex, (match) {
            return '${match.group(1)}$formattedHours hrs)';
          });
        }
      }
    }
    return text;
  }
}

// ==========================================
// BADGE & ACHIEVEMENT MODELS
// ==========================================
class BadgeItem {
  BadgeItem({
    required this.id,
    required this.title,
    required this.description,
    required this.category,
    required this.iconData,
    this.customImagePath,
    this.iconBgColor = const Color(0xFFFEF3C7), // Default warm amber tint
    this.iconColor = const Color(0xFFD97706),
    required this.points,
    this.awardedCount = 0,
    this.status = 'Active',
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  final String id;
  String title;
  String description;
  String category;
  IconData iconData;
  String? customImagePath;
  Color iconBgColor;
  Color iconColor;
  int points;
  int awardedCount;
  String status; // 'Active', 'Archived', 'Draft'
  final DateTime createdAt;
}

class AwardedBadgeRecord {
  AwardedBadgeRecord({
    required this.id,
    required this.badgeId,
    required this.badgeTitle,
    this.badgeDescription = '',
    required this.badgeIcon,
    this.customImagePath,
    required this.badgeIconBgColor,
    required this.badgeIconColor,
    required this.employeeId,
    required this.employeeName,
    required this.employeeDepartment,
    this.employeeAvatarColor = const Color(0xFF2563EB),
    this.employeePhotoUrl,
    required this.awardedBy,
    required this.awardedAt,
    this.note = '',
    required this.pointsAwarded,
  });

  final String id;
  final String badgeId;
  final String badgeTitle;
  final String badgeDescription;
  final IconData badgeIcon;
  final String? customImagePath;
  final Color badgeIconBgColor;
  final Color badgeIconColor;
  final String employeeId;
  final String employeeName;
  final String employeeDepartment;
  final Color employeeAvatarColor;
  final String? employeePhotoUrl;
  final String awardedBy;
  final DateTime awardedAt;
  final String note;
  final int pointsAwarded;
}

class BadgeAwardRequisition {
  BadgeAwardRequisition({
    required this.id,
    this.badgeId,
    required this.badgeTitle,
    required this.badgeIcon,
    this.customImagePath,
    this.badgeIconBgColor = const Color(0xFFFEF3C7),
    this.badgeIconColor = const Color(0xFFD97706),
    this.points = 0,
    required this.employeeId,
    required this.employeeName,
    this.employeeDepartment = 'General',
    this.employeeAvatarColor = const Color(0xFF2563EB),
    this.employeePhotoUrl,
    this.requestedById,
    required this.requestedByName,
    this.requestedByRole,
    this.reason = '',
    this.status = 'pending',
    this.reviewedBy,
    this.reviewedAt,
    this.reviewNote,
    required this.createdAt,
  });

  final String id;
  final String? badgeId;
  final String badgeTitle;
  final IconData badgeIcon;
  final String? customImagePath;
  final Color badgeIconBgColor;
  final Color badgeIconColor;
  final int points;
  final String employeeId;
  final String employeeName;
  final String employeeDepartment;
  final Color employeeAvatarColor;
  final String? employeePhotoUrl;
  final String? requestedById;
  final String requestedByName;
  final String? requestedByRole;
  final String reason;
  String status; // 'pending', 'approved', 'rejected'
  String? reviewedBy;
  DateTime? reviewedAt;
  String? reviewNote;
  final DateTime createdAt;
}

// ==========================================
// TUTORIAL MODELS
// ==========================================
class PortalTutorialItem {
  const PortalTutorialItem({
    required this.id,
    required this.title,
    required this.youtubeUrl,
    required this.videoId,
    this.description = '',
    this.sortOrder = 0,
    this.isActive = true,
    this.category = 'General',
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String title;
  final String youtubeUrl;
  final String videoId;
  final String description;
  final int sortOrder;
  final bool isActive;
  final String category;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  String get thumbnailUrl => videoId.isNotEmpty
      ? 'https://img.youtube.com/vi/$videoId/hqdefault.jpg'
      : '';

  String get embedUrl => videoId.isNotEmpty
      ? 'https://www.youtube.com/embed/$videoId'
      : '';

  static String _inferCategory(String title, String description) {
    final text = '$title $description'.toLowerCase();
    if (text.contains('update') ||
        text.contains('install') ||
        text.contains('download') ||
        text.contains('apk') ||
        text.contains('version') ||
        text.contains('setup') ||
        text.contains('updating') ||
        text.contains('installing')) {
      return 'Update and Install';
    }
    if (text.contains('esarf') ||
        text.contains('time request') ||
        text.contains('time adjustment') ||
        text.contains('attendance') ||
        text.contains('dtr') ||
        text.contains('biometric') ||
        text.contains('clock in') ||
        text.contains('clock out') ||
        text.contains('punch') ||
        text.contains('change schedule')) {
      return 'ESARF';
    }
    if (text.contains('pre-approved') ||
        text.contains('preapproved') ||
        text.contains('overtime') ||
        text.contains(' ot ') ||
        text.contains('offset') ||
        text.contains('ot/offset') ||
        text.contains('ot / offset')) {
      return 'Pre-approved OT/Offset';
    }
    if (text.contains('leave') ||
        text.contains('vacation') ||
        text.contains('sick') ||
        text.contains('maternity') ||
        text.contains('paternity') ||
        text.contains('bereavement') ||
        text.contains('credit')) {
      return 'Leave';
    }
    if (text.contains('perk') ||
        text.contains('reward') ||
        text.contains('discount') ||
        text.contains('point') ||
        text.contains('benefit')) {
      return 'Perks';
    }
    if (text.contains('travel') ||
        text.contains('travel order') ||
        text.contains('trip') ||
        text.contains('errand') ||
        text.contains('locator') ||
        text.contains('pass slip')) {
      return 'Travel Order';
    }
    return 'General';
  }

  factory PortalTutorialItem.fromMap(Map<String, dynamic> map) {
    final title = map['title']?.toString() ?? '';
    final description = map['description']?.toString() ?? '';
    final rawCategory = map['category']?.toString() ?? '';
    final category = rawCategory.isNotEmpty ? rawCategory : _inferCategory(title, description);

    return PortalTutorialItem(
      id: map['id']?.toString() ?? '',
      title: title,
      youtubeUrl: map['youtube_url']?.toString() ?? '',
      videoId: map['video_id']?.toString() ?? '',
      description: description,
      sortOrder: (map['sort_order'] as num?)?.toInt() ?? 0,
      isActive: map['is_active'] == true || map['is_active'] == null,
      category: category,
      createdAt: map['created_at'] != null ? DateTime.tryParse(map['created_at'].toString()) : null,
      updatedAt: map['updated_at'] != null ? DateTime.tryParse(map['updated_at'].toString()) : null,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      if (id.isNotEmpty) 'id': id,
      'title': title,
      'youtube_url': youtubeUrl,
      'video_id': videoId,
      'description': description,
      'sort_order': sortOrder,
      'is_active': isActive,
      'category': category,
    };
  }

  PortalTutorialItem copyWith({
    String? id,
    String? title,
    String? youtubeUrl,
    String? videoId,
    String? description,
    int? sortOrder,
    bool? isActive,
    String? category,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return PortalTutorialItem(
      id: id ?? this.id,
      title: title ?? this.title,
      youtubeUrl: youtubeUrl ?? this.youtubeUrl,
      videoId: videoId ?? this.videoId,
      description: description ?? this.description,
      sortOrder: sortOrder ?? this.sortOrder,
      isActive: isActive ?? this.isActive,
      category: category ?? this.category,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

// ==========================================
// PORTAL EVENT / ACTIVITY MODEL
// ==========================================
class PortalEventActivityItem {
  const PortalEventActivityItem({
    required this.id,
    required this.title,
    required this.type,
    required this.description,
    required this.location,
    required this.eventDate,
    this.endDate,
    required this.timeFrom,
    required this.timeTo,
    required this.totalHours,
    required this.isActive,
    this.createdBy = '',
    this.companyIds = const [],
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String title;
  final String type; // 'Event' or 'Activity'
  final String description;
  final String location;
  final DateTime eventDate;
  final DateTime? endDate;
  final String timeFrom;
  final String timeTo;
  final double totalHours;
  final bool isActive;
  final String createdBy;
  final List<String> companyIds;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  bool get isEvent => type.toLowerCase() == 'event';
  bool get isActivity => type.toLowerCase() == 'activity';

  factory PortalEventActivityItem.fromMap(Map<String, dynamic> map) {
    DateTime parseDate(dynamic val) {
      if (val == null) return DateTime.now();
      if (val is DateTime) return val;
      return DateTime.tryParse(val.toString()) ?? DateTime.now();
    }

    DateTime? parseNullableDate(dynamic val) {
      if (val == null) return null;
      if (val is DateTime) return val;
      return DateTime.tryParse(val.toString());
    }

    double parseHours(dynamic val) {
      if (val == null) return 8.0;
      if (val is num) return val.toDouble();
      return double.tryParse(val.toString()) ?? 8.0;
    }

    return PortalEventActivityItem(
      id: map['id']?.toString() ?? '',
      title: map['title']?.toString() ?? '',
      type: map['type']?.toString().trim().isNotEmpty == true
          ? map['type'].toString().trim()
          : 'Event',
      description: map['description']?.toString() ?? '',
      location: map['location']?.toString() ?? '',
      eventDate: parseDate(map['event_date']),
      endDate: parseNullableDate(map['end_date']),
      timeFrom: map['time_from']?.toString() ?? '08:00',
      timeTo: map['time_to']?.toString() ?? '17:00',
      totalHours: parseHours(map['total_hours']),
      isActive: map['is_active'] == true ||
          map['is_active'] == 1 ||
          map['is_active'] == null,
      createdBy: map['created_by']?.toString() ?? '',
      companyIds: (map['company_ids'] as List?)
              ?.map((e) => e.toString().trim())
              .where((e) => e.isNotEmpty)
              .toList() ??
          const [],
      createdAt: parseNullableDate(map['created_at']),
      updatedAt: parseNullableDate(map['updated_at']),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      if (id.isNotEmpty) 'id': id,
      'title': title,
      'type': type,
      'description': description,
      'location': location,
      'event_date': eventDate.toIso8601String().split('T').first,
      if (endDate != null)
        'end_date': endDate!.toIso8601String().split('T').first
      else
        'end_date': eventDate.toIso8601String().split('T').first,
      'time_from': timeFrom,
      'time_to': timeTo,
      'total_hours': totalHours,
      'is_active': isActive,
      if (createdBy.isNotEmpty) 'created_by': createdBy,
      'company_ids': companyIds,
    };
  }

  PortalEventActivityItem copyWith({
    String? id,
    String? title,
    String? type,
    String? description,
    String? location,
    DateTime? eventDate,
    DateTime? endDate,
    String? timeFrom,
    String? timeTo,
    double? totalHours,
    bool? isActive,
    String? createdBy,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return PortalEventActivityItem(
      id: id ?? this.id,
      title: title ?? this.title,
      type: type ?? this.type,
      description: description ?? this.description,
      location: location ?? this.location,
      eventDate: eventDate ?? this.eventDate,
      endDate: endDate ?? this.endDate,
      timeFrom: timeFrom ?? this.timeFrom,
      timeTo: timeTo ?? this.timeTo,
      totalHours: totalHours ?? this.totalHours,
      isActive: isActive ?? this.isActive,
      createdBy: createdBy ?? this.createdBy,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

class AuditLogRecord {
  const AuditLogRecord({
    required this.id,
    required this.createdAt,
    required this.action,
    required this.actionLabel,
    required this.entityType,
    this.entityId,
    this.actorUserProfileId,
    required this.actorUsername,
    required this.actorFullName,
    required this.actorRole,
    required this.targetName,
    required this.targetIdentifier,
    required this.description,
    required this.metadata,
  });

  final String id;
  final DateTime createdAt;
  final String action;
  final String actionLabel;
  final String entityType;
  final String? entityId;
  final String? actorUserProfileId;
  final String actorUsername;
  final String actorFullName;
  final String actorRole;
  final String targetName;
  final String targetIdentifier;
  final String description;
  final Map<String, dynamic> metadata;

  factory AuditLogRecord.fromMap(Map<String, dynamic> map) {
    DateTime parsedDate;
    try {
      final rawDate = map['created_at'];
      if (rawDate is DateTime) {
        parsedDate = rawDate;
      } else if (rawDate != null) {
        parsedDate = DateTime.parse(rawDate.toString()).toLocal();
      } else {
        parsedDate = DateTime.now();
      }
    } catch (_) {
      parsedDate = DateTime.now();
    }

    Map<String, dynamic> meta = {};
    if (map['metadata'] is Map) {
      meta = Map<String, dynamic>.from(map['metadata'] as Map);
    }

    return AuditLogRecord(
      id: map['id']?.toString() ?? '',
      createdAt: parsedDate,
      action: map['action']?.toString() ?? '',
      actionLabel: _formatActionLabel(map['action_label']?.toString(), map['action']?.toString()),
      entityType: map['entity_type']?.toString() ?? '',
      entityId: map['entity_id']?.toString(),
      actorUserProfileId: map['actor_user_profile_id']?.toString(),
      actorUsername: map['actor_username']?.toString() ?? 'System',
      actorFullName: map['actor_full_name']?.toString() ?? 'System',
      actorRole: map['actor_role']?.toString() ?? 'system',
      targetName: map['target_name']?.toString() ?? 'N/A',
      targetIdentifier: map['target_identifier']?.toString() ?? '',
      description: map['description']?.toString() ?? '',
      metadata: meta,
    );
  }

  static String _formatActionLabel(String? rawLabel, String? rawAction) {
    if (rawLabel != null &&
        rawLabel.isNotEmpty &&
        !rawLabel.contains('_') &&
        rawLabel != rawAction) {
      return rawLabel;
    }
    final action = (rawAction ?? rawLabel ?? '').trim().toLowerCase();
    switch (action) {
      case 'password_reset':
        return 'Password Reset';
      case 'admin_validate_esarf_request':
      case 'validate_esarf_request':
        return 'ESARF Request Validated';
      case 'admin_revalidate_esarf_request':
      case 'revalidate_esarf_request':
        return 'ESARF Request Re-validated';
      case 'admin_validate_leave_request':
      case 'validate_leave_request':
        return 'Leave Request Validated';
      case 'admin_reassign_request_approver':
      case 'reassign_request_approver':
        return 'Approver Reassigned';
      case 'hr_admin_set_authority_assignment':
      case 'admin_set_authority_assignment':
        return 'Set Authority Assignment';
      case 'hr_admin_set_position_authority_level':
      case 'position_authority_level':
        return 'Position Authority Level';
      case 'admin_deduct_employee_offset_balance':
        return 'Deduct Offset Balance';
      case 'admin_set_employee_offset_balance':
        return 'Set Offset Balance';
      case 'admin_reimburse_employee_offset_balance':
        return 'Reimburse Offset Balance';
      case 'admin_set_employee_leave_credits':
        return 'Set Leave Credits';
      case 'admin_deduct_employee_leave_credits':
        return 'Deduct Leave Credits';
      case 'admin_reimburse_employee_leave_credits':
        return 'Reimburse Leave Credits';
      case 'hr_admin_set_department_approval_ladder':
      case 'department_approval_ladders':
        return 'Department Approval Ladder';
      case 'department_position_catalog':
        return 'Position Catalog Update';
      case 'admin_approval_routes':
        return 'Approval Route Update';
      case 'update_employee_information':
      case 'update_employee_profile':
        return 'Employee Info Updated';
      case 'update_employee_details':
        return 'Employee Details Updated';
      case 'update_employee_assignment':
        return 'Job Assignment Updated';
      case 'update_user_information':
        return 'User Info Updated';
      case 'user_role_change':
        return 'User Role Changed';
      case 'user_banned':
        return 'User Banned';
      case 'user_unbanned':
        return 'User Unbanned';
      case 'create_user':
      case 'admin_create_user':
        return 'User Created';
      case 'admin_delete_user':
        return 'User Deleted';
      case 'hr_delete_employee':
        return 'Employee Deleted';
      default:
        return action
            .replaceAll('_', ' ')
            .split(' ')
            .where((w) => w.isNotEmpty)
            .map((w) => '${w[0].toUpperCase()}${w.substring(1)}')
            .join(' ');
    }
  }
}

class AuditStats {
  const AuditStats({
    required this.totalLogs,
    required this.passwordResets,
    required this.userUpdates,
    required this.todayActions,
  });

  final int totalLogs;
  final int passwordResets;
  final int userUpdates;
  final int todayActions;

  factory AuditStats.fromMap(Map<String, dynamic> map) {
    return AuditStats(
      totalLogs: (map['total_logs'] as num?)?.toInt() ?? 0,
      passwordResets: (map['password_resets'] as num?)?.toInt() ?? 0,
      userUpdates: (map['user_updates'] as num?)?.toInt() ?? 0,
      todayActions: (map['today_actions'] as num?)?.toInt() ?? 0,
    );
  }
}

// ==========================================
// TRAINING & CERTIFICATION MODELS
// ==========================================
class TrainingAttendee {
  TrainingAttendee({
    required this.id,
    required this.name,
    required this.department,
    this.position = '',
    this.avatarColor = const Color(0xFF2563EB),
    this.photoUrl,
    this.status = 'Enrolled',
  });

  final String id;
  final String name;
  final String department;
  final String position;
  final Color avatarColor;
  final String? photoUrl;
  final String status;

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'department': department,
      'position': position,
      'avatar_color': BadgesDatabaseService.colorToHex(avatarColor),
      if (photoUrl != null) 'photo_url': photoUrl,
      'status': status,
    };
  }

  factory TrainingAttendee.fromMap(Map<String, dynamic> map) {
    return TrainingAttendee(
      id: map['id']?.toString() ?? '',
      name: map['name']?.toString() ?? '',
      department: map['department']?.toString() ?? 'General',
      position: map['position']?.toString() ?? '',
      avatarColor: BadgesDatabaseService.parseColor(
        map['avatar_color']?.toString() ?? '',
        const Color(0xFF2563EB),
      ),
      photoUrl: map['photo_url']?.toString(),
      status: map['status']?.toString() ?? 'Enrolled',
    );
  }
}

class TrainingItem {
  TrainingItem({
    required this.id,
    required this.title,
    this.description = '',
    required this.trainingDate,
    this.startTime = '09:00 AM',
    this.endTime = '12:00 PM',
    this.location = '',
    this.trainer = '',
    this.badgeId,
    this.badgeTitle,
    this.badgeIcon,
    this.badgeIconBgColor,
    this.badgeIconColor,
    this.badgePoints = 0,
    this.attendees = const [],
    this.status = 'Upcoming',
    this.isBadgesAwarded = false,
    this.createdBy = 'Super Admin',
    DateTime? createdAt,
    DateTime? updatedAt,
  })  : createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? DateTime.now();

  final String id;
  String title;
  String description;
  DateTime trainingDate;
  String startTime;
  String endTime;
  String location;
  String trainer;
  String? badgeId;
  String? badgeTitle;
  IconData? badgeIcon;
  Color? badgeIconBgColor;
  Color? badgeIconColor;
  int badgePoints;
  List<TrainingAttendee> attendees;
  String status; // 'Upcoming', 'Concluded', 'Cancelled'
  bool isBadgesAwarded;
  String createdBy;
  final DateTime createdAt;
  DateTime updatedAt;

  bool get hasBadge => badgeTitle != null && badgeTitle!.trim().isNotEmpty;
  bool get isUpcoming => status == 'Upcoming';
  bool get isConcluded => status == 'Concluded';

  String get formattedDate {
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final m = months[trainingDate.month - 1];
    return '$m ${trainingDate.day}, ${trainingDate.year}';
  }

  String get timeDisplay {
    if (startTime.isNotEmpty && endTime.isNotEmpty) {
      return '$startTime - $endTime';
    }
    if (startTime.isNotEmpty) return startTime;
    return 'TBD';
  }

  TrainingItem copyWith({
    String? id,
    String? title,
    String? description,
    DateTime? trainingDate,
    String? startTime,
    String? endTime,
    String? location,
    String? trainer,
    String? badgeId,
    String? badgeTitle,
    IconData? badgeIcon,
    Color? badgeIconBgColor,
    Color? badgeIconColor,
    int? badgePoints,
    List<TrainingAttendee>? attendees,
    String? status,
    bool? isBadgesAwarded,
    String? createdBy,
  }) {
    return TrainingItem(
      id: id ?? this.id,
      title: title ?? this.title,
      description: description ?? this.description,
      trainingDate: trainingDate ?? this.trainingDate,
      startTime: startTime ?? this.startTime,
      endTime: endTime ?? this.endTime,
      location: location ?? this.location,
      trainer: trainer ?? this.trainer,
      badgeId: badgeId ?? this.badgeId,
      badgeTitle: badgeTitle ?? this.badgeTitle,
      badgeIcon: badgeIcon ?? this.badgeIcon,
      badgeIconBgColor: badgeIconBgColor ?? this.badgeIconBgColor,
      badgeIconColor: badgeIconColor ?? this.badgeIconColor,
      badgePoints: badgePoints ?? this.badgePoints,
      attendees: attendees ?? this.attendees,
      status: status ?? this.status,
      isBadgesAwarded: isBadgesAwarded ?? this.isBadgesAwarded,
      createdBy: createdBy ?? this.createdBy,
      createdAt: createdAt,
      updatedAt: DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'description': description,
      'training_date': trainingDate.toIso8601String().split('T').first,
      'start_time': startTime,
      'end_time': endTime,
      'location': location,
      'trainer': trainer,
      'badge_id': badgeId,
      'badge_title': badgeTitle,
      'badge_icon': badgeIcon != null ? BadgesDatabaseService.iconToString(badgeIcon!) : 'star',
      'badge_icon_bg_color': badgeIconBgColor != null ? BadgesDatabaseService.colorToHex(badgeIconBgColor!) : '#FEF3C7',
      'badge_icon_color': badgeIconColor != null ? BadgesDatabaseService.colorToHex(badgeIconColor!) : '#D97706',
      'badge_points': badgePoints,
      'attendees': attendees.map((a) => a.toMap()).toList(),
      'status': status,
      'is_badges_awarded': isBadgesAwarded,
      'created_by': createdBy,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }

  factory TrainingItem.fromMap(Map<String, dynamic> map) {
    List<TrainingAttendee> attList = [];
    if (map['attendees'] != null) {
      final rawAtt = map['attendees'];
      if (rawAtt is List) {
        attList = rawAtt.map((x) => TrainingAttendee.fromMap(Map<String, dynamic>.from(x as Map))).toList();
      } else if (rawAtt is String) {
        try {
          final decoded = jsonDecode(rawAtt);
          if (decoded is List) {
            attList = decoded.map((x) => TrainingAttendee.fromMap(Map<String, dynamic>.from(x as Map))).toList();
          }
        } catch (_) {}
      }
    }

    DateTime parsedDate = DateTime.now();
    if (map['training_date'] != null) {
      final p = DateTime.tryParse(map['training_date'].toString());
      if (p != null) parsedDate = p;
    }

    return TrainingItem(
      id: map['id']?.toString() ?? '',
      title: map['title']?.toString() ?? '',
      description: map['description']?.toString() ?? '',
      trainingDate: parsedDate,
      startTime: map['start_time']?.toString() ?? '09:00 AM',
      endTime: map['end_time']?.toString() ?? '12:00 PM',
      location: map['location']?.toString() ?? '',
      trainer: map['trainer']?.toString() ?? '',
      badgeId: map['badge_id']?.toString(),
      badgeTitle: map['badge_title']?.toString(),
      badgeIcon: map['badge_icon'] != null
          ? BadgesDatabaseService.parseIcon(map['badge_icon'].toString())
          : Icons.star,
      badgeIconBgColor: BadgesDatabaseService.parseColor(
        map['badge_icon_bg_color']?.toString() ?? '',
        const Color(0xFFFEF3C7),
      ),
      badgeIconColor: BadgesDatabaseService.parseColor(
        map['badge_icon_color']?.toString() ?? '',
        const Color(0xFFD97706),
      ),
      badgePoints: (map['badge_points'] as num?)?.toInt() ?? 0,
      attendees: attList,
      status: map['status']?.toString() ?? 'Upcoming',
      isBadgesAwarded: map['is_badges_awarded'] == true,
      createdBy: map['created_by']?.toString() ?? 'Super Admin',
      createdAt: map['created_at'] != null ? DateTime.tryParse(map['created_at'].toString()) : null,
      updatedAt: map['updated_at'] != null ? DateTime.tryParse(map['updated_at'].toString()) : null,
    );
  }
}

