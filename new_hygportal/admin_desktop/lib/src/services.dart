part of '../main.dart';

class AdminAuthService {
  static final _client = Supabase.instance.client;

  static void _checkNetworkError(Object error) {
    final str = error.toString().toLowerCase();
    if (error is SocketException ||
        error is TimeoutException ||
        str.contains('failed host lookup') ||
        str.contains('no such host is known') ||
        str.contains('socket') ||
        str.contains('clientexception') ||
        str.contains('network') ||
        str.contains('connection') ||
        str.contains('timed out') ||
        str.contains('timeout') ||
        str.contains('handshake') ||
        str.contains('errno = 11001') ||
        str.contains('errno = 10054') ||
        str.contains('errno = 10060') ||
        str.contains('errno = 10061') ||
        str.contains('errno = 10051') ||
        str.contains('errno = 10050') ||
        str.contains('host lookup') ||
        str.contains('os error')) {
      throw Exception('No internet connection. Please check your network and try again.');
    }
  }

  static Future<AdminLoginSession> signInAdmin({
    required String username,
    required String password,
  }) async {
    final loginName = username.trim();
    if (loginName.isEmpty || password.isEmpty) {
      throw Exception('Enter username and password.');
    }

    String email = '';
    try {
      final resolvedEmail = await _client.rpc(
        'resolve_login_email',
        params: {'p_username': loginName},
      );
      email = resolvedEmail?.toString().trim() ?? '';
    } on PostgrestException catch (e) {
      _checkNetworkError(e);
      final msg = e.message.toLowerCase();
      if (msg.contains('not found') ||
          msg.contains('not registered') ||
          msg.contains('no login account')) {
        throw Exception('Invalid username or password. Please try again.');
      }
      rethrow;
    } catch (e) {
      _checkNetworkError(e);
      rethrow;
    }

    if (email.isEmpty) {
      throw Exception('Invalid username or password. Please try again.');
    }

    try {
      final authResponse = await _client.auth.signInWithPassword(
        email: email,
        password: password,
      );
      final userId = authResponse.user?.id;
      if (userId == null) {
        throw Exception('Invalid username or password. Please try again.');
      }
    } on AuthException catch (e) {
      _checkNetworkError(e);
      throw Exception('Invalid username or password. Please try again.');
    } catch (e) {
      _checkNetworkError(e);
      rethrow;
    }

    try {
      final checkResponse = await _client.rpc('admin_desktop_login_check');
      if (checkResponse is! List || checkResponse.isEmpty) {
        await _client.auth.signOut();
        throw Exception('Admin access is required.');
      }

      final row = checkResponse.first;
      if (row is! Map<String, dynamic>) {
        await _client.auth.signOut();
        throw Exception('Admin access is required.');
      }

      return AdminLoginSession(
        username: row['username']?.toString() ?? loginName,
        appRole: row['app_role']?.toString() ?? 'hr',
      );
    } catch (e) {
      _checkNetworkError(e);
      rethrow;
    }
  }

  static Future<void> signOut() async {
    EmployeeDirectoryService.invalidateCache();
    CompanyDirectoryService.invalidateCache();
    DepartmentDirectoryService.invalidateCache();
    PositionDirectoryService.invalidateCache();
    StoreDirectoryService.invalidateCache();
    ClusterDirectoryService.invalidateCache();
    AreaDirectoryService.invalidateCache();
    RegisteredUsersService.invalidateCache();
    AdminRequestsService.invalidateCache();
    PortalEventActivityService.invalidateCache();
    TutorialService.invalidateCache();
    PointsManagementPanel.invalidateCache();
    RewardService.invalidateCache();
    RewardRedemptionService.invalidateCache();
    BadgesDatabaseService.invalidateCache();
    TrainingsDatabaseService.invalidateCache();
    RewardsReportsScreen.invalidateCache();
    PerksAccessService.invalidateCache();
    AdminNotificationsService.dispose();
    await _client.auth.signOut();
  }
}

class AdminLoginSession {
  const AdminLoginSession({required this.username, required this.appRole});

  final String username;
  final String appRole;

  bool get isSuperAdmin {
    return appRole.toLowerCase() == 'super_admin';
  }

  bool get isAdmin {
    return appRole.toLowerCase() == 'admin';
  }

  bool get isHr {
    return appRole.toLowerCase() == 'hr';
  }

  bool get canManageAdminSettings {
    return isSuperAdmin;
  }

  bool get canEditAndDeleteMasterData {
    return isSuperAdmin;
  }
}

class EmployeeDirectoryService {
  static final _client = Supabase.instance.client;
  static List<EmployeePreview>? _cachedEmployees;

  static List<EmployeePreview>? get cachedEmployees =>
      _cachedEmployees != null ? List<EmployeePreview>.from(_cachedEmployees!) : null;
  static DateTime? _lastFetchTime;
  static Future<List<EmployeePreview>>? _inFlightFetch;

  // SWR timings:
  // Deduping interval: Within 2 minutes of fetching, skip remote queries unless forced.
  static const Duration _dedupingInterval = Duration(minutes: 2);
  // Profile cache
  static final Map<String, EmployeeProfileDetails> _cachedProfiles = {};
  static final Map<String, DateTime> _profileFetchTimes = {};

  static void invalidateCache() {
    _cachedEmployees = null;
    _lastFetchTime = null;
  }

  /// Synchronously or locally access cached employees (0-5ms delay).
  static Future<List<EmployeePreview>> loadLocalEmployees() async {
    if (_cachedEmployees != null && _cachedEmployees!.isNotEmpty) {
      return _cachedEmployees!;
    }
    try {
      final cached = await LocalSyncService.loadCachedRows('employee_cache');
      if (cached.isNotEmpty) {
        final list = _sortNewestFirst(
          cached.map(EmployeeDirectoryService._fromRow).toList(growable: false),
        );
        _cachedEmployees = list;
        return list;
      }
    } catch (_) {}
    return const [];
  }

  /// SWR (Stale-While-Revalidate) Loader:
  /// 1. Immediately triggers [onData] with local/cached data if available (0ms delay).
  /// 2. If data is fresh (< 2 mins) and [forceRefresh] is false, finishes without querying the database.
  /// 3. Otherwise, revalidates in the background from Supabase RPC, updates local SQLite + memory cache,
  ///    and triggers [onData] with the fresh data.
  static Future<void> loadEmployeesSwr({
    required void Function(List<EmployeePreview> employees, {required bool isFresh}) onData,
    void Function(Object error)? onError,
    bool forceRefresh = false,
  }) async {
    // 1. STALE: Deliver memory or SQLite cache immediately
    List<EmployeePreview>? current = _cachedEmployees;
    if (current == null || current.isEmpty) {
      current = await loadLocalEmployees();
    }
    if (current.isNotEmpty) {
      onData(current, isFresh: false);
    }

    _lastFetchTime ??= await LocalSyncService.getCacheTimestamp('employee_cache');

    // 2. DEDUPING:
    final isWithinDeduping = !forceRefresh &&
        current.isNotEmpty &&
        _lastFetchTime != null &&
        DateTime.now().difference(_lastFetchTime!) < _dedupingInterval;

    if (isWithinDeduping) {
      return;
    }

    // 3. REVALIDATE (Background fetch, deduplicated across concurrent requests):
    if (_inFlightFetch != null) {
      try {
        final result = await _inFlightFetch!;
        onData(result, isFresh: true);
      } catch (e) {
        if (current.isEmpty && onError != null) onError(e);
      }
      return;
    }

    _inFlightFetch = _fetchRemoteEmployees();
    try {
      final fresh = await _inFlightFetch!;
      _cachedEmployees = fresh;
      _lastFetchTime = DateTime.now();
      await LocalSyncService.setCacheTimestamp('employee_cache', _lastFetchTime!);
      onData(fresh, isFresh: true);
    } catch (e) {
      debugPrint('[EmployeeDirectoryService] SWR revalidation error: $e');
      if (current.isEmpty && onError != null) {
        onError(e);
      }
    } finally {
      _inFlightFetch = null;
    }
  }

  static Future<T> _withNetworkTimeout<T>(
    Future<T> operation, {
    Duration duration = const Duration(seconds: 15),
  }) {
    return operation.timeout(
      duration,
      onTimeout: () => throw TimeoutException(
        'The server did not respond. Check your internet connection.',
      ),
    );
  }

  static Future<List<EmployeePreview>> loadEmployees({bool forceRefresh = false}) async {
    if (!forceRefresh && _cachedEmployees != null && _cachedEmployees!.isNotEmpty) {
      if (_lastFetchTime != null && DateTime.now().difference(_lastFetchTime!) < _dedupingInterval) {
        return _cachedEmployees!;
      }
    }

    if (_inFlightFetch != null) {
      return _inFlightFetch!;
    }

    _inFlightFetch = _fetchRemoteEmployees();
    try {
      final result = await _inFlightFetch!;
      _cachedEmployees = result;
      _lastFetchTime = DateTime.now();
      await LocalSyncService.setCacheTimestamp('employee_cache', _lastFetchTime!);
      return result;
    } catch (fetchError) {
      if (_cachedEmployees != null && _cachedEmployees!.isNotEmpty) {
        return _cachedEmployees!;
      }
      final cached = await LocalSyncService.loadCachedRows('employee_cache');
      if (cached.isNotEmpty) {
        final list = _sortNewestFirst(
          cached.map(EmployeeDirectoryService._fromRow).toList(growable: false),
        );
        _cachedEmployees = list;
        return list;
      }
      rethrow;
    } finally {
      _inFlightFetch = null;
    }
  }

  static Future<List<EmployeePreview>> _fetchRemoteEmployees() async {
    final response = await _withNetworkTimeout(
      _client.rpc(
        'hr_employee_directory',
        params: {
          'p_username': AppConfig.hrUsername,
          'p_password': AppConfig.hrPassword,
        },
      ),
    );
    if (response is List) {
      final rows = response.whereType<Map<String, dynamic>>().toList();
      final missingBirthdates = rows
          .where((r) {
            final bd = r['birth_date'] ?? r['birthdate'] ?? r['date_of_birth'];
            return bd == null || bd.toString().trim().isEmpty;
          })
          .toList();

      if (missingBirthdates.isNotEmpty) {
        final futures = missingBirthdates.map((row) async {
          final empId = row['employee_id']?.toString() ?? '';
          if (empId.isEmpty) return null;
          try {
            final profResponse = await _withNetworkTimeout(
              _client.rpc(
                'hr_employee_profile_detail',
                params: {
                  'p_username': AppConfig.hrUsername,
                  'p_password': AppConfig.hrPassword,
                  'p_employee_id': empId,
                },
              ),
              duration: const Duration(seconds: 3),
            );
            if (profResponse is List && profResponse.isNotEmpty) {
              final profMap = profResponse.first as Map<String, dynamic>;
              final bdate = profMap['birth_date']?.toString().trim();
              if (bdate != null && bdate.isNotEmpty) {
                return MapEntry(empId, bdate);
              }
            }
          } catch (_) {}
          return null;
        });

        final results = await Future.wait(futures);
        final bmap = <String, String>{};
        for (final res in results) {
          if (res != null) {
            bmap[res.key] = res.value;
          }
        }

        for (final row in rows) {
          final empId = row['employee_id']?.toString() ?? '';
          if (bmap.containsKey(empId)) {
            row['birth_date'] = bmap[empId];
          }
        }
      }

      await LocalSyncService.cacheRows('employee_cache', rows);
      unawaited(LocalSyncService.syncNow());
      return _sortNewestFirst(
        rows.map(EmployeeDirectoryService._fromRow).toList(growable: false),
      );
    }
    return const [];
  }

  static Future<EmployeeProfileDetails?> loadEmployeeProfile(
    String employeeId, {
    bool forceRefresh = false,
  }) async {
    final cleanId = employeeId.trim();
    if (cleanId.isEmpty) {
      return null;
    }

    if (!forceRefresh && _cachedProfiles.containsKey(cleanId)) {
      final cachedAt = _profileFetchTimes[cleanId];
      if (cachedAt != null && DateTime.now().difference(cachedAt) < const Duration(minutes: 5)) {
        return _cachedProfiles[cleanId];
      }
    }

    EmployeeProfileDetails? profile;
    try {
      final response = await _client.rpc(
        'hr_employee_profile_detail',
        params: {
          'p_username': AppConfig.hrUsername,
          'p_password': AppConfig.hrPassword,
          'p_employee_id': cleanId,
        },
      );
      if (response is List &&
          response.isNotEmpty &&
          response.first is Map<String, dynamic>) {
        final row = response.first as Map<String, dynamic>;
        final mergedRow = await _mergeSupplementalProfileDetails(
          cleanId,
          row,
        );
        await LocalSyncService.cacheProfile(cleanId, mergedRow);
        profile = _profileFromRow(
          mergedRow,
          storeName: await _loadEmployeeStoreName(cleanId),
          additionalStores: await _loadEmployeeAssignedStores(cleanId),
          additionalRoleAssignments: await _loadEmployeeRoleAssignments(cleanId),
        );
      }
    } catch (e) {
      debugPrint('[EmployeeDirectoryService] hr_employee_profile_detail RPC error: $e');
    }

    if (profile == null) {
      // Direct table fetch fallback if RPC failed:
      try {
        final empRow = await _client
            .from('employees')
            .select('id, employee_no, first_name, middle_name, last_name, suffix, birth_date, gender, civil_status, email, phone, photo_url, employment_status')
            .eq('id', cleanId)
            .maybeSingle();
        if (empRow != null) {
          final merged = await _mergeSupplementalProfileDetails(cleanId, empRow);
          await LocalSyncService.cacheProfile(cleanId, merged);
          profile = _profileFromRow(
            merged,
            storeName: await _loadEmployeeStoreName(cleanId),
            additionalStores: await _loadEmployeeAssignedStores(cleanId),
            additionalRoleAssignments: await _loadEmployeeRoleAssignments(cleanId),
          );
        }
      } catch (e) {
        debugPrint('[EmployeeDirectoryService] direct employee table fallback error: $e');
      }
    }

    if (profile == null) {
      final cached = await LocalSyncService.loadCachedProfile(cleanId);
      if (cached != null) {
        final mergedCached = await _mergeSupplementalProfileDetails(
          cleanId,
          cached,
        );
        profile = _profileFromRow(
          mergedCached,
          storeName: await _loadEmployeeStoreName(cleanId),
          additionalStores: await _loadEmployeeAssignedStores(cleanId),
          additionalRoleAssignments: await _loadEmployeeRoleAssignments(cleanId),
        );
      }
    }

    if (profile != null) {
      _cachedProfiles[cleanId] = profile;
      _profileFetchTimes[cleanId] = DateTime.now();
    }
    return profile;
  }

  static Future<Map<String, dynamic>> _mergeSupplementalProfileDetails(
    String employeeId,
    Map<String, dynamic> baseRow,
  ) async {
    final merged = Map<String, dynamic>.of(baseRow);

    try {
      final row = await _client
          .from('employee_profile_details')
          .select('*')
          .eq('employee_id', employeeId)
          .maybeSingle();
      if (row != null) {
        for (final entry in row.entries) {
          // employee_profile_details is the source used by the Expo app.
          // Prefer it over stale/null placeholder values returned by the HR
          // directory RPC, especially for government, bank, and family information.
          final value = _profileValue(entry.value);
          if (value != null && value.isNotEmpty) {
            merged[entry.key] = value;
            if (entry.key == 'day_off') {
              merged['day_off_day'] = value;
            } else if (entry.key == 'time_schedule') {
              merged['schedule'] = value;
            }
          }
        }
      }
    } catch (e) {
      debugPrint('[EmployeeDirectoryService] _mergeSupplementalProfileDetails error: $e');
    }

    return merged;
  }

  static Future<String> createEmployee(EmployeeProfilePayload payload) async {
    invalidateCache();
    if (await LocalSyncService.isOnline()) {
      return _withNetworkTimeout(_createEmployeeRemote(payload));
    }
    await LocalSyncService.enqueue(
      entity: 'employee',
      action: 'create',
      payload: _payloadToMap(payload),
    );
    return 'Saved locally (offline). Will sync when internet is available.';
  }

  static Future<String> _createEmployeeRemote(
    EmployeeProfilePayload payload,
  ) async {
    final response = await _client.rpc(
      'create_employee_profile_with_store',
      params: {
        'p_last_name': payload.lastName,
        'p_first_name': payload.firstName,
        'p_middle_name': payload.middleName,
        'p_suffix': payload.suffix,
        'p_birth_date': payload.birthDate,
        'p_gender': payload.gender,
        'p_civil_status': payload.civilStatus,
        'p_cellphone': payload.phone ?? '',
        'p_email': payload.email,
        'p_company': payload.company ?? '',
        'p_work_unit': payload.department ?? '',
        'p_store': payload.store == null || payload.store!.trim().isEmpty
            ? 'N/A'
            : payload.store,
        'p_position': payload.position ?? '',
        'p_date_hired': payload.dateHired,
        'p_employee_type': payload.employeeType,
        'p_tin': payload.tin,
        'p_sss': payload.sss,
        'p_pagibig': payload.pagibig,
        'p_philhealth': payload.philhealth,
        'p_bank_type': payload.bankType,
        'p_account_no': payload.accountNo,
        'p_education': '',
        'p_present_address': payload.presentAddress,
        'p_emergency_contact': payload.emergencyContact,
        'p_document_refs': null,
        'p_emergency_contact_no': payload.emergencyContactNo,
      },
    );

    final employeeId = response.toString();
    await _updateEmployeeSupplementalDetails(
      employeeId: employeeId,
      payload: payload,
    );
    try {
      await _setEmployeeRoleAssignments(
        employeeId: employeeId,
        assignments: payload.additionalRoleAssignments,
      );
    } catch (e) {
      debugPrint('[EmployeeDirectoryService] _setEmployeeRoleAssignments error: $e');
      if (payload.additionalRoleAssignments.isNotEmpty) rethrow;
    }
    return employeeId;
  }

  static Future<String> updateEmployee({
    required String id,
    required EmployeeProfilePayload payload,
  }) async {
    await _withNetworkTimeout(_updateEmployeeRemote(id: id, payload: payload));
    await LocalSyncService.purgeCachedProfile(id);
    invalidateCache();
    _cachedProfiles.remove(id);
    _profileFetchTimes.remove(id);
    return 'Employee updated successfully.';
  }

  static Future<String> _updateEmployeeRemote({
    required String id,
    required EmployeeProfilePayload payload,
  }) async {
    final paramsWithStatus = <String, dynamic>{
      'p_username': AppConfig.hrUsername,
      'p_password': AppConfig.hrPassword,
      'p_employee_id': id,
      'p_last_name': payload.lastName,
      'p_first_name': payload.firstName,
      'p_middle_name': payload.middleName,
      'p_suffix': payload.suffix,
      'p_birth_date': payload.birthDate,
      'p_gender': payload.gender,
      'p_civil_status': payload.civilStatus,
      'p_cellphone': payload.phone,
      'p_email': payload.email,
      'p_company': payload.company,
      'p_work_unit': payload.department,
      'p_position': payload.position,
      'p_date_hired': payload.dateHired,
      'p_employee_type': payload.employeeType,
      'p_time_schedule': payload.schedule,
      'p_day_off_day': payload.dayOffDay,
      'p_payroll_class': payload.payrollClass,
      'p_tin': payload.tin,
      'p_sss': payload.sss,
      'p_pagibig': payload.pagibig,
      'p_philhealth': payload.philhealth,
      'p_bank_type': payload.bankType,
      'p_account_no': payload.accountNo,
      'p_present_address': payload.presentAddress,
      'p_emergency_contact': payload.emergencyContact,
      'p_employment_status': payload.employmentStatus,
    };

    bool primaryRpcUpdatedStatus = false;
    dynamic response;
    try {
      response = await _client.rpc(
        'hr_update_employee_profile',
        params: paramsWithStatus,
      );
      primaryRpcUpdatedStatus = true;
    } catch (error) {
      final msg = error.toString();
      if (msg.contains('p_employment_status') ||
          msg.contains('PGRST202') ||
          msg.contains('hr_update_employee_profile')) {
        final legacyParams = Map<String, dynamic>.from(paramsWithStatus)
          ..remove('p_employment_status');
        response = await _client.rpc(
          'hr_update_employee_profile',
          params: legacyParams,
        );
      } else {
        rethrow;
      }
    }

    if (payload.employmentStatus.trim().isNotEmpty) {
      final normalizedStatus = payload.employmentStatus.trim().toLowerCase();
      bool setStatusSucceeded = false;
      Object? setStatusError;
      try {
        await _client.rpc(
          'hr_set_employee_status',
          params: {
            'p_username': AppConfig.hrUsername,
            'p_password': AppConfig.hrPassword,
            'p_employee_id': id,
            'p_employment_status': normalizedStatus,
          },
        );
        setStatusSucceeded = true;
      } catch (error) {
        setStatusError = error;
      }

      if (!primaryRpcUpdatedStatus && !setStatusSucceeded) {
        throw Exception(
          'Employee status update failed on database. Please run migration 0158_hr_employee_status_update_fix.sql in your Supabase SQL Editor, then retry. Details: $setStatusError',
        );
      }
    }

    try {
      final cachedRows = await LocalSyncService.loadCachedRows('employee_cache');
      bool updatedInCache = false;
      for (final row in cachedRows) {
        final rowId = (row['employee_id'] ?? row['id'])?.toString();
        if (rowId == id) {
          row['first_name'] = payload.firstName;
          row['last_name'] = payload.lastName;
          row['middle_name'] = payload.middleName;
          row['suffix'] = payload.suffix;
          row['company_name'] = payload.company;
          row['department_name'] = payload.department;
          row['position_name'] = payload.position;
          row['employment_status'] = payload.employmentStatus.trim().toLowerCase();
          row['phone'] = payload.phone;
          row['email'] = payload.email;
          if (payload.dateHired != null) {
            row['hired_date'] = payload.dateHired;
          }
          if (payload.birthDate != null) {
            row['birth_date'] = payload.birthDate;
          }
          updatedInCache = true;
          break;
        }
      }
      if (updatedInCache) {
        await LocalSyncService.cacheRows('employee_cache', cachedRows);
      }
    } catch (_) {}

    await _updateEmployeeSupplementalDetails(employeeId: id, payload: payload);
    try {
      await _setEmployeeStore(employeeId: id, payload: payload);
    } catch (e) {
      debugPrint('[EmployeeDirectoryService] _setEmployeeStore non-fatal error: $e');
    }
    try {
      await _setEmployeeRoleAssignments(
        employeeId: id,
        assignments: payload.additionalRoleAssignments,
      );
    } catch (e) {
      debugPrint('[EmployeeDirectoryService] _setEmployeeRoleAssignments error: $e');
      if (payload.additionalRoleAssignments.isNotEmpty) rethrow;
    }
    return response.toString();
  }

  static Future<void> _updateEmployeeSupplementalDetails({
    required String employeeId,
    required EmployeeProfilePayload payload,
  }) async {
    final suppMap = _supplementalProfileToMap(payload);
    try {
      await _client.rpc(
        'hr_update_employee_supplemental_details',
        params: {
          'p_username': AppConfig.hrUsername,
          'p_password': AppConfig.hrPassword,
          'p_employee_id': employeeId,
          'p_profile': suppMap,
        },
      );
    } catch (_) {}

    try {
      await _client.from('employee_profile_details').upsert({
        'employee_id': employeeId,
        'reason_of_inactivity':
            payload.reasonOfInactivity.trim().isEmpty
                ? null
                : payload.reasonOfInactivity.trim(),
        'date_inactive':
            payload.dateInactive.trim().isEmpty
                ? null
                : payload.dateInactive.trim(),
        'updated_at': DateTime.now().toIso8601String(),
      }, onConflict: 'employee_id');
    } catch (_) {}

    try {
      await LocalSyncService.purgeCachedProfile(employeeId);
    } catch (_) {}
  }

  static Future<void> _setEmployeeStore({
    required String employeeId,
    required EmployeeProfilePayload payload,
  }) async {
    try {
      await _client.rpc(
        'hr_set_employee_stores',
        params: {
          'p_username': AppConfig.hrUsername,
          'p_password': AppConfig.hrPassword,
          'p_employee_id': employeeId,
          'p_company_name': payload.company,
          'p_primary_store_name': payload.store,
          'p_additional_store_names': payload.additionalStores,
        },
      );
    } catch (e) {
      // Fallback to legacy single-store RPC if hr_set_employee_stores is not yet available
      await _client.rpc(
        'hr_set_employee_store',
        params: {
          'p_username': AppConfig.hrUsername,
          'p_password': AppConfig.hrPassword,
          'p_employee_id': employeeId,
          'p_company_name': payload.company,
          'p_store_name': payload.store,
        },
      );
    }
  }

  static Future<List<String>> _loadEmployeeAssignedStores(String employeeId) async {
    try {
      final response = await _client.rpc(
        'hr_get_employee_assigned_stores',
        params: {
          'p_username': AppConfig.hrUsername,
          'p_password': AppConfig.hrPassword,
          'p_employee_id': employeeId,
        },
      );
      if (response is List) {
        return response
            .whereType<Map<String, dynamic>>()
            .where((row) => row['is_primary'] != true)
            .map((row) => row['store_name']?.toString().trim() ?? '')
            .where((name) => name.isNotEmpty)
            .toList();
      }
    } catch (_) {}
    return const [];
  }

  static Future<void> _setEmployeeRoleAssignments({
    required String employeeId,
    required List<EmployeeRoleAssignment> assignments,
  }) async {
    await _client.rpc(
      'hr_set_employee_role_assignments',
      params: {
        'p_username': AppConfig.hrUsername,
        'p_password': AppConfig.hrPassword,
        'p_employee_id': employeeId,
        'p_assignments': assignments.map((a) => a.toJson()).toList(),
      },
    );
  }

  static Future<List<EmployeeRoleAssignment>> _loadEmployeeRoleAssignments(
    String employeeId,
  ) async {
    try {
      final response = await _client.rpc(
        'hr_get_employee_role_assignments',
        params: {
          'p_username': AppConfig.hrUsername,
          'p_password': AppConfig.hrPassword,
          'p_employee_id': employeeId,
        },
      );
      if (response is List) {
        return response
            .whereType<Map<String, dynamic>>()
            .map(
              (row) => EmployeeRoleAssignment(
                companyName: row['company_name']?.toString().trim() ?? '',
                departmentName: row['department_name']?.toString().trim() ?? '',
                positionName: row['position_name']?.toString().trim() ?? '',
              ),
            )
            .where(
              (a) => a.companyName.isNotEmpty && a.positionName.isNotEmpty,
            )
            .toList();
      }
    } catch (_) {}
    return const [];
  }

  static Future<String?> _loadEmployeeStoreName(String employeeId) async {
    try {
      final response = await _client.rpc(
        'hr_employee_store_detail',
        params: {
          'p_username': AppConfig.hrUsername,
          'p_password': AppConfig.hrPassword,
          'p_employee_id': employeeId,
        },
      );
      if (response is List &&
          response.isNotEmpty &&
          response.first is Map<String, dynamic>) {
        return _nullableString(
          (response.first as Map<String, dynamic>)['store_name'],
        );
      }
    } catch (_) {}
    return null;
  }

  static Future<void> deleteEmployee({
    required String id,
    required EmployeeDeleteMode mode,
  }) async {
    await _client.rpc(
      'hr_delete_employee',
      params: {
        'p_username': AppConfig.hrUsername,
        'p_password': AppConfig.hrPassword,
        'p_employee_id': id,
        'p_delete_mode': mode.name,
      },
    );

    invalidateCache();
    _cachedProfiles.remove(id);
    _profileFetchTimes.remove(id);

    try {
      final cachedRows =
          await LocalSyncService.loadCachedRows('employee_cache');
      final updatedRows =
          cachedRows.where((row) {
            final rowId = (row['employee_id'] ?? row['id'])?.toString();
            return rowId != id;
          }).toList();
      await LocalSyncService.cacheRows('employee_cache', updatedRows);
    } catch (_) {}
  }

  static Future<void> purgeCachedEmployee(String id) async {
    invalidateCache();
    _cachedProfiles.remove(id);
    _profileFetchTimes.remove(id);
    try {
      final cachedRows =
          await LocalSyncService.loadCachedRows('employee_cache');
      final updatedRows =
          cachedRows.where((row) {
            final rowId = (row['employee_id'] ?? row['id'])?.toString();
            return rowId != id;
          }).toList();
      await LocalSyncService.cacheRows('employee_cache', updatedRows);
    } catch (_) {}
  }

  static Map<String, dynamic> _payloadToMap(EmployeeProfilePayload payload) {
    return <String, dynamic>{
      'firstName': payload.firstName,
      'middleName': payload.middleName,
      'lastName': payload.lastName,
      'suffix': payload.suffix,
      'birthDate': payload.birthDate,
      'gender': payload.gender,
      'civilStatus': payload.civilStatus,
      'phone': payload.phone,
      'email': payload.email,
      'company': payload.company,
      'department': payload.department,
      'store': payload.store,
      'position': payload.position,
      'dateHired': payload.dateHired,
      'employeeType': payload.employeeType,
      'employmentStatus': payload.employmentStatus,
      'schedule': payload.schedule,
      'dayOffDay': payload.dayOffDay,
      'payrollClass': payload.payrollClass,
      'tin': payload.tin,
      'sss': payload.sss,
      'pagibig': payload.pagibig,
      'philhealth': payload.philhealth,
      'bankType': payload.bankType,
      'accountNo': payload.accountNo,
      'presentAddress': payload.presentAddress,
      'emergencyContact': payload.emergencyContact,
      'emergencyContactNo': payload.emergencyContactNo,
      ..._supplementalProfileToMap(payload),
    };
  }

  static Map<String, dynamic> _supplementalProfileToMap(
    EmployeeProfilePayload payload,
  ) {
    return <String, dynamic>{
      'zipCode': payload.zipCode,
      'socialMediaType': payload.socialMediaType,
      'socialMediaDetail': payload.socialMediaDetail,
      'otherPhone': payload.otherPhone,
      'permanentAddress': payload.permanentAddress,
      'religion': payload.religion,
      'height': payload.height,
      'weight': payload.weight,
      'reasonOfInactivity': payload.reasonOfInactivity,
      'dateInactive': payload.dateInactive,
      'elementarySchool': payload.elementarySchool,
      'elementaryYear': payload.elementaryYear,
      'secondarySchool': payload.secondarySchool,
      'secondaryYear': payload.secondaryYear,
      'collegeSchool': payload.collegeSchool,
      'collegeYear': payload.collegeYear,
      'collegeCourse': payload.collegeCourse,
      'yearGraduated': payload.yearGraduated,
      'fatherName': payload.fatherName,
      'fatherOccupation': payload.fatherOccupation,
      'motherMaidenName': payload.motherMaidenName,
      'motherOccupation': payload.motherOccupation,
      'numberOfSiblings': payload.numberOfSiblings,
      'birthOrder': payload.birthOrder,
      'spouseName': payload.spouseName,
      'spouseOccupation': payload.spouseOccupation,
      'spouseContact': payload.spouseContact,
      'childrenNames': payload.childrenNames,
      'childrenCount': payload.childrenCount,
      'emergencyContactNo': payload.emergencyContactNo,
    };
  }

  static EmployeeProfileDetails _profileFromRow(
    Map<String, dynamic> row, {
    String? storeName,
    List<String> additionalStores = const [],
    List<EmployeeRoleAssignment> additionalRoleAssignments = const [],
  }) {
    return EmployeeProfileDetails(
      idNumber: _nullableString(row['employee_no']),
      firstName: _nullableString(row['first_name']),
      middleName: _nullableString(row['middle_name']),
      lastName: _nullableString(row['last_name']),
      suffix: _nullableString(row['suffix']),
      birthDate: _nullableString(row['birth_date']),
      gender: _nullableString(row['gender']),
      civilStatus: _nullableString(row['civil_status']),
      email: _nullableString(row['email']),
      phone: _nullableString(row['phone']),
      zipCode: _nullableString(row['zip_code']),
      socialMediaType: _nullableString(row['social_media_type']),
      socialMediaDetail: _nullableString(row['social_media_detail']),
      otherPhone: _nullableString(row['other_phone'] ?? row['otherPhone']),
      presentAddress: _nullableString(row['present_address']),
      permanentAddress: _nullableString(row['permanent_address']),
      dateHired: _nullableString(
        row['hired_date'] ?? row['date_hired'] ?? row['effective_from'],
      ),
      religion: _nullableString(row['religion']),
      height: _nullableString(row['height']),
      weight: _nullableString(row['weight']),
      employeeType: _nullableString(row['employee_type']),
      employmentStatus: _nullableString(
        row['employment_status'] ?? row['status'],
      ),
      schedule: _nullableString(row['time_schedule'] ?? row['schedule']),
      dayOffDay: _nullableString(
        row['day_off_day'] ?? row['day_off'] ?? row['dayOffDay'],
      ),
      reasonOfInactivity: _nullableString(
        row['reason_of_inactivity'] ?? row['reasonOfInactivity'],
      ),
      dateInactive: _nullableString(
        row['date_inactive'] ?? row['dateInactive'],
      ),
      payrollClass: _nullableString(row['payroll_class']),
      bankType: _nullableString(row['bank_type']),
      companyName: _nullableString(
        row['company_name'] ?? row['company'] ?? row['companyName'],
      ),
      departmentName: _nullableString(
        row['department_name'] ?? row['department'] ?? row['departmentName'],
      ),
      storeName:
          storeName ??
          _nullableString(row['store_name'] ?? row['store'] ?? row['storeName']),
      additionalStores: additionalStores.isNotEmpty
          ? additionalStores
          : ((row['additional_stores'] as List?)
                  ?.map((e) => e.toString().trim())
                  .where((e) => e.isNotEmpty)
                  .toList() ??
              const []),
      additionalRoleAssignments: additionalRoleAssignments,
      positionName: _nullableString(
        row['position_name'] ?? row['position'] ?? row['positionName'],
      ),
      tin: _nullableString(row['tin']),
      sss: _nullableString(row['sss']),
      pagibig: _nullableString(row['pagibig']),
      philhealth: _nullableString(row['philhealth']),
      accountNo: _nullableString(row['account_no']),
      emergencyContact: _nullableString(row['emergency_contact']),
      emergencyContactNo: _nullableString(row['emergency_contact_no']),
      elementarySchool: _nullableString(row['elementary_school']),
      elementaryYear: _nullableString(row['elementary_year']),
      secondarySchool: _nullableString(row['secondary_school']),
      secondaryYear: _nullableString(row['secondary_year']),
      collegeSchool: _nullableString(row['college_school']),
      collegeYear: _nullableString(row['college_year']),
      collegeCourse: _nullableString(row['college_course']),
      yearGraduated: _nullableString(row['year_graduated']),
      fatherName: _nullableString(row['father_name']),
      fatherOccupation: _nullableString(row['father_occupation']),
      motherMaidenName: _nullableString(row['mother_maiden_name']),
      motherOccupation: _nullableString(row['mother_occupation']),
      numberOfSiblings: _nullableString(row['number_of_siblings']),
      birthOrder: _nullableString(row['birth_order']),
      spouseName: _nullableString(row['spouse_name']),
      spouseOccupation: _nullableString(row['spouse_occupation']),
      spouseContact: _nullableString(row['spouse_contact']),
      childrenNames: _nullableString(row['children_names']),
      childrenCount: _nullableString(row['children_count']),
    );
  }

  static Future<String> uploadEmployeePhoto({
    required String employeeId,
    required Uint8List bytes,
    required String fileName,
  }) async {
    final extension = _fileExtension(fileName);
    final path =
        'employees/$employeeId/${DateTime.now().millisecondsSinceEpoch}.$extension';
    final contentType = _contentTypeForExtension(extension);

    await _client.storage
        .from(AppConfig.employeePhotoBucket)
        .uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(
            upsert: true,
            contentType: contentType,
            cacheControl: '3600',
          ),
        );

    return _client.storage
        .from(AppConfig.employeePhotoBucket)
        .getPublicUrl(path);
  }

  static Future<void> setEmployeePhotoUrl({
    required String employeeId,
    required String photoUrl,
  }) async {
    await _client.rpc(
      'hr_set_employee_photo_url',
      params: {
        'p_username': AppConfig.hrUsername,
        'p_password': AppConfig.hrPassword,
        'p_employee_id': employeeId,
        'p_photo_url': photoUrl,
      },
    );
    invalidateCache();
    _cachedProfiles.remove(employeeId);
    _profileFetchTimes.remove(employeeId);
  }

  static EmployeePreview _fromRow(Map<String, dynamic> row) {
    final fullName = _employeeDisplayName(row);
    final position = _stringValue(row['position_name']);
    final department = _stringValue(row['department_name']);
    final company = _stringValue(row['company_name'], fallback: '-');
    final hiredDate = _nullableString(row['hired_date']);
    final birthDate = _nullableString(
      row['birth_date'] ?? row['birthdate'] ?? row['date_of_birth'],
    );
    final createdAt = _dateTimeValue(row['created_at']);

    return EmployeePreview(
      id: _stringValue(row['employee_id'], fallback: ''),
      name: fullName,
      initial: _initial(fullName),
      firstName: _nullableString(row['first_name']),
      middleName: _nullableString(row['middle_name']),
      lastName: _nullableString(row['last_name']),
      suffix: _nullableString(row['suffix']),
      email: _nullableString(row['email']),
      phone: _nullableString(row['phone']),
      photoUrl: _nullableString(row['photo_url']),
      idNumber: _stringValue(row['employee_no'], fallback: 'None'),
      company: _ellipsize(company, 24),
      companyName: company,
      departmentName: department,
      positionName: position,
      roleDepartment: _roleDepartment(position, department),
      hired: _formatDate(_stringValue(row['hired_date'])),
      rawHiredDate: hiredDate,
      rawBirthDate: birthDate,
      createdAt: createdAt,
      status: _stringValue(row['employment_status'], fallback: 'active'),
      avatarColor: _avatarColor(fullName),
    );
  }

  static List<EmployeePreview> _sortNewestFirst(
    List<EmployeePreview> employees,
  ) {
    return employees.toList(growable: false)..sort((a, b) {
      final aDate = a.createdAt ?? _dateTimeValue(a.rawHiredDate);
      final bDate = b.createdAt ?? _dateTimeValue(b.rawHiredDate);
      if (aDate != null && bDate != null) {
        return bDate.compareTo(aDate);
      }
      if (aDate != null) return -1;
      if (bDate != null) return 1;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
  }

  static String _stringValue(dynamic value, {String fallback = '-'}) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? fallback : text;
  }

  static String? _nullableString(dynamic value) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? null : text;
  }

  static String? _profileValue(dynamic value) {
    final text = value?.toString().trim() ?? '';
    if (text.isEmpty ||
        text.toLowerCase() == 'none' ||
        text.toLowerCase() == 'null' ||
        text.toLowerCase() == 'n/a') {
      return null;
    }
    return text;
  }

  static DateTime? _dateTimeValue(dynamic value) {
    final text = value?.toString().trim() ?? '';
    if (text.isEmpty) {
      return null;
    }
    return DateTime.tryParse(text);
  }

  static String _initial(String name) {
    final trimmed = name.trim();
    return trimmed.isEmpty ? '?' : trimmed[0].toUpperCase();
  }

  static String _displayName(String fullName) {
    final parts = fullName
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => _cleanNamePart(part) != null)
        .toList();

    return parts.isEmpty ? 'UNNAMED EMPLOYEE' : parts.join(' ').toUpperCase();
  }

  static String _employeeDisplayName(Map<String, dynamic> row) {
    final firstName = _cleanNamePart(row['first_name']);
    final middleName = _cleanNamePart(row['middle_name']);
    final lastName = _cleanNamePart(row['last_name']);
    final suffix = _cleanNamePart(row['suffix']);
    final parts = <String>[
      ?firstName,
      if (middleName != null) '${middleName[0].toUpperCase()}.',
      ?lastName,
      ?suffix,
    ];

    if (parts.isNotEmpty) {
      return parts.join(' ').toUpperCase();
    }

    return _displayName(
      _stringValue(row['full_name'], fallback: 'Unnamed Employee'),
    );
  }

  static String? _cleanNamePart(dynamic value) {
    final text = value?.toString().trim() ?? '';
    final normalized = text
        .replaceAll(RegExp(r'[^a-zA-Z0-9]'), '')
        .toLowerCase();
    if (text.isEmpty || normalized == 'na') {
      return null;
    }
    return text;
  }

  static String _roleDepartment(String position, String department) {
    if (position == '-' && department == '-') {
      return '-\n-';
    }

    return '$position\n$department';
  }

  static String _formatDate(String value) {
    if (value == '-') {
      return '-';
    }

    final date = DateTime.tryParse(value);
    if (date == null) {
      return value;
    }

    const months = [
      'Jan.',
      'Feb.',
      'Mar.',
      'Apr.',
      'May',
      'Jun.',
      'Jul.',
      'Aug.',
      'Sep.',
      'Oct.',
      'Nov.',
      'Dec.',
    ];
    return '${months[date.month - 1]} ${date.day}, ${date.year}';
  }

  static String _fileExtension(String fileName) {
    final index = fileName.lastIndexOf('.');
    if (index == -1 || index == fileName.length - 1) {
      return 'jpg';
    }
    return fileName.substring(index + 1).toLowerCase();
  }

  static String _contentTypeForExtension(String extension) {
    switch (extension) {
      case 'png':
        return 'image/png';
      case 'jpeg':
      case 'jpg':
      default:
        return 'image/jpeg';
    }
  }

  static String _ellipsize(String value, int maxLength) {
    if (value.length <= maxLength) {
      return value;
    }

    return '${value.substring(0, maxLength - 3)}...';
  }

  static Color _avatarColor(String value) {
    const colors = [
      Color(0xFFDBEAFE),
      Color(0xFFEDE9FE),
      Color(0xFFD1FAE5),
      Color(0xFFFFEDD5),
      Color(0xFFE0F2FE),
    ];
    final index =
        value.codeUnits.fold<int>(0, (sum, codeUnit) => sum + codeUnit) %
        colors.length;
    return colors[index];
  }
}

class CompanyDirectoryService {
  static final _client = Supabase.instance.client;
  static List<CompanyPreview>? _cachedCompanies;
  static DateTime? _lastFetchTime;
  static Future<List<CompanyPreview>>? _inFlightFetch;
  static const Duration _dedupingInterval = Duration(minutes: 5);

  static void invalidateCache() {
    _cachedCompanies = null;
    _lastFetchTime = null;
    unawaited(LocalSyncService.cacheRows('company_cache', const []));
    unawaited(
      LocalSyncService.setCacheTimestamp(
        'company_cache',
        DateTime.fromMillisecondsSinceEpoch(0),
      ),
    );
  }

  static Future<List<CompanyPreview>> loadLocalCompanies() async {
    if (_cachedCompanies != null && _cachedCompanies!.isNotEmpty) {
      return _cachedCompanies!;
    }
    try {
      final cached = await LocalSyncService.loadCachedRows('company_cache');
      if (cached.isNotEmpty) {
        final list = cached
            .map(CompanyDirectoryService._fromRow)
            .where((c) => c.status == 'active')
            .toList(growable: false);
        _cachedCompanies = list;
        return list;
      }
    } catch (_) {}
    return const [];
  }

  static Future<void> loadCompaniesSwr({
    required void Function(List<CompanyPreview> companies, {required bool isFresh}) onData,
    void Function(Object error)? onError,
    bool forceRefresh = false,
  }) async {
    List<CompanyPreview>? current = forceRefresh ? null : _cachedCompanies;
    if (!forceRefresh) {
      if (current == null || current.isEmpty) {
        current = await loadLocalCompanies();
      }
      if (current.isNotEmpty) {
        onData(current, isFresh: false);
      }
    }

    _lastFetchTime ??= await LocalSyncService.getCacheTimestamp('company_cache');

    final isWithinDeduping = !forceRefresh &&
        current != null &&
        current.isNotEmpty &&
        _lastFetchTime != null &&
        DateTime.now().difference(_lastFetchTime!) < _dedupingInterval;

    if (isWithinDeduping) {
      return;
    }

    if (_inFlightFetch != null) {
      try {
        final result = await _inFlightFetch!;
        onData(result, isFresh: true);
      } catch (e) {
        if ((forceRefresh || current == null || current.isEmpty) && onError != null) {
          onError(e);
        }
      }
      return;
    }

    _inFlightFetch = _performRemoteFetch();
    try {
      final fresh = await _inFlightFetch!;
      _cachedCompanies = fresh;
      _lastFetchTime = DateTime.now();
      await LocalSyncService.setCacheTimestamp('company_cache', _lastFetchTime!);
      onData(fresh, isFresh: true);
    } catch (e) {
      debugPrint('[CompanyDirectoryService] SWR revalidation error: $e');
      if ((forceRefresh || current == null || current.isEmpty) && onError != null) {
        onError(e);
      }
    } finally {
      _inFlightFetch = null;
    }
  }

  static Future<List<CompanyPreview>> loadCompanies({bool forceRefresh = false}) async {
    if (!forceRefresh && _cachedCompanies != null && _cachedCompanies!.isNotEmpty) {
      if (_lastFetchTime != null && DateTime.now().difference(_lastFetchTime!) < _dedupingInterval) {
        return _cachedCompanies!;
      }
    }

    if (_inFlightFetch != null) {
      return _inFlightFetch!;
    }

    _inFlightFetch = _performRemoteFetch();
    try {
      final result = await _inFlightFetch!;
      _cachedCompanies = result;
      _lastFetchTime = DateTime.now();
      await LocalSyncService.setCacheTimestamp('company_cache', _lastFetchTime!);
      return result;
    } catch (fetchError) {
      if (_cachedCompanies != null && _cachedCompanies!.isNotEmpty) {
        return _cachedCompanies!;
      }
      final cached = await LocalSyncService.loadCachedRows('company_cache');
      if (cached.isNotEmpty) {
        final list = cached
            .map(CompanyDirectoryService._fromRow)
            .where((c) => c.status == 'active')
            .toList(growable: false);
        _cachedCompanies = list;
        return list;
      }
      rethrow;
    } finally {
      _inFlightFetch = null;
    }
  }

  static Future<List<CompanyPreview>> _performRemoteFetch() async {
    final response = await _client.rpc(
      'hr_company_directory',
      params: {
        'p_username': AppConfig.hrUsername,
        'p_password': AppConfig.hrPassword,
      },
    ).timeout(const Duration(seconds: 12));

    if (response is List) {
      final rows = response.whereType<Map<String, dynamic>>().toList(
        growable: false,
      );
      unawaited(LocalSyncService.cacheRows('company_cache', rows));
      unawaited(LocalSyncService.syncNow());
      return rows
          .map(CompanyDirectoryService._fromRow)
          .where((c) => c.status == 'active')
          .toList(growable: false);
    }
    return const [];
  }

  static Future<String> uploadCompanyLogo({
    required String companyIdOrSlug,
    required Uint8List bytes,
    required String fileName,
  }) async {
    final extension = EmployeeDirectoryService._fileExtension(fileName);
    final cleanSlug = companyIdOrSlug
        .trim()
        .replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final path =
        'logos/$cleanSlug/${DateTime.now().millisecondsSinceEpoch}.$extension';
    final contentType =
        EmployeeDirectoryService._contentTypeForExtension(extension);

    await _client.storage
        .from(AppConfig.companyLogoBucket)
        .uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(
            upsert: true,
            contentType: contentType,
            cacheControl: '3600',
          ),
        );

    return _client.storage
        .from(AppConfig.companyLogoBucket)
        .getPublicUrl(path);
  }

  static Future<String> createCompany({
    required String name,
    required String contactNumber,
    required String address,
    required String logoUrl,
  }) async {
    invalidateCache();
    if (await LocalSyncService.isOnline()) {
      return await _createCompanyRemote(
        name: name,
        contactNumber: contactNumber,
        address: address,
        logoUrl: logoUrl,
      );
    }
    await LocalSyncService.enqueue(
      entity: 'company',
      action: 'create',
      payload: {
        'name': name,
        'contactNumber': contactNumber,
        'address': address,
        'logoUrl': logoUrl,
      },
    );
    return 'Saved locally (offline). Will sync when internet is available.';
  }

  static Future<String> _createCompanyRemote({
    required String name,
    required String contactNumber,
    required String address,
    required String logoUrl,
  }) async {
    final response = await _client.rpc(
      'hr_create_company',
      params: {
        'p_username': AppConfig.hrUsername,
        'p_password': AppConfig.hrPassword,
        'p_name': name.trim(),
        'p_contact_number': contactNumber.trim(),
        'p_address': address.trim(),
        'p_logo_url': logoUrl.trim(),
      },
    );

    return response.toString();
  }

  static Future<String> updateCompany({
    required String id,
    required String name,
    required String contactNumber,
    required String address,
    required String logoUrl,
  }) async {
    invalidateCache();
    if (await LocalSyncService.isOnline()) {
      return await _updateCompanyRemote(
        id: id,
        name: name,
        contactNumber: contactNumber,
        address: address,
        logoUrl: logoUrl,
      );
    }
    await LocalSyncService.enqueue(
      entity: 'company',
      action: 'update',
      payload: {
        'id': id,
        'name': name,
        'contactNumber': contactNumber,
        'address': address,
        'logoUrl': logoUrl,
      },
    );
    return 'Update saved locally (offline). Will sync when internet is available.';
  }

  static Future<String> _updateCompanyRemote({
    required String id,
    required String name,
    required String contactNumber,
    required String address,
    required String logoUrl,
  }) async {
    final response = await _client.rpc(
      'hr_update_company',
      params: {
        'p_username': AppConfig.hrUsername,
        'p_password': AppConfig.hrPassword,
        'p_company_id': id,
        'p_name': name.trim(),
        'p_contact_number': contactNumber.trim(),
        'p_address': address.trim(),
        'p_logo_url': logoUrl.trim(),
      },
    );

    return response.toString();
  }

  static Future<String> deleteCompany(String id) async {
    invalidateCache();
    if (await LocalSyncService.isOnline()) {
      return await _deleteCompanyRemote(id);
    }
    await LocalSyncService.enqueue(
      entity: 'company',
      action: 'delete',
      payload: {'id': id},
    );
    return 'Delete queued offline. Will sync when internet is available.';
  }

  static Future<String> _deleteCompanyRemote(String id) async {
    final response = await _client.rpc(
      'hr_delete_company',
      params: {
        'p_username': AppConfig.hrUsername,
        'p_password': AppConfig.hrPassword,
        'p_company_id': id,
      },
    );

    return response.toString();
  }

  static CompanyPreview _fromRow(Map<String, dynamic> row) {
    final name = EmployeeDirectoryService._stringValue(
      row['company_name'],
      fallback: 'Unnamed Company',
    );
    final code = EmployeeDirectoryService._stringValue(
      row['company_code'],
      fallback: '',
    );
    final rawActive = row['is_active'];
    final isActive = rawActive == true ||
        rawActive == 1 ||
        rawActive == '1' ||
        rawActive == 'true' ||
        rawActive == 't' ||
        rawActive == null;

    return CompanyPreview(
      id: EmployeeDirectoryService._stringValue(row['company_id']),
      name: name,
      initials: _initials(code.isEmpty ? name : code),
      contactNumber: EmployeeDirectoryService._stringValue(
        row['contact_number'],
      ),
      address: EmployeeDirectoryService._stringValue(row['address']),
      status: isActive ? 'active' : 'inactive',
      logoUrl: EmployeeDirectoryService._nullableString(row['logo_url']),
    );
  }

  static String _initials(String value) {
    final clean = value.trim();
    if (clean.isEmpty) {
      return '?';
    }

    final words = clean
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty)
        .toList();
    if (words.length == 1) {
      return words.first
          .substring(0, words.first.length >= 2 ? 2 : 1)
          .toUpperCase();
    }

    return '${words[0][0]}${words[1][0]}'.toUpperCase();
  }
}

class DepartmentDirectoryService {
  static final _client = Supabase.instance.client;
  static List<DepartmentPreview>? _cachedDepartments;
  static DateTime? _lastFetchTime;
  static Future<List<DepartmentPreview>>? _inFlightFetch;
  static const Duration _dedupingInterval = Duration(minutes: 5);

  static void invalidateCache() {
    _cachedDepartments = null;
    _lastFetchTime = null;
  }

  static Future<List<DepartmentPreview>> loadLocalDepartments() async {
    if (_cachedDepartments != null && _cachedDepartments!.isNotEmpty) {
      return _cachedDepartments!;
    }
    try {
      final cached = await LocalSyncService.loadCachedRows('department_cache');
      if (cached.isNotEmpty) {
        final list = cached.map(DepartmentDirectoryService._fromRow).toList();
        _cachedDepartments = list;
        return list;
      }
    } catch (_) {}
    return const [];
  }

  static Future<void> loadDepartmentsSwr({
    required void Function(List<DepartmentPreview> departments, {required bool isFresh}) onData,
    void Function(Object error)? onError,
    bool forceRefresh = false,
  }) async {
    List<DepartmentPreview>? current = _cachedDepartments;
    if (current == null || current.isEmpty) {
      current = await loadLocalDepartments();
    }
    if (current.isNotEmpty) {
      onData(current, isFresh: false);
    }

    _lastFetchTime ??= await LocalSyncService.getCacheTimestamp('department_cache');

    final isWithinDeduping = !forceRefresh &&
        current.isNotEmpty &&
        _lastFetchTime != null &&
        DateTime.now().difference(_lastFetchTime!) < _dedupingInterval;

    if (isWithinDeduping) {
      return;
    }

    if (_inFlightFetch != null) {
      try {
        final result = await _inFlightFetch!;
        onData(result, isFresh: true);
      } catch (e) {
        if (current.isEmpty && onError != null) onError(e);
      }
      return;
    }

    _inFlightFetch = _performRemoteFetch();
    try {
      final fresh = await _inFlightFetch!;
      _cachedDepartments = fresh;
      _lastFetchTime = DateTime.now();
      await LocalSyncService.setCacheTimestamp('department_cache', _lastFetchTime!);
      onData(fresh, isFresh: true);
    } catch (e) {
      debugPrint('[DepartmentDirectoryService] SWR revalidation error: $e');
      if (current.isEmpty && onError != null) onError(e);
    } finally {
      _inFlightFetch = null;
    }
  }

  static Future<List<DepartmentPreview>> loadDepartments({bool forceRefresh = false}) async {
    if (!forceRefresh && _cachedDepartments != null && _cachedDepartments!.isNotEmpty) {
      if (_lastFetchTime != null && DateTime.now().difference(_lastFetchTime!) < _dedupingInterval) {
        return _cachedDepartments!;
      }
    }

    if (_inFlightFetch != null) {
      return _inFlightFetch!;
    }

    _inFlightFetch = _performRemoteFetch();
    try {
      final result = await _inFlightFetch!;
      _cachedDepartments = result;
      _lastFetchTime = DateTime.now();
      await LocalSyncService.setCacheTimestamp('department_cache', _lastFetchTime!);
      return result;
    } finally {
      _inFlightFetch = null;
    }
  }

  static Future<List<DepartmentPreview>> _performRemoteFetch() async {
    final response = await _client.rpc(
      'hr_department_directory',
      params: {
        'p_username': AppConfig.hrUsername,
        'p_password': AppConfig.hrPassword,
      },
    );

    if (response is! List) {
      return const [];
    }

    final rawRows = response.whereType<Map<String, dynamic>>().toList();
    unawaited(LocalSyncService.cacheRows('department_cache', rawRows));
    return rawRows.map(DepartmentDirectoryService._fromRow).toList();
  }

  static Future<String> createDepartment(String name) async {
    invalidateCache();
    final response = await _client.rpc(
      'hr_create_department',
      params: {
        'p_username': AppConfig.hrUsername,
        'p_password': AppConfig.hrPassword,
        'p_name': name.trim(),
      },
    );

    return response.toString();
  }

  static Future<String> updateDepartment({
    required String id,
    required String name,
  }) async {
    invalidateCache();
    final response = await _client.rpc(
      'hr_update_department',
      params: {
        'p_username': AppConfig.hrUsername,
        'p_password': AppConfig.hrPassword,
        'p_department_id': id,
        'p_name': name.trim(),
      },
    );

    return response.toString();
  }

  static Future<String> deleteDepartment(String id) async {
    invalidateCache();
    final response = await _client.rpc(
      'hr_delete_department',
      params: {
        'p_username': AppConfig.hrUsername,
        'p_password': AppConfig.hrPassword,
        'p_department_id': id,
      },
    );

    return response.toString();
  }

  static DepartmentPreview _fromRow(Map<String, dynamic> row) {
    final createdAt = EmployeeDirectoryService._stringValue(row['created_at']);
    final updatedAt = EmployeeDirectoryService._stringValue(
      row['updated_at'],
      fallback: createdAt,
    );

    return DepartmentPreview(
      id: EmployeeDirectoryService._stringValue(row['department_id']),
      name: EmployeeDirectoryService._stringValue(
        row['department_name'],
        fallback: 'Unnamed Department',
      ).toUpperCase(),
      employeeCount: _intValue(row['employee_count']),
      created: _formatDate(createdAt),
      updated: _formatDate(updatedAt),
    );
  }

  static int _intValue(dynamic value) {
    if (value is int) {
      return value;
    }

    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  static String _formatDate(String value) {
    if (value == '-') {
      return '-';
    }

    final date = DateTime.tryParse(value);
    if (date == null) {
      return value;
    }

    const months = [
      'Jan.',
      'Feb.',
      'Mar.',
      'Apr.',
      'May',
      'Jun.',
      'Jul.',
      'Aug.',
      'Sep.',
      'Oct.',
      'Nov.',
      'Dec.',
    ];
    return '${months[date.month - 1]} ${date.day}, ${date.year}';
  }
}

class PositionDirectoryService {
  static final _client = Supabase.instance.client;
  static final Map<String, int> _authorityLevelByName = {};
  static List<PositionPreview>? _cachedPositions;
  static DateTime? _lastFetchTime;
  static Future<List<PositionPreview>>? _inFlightFetch;
  static const Duration _dedupingInterval = Duration(minutes: 5);

  static void invalidateCache() {
    _cachedPositions = null;
    _lastFetchTime = null;
  }

  static bool get isCacheEmpty => _authorityLevelByName.isEmpty;

  static int? lookupAuthorityLevel(String? positionName) {
    if (positionName == null) return null;
    final cleaned = positionName.trim().toLowerCase();
    if (cleaned.isEmpty) return null;
    final exact = _authorityLevelByName[cleaned];
    if (exact != null && exact > 0) return exact;
    for (final entry in _authorityLevelByName.entries) {
      if (entry.key == cleaned) return entry.value;
    }
    return null;
  }

  static void cachePositions(Iterable<PositionPreview> positions) {
    for (final p in positions) {
      final name = p.name.trim().toLowerCase();
      if (name.isNotEmpty && p.authorityLevel > 0) {
        _authorityLevelByName[name] = p.authorityLevel;
      }
    }
  }

  static void cachePositionAuthorities(Iterable<AdminPositionAuthorityPreview> items) {
    for (final p in items) {
      final name = p.positionName.trim().toLowerCase();
      final level = p.authorityLevel;
      if (name.isNotEmpty && level != null && level > 0) {
        _authorityLevelByName[name] = level;
      }
    }
  }

  static Future<List<PositionPreview>> loadLocalPositions() async {
    if (_cachedPositions != null && _cachedPositions!.isNotEmpty) {
      return _cachedPositions!;
    }
    try {
      final cached = await LocalSyncService.loadCachedRows('position_cache');
      if (cached.isNotEmpty) {
        final list = cached.map(PositionDirectoryService._fromRow).toList();
        _cachedPositions = list;
        cachePositions(list);
        return list;
      }
    } catch (_) {}
    return const [];
  }

  static Future<void> loadPositionsSwr({
    required void Function(List<PositionPreview> positions, {required bool isFresh}) onData,
    void Function(Object error)? onError,
    bool forceRefresh = false,
  }) async {
    List<PositionPreview>? current = _cachedPositions;
    if (current == null || current.isEmpty) {
      current = await loadLocalPositions();
    }
    if (current.isNotEmpty) {
      onData(current, isFresh: false);
    }

    _lastFetchTime ??= await LocalSyncService.getCacheTimestamp('position_cache');

    final isWithinDeduping = !forceRefresh &&
        current.isNotEmpty &&
        _lastFetchTime != null &&
        DateTime.now().difference(_lastFetchTime!) < _dedupingInterval;

    if (isWithinDeduping) {
      return;
    }

    if (_inFlightFetch != null) {
      try {
        final result = await _inFlightFetch!;
        onData(result, isFresh: true);
      } catch (e) {
        if (current.isEmpty && onError != null) onError(e);
      }
      return;
    }

    _inFlightFetch = _performRemoteFetch();
    try {
      final fresh = await _inFlightFetch!;
      _cachedPositions = fresh;
      _lastFetchTime = DateTime.now();
      await LocalSyncService.setCacheTimestamp('position_cache', _lastFetchTime!);
      onData(fresh, isFresh: true);
    } catch (e) {
      debugPrint('[PositionDirectoryService] SWR revalidation error: $e');
      if (current.isEmpty && onError != null) onError(e);
    } finally {
      _inFlightFetch = null;
    }
  }

  static Future<List<PositionPreview>> loadPositions({bool forceRefresh = false}) async {
    if (!forceRefresh && _cachedPositions != null && _cachedPositions!.isNotEmpty) {
      if (_lastFetchTime != null && DateTime.now().difference(_lastFetchTime!) < _dedupingInterval) {
        return _cachedPositions!;
      }
    }

    if (_inFlightFetch != null) {
      return _inFlightFetch!;
    }

    _inFlightFetch = _performRemoteFetch();
    try {
      final result = await _inFlightFetch!;
      _cachedPositions = result;
      _lastFetchTime = DateTime.now();
      await LocalSyncService.setCacheTimestamp('position_cache', _lastFetchTime!);
      return result;
    } finally {
      _inFlightFetch = null;
    }
  }

  static Future<List<PositionPreview>> _performRemoteFetch() async {
    final response = await _client.rpc(
      'hr_position_directory',
      params: {
        'p_username': AppConfig.hrUsername,
        'p_password': AppConfig.hrPassword,
      },
    );

    if (response is! List) {
      return const [];
    }

    final rawRows = response.whereType<Map<String, dynamic>>().toList();
    unawaited(LocalSyncService.cacheRows('position_cache', rawRows));
    final list = rawRows.map(PositionDirectoryService._fromRow).toList();
    cachePositions(list);
    return list;
  }

  static Future<String> createPosition(String name) async {
    invalidateCache();
    final response = await _client.rpc(
      'hr_create_position',
      params: {
        'p_username': AppConfig.hrUsername,
        'p_password': AppConfig.hrPassword,
        'p_name': name.trim(),
      },
    );

    return response.toString();
  }

  static Future<String> updatePosition({
    required String id,
    required String name,
  }) async {
    invalidateCache();
    final response = await _client.rpc(
      'hr_update_position',
      params: {
        'p_username': AppConfig.hrUsername,
        'p_password': AppConfig.hrPassword,
        'p_position_id': id,
        'p_name': name.trim(),
      },
    );

    return response.toString();
  }

  static Future<String> deletePosition(String id) async {
    invalidateCache();
    final response = await _client.rpc(
      'hr_delete_position',
      params: {
        'p_username': AppConfig.hrUsername,
        'p_password': AppConfig.hrPassword,
        'p_position_id': id,
      },
    );

    return response.toString();
  }

  static PositionPreview _fromRow(Map<String, dynamic> row) {
    final createdAt = EmployeeDirectoryService._stringValue(row['created_at']);
    final updatedAt = EmployeeDirectoryService._stringValue(
      row['updated_at'],
      fallback: createdAt,
    );

    return PositionPreview(
      id: EmployeeDirectoryService._stringValue(row['position_id']),
      name: EmployeeDirectoryService._stringValue(
        row['position_name'],
        fallback: 'Unnamed Position',
      ).toUpperCase(),
      authorityLevel: DepartmentDirectoryService._intValue(
        row['authority_level'],
      ),
      employeeCount: DepartmentDirectoryService._intValue(
        row['employee_count'],
      ),
      created: DepartmentDirectoryService._formatDate(createdAt),
      updated: DepartmentDirectoryService._formatDate(updatedAt),
    );
  }
}

class DepartmentPositionCatalogService {
  static final _client = Supabase.instance.client;

  static Future<List<DepartmentPositionCatalogPreview>>
  loadDepartmentPositionCatalog() async {
    final response = await _client.rpc('admin_department_position_catalog');

    if (response is! List) {
      return const [];
    }

    return response
        .whereType<Map<String, dynamic>>()
        .map(_departmentPositionFromRow)
        .toList();
  }

  static Future<List<AdminPositionCatalogPreview>> loadPositionCatalog() async {
    final response = await _client.rpc('admin_position_catalog');

    if (response is! List) {
      return const [];
    }

    return response
        .whereType<Map<String, dynamic>>()
        .map(_positionCatalogFromRow)
        .toList();
  }

  static Future<String> assignDepartmentPosition({
    required String departmentId,
    required String positionId,
  }) async {
    final response = await _client.rpc(
      'admin_assign_department_position',
      params: {'p_department_id': departmentId, 'p_position_id': positionId},
    );

    return response.toString();
  }

  static Future<String> removeDepartmentPosition({
    required String departmentId,
    required String positionId,
  }) async {
    final response = await _client.rpc(
      'admin_remove_department_position',
      params: {'p_department_id': departmentId, 'p_position_id': positionId},
    );

    return response.toString();
  }

  static DepartmentPositionCatalogPreview _departmentPositionFromRow(
    Map<String, dynamic> row,
  ) {
    final positionId = EmployeeDirectoryService._stringValue(
      row['position_id'],
      fallback: '',
    );
    final positionName = EmployeeDirectoryService._stringValue(
      row['position_name'],
      fallback: '',
    );

    return DepartmentPositionCatalogPreview(
      departmentId: EmployeeDirectoryService._stringValue(row['department_id']),
      departmentName: EmployeeDirectoryService._stringValue(
        row['department_name'],
        fallback: 'Unnamed Department',
      ).toUpperCase(),
      positionId: positionId.isEmpty ? null : positionId,
      positionName: positionName.isEmpty ? null : positionName.toUpperCase(),
      authorityLevel: int.tryParse(row['authority_level']?.toString() ?? ''),
      employeeCount: DepartmentDirectoryService._intValue(
        row['employee_count'],
      ),
    );
  }

  static AdminPositionCatalogPreview _positionCatalogFromRow(
    Map<String, dynamic> row,
  ) {
    return AdminPositionCatalogPreview(
      positionId: EmployeeDirectoryService._stringValue(row['position_id']),
      positionName: EmployeeDirectoryService._stringValue(
        row['position_name'],
        fallback: 'Unnamed Position',
      ).toUpperCase(),
      employeeCount: DepartmentDirectoryService._intValue(
        row['employee_count'],
      ),
    );
  }
}

class RegisteredUsersService {
  static final _client = Supabase.instance.client;
  static List<RegisteredUserPreview>? _cachedUsers;
  static DateTime? _lastFetchTime;
  static Future<List<RegisteredUserPreview>>? _inFlightFetch;
  static const Duration _dedupingInterval = Duration(minutes: 2);

  static void invalidateCache() {
    _cachedUsers = null;
    _lastFetchTime = null;
  }

  /// Synchronously or locally access cached users (0-5ms delay).
  static Future<List<RegisteredUserPreview>> loadLocalUsers() async {
    if (_cachedUsers != null && _cachedUsers!.isNotEmpty) {
      return _cachedUsers!;
    }
    try {
      final cachedRows = await LocalSyncService.loadCachedRows('users_cache');
      if (cachedRows.isNotEmpty) {
        final list = cachedRows.map(_fromRow).toList();
        _cachedUsers = list;
        return list;
      }
    } catch (_) {}
    return const [];
  }

  /// SWR (Stale-While-Revalidate) Loader:
  /// 1. Immediately triggers [onData] with local/cached users (0ms delay).
  /// 2. If data is fresh (< 2 mins) and [forceRefresh] is false, finishes without querying the database.
  /// 3. Otherwise, revalidates in the background from Supabase RPC, updates local SQLite + memory cache,
  ///    and triggers [onData] with the fresh data.
  static Future<void> loadUsersSwr({
    required void Function(List<RegisteredUserPreview> users, {required bool isFresh}) onData,
    void Function(Object error)? onError,
    bool forceRefresh = false,
  }) async {
    // 1. STALE: Deliver memory or SQLite cache immediately
    List<RegisteredUserPreview>? current = _cachedUsers;
    if (current == null || current.isEmpty) {
      current = await loadLocalUsers();
    }
    if (current.isNotEmpty) {
      onData(current, isFresh: false);
    }

    _lastFetchTime ??= await LocalSyncService.getCacheTimestamp('users_cache');

    // 2. DEDUPING:
    final isWithinDeduping = !forceRefresh &&
        current.isNotEmpty &&
        _lastFetchTime != null &&
        DateTime.now().difference(_lastFetchTime!) < _dedupingInterval;

    if (isWithinDeduping) {
      return;
    }

    // 3. REVALIDATE (Background fetch, deduplicated):
    if (_inFlightFetch != null) {
      try {
        final result = await _inFlightFetch!;
        onData(result, isFresh: true);
      } catch (e) {
        if (current.isEmpty && onError != null) onError(e);
      }
      return;
    }

    _inFlightFetch = _performRemoteFetch();
    try {
      final fresh = await _inFlightFetch!;
      _cachedUsers = fresh;
      _lastFetchTime = DateTime.now();
      await LocalSyncService.setCacheTimestamp('users_cache', _lastFetchTime!);
      onData(fresh, isFresh: true);
    } catch (e) {
      debugPrint('[RegisteredUsersService] SWR revalidation error: $e');
      if (current.isEmpty && onError != null) {
        onError(e);
      }
    } finally {
      _inFlightFetch = null;
    }
  }

  static Future<List<RegisteredUserPreview>> loadUsers({bool forceRefresh = false}) async {
    if (!forceRefresh && _cachedUsers != null && _cachedUsers!.isNotEmpty) {
      if (_lastFetchTime != null && DateTime.now().difference(_lastFetchTime!) < _dedupingInterval) {
        return _cachedUsers!;
      }
    }

    if (_inFlightFetch != null) {
      return _inFlightFetch!;
    }

    _inFlightFetch = _performRemoteFetch();
    try {
      final result = await _inFlightFetch!;
      _cachedUsers = result;
      _lastFetchTime = DateTime.now();
      await LocalSyncService.setCacheTimestamp('users_cache', _lastFetchTime!);
      return result;
    } finally {
      _inFlightFetch = null;
    }
  }

  static Future<List<RegisteredUserPreview>> _performRemoteFetch() async {
    final response = await _client.rpc('admin_registered_users');

    if (response is! List) {
      return const [];
    }

    final rawRows = response.whereType<Map<String, dynamic>>().toList();
    unawaited(LocalSyncService.cacheRows('users_cache', rawRows));
    return rawRows.map(_fromRow).toList();
  }

  static Future<List<String>> loadUserCompanyAssignments(
    String userProfileId,
  ) async {
    try {
      final response = await _client
          .from('hr_company_assignments')
          .select('company_id')
          .eq('user_profile_id', userProfileId);
      return response.map((row) => row['company_id'] as String).toList();
    } catch (_) {}
    return const [];
  }

  static Future<String> setUserBan({
    required String userProfileId,
    required bool isBanned,
  }) async {
    invalidateCache();
    final response = await _client.rpc(
      'admin_set_user_ban',
      params: {'p_user_profile_id': userProfileId, 'p_is_banned': isBanned},
    );

    return response.toString();
  }

  static Future<String> setUserRole({
    required String userProfileId,
    required String appRole,
    List<String>? companyIds,
  }) async {
    invalidateCache();
    final params = <String, dynamic>{
      'p_user_profile_id': userProfileId,
      'p_app_role': appRole,
    };
    if (companyIds != null) {
      params['p_company_ids'] = companyIds;
    }
    final response = await _client.rpc('admin_set_user_role', params: params);

    return response.toString();
  }

  static Future<String> resetUserPassword({
    required String userProfileId,
    required String newPassword,
  }) async {
    invalidateCache();
    final response = await _client.rpc(
      'admin_reset_user_password',
      params: {
        'p_user_profile_id': userProfileId,
        'p_new_password': newPassword,
      },
    );

    return response.toString();
  }

  static Future<String> setLeaveCredits({
    required String userProfileId,
    required double annualCreditDays,
  }) async {
    invalidateCache();
    final response = await _client.rpc(
      'admin_set_employee_leave_credits',
      params: {
        'p_user_profile_id': userProfileId,
        'p_annual_credit_days': annualCreditDays,
      },
    );

    return response.toString();
  }

  static Future<String> deductLeaveCredits({
    required String userProfileId,
    required double deductDays,
    String? reason,
  }) async {
    invalidateCache();
    try {
      final response = await _client.rpc(
        'admin_deduct_employee_leave_credits',
        params: {
          'p_user_profile_id': userProfileId,
          'p_deduct_days': deductDays,
          'p_reason': reason ?? 'Admin deduction',
        },
      );
      return response.toString();
    } on PostgrestException catch (e) {
      throw Exception(e.message);
    }
  }

  static Future<String> reimburseLeaveCredits({
    required String userProfileId,
    required double reimburseDays,
    String? reason,
  }) async {
    try {
      final response = await _client.rpc(
        'admin_reimburse_employee_leave_credits',
        params: {
          'p_user_profile_id': userProfileId,
          'p_reimburse_days': reimburseDays,
          'p_reason': reason ?? 'Admin reimbursement',
        },
      );
      return response.toString();
    } on PostgrestException catch (e) {
      throw Exception(e.message);
    }
  }

  static Future<String> setOffsetBalance({
    required String userProfileId,
    required double balanceHours,
    String? reason,
  }) async {
    try {
      final response = await _client.rpc(
        'admin_set_employee_offset_balance',
        params: {
          'p_user_profile_id': userProfileId,
          'p_balance_hours': balanceHours,
          'p_reason': reason ?? 'Admin set balance',
        },
      );
      return response.toString();
    } on PostgrestException catch (e) {
      throw Exception(e.message);
    } catch (_) {
      final user = await _client
          .from('user_profiles')
          .select('employee_id')
          .eq('id', userProfileId)
          .maybeSingle();
      final empId = user?['employee_id']?.toString();
      if (empId != null && empId.isNotEmpty) {
        await _client.from('offset_balances').upsert({
          'employee_id': empId,
          'balance_hours': balanceHours,
          'updated_at': DateTime.now().toIso8601String(),
        }, onConflict: 'employee_id');

        await _client.from('offset_transactions').insert({
          'employee_id': empId,
          'transaction_type': 'adjustment',
          'hours': balanceHours,
          'balance_after': balanceHours,
        });
      }
      return userProfileId;
    }
  }

  static Future<String> addOffsetBalance({
    required String userProfileId,
    required double addHours,
    String? reason,
  }) async {
    try {
      final response = await _client.rpc(
        'admin_add_employee_offset_balance',
        params: {
          'p_user_profile_id': userProfileId,
          'p_add_hours': addHours,
          'p_reason': reason ?? 'Admin addition',
        },
      );
      return response.toString();
    } on PostgrestException catch (e) {
      throw Exception(e.message);
    } catch (_) {
      final user = await _client
          .from('user_profiles')
          .select('employee_id')
          .eq('id', userProfileId)
          .maybeSingle();
      final empId = user?['employee_id']?.toString();
      if (empId != null && empId.isNotEmpty) {
        final bal = await _client
            .from('offset_balances')
            .select('balance_hours')
            .eq('employee_id', empId)
            .maybeSingle();
        final current = (bal?['balance_hours'] as num?)?.toDouble() ?? 0.0;
        final newBal = current + addHours;

        await _client.from('offset_balances').upsert({
          'employee_id': empId,
          'balance_hours': newBal,
          'updated_at': DateTime.now().toIso8601String(),
        }, onConflict: 'employee_id');

        await _client.from('offset_transactions').insert({
          'employee_id': empId,
          'transaction_type': 'adjustment',
          'hours': addHours,
          'balance_after': newBal,
        });
      }
      return userProfileId;
    }
  }

  static Future<String> deductOffsetBalance({
    required String userProfileId,
    required double deductHours,
    String? reason,
  }) async {
    try {
      final response = await _client.rpc(
        'admin_deduct_employee_offset_balance',
        params: {
          'p_user_profile_id': userProfileId,
          'p_deduct_hours': deductHours,
          'p_reason': reason ?? 'Admin deduction',
        },
      );
      return response.toString();
    } on PostgrestException catch (e) {
      throw Exception(e.message);
    } catch (_) {
      final user = await _client
          .from('user_profiles')
          .select('employee_id')
          .eq('id', userProfileId)
          .maybeSingle();
      final empId = user?['employee_id']?.toString();
      if (empId != null && empId.isNotEmpty) {
        final bal = await _client
            .from('offset_balances')
            .select('balance_hours')
            .eq('employee_id', empId)
            .maybeSingle();
        final current = (bal?['balance_hours'] as num?)?.toDouble() ?? 0.0;
        final newBal = current >= deductHours ? current - deductHours : 0.0;

        await _client.from('offset_balances').upsert({
          'employee_id': empId,
          'balance_hours': newBal,
          'updated_at': DateTime.now().toIso8601String(),
        }, onConflict: 'employee_id');

        await _client.from('offset_transactions').insert({
          'employee_id': empId,
          'transaction_type': 'adjustment',
          'hours': -deductHours,
          'balance_after': newBal,
        });
      }
      return userProfileId;
    }
  }

  static Future<void> deleteUser({
    required String userProfileId,
  }) async {
    await _client.rpc(
      'admin_delete_user',
      params: {'p_user_profile_id': userProfileId},
    );
  }

  static Future<String> createUnlinkedUser({
    required String username,
    required String email,
    required String password,
    required String appRole,
    String? employeeId,
    List<String>? companyIds,
  }) async {
    final response = await _client.rpc(
      'admin_create_unlinked_user',
      params: {
        'p_username': username,
        'p_email': email,
        'p_password': password,
        'p_app_role': appRole,
        'p_employee_id': employeeId,
        'p_company_ids': companyIds,
      },
    );

    return response.toString();
  }

  static final Set<String> _hiddenTransactionIds = <String>{};
  static final Set<String> _hardDeletedTransactionIds = <String>{};
  static bool _hiddenDbInitialized = false;

  static Future<void> _initHiddenTransactionsDb() async {
    if (_hiddenDbInitialized) return;
    try {
      final db = await LocalSyncService._database;
      await db.execute('''
        CREATE TABLE IF NOT EXISTS hidden_balance_transactions (
          transaction_id TEXT PRIMARY KEY,
          hidden_at TEXT NOT NULL,
          is_hard_deleted INTEGER NOT NULL DEFAULT 0
        )
      ''');
      try {
        await db.execute(
          'ALTER TABLE hidden_balance_transactions ADD COLUMN is_hard_deleted INTEGER NOT NULL DEFAULT 0;',
        );
      } catch (_) {}
      final rows = await db.query('hidden_balance_transactions');
      for (final r in rows) {
        final id = r['transaction_id']?.toString();
        final isHard = (r['is_hard_deleted'] as int? ?? 0) == 1;
        if (id != null && id.isNotEmpty) {
          _hiddenTransactionIds.add(id);
          if (isHard) {
            _hardDeletedTransactionIds.add(id);
          }
        }
      }
      _hiddenDbInitialized = true;
    } catch (e) {
      debugPrint('RegisteredUsersService: error init hidden DB: $e');
    }

    try {
      final remoteRows = await _client
          .from('hidden_balance_transactions')
          .select('transaction_id, is_hard_deleted');
      if (remoteRows is List) {
        for (final r in remoteRows) {
          final id = r['transaction_id']?.toString();
          final isHard = r['is_hard_deleted'] == true;
          if (id != null && id.isNotEmpty) {
            _hiddenTransactionIds.add(id);
            if (isHard) {
              _hardDeletedTransactionIds.add(id);
            } else {
              _hardDeletedTransactionIds.remove(id);
            }
          }
        }
      }
    } catch (_) {}
  }

  static Future<Set<String>> getHiddenTransactionIds({
    bool excludeHardDeleted = true,
  }) async {
    await _initHiddenTransactionsDb();
    if (excludeHardDeleted) {
      return Set<String>.from(
        _hiddenTransactionIds.difference(_hardDeletedTransactionIds),
      );
    }
    return Set<String>.from(_hiddenTransactionIds);
  }

  static Future<void> softDeleteTransaction(String transactionId) async {
    await _initHiddenTransactionsDb();
    _hiddenTransactionIds.add(transactionId);
    _hardDeletedTransactionIds.remove(transactionId);

    try {
      final db = await LocalSyncService._database;
      await db.insert(
        'hidden_balance_transactions',
        {
          'transaction_id': transactionId,
          'hidden_at': DateTime.now().toIso8601String(),
          'is_hard_deleted': 0,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    } catch (e) {
      debugPrint('Error saving local hidden transaction: $e');
    }

    try {
      await _client.from('hidden_balance_transactions').upsert({
        'transaction_id': transactionId,
        'is_hard_deleted': false,
      });
    } catch (_) {}
  }

  static Future<void> restoreTransaction(String transactionId) async {
    await _initHiddenTransactionsDb();
    _hiddenTransactionIds.remove(transactionId);
    _hardDeletedTransactionIds.remove(transactionId);

    try {
      final db = await LocalSyncService._database;
      await db.delete(
        'hidden_balance_transactions',
        where: 'transaction_id = ?',
        whereArgs: [transactionId],
      );
    } catch (e) {
      debugPrint('Error deleting local hidden transaction: $e');
    }

    try {
      await _client
          .from('hidden_balance_transactions')
          .delete()
          .eq('transaction_id', transactionId);
    } catch (_) {}
  }

  static Future<void> restoreAllHiddenTransactions() async {
    await _initHiddenTransactionsDb();
    _hiddenTransactionIds.clear();
    _hardDeletedTransactionIds.clear();

    try {
      final db = await LocalSyncService._database;
      await db.delete('hidden_balance_transactions');
    } catch (_) {}

    try {
      await _client
          .from('hidden_balance_transactions')
          .delete()
          .neq('transaction_id', '');
    } catch (_) {}
  }

  static Future<bool> hardDeleteTransaction(String transactionId) async {
    await _initHiddenTransactionsDb();
    _hiddenTransactionIds.add(transactionId);
    _hardDeletedTransactionIds.add(transactionId);

    try {
      final db = await LocalSyncService._database;
      await db.insert(
        'hidden_balance_transactions',
        {
          'transaction_id': transactionId,
          'hidden_at': DateTime.now().toIso8601String(),
          'is_hard_deleted': 1,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    } catch (_) {}

    try {
      final res = await _client.rpc(
        'admin_hard_delete_balance_transaction',
        params: {'p_transaction_id': transactionId},
      );
      return res == true;
    } catch (e) {
      debugPrint('admin_hard_delete_balance_transaction rpc error: $e');
      try {
        if (transactionId.startsWith('offset_') || transactionId.startsWith('ot_')) {
          final rawId = transactionId.startsWith('offset_')
              ? transactionId.substring(7)
              : transactionId.substring(3);
          await _client.from('offset_transactions').delete().eq('id', rawId);
        } else if (transactionId.startsWith('leave_')) {
          final rawId = transactionId.substring(6);
          await _client.from('leave_transactions').delete().eq('id', rawId);
        } else if (transactionId.startsWith('audit_')) {
          final rawId = transactionId.substring(6);
          await _client.from('audit_logs').delete().eq('id', rawId);
        } else if (transactionId.startsWith('req_')) {
          final rawId = transactionId.substring(4);
          await _client.from('requests').delete().eq('id', rawId);
        }
        return true;
      } catch (err) {
        debugPrint('Direct delete fallback error: $err');
        return false;
      }
    }
  }

  static Future<List<BalanceTransactionRecord>> fetchHiddenBalanceTransactions({
    String? employeeId,
    String? userProfileId,
    List<RegisteredUserPreview>? registeredUsers,
  }) async {
    final hiddenIds = await getHiddenTransactionIds(excludeHardDeleted: true);
    if (hiddenIds.isEmpty) return [];

    final all = await fetchBalanceTransactions(
      employeeId: employeeId,
      userProfileId: userProfileId,
      limit: 5000,
      registeredUsers: registeredUsers,
      includeHidden: true,
    );
    return all.where((t) => hiddenIds.contains(t.id)).toList();
  }

  static Future<List<BalanceTransactionRecord>> fetchBalanceTransactions({
    String? employeeId,
    String? userProfileId,
    String? balanceType,
    int limit = 5000,
    List<RegisteredUserPreview>? registeredUsers,
    bool includeHidden = false,
  }) async {
    try {
      final params = <String, dynamic>{
        'p_limit': limit,
      };
      if (employeeId != null && employeeId.isNotEmpty) {
        params['p_employee_id'] = employeeId;
      }
      if (userProfileId != null && userProfileId.isNotEmpty) {
        params['p_user_profile_id'] = userProfileId;
      }
      if (balanceType != null &&
          balanceType.isNotEmpty &&
          balanceType != 'all') {
        params['p_balance_type'] = balanceType;
      }

      final response = await _client.rpc(
        'admin_get_balance_transactions',
        params: params,
      );

      if (response is List) {
        final list = response
            .whereType<Map<String, dynamic>>()
            .map(_transactionFromRow)
            .toList();
        if (includeHidden) return list;
        final hiddenIds = await getHiddenTransactionIds(excludeHardDeleted: false);
        return list.where((t) => !hiddenIds.contains(t.id)).toList();
      }
    } catch (e) {
      debugPrint('admin_get_balance_transactions failed: $e');
    }

    return _fetchBalanceTransactionsFallback(
      employeeId: employeeId,
      userProfileId: userProfileId,
      balanceType: balanceType,
      limit: limit,
      registeredUsers: registeredUsers,
      includeHidden: includeHidden,
    );
  }

  static BalanceTransactionRecord _transactionFromRow(
    Map<String, dynamic> row,
  ) {
    final rawDate = EmployeeDirectoryService._stringValue(row['created_at']);
    DateTime createdAt;
    try {
      createdAt = DateTime.parse(rawDate).toLocal();
    } catch (_) {
      createdAt = DateTime.now();
    }

    return BalanceTransactionRecord(
      id: EmployeeDirectoryService._stringValue(row['id']),
      userProfileId: _nullableString(row['user_profile_id']),
      employeeId: EmployeeDirectoryService._stringValue(row['employee_id']),
      employeeNo: EmployeeDirectoryService._stringValue(
        row['employee_no'],
        fallback: '-',
      ),
      fullName: EmployeeDirectoryService._stringValue(
        row['full_name'],
        fallback: 'Unknown Employee',
      ),
      username: EmployeeDirectoryService._stringValue(
        row['username'],
        fallback: 'unlinked',
      ),
      photoUrl: _nullableString(row['photo_url']),
      balanceType: EmployeeDirectoryService._stringValue(
        row['balance_type'],
        fallback: 'leave',
      ),
      category: EmployeeDirectoryService._stringValue(
        row['category'],
        fallback: 'allocation',
      ),
      title: EmployeeDirectoryService._stringValue(
        row['title'],
        fallback: 'Transaction',
      ),
      subtitle: EmployeeDirectoryService._stringValue(
        row['subtitle'],
        fallback: '',
      ),
      amount: _nullableDouble(row['amount']) ?? 0.0,
      unit: EmployeeDirectoryService._stringValue(row['unit'], fallback: 'days'),
      balanceAfter: _nullableDouble(row['balance_after']),
      reason: _nullableString(row['reason']),
      actorName: _nullableString(row['actor_name']),
      requestId: _nullableString(row['request_id']),
      requestStatus: _nullableString(row['request_status']),
      createdAt: createdAt,
      dateFrom: _nullableString(row['date_from']),
      dateTo: _nullableString(row['date_to']),
    );
  }

  static Future<List<BalanceTransactionRecord>>
  _fetchBalanceTransactionsFallback({
    String? employeeId,
    String? userProfileId,
    String? balanceType,
    int limit = 5000,
    List<RegisteredUserPreview>? registeredUsers,
    bool includeHidden = false,
  }) async {
    final results = <BalanceTransactionRecord>[];
    final seenIds = <String>{};
    final seenReqIds = <String>{};

    try {
      // 1. Resolve registered users & employee mappings
      List<RegisteredUserPreview> users = registeredUsers ?? [];
      if (users.isEmpty) {
        try {
          users = await loadUsers();
        } catch (_) {}
      }

      final empToUser = <String, RegisteredUserPreview>{};
      final profileToUser = <String, RegisteredUserPreview>{};
      final empNoToUser = <String, RegisteredUserPreview>{};

      for (final u in users) {
        if (u.employeeId != null && u.employeeId!.isNotEmpty) {
          empToUser[u.employeeId!] = u;
        }
        if (u.userProfileId.isNotEmpty) {
          profileToUser[u.userProfileId] = u;
        }
        if (u.employeeNo.isNotEmpty && u.employeeNo != '-') {
          empNoToUser[u.employeeNo.trim().toLowerCase()] = u;
        }
      }

      String? targetEmpId = employeeId;
      if ((targetEmpId == null || targetEmpId.isEmpty) &&
          userProfileId != null &&
          userProfileId.isNotEmpty) {
        targetEmpId = profileToUser[userProfileId]?.employeeId;
        if (targetEmpId == null || targetEmpId.isEmpty) {
          try {
            final u = await _client
                .from('user_profiles')
                .select('employee_id')
                .eq('id', userProfileId)
                .maybeSingle();
            targetEmpId = u?['employee_id']?.toString();
          } catch (_) {}
        }
      }

      bool matchesTarget(String? empId) {
        if (targetEmpId == null || targetEmpId.isEmpty) return true;
        return empId == targetEmpId;
      }

      final normalizedType = balanceType?.toLowerCase();
      final wantsAll =
          normalizedType == null || normalizedType == 'all' || normalizedType.isEmpty;
      final wantsLeave = wantsAll || normalizedType == 'leave';
      final wantsOffset = wantsAll || normalizedType == 'offset';

      // 2. Query requests via admin_get_all_requests
      try {
        final reqResponse = await _client.rpc('admin_get_all_requests');
        if (reqResponse is List) {
          for (final raw in reqResponse) {
            if (raw is! Map<String, dynamic>) continue;

            final reqId = raw['request_id']?.toString() ?? '';
            final reqEmpId = raw['employee_id']?.toString() ?? '';
            final empNo = raw['employee_no']?.toString() ?? '-';
            final empName = raw['employee_name']?.toString() ?? 'Employee';
            final photoUrl = raw['employee_photo']?.toString();
            final reqStatus =
                raw['status']?.toString().toLowerCase() ?? 'approved';
            final code =
                (raw['request_type_code']?.toString() ?? '').toLowerCase();
            final typeName =
                (raw['request_type_name']?.toString() ?? '').toLowerCase();
            final transType = raw['transaction_type']?.toString() ?? '';
            final transTypeLower = transType.toLowerCase();
            final leaveCat =
                raw['leave_category']?.toString() ?? 'Paid Leave';
            final reason = raw['reason']?.toString();
            final dateFrom = raw['start_date']?.toString() ??
                raw['date_from']?.toString();
            final dateTo =
                raw['end_date']?.toString() ?? raw['date_to']?.toString();

            DateTime createdAt;
            try {
              createdAt =
                  DateTime.parse(raw['submitted_at']?.toString() ?? '')
                      .toLocal();
            } catch (_) {
              createdAt = DateTime.now();
            }

            final matchedUser = empToUser[reqEmpId] ??
                empNoToUser[empNo.trim().toLowerCase()];
            final username = matchedUser?.username ?? 'user';
            final userProfId = matchedUser?.userProfileId;

            if (!matchesTarget(reqEmpId)) continue;

            // 2A. Leave Request Used (Paid Leave Deducted)
            final isLeaveReq = code == 'leave' ||
                typeName.contains('leave') ||
                raw['paid_days'] != null;
            if (wantsLeave && isLeaveReq) {
              final paidDays =
                  (raw['paid_days'] as num?)?.toDouble() ?? 0.0;
              if (paidDays > 0 &&
                  (reqStatus == 'approved' || reqStatus == 'validated')) {
                final txId = 'leave_req_$reqId';
                if (!seenIds.contains(txId)) {
                  seenIds.add(txId);
                  seenReqIds.add(reqId);
                  results.add(
                    BalanceTransactionRecord(
                      id: txId,
                      userProfileId: userProfId,
                      employeeId: reqEmpId,
                      employeeNo: empNo,
                      fullName: empName,
                      username: username,
                      photoUrl: photoUrl ?? matchedUser?.photoUrl,
                      balanceType: 'leave',
                      category: 'use',
                      title: '$leaveCat (Paid)',
                      subtitle: 'Approved paid leave',
                      amount: -paidDays.abs(),
                      unit: 'days',
                      balanceAfter: null,
                      reason: reason ?? 'Paid leave days used',
                      actorName: empName,
                      requestId: reqId,
                      requestStatus: reqStatus,
                      createdAt: createdAt,
                      dateFrom: dateFrom,
                      dateTo: dateTo,
                      sourceTable: 'requests',
                    ),
                  );
                }
              }
            }

            // 2B. Offset Request Used (Offset Deducted)
            final isOffsetUse = code == 'use_offset' ||
                typeName.contains('use offset') ||
                transTypeLower == 'use_offset' ||
                transTypeLower == 'use offset' ||
                (transTypeLower.contains('offset') &&
                    transTypeLower.contains('use'));
            if (wantsOffset && isOffsetUse) {
              final hours =
                  (raw['total_hours'] as num?)?.toDouble() ?? 0.0;
              if (hours > 0 &&
                  (reqStatus == 'approved' || reqStatus == 'validated')) {
                final txId = 'offset_use_$reqId';
                if (!seenIds.contains(txId)) {
                  seenIds.add(txId);
                  seenReqIds.add(reqId);
                  results.add(
                    BalanceTransactionRecord(
                      id: txId,
                      userProfileId: userProfId,
                      employeeId: reqEmpId,
                      employeeNo: empNo,
                      fullName: empName,
                      username: username,
                      photoUrl: photoUrl ?? matchedUser?.photoUrl,
                      balanceType: 'offset',
                      category: 'use',
                      title: 'Offset Deducted',
                      subtitle: transType.isNotEmpty
                          ? transType
                          : 'Use Offset Request',
                      amount: -hours.abs(),
                      unit: 'hours',
                      balanceAfter: null,
                      reason: reason ?? 'Offset hours used',
                      actorName: empName,
                      requestId: reqId,
                      requestStatus: reqStatus,
                      createdAt: createdAt,
                      dateFrom: dateFrom,
                      dateTo: dateTo,
                      sourceTable: 'requests',
                    ),
                  );
                }
              }
            }

            final reasonLower = (reason ?? '').toLowerCase();
            final hasOffsetInReasonTag = RegExp(
              r'\([^)]*offset[^)]*\)',
              caseSensitive: false,
            ).hasMatch(reason ?? '');

            // 2C. Offset Request Earned (Includes combined types like FIO/OB/OT/Offset, FIO/OB/Offset)
            final isOffsetEarn = (code == 'offset_earn' ||
                    (typeName.contains('offset') &&
                        !typeName.contains('use')) ||
                    (transTypeLower == 'offset_earn' ||
                        transTypeLower == 'offset earn' ||
                        (transTypeLower.contains('offset') &&
                            !transTypeLower.contains('use'))) ||
                    (hasOffsetInReasonTag &&
                        !reasonLower.contains('use offset') &&
                        !reasonLower.contains('use_offset'))) &&
                !isOffsetUse;
            if (wantsOffset && isOffsetEarn) {
              final hours =
                  (raw['total_hours'] as num?)?.toDouble() ?? 0.0;
              if (hours > 0 &&
                  (reqStatus == 'approved' || reqStatus == 'validated')) {
                final txId = 'offset_earn_$reqId';
                if (!seenIds.contains(txId)) {
                  seenIds.add(txId);
                  seenReqIds.add(reqId);
                  results.add(
                    BalanceTransactionRecord(
                      id: txId,
                      userProfileId: userProfId,
                      employeeId: reqEmpId,
                      employeeNo: empNo,
                      fullName: empName,
                      username: username,
                      photoUrl: photoUrl ?? matchedUser?.photoUrl,
                      balanceType: 'offset',
                      category: 'earn',
                      title: 'Offset Earned',
                      subtitle: transType.isNotEmpty
                          ? transType
                          : 'ESARF Offset Credit',
                      amount: hours.abs(),
                      unit: 'hours',
                      balanceAfter: null,
                      reason: reason ?? 'Earned offset hours',
                      actorName: empName,
                      requestId: reqId,
                      requestStatus: reqStatus,
                      createdAt: createdAt,
                      dateFrom: dateFrom,
                      dateTo: dateTo,
                      sourceTable: 'requests',
                    ),
                  );
                }
              }
            }
          }
        }
      } catch (_) {}

      // 3. Initial Leave Credit Grants (Policy Allocations)
      if (wantsLeave) {
        for (final user in users) {
          final empId = user.employeeId;
          if (empId == null || empId.isEmpty) continue;
          if (!matchesTarget(empId)) continue;

          final creditDays = user.leaveCreditDays ?? 0.0;
          if (creditDays > 0) {
            final txId = 'initial_leave_grant_$empId';
            if (!seenIds.contains(txId)) {
              seenIds.add(txId);
              final rawDate = user.rawRegisteredAt ?? '';
              final regDate = DateTime.tryParse(rawDate) ??
                  DateTime.tryParse(user.registeredAt) ??
                  DateTime.now();
              results.add(
                BalanceTransactionRecord(
                  id: txId,
                  userProfileId: user.userProfileId,
                  employeeId: empId,
                  employeeNo: user.employeeNo,
                  fullName: user.fullName,
                  username: user.username,
                  photoUrl: user.photoUrl,
                  balanceType: 'leave',
                  category: 'allocation',
                  title: 'Annual Leave Credits Granted',
                  subtitle: 'Policy leave entitlement',
                  amount: creditDays,
                  unit: 'days',
                  balanceAfter: creditDays,
                  reason: 'Annual policy leave credit entitlement',
                  actorName: 'System Policy',
                  requestStatus: 'approved',
                  createdAt: regDate,
                  sourceTable: 'leave_balances',
                ),
              );
            }
          }
        }
      }

      // 4. Initial Offset Balance Allocations
      if (wantsOffset) {
        for (final user in users) {
          final empId = user.employeeId;
          if (empId == null || empId.isEmpty) continue;
          if (!matchesTarget(empId)) continue;

          final offsetHours = user.offsetBalanceHours ?? 0.0;
          if (offsetHours > 0) {
            final txId = 'initial_offset_alloc_$empId';
            if (!seenIds.contains(txId)) {
              seenIds.add(txId);
              final rawDate = user.rawRegisteredAt ?? '';
              final regDate = DateTime.tryParse(rawDate) ??
                  DateTime.tryParse(user.registeredAt) ??
                  DateTime.now();
              results.add(
                BalanceTransactionRecord(
                  id: txId,
                  userProfileId: user.userProfileId,
                  employeeId: empId,
                  employeeNo: user.employeeNo,
                  fullName: user.fullName,
                  username: user.username,
                  photoUrl: user.photoUrl,
                  balanceType: 'offset',
                  category: 'allocation',
                  title: 'Offset Balance Allocation',
                  subtitle: 'Initial offset balance grant',
                  amount: offsetHours,
                  unit: 'hours',
                  balanceAfter: offsetHours,
                  reason: 'Allocated offset balance',
                  actorName: 'Super Admin',
                  requestStatus: 'approved',
                  createdAt: regDate,
                  sourceTable: 'offset_balances',
                ),
              );
            }
          }
        }
      }

      // 5. Query leave_transactions table for direct ledger adjustments
      if (wantsLeave) {
        try {
          var ltQuery = _client.from('leave_transactions').select(
                'id, employee_id, request_id, transaction_type, days, balance_after, created_at',
              );
          if (targetEmpId != null && targetEmpId.isNotEmpty) {
            ltQuery = ltQuery.eq('employee_id', targetEmpId);
          }
          final ltRows = await ltQuery
              .order('created_at', ascending: false)
              .limit(limit);
          for (final row in ltRows) {
            final eId = row['employee_id']?.toString() ?? '';
            final reqId = row['request_id']?.toString();
            final txId = 'lt_${row['id']}';
            if (seenIds.contains(txId)) continue;
            if (reqId != null && seenReqIds.contains(reqId)) continue;

            final user = empToUser[eId];
            final days = (row['days'] as num?)?.toDouble() ?? 0.0;
            final txType =
                (row['transaction_type']?.toString() ?? '').toLowerCase();

            final isDeduct =
                days < 0 || txType == 'use_paid' || txType.contains('deduct');
            final isReimburse = txType == 'reimburse' || txType == 'refund';
            final hasReq = reqId != null;

            final category = isDeduct
                ? (hasReq ? 'use' : 'deduction')
                : (isReimburse ? 'refund' : 'allocation');
            final title = isDeduct
                ? (hasReq ? 'Paid Leave Deducted' : 'Leave Deducted (Admin)')
                : (isReimburse
                    ? 'Credit Reimbursed (Admin)'
                    : 'Leave Credits Allocated');
            final subtitle = isDeduct
                ? (hasReq ? 'Approved paid leave' : 'Admin deduction')
                : (isReimburse
                    ? 'Admin reimbursement'
                    : 'Admin allocation');

            DateTime createdAt;
            try {
              createdAt =
                  DateTime.parse(row['created_at']?.toString() ?? '').toLocal();
            } catch (_) {
              createdAt = DateTime.now();
            }

            seenIds.add(txId);
            results.add(
              BalanceTransactionRecord(
                id: txId,
                userProfileId: user?.userProfileId,
                employeeId: eId,
                employeeNo: user?.employeeNo ?? '-',
                fullName: user?.fullName ?? 'Employee',
                username: user?.username ?? 'unlinked',
                photoUrl: user?.photoUrl,
                balanceType: 'leave',
                category: category,
                title: title,
                subtitle: subtitle,
                amount: isDeduct ? -days.abs() : days.abs(),
                unit: 'days',
                balanceAfter: (row['balance_after'] as num?)?.toDouble(),
                reason: subtitle,
                actorName: hasReq
                    ? (user?.fullName ?? 'Employee')
                    : 'Super Admin',
                requestId: reqId,
                createdAt: createdAt,
                sourceTable: 'leave_transactions',
              ),
            );
          }
        } catch (_) {}
      }

      // 6. Query offset_transactions table for direct ledger adjustments
      if (wantsOffset) {
        try {
          var otQuery = _client.from('offset_transactions').select(
                'id, employee_id, request_id, transaction_type, hours, balance_after, created_at',
              );
          if (targetEmpId != null && targetEmpId.isNotEmpty) {
            otQuery = otQuery.eq('employee_id', targetEmpId);
          }
          final otRows = await otQuery
              .order('created_at', ascending: false)
              .limit(limit);
          for (final row in otRows) {
            final eId = row['employee_id']?.toString() ?? '';
            final reqId = row['request_id']?.toString();
            final txId = 'ot_${row['id']}';
            if (seenIds.contains(txId)) continue;
            if (reqId != null && seenReqIds.contains(reqId)) continue;

            final user = empToUser[eId];
            final hours = (row['hours'] as num?)?.toDouble() ?? 0.0;
            final txType =
                (row['transaction_type']?.toString() ?? '').toLowerCase();
            final hasReq = reqId != null;

            final isDeduct =
                hours < 0 || txType == 'use' || txType.contains('deduct');
            final isRefund =
                txType == 'refund' || (txType == 'adjustment' && hasReq);

            final category = isDeduct
                ? (hasReq ? 'use' : 'deduction')
                : (isRefund ? 'refund' : (hasReq ? 'earn' : 'allocation'));
            final title = isDeduct
                ? (hasReq ? 'Offset Deducted' : 'Offset Deducted (Admin)')
                : (isRefund
                    ? 'Offset Refunded'
                    : (hasReq ? 'Offset Earned' : 'Offset Added (Admin)'));
            final subtitle = isDeduct
                ? (hasReq ? 'Use Offset Request' : 'Admin deduction')
                : (isRefund
                    ? 'Credited back upon rejection'
                    : (hasReq
                        ? 'ESARF Offset Credit'
                        : 'Admin credit adjustment'));

            DateTime createdAt;
            try {
              createdAt =
                  DateTime.parse(row['created_at']?.toString() ?? '').toLocal();
            } catch (_) {
              createdAt = DateTime.now();
            }

            seenIds.add(txId);
            results.add(
              BalanceTransactionRecord(
                id: txId,
                userProfileId: user?.userProfileId,
                employeeId: eId,
                employeeNo: user?.employeeNo ?? '-',
                fullName: user?.fullName ?? 'Employee',
                username: user?.username ?? 'unlinked',
                photoUrl: user?.photoUrl,
                balanceType: 'offset',
                category: category,
                title: title,
                subtitle: subtitle,
                amount: isDeduct ? -hours.abs() : hours.abs(),
                unit: 'hours',
                balanceAfter: (row['balance_after'] as num?)?.toDouble(),
                reason: subtitle,
                actorName: hasReq
                    ? (user?.fullName ?? 'Employee')
                    : 'Super Admin',
                requestId: reqId,
                createdAt: createdAt,
                sourceTable: 'offset_transactions',
              ),
            );
          }
        } catch (_) {}
      }

      // 7. Sort all combined descending by date
      results.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      if (!includeHidden) {
        final hiddenIds = await getHiddenTransactionIds(excludeHardDeleted: false);
        final filtered = results.where((t) => !hiddenIds.contains(t.id)).toList();
        if (filtered.length > limit) {
          return filtered.sublist(0, limit);
        }
        return filtered;
      }
      if (results.length > limit) {
        return results.sublist(0, limit);
      }
      return results;
    } catch (_) {}

    if (!includeHidden) {
      final hiddenIds = await getHiddenTransactionIds(excludeHardDeleted: false);
      return results.where((t) => !hiddenIds.contains(t.id)).toList();
    }
    return results;
  }

  static RegisteredUserPreview _fromRow(Map<String, dynamic> row) {
    final registeredAt = EmployeeDirectoryService._stringValue(
      row['registered_at'],
    );
    final emailConfirmedAt = EmployeeDirectoryService._stringValue(
      row['email_confirmed_at'],
    );
    final lastSignInAt = EmployeeDirectoryService._stringValue(
      row['last_sign_in_at'],
    );
    final employeeId = EmployeeDirectoryService._stringValue(
      row['employee_id'],
      fallback: '',
    );

    return RegisteredUserPreview(
      userProfileId: EmployeeDirectoryService._stringValue(
        row['user_profile_id'],
      ),
      authUserId: EmployeeDirectoryService._stringValue(row['auth_user_id']),
      username: EmployeeDirectoryService._stringValue(
        row['username'],
        fallback: 'NO USERNAME',
      ),
      email: EmployeeDirectoryService._stringValue(
        row['email'],
        fallback: 'NO EMAIL',
      ),
      appRole: EmployeeDirectoryService._stringValue(
        row['app_role'],
        fallback: 'employee',
      ).toUpperCase(),
      isActive: row['is_active'] == true,
      isBanned: row['is_banned'] == true,
      employeeId: employeeId.isEmpty ? null : employeeId,
      employeeNo: EmployeeDirectoryService._stringValue(
        row['employee_no'],
        fallback: '-',
      ),
      fullName: EmployeeDirectoryService._stringValue(
        row['full_name'],
        fallback: 'No linked employee',
      ).toUpperCase(),
      photoUrl: _nullableString(row['photo_url']),
      employmentStatus: EmployeeDirectoryService._stringValue(
        row['employment_status'],
        fallback: 'N/A',
      ).toUpperCase(),
      leaveCreditDays: _nullableDouble(row['leave_credit_days']),
      leaveUsedDays: _nullableDouble(row['leave_used_days']),
      leaveRemainingDays: _nullableDouble(row['leave_remaining_days']),
      offsetBalanceHours: _nullableDouble(row['offset_balance_hours']),
      registeredAt: DepartmentDirectoryService._formatDate(registeredAt),
      rawRegisteredAt: registeredAt.isNotEmpty && registeredAt != '-' ? registeredAt : null,
      emailConfirmedAt: DepartmentDirectoryService._formatDate(
        emailConfirmedAt,
      ),
      lastSignInAt: DepartmentDirectoryService._formatDate(lastSignInAt),
    );
  }

  static String? _nullableString(dynamic value) {
    final text = EmployeeDirectoryService._stringValue(value, fallback: '');
    return text.isEmpty ? null : text;
  }

  static double? _nullableDouble(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString());
  }
}

class StoreDirectoryService {
  static final _client = Supabase.instance.client;
  static List<StorePreview>? _cachedStores;
  static DateTime? _lastFetchTime;
  static Future<List<StorePreview>>? _inFlightFetch;
  static const Duration _dedupingInterval = Duration(minutes: 5);

  static void invalidateCache() {
    _cachedStores = null;
    _lastFetchTime = null;
  }

  static Future<List<StorePreview>> loadLocalStores() async {
    if (_cachedStores != null && _cachedStores!.isNotEmpty) {
      return _cachedStores!;
    }
    try {
      final cached = await LocalSyncService.loadCachedRows('store_cache');
      if (cached.isNotEmpty) {
        final list = cached.map(_fromRow).toList();
        _cachedStores = list;
        return list;
      }
    } catch (_) {}
    return const [];
  }

  static Future<void> loadStoresSwr({
    required void Function(List<StorePreview> stores, {required bool isFresh}) onData,
    void Function(Object error)? onError,
    bool forceRefresh = false,
  }) async {
    List<StorePreview>? current = _cachedStores;
    if (current == null || current.isEmpty) {
      current = await loadLocalStores();
    }
    if (current.isNotEmpty) {
      onData(current, isFresh: false);
    }

    _lastFetchTime ??= await LocalSyncService.getCacheTimestamp('store_cache');

    final isWithinDeduping = !forceRefresh &&
        current.isNotEmpty &&
        _lastFetchTime != null &&
        DateTime.now().difference(_lastFetchTime!) < _dedupingInterval;

    if (isWithinDeduping) {
      return;
    }

    if (_inFlightFetch != null) {
      try {
        final result = await _inFlightFetch!;
        onData(result, isFresh: true);
      } catch (e) {
        if (current.isEmpty && onError != null) onError(e);
      }
      return;
    }

    _inFlightFetch = _performRemoteFetch();
    try {
      final fresh = await _inFlightFetch!;
      _cachedStores = fresh;
      _lastFetchTime = DateTime.now();
      await LocalSyncService.setCacheTimestamp('store_cache', _lastFetchTime!);
      onData(fresh, isFresh: true);
    } catch (e) {
      debugPrint('[StoreDirectoryService] SWR revalidation error: $e');
      if (current.isEmpty && onError != null) onError(e);
    } finally {
      _inFlightFetch = null;
    }
  }

  static Future<List<StorePreview>> loadStores({bool forceRefresh = false}) async {
    if (!forceRefresh && _cachedStores != null && _cachedStores!.isNotEmpty) {
      if (_lastFetchTime != null && DateTime.now().difference(_lastFetchTime!) < _dedupingInterval) {
        return _cachedStores!;
      }
    }

    if (_inFlightFetch != null) {
      return _inFlightFetch!;
    }

    _inFlightFetch = _performRemoteFetch();
    try {
      final result = await _inFlightFetch!;
      _cachedStores = result;
      _lastFetchTime = DateTime.now();
      await LocalSyncService.setCacheTimestamp('store_cache', _lastFetchTime!);
      return result;
    } finally {
      _inFlightFetch = null;
    }
  }

  static Future<List<StorePreview>> _performRemoteFetch() async {
    final response = await _client.rpc(
      'hr_store_directory',
      params: {
        'p_username': AppConfig.hrUsername,
        'p_password': AppConfig.hrPassword,
      },
    );
    if (response is! List) return const [];
    final rawRows = response.whereType<Map<String, dynamic>>().toList();
    unawaited(LocalSyncService.cacheRows('store_cache', rawRows));
    return rawRows.map(_fromRow).toList();
  }

  static Future<String> createStore({
    required String name,
    required String companyName,
    required String clusterName,
  }) async {
    invalidateCache();
    return (await _client.rpc(
      'hr_create_store',
      params: {
        'p_username': AppConfig.hrUsername,
        'p_password': AppConfig.hrPassword,
        'p_company_name': companyName,
        'p_name': name.trim(),
        'p_cluster_name': clusterName == 'Unassigned' ? null : clusterName,
      },
    )).toString();
  }

  static Future<String> updateStore({
    required String id,
    required String name,
    required String companyName,
    required String clusterName,
  }) async {
    invalidateCache();
    return (await _client.rpc(
      'hr_update_store',
      params: {
        'p_username': AppConfig.hrUsername,
        'p_password': AppConfig.hrPassword,
        'p_store_id': id,
        'p_company_name': companyName,
        'p_name': name.trim(),
        'p_cluster_name': clusterName == 'Unassigned' ? null : clusterName,
      },
    )).toString();
  }

  static Future<String> deleteStore(String id) async {
    invalidateCache();
    return (await _client.rpc(
      'hr_delete_store',
      params: {
        'p_username': AppConfig.hrUsername,
        'p_password': AppConfig.hrPassword,
        'p_store_id': id,
      },
    )).toString();
  }

  static StorePreview _fromRow(Map<String, dynamic> row) {
    final createdAt = EmployeeDirectoryService._stringValue(row['created_at']);
    final updatedAt = EmployeeDirectoryService._stringValue(
      row['updated_at'],
      fallback: createdAt,
    );
    return StorePreview(
      id: EmployeeDirectoryService._stringValue(row['store_id']),
      name: EmployeeDirectoryService._stringValue(
        row['store_name'],
        fallback: 'Unnamed Store',
      ).toUpperCase(),
      companyName: EmployeeDirectoryService._stringValue(row['company_name']),
      clusterName: EmployeeDirectoryService._stringValue(
        row['cluster_name'],
        fallback: 'Unassigned',
      ).toUpperCase(),
      employeeCount: DepartmentDirectoryService._intValue(
        row['employee_count'],
      ),
      created: DepartmentDirectoryService._formatDate(createdAt),
      updated: DepartmentDirectoryService._formatDate(updatedAt),
    );
  }
}

class ClusterDirectoryService {
  static final _client = Supabase.instance.client;
  static List<ClusterPreview>? _cachedClusters;
  static DateTime? _lastFetchTime;
  static Future<List<ClusterPreview>>? _inFlightFetch;
  static const Duration _dedupingInterval = Duration(minutes: 5);

  static void invalidateCache() {
    _cachedClusters = null;
    _lastFetchTime = null;
  }

  static Future<List<ClusterPreview>> loadLocalClusters() async {
    if (_cachedClusters != null && _cachedClusters!.isNotEmpty) {
      return _cachedClusters!;
    }
    try {
      final cached = await LocalSyncService.loadCachedRows('cluster_cache');
      if (cached.isNotEmpty) {
        final list = cached.map(_fromRow).toList();
        _cachedClusters = list;
        return list;
      }
    } catch (_) {}
    return const [];
  }

  static Future<void> loadClustersSwr({
    required void Function(List<ClusterPreview> clusters, {required bool isFresh}) onData,
    void Function(Object error)? onError,
    bool forceRefresh = false,
  }) async {
    List<ClusterPreview>? current = _cachedClusters;
    if (current == null || current.isEmpty) {
      current = await loadLocalClusters();
    }
    if (current.isNotEmpty) {
      onData(current, isFresh: false);
    }

    _lastFetchTime ??= await LocalSyncService.getCacheTimestamp('cluster_cache');

    final isWithinDeduping = !forceRefresh &&
        current.isNotEmpty &&
        _lastFetchTime != null &&
        DateTime.now().difference(_lastFetchTime!) < _dedupingInterval;

    if (isWithinDeduping) {
      return;
    }

    if (_inFlightFetch != null) {
      try {
        final result = await _inFlightFetch!;
        onData(result, isFresh: true);
      } catch (e) {
        if (current.isEmpty && onError != null) onError(e);
      }
      return;
    }

    _inFlightFetch = _performRemoteFetch();
    try {
      final fresh = await _inFlightFetch!;
      _cachedClusters = fresh;
      _lastFetchTime = DateTime.now();
      await LocalSyncService.setCacheTimestamp('cluster_cache', _lastFetchTime!);
      onData(fresh, isFresh: true);
    } catch (e) {
      debugPrint('[ClusterDirectoryService] SWR revalidation error: $e');
      if (current.isEmpty && onError != null) onError(e);
    } finally {
      _inFlightFetch = null;
    }
  }

  static Future<List<ClusterPreview>> loadClusters({bool forceRefresh = false}) async {
    if (!forceRefresh && _cachedClusters != null && _cachedClusters!.isNotEmpty) {
      if (_lastFetchTime != null && DateTime.now().difference(_lastFetchTime!) < _dedupingInterval) {
        return _cachedClusters!;
      }
    }

    if (_inFlightFetch != null) {
      return _inFlightFetch!;
    }

    _inFlightFetch = _performRemoteFetch();
    try {
      final result = await _inFlightFetch!;
      _cachedClusters = result;
      _lastFetchTime = DateTime.now();
      await LocalSyncService.setCacheTimestamp('cluster_cache', _lastFetchTime!);
      return result;
    } finally {
      _inFlightFetch = null;
    }
  }

  static Future<List<ClusterPreview>> _performRemoteFetch() async {
    final response = await _client.rpc(
      'hr_cluster_directory',
      params: {
        'p_username': AppConfig.hrUsername,
        'p_password': AppConfig.hrPassword,
      },
    );
    if (response is! List) return const [];
    final rawRows = response.whereType<Map<String, dynamic>>().toList();
    unawaited(LocalSyncService.cacheRows('cluster_cache', rawRows));
    return rawRows.map(_fromRow).toList();
  }

  static Future<String> createCluster({
    required String name,
    required List<String> storeIds,
  }) async {
    invalidateCache();
    return (await _client.rpc(
      'hr_create_cluster_with_stores',
      params: {
        'p_username': AppConfig.hrUsername,
        'p_password': AppConfig.hrPassword,
        'p_name': name.trim(),
        'p_store_ids': storeIds,
      },
    )).toString();
  }

  static Future<String> updateCluster({
    required String id,
    required String name,
    required List<String> storeIds,
  }) async {
    invalidateCache();
    return (await _client.rpc(
      'hr_update_cluster_with_stores',
      params: {
        'p_username': AppConfig.hrUsername,
        'p_password': AppConfig.hrPassword,
        'p_cluster_id': id,
        'p_name': name.trim(),
        'p_store_ids': storeIds,
      },
    )).toString();
  }

  static Future<String> deleteCluster(String id) async {
    invalidateCache();
    return (await _client.rpc(
      'hr_delete_cluster',
      params: {
        'p_username': AppConfig.hrUsername,
        'p_password': AppConfig.hrPassword,
        'p_cluster_id': id,
      },
    )).toString();
  }

  static ClusterPreview _fromRow(Map<String, dynamic> row) {
    final createdAt = EmployeeDirectoryService._stringValue(row['created_at']);
    final updatedAt = EmployeeDirectoryService._stringValue(
      row['updated_at'],
      fallback: createdAt,
    );
    return ClusterPreview(
      id: EmployeeDirectoryService._stringValue(row['cluster_id']),
      name: EmployeeDirectoryService._stringValue(
        row['cluster_name'],
        fallback: 'Unnamed Cluster',
      ).toUpperCase(),
      companyName: EmployeeDirectoryService._stringValue(row['company_name']),
      storeCount: DepartmentDirectoryService._intValue(row['store_count']),
      storeNames: EmployeeDirectoryService._stringValue(
        row['store_names'],
        fallback: 'No stores',
      ).toUpperCase(),
      created: DepartmentDirectoryService._formatDate(createdAt),
      updated: DepartmentDirectoryService._formatDate(updatedAt),
    );
  }
}

class AreaDirectoryService {
  static final _client = Supabase.instance.client;
  static List<AreaPreview>? _cachedAreas;
  static DateTime? _lastFetchTime;
  static Future<List<AreaPreview>>? _inFlightFetch;
  static const Duration _dedupingInterval = Duration(minutes: 5);

  static void invalidateCache() {
    _cachedAreas = null;
    _lastFetchTime = null;
  }

  static Future<List<AreaPreview>> loadLocalAreas() async {
    if (_cachedAreas != null && _cachedAreas!.isNotEmpty) {
      return _cachedAreas!;
    }
    try {
      final cached = await LocalSyncService.loadCachedRows('area_cache');
      if (cached.isNotEmpty) {
        final list = cached.map(_fromRow).toList();
        _cachedAreas = list;
        return list;
      }
    } catch (_) {}
    return const [];
  }

  static Future<void> loadAreasSwr({
    required void Function(List<AreaPreview> areas, {required bool isFresh}) onData,
    void Function(Object error)? onError,
    bool forceRefresh = false,
  }) async {
    List<AreaPreview>? current = _cachedAreas;
    if (current == null || current.isEmpty) {
      current = await loadLocalAreas();
    }
    if (current.isNotEmpty) {
      onData(current, isFresh: false);
    }

    _lastFetchTime ??= await LocalSyncService.getCacheTimestamp('area_cache');

    final isWithinDeduping = !forceRefresh &&
        current.isNotEmpty &&
        _lastFetchTime != null &&
        DateTime.now().difference(_lastFetchTime!) < _dedupingInterval;

    if (isWithinDeduping) {
      return;
    }

    if (_inFlightFetch != null) {
      try {
        final result = await _inFlightFetch!;
        onData(result, isFresh: true);
      } catch (e) {
        if (current.isEmpty && onError != null) onError(e);
      }
      return;
    }

    _inFlightFetch = _performRemoteFetch();
    try {
      final fresh = await _inFlightFetch!;
      _cachedAreas = fresh;
      _lastFetchTime = DateTime.now();
      await LocalSyncService.setCacheTimestamp('area_cache', _lastFetchTime!);
      onData(fresh, isFresh: true);
    } catch (e) {
      debugPrint('[AreaDirectoryService] SWR revalidation error: $e');
      if (current.isEmpty && onError != null) onError(e);
    } finally {
      _inFlightFetch = null;
    }
  }

  static Future<List<AreaPreview>> loadAreas({bool forceRefresh = false}) async {
    if (!forceRefresh && _cachedAreas != null && _cachedAreas!.isNotEmpty) {
      if (_lastFetchTime != null && DateTime.now().difference(_lastFetchTime!) < _dedupingInterval) {
        return _cachedAreas!;
      }
    }

    if (_inFlightFetch != null) {
      return _inFlightFetch!;
    }

    _inFlightFetch = _performRemoteFetch();
    try {
      final result = await _inFlightFetch!;
      _cachedAreas = result;
      _lastFetchTime = DateTime.now();
      await LocalSyncService.setCacheTimestamp('area_cache', _lastFetchTime!);
      return result;
    } finally {
      _inFlightFetch = null;
    }
  }

  static Future<List<AreaPreview>> _performRemoteFetch() async {
    final response = await _client.rpc(
      'hr_area_directory',
      params: {
        'p_username': AppConfig.hrUsername,
        'p_password': AppConfig.hrPassword,
      },
    );
    if (response is! List) return const [];
    final rawRows = response.whereType<Map<String, dynamic>>().toList();
    unawaited(LocalSyncService.cacheRows('area_cache', rawRows));
    return rawRows.map(_fromRow).toList();
  }

  static Future<String> createArea({
    required String name,
    required List<String> clusterIds,
  }) async {
    invalidateCache();
    return (await _client.rpc(
      'hr_create_area_with_clusters',
      params: {
        'p_username': AppConfig.hrUsername,
        'p_password': AppConfig.hrPassword,
        'p_name': name.trim(),
        'p_cluster_ids': clusterIds,
      },
    )).toString();
  }

  static Future<String> updateArea({
    required String id,
    required String name,
    required List<String> clusterIds,
  }) async {
    invalidateCache();
    return (await _client.rpc(
      'hr_update_area_with_clusters',
      params: {
        'p_username': AppConfig.hrUsername,
        'p_password': AppConfig.hrPassword,
        'p_area_id': id,
        'p_name': name.trim(),
        'p_cluster_ids': clusterIds,
      },
    )).toString();
  }

  static Future<String> deleteArea(String id) async {
    invalidateCache();
    return (await _client.rpc(
      'hr_delete_area',
      params: {
        'p_username': AppConfig.hrUsername,
        'p_password': AppConfig.hrPassword,
        'p_area_id': id,
      },
    )).toString();
  }

  static AreaPreview _fromRow(Map<String, dynamic> row) {
    final createdAt = EmployeeDirectoryService._stringValue(row['created_at']);
    final updatedAt = EmployeeDirectoryService._stringValue(
      row['updated_at'],
      fallback: createdAt,
    );
    return AreaPreview(
      id: EmployeeDirectoryService._stringValue(row['area_id']),
      name: EmployeeDirectoryService._stringValue(
        row['area_name'],
        fallback: 'Unnamed Area',
      ).toUpperCase(),
      clusterCount: DepartmentDirectoryService._intValue(row['cluster_count']),
      storeCount: DepartmentDirectoryService._intValue(row['store_count']),
      clusterNames: EmployeeDirectoryService._stringValue(
        row['cluster_names'],
        fallback: 'No clusters',
      ).toUpperCase(),
      created: DepartmentDirectoryService._formatDate(createdAt),
      updated: DepartmentDirectoryService._formatDate(updatedAt),
    );
  }
}

class AdminWorkflowService {
  static final _client = Supabase.instance.client;
  static List<AuthorityCandidatePreview>? _cachedAuthorityCandidates;
  static List<StoreRouteScopePreview>? _cachedStoreRouteScopes;
  static List<AdminPositionAuthorityPreview>? _cachedPositionAuthorities;
  static List<DepartmentLadderPreview>? _cachedDepartmentLadders;
  static final Map<String, List<DepartmentLadderPreview>>
      _cachedCompanyDepartmentLadders = {};
  static DateTime? _lastFetchTime;
  static const Duration _dedupingInterval = Duration(minutes: 5);

  static void invalidateCache() {
    _cachedAuthorityCandidates = null;
    _cachedStoreRouteScopes = null;
    _cachedPositionAuthorities = null;
    _cachedDepartmentLadders = null;
    _cachedCompanyDepartmentLadders.clear();
    _lastFetchTime = null;
  }

  static Map<String, dynamic> get _credentials => {
    'p_username': AppConfig.hrUsername,
    'p_password': AppConfig.hrPassword,
  };

  static Future<List<AuthorityCandidatePreview>>
  loadAuthorityCandidates({bool forceRefresh = false}) async {
    if (!forceRefresh && _cachedAuthorityCandidates != null && _lastFetchTime != null) {
      if (DateTime.now().difference(_lastFetchTime!) < _dedupingInterval) {
        return _cachedAuthorityCandidates!;
      }
    }
    final response = await _client.rpc(
      'hr_admin_authority_candidates',
      params: _credentials,
    );
    if (response is! List) return const [];
    final list = response
        .whereType<Map<String, dynamic>>()
        .map(_authorityCandidateFromRow)
        .toList();
    _cachedAuthorityCandidates = list;
    _lastFetchTime = DateTime.now();
    return list;
  }

  static Future<List<StoreRouteScopePreview>> loadStoreRouteScopes({bool forceRefresh = false}) async {
    if (!forceRefresh && _cachedStoreRouteScopes != null && _lastFetchTime != null) {
      if (DateTime.now().difference(_lastFetchTime!) < _dedupingInterval) {
        return _cachedStoreRouteScopes!;
      }
    }
    final response = await _client.rpc(
      'hr_admin_store_route_scopes',
      params: _credentials,
    );
    if (response is! List) return const [];
    final list = response
        .whereType<Map<String, dynamic>>()
        .map(_storeRouteScopeFromRow)
        .toList();
    _cachedStoreRouteScopes = list;
    _lastFetchTime = DateTime.now();
    return list;
  }

  static Future<String> setAuthorityAssignment({
    required String employeeId,
    required String functionId,
    required int authorityLevel,
    String? storeId,
    String? clusterId,
    String? areaId,
  }) async {
    invalidateCache();
    return (await _client.rpc(
      'hr_admin_set_authority_assignment',
      params: {
        ..._credentials,
        'p_employee_id': employeeId,
        'p_function_id': functionId,
        'p_authority_level': authorityLevel,
        'p_store_id': storeId,
        'p_cluster_id': clusterId,
        'p_area_id': areaId,
      },
    )).toString();
  }

  static Future<List<AdminPositionAuthorityPreview>>
  loadPositionAuthorityLevels({bool forceRefresh = false}) async {
    if (!forceRefresh && _cachedPositionAuthorities != null && _lastFetchTime != null) {
      if (DateTime.now().difference(_lastFetchTime!) < _dedupingInterval) {
        return _cachedPositionAuthorities!;
      }
    }
    final response = await _client.rpc(
      'hr_admin_position_authority_levels',
      params: _credentials,
    );
    if (response is! List) return const [];
    final list = response
        .whereType<Map<String, dynamic>>()
        .map(_positionAuthorityFromRow)
        .toList();
    PositionDirectoryService.cachePositionAuthorities(list);
    _cachedPositionAuthorities = list;
    _lastFetchTime = DateTime.now();
    return list;
  }

  static Future<String> setPositionAuthorityLevel({
    required String positionId,
    required int authorityLevel,
  }) async {
    invalidateCache();
    return (await _client.rpc(
      'hr_admin_set_position_authority_level',
      params: {
        ..._credentials,
        'p_position_id': positionId,
        'p_authority_level': authorityLevel,
      },
    )).toString();
  }

  static Future<String> clearPositionAuthorityLevel(String positionId) async {
    invalidateCache();
    return (await _client.rpc(
      'hr_admin_clear_position_authority_level',
      params: {..._credentials, 'p_position_id': positionId},
    )).toString();
  }

  static Future<List<DepartmentLadderPreview>>
  loadDepartmentApprovalLadders({
    bool forceRefresh = false,
    String? companyId,
  }) async {
    if (!forceRefresh && _lastFetchTime != null) {
      if (DateTime.now().difference(_lastFetchTime!) < _dedupingInterval) {
        if (companyId == null && _cachedDepartmentLadders != null) {
          return _cachedDepartmentLadders!;
        }
        if (companyId != null &&
            _cachedCompanyDepartmentLadders.containsKey(companyId)) {
          return _cachedCompanyDepartmentLadders[companyId]!;
        }
      }
    }
    final params = <String, dynamic>{
      ..._credentials,
      if (companyId != null) 'p_company_id': companyId,
    };
    dynamic response;
    try {
      response = await _client.rpc(
        'hr_admin_department_approval_ladders',
        params: params,
      );
    } catch (error) {
      // Fallback for older DB schema before migration 0239 is applied
      if (companyId != null && error.toString().contains('PGRST202')) {
        response = await _client.rpc(
          'hr_admin_department_approval_ladders',
          params: _credentials,
        );
      } else {
        rethrow;
      }
    }
    if (response is! List) return const [];
    final list = response
        .whereType<Map<String, dynamic>>()
        .map(_departmentLadderFromRow)
        .toList();
    if (companyId == null) {
      _cachedDepartmentLadders = list;
    } else {
      _cachedCompanyDepartmentLadders[companyId] = list;
    }
    _lastFetchTime = DateTime.now();
    return list;
  }

  static Future<String> setDepartmentApprovalLadder({
    required String departmentId,
    required List<int> levels,
    required Map<int, String> roles,
    String? companyId,
  }) async {
    invalidateCache();
    final params = <String, dynamic>{
      ..._credentials,
      'p_department_id': departmentId,
      'p_levels': levels,
      'p_roles': roles.map((level, positionId) {
        return MapEntry(level.toString(), positionId);
      }),
      if (companyId != null) 'p_company_id': companyId,
    };

    try {
      return (await _client.rpc(
        'hr_admin_set_department_approval_ladder',
        params: params,
      )).toString();
    } catch (error) {
      final message = error.toString();
      if (roles.isEmpty && message.contains('PGRST202')) {
        return (await _client.rpc(
          'hr_admin_set_department_approval_ladder',
          params: {
            ..._credentials,
            'p_department_id': departmentId,
            'p_levels': levels,
            if (companyId != null) 'p_company_id': companyId,
          },
        )).toString();
      }
      rethrow;
    }
  }

  static AuthorityCandidatePreview _authorityCandidateFromRow(
    Map<String, dynamic> row,
  ) {
    return AuthorityCandidatePreview(
      employeeId: EmployeeDirectoryService._stringValue(row['employee_id']),
      employeeNo: EmployeeDirectoryService._stringValue(row['employee_no']),
      fullName: EmployeeDirectoryService._stringValue(
        row['full_name'],
        fallback: 'Unnamed Employee',
      ).toUpperCase(),
      positionId: EmployeeDirectoryService._stringValue(row['position_id']),
      positionName: EmployeeDirectoryService._stringValue(
        row['position_name'],
      ).toUpperCase(),
      positionLevel: _nullableInt(row['position_level']),
      functionId: EmployeeDirectoryService._stringValue(row['function_id']),
      functionName: EmployeeDirectoryService._stringValue(
        row['function_name'],
      ).toUpperCase(),
      areaId: _nullableString(row['area_id']),
      areaName: EmployeeDirectoryService._stringValue(
        row['area_name'],
        fallback: 'N/A',
      ).toUpperCase(),
      clusterId: _nullableString(row['cluster_id']),
      clusterName: EmployeeDirectoryService._stringValue(
        row['cluster_name'],
        fallback: 'N/A',
      ).toUpperCase(),
      storeId: _nullableString(row['store_id']),
      storeName: EmployeeDirectoryService._stringValue(
        row['store_name'],
        fallback: 'N/A',
      ).toUpperCase(),
      companyName: EmployeeDirectoryService._stringValue(
        row['company_name'],
      ).toUpperCase(),
      departmentId: _nullableString(row['department_id']),
      departmentName: EmployeeDirectoryService._stringValue(
        row['department_name'],
        fallback: 'N/A',
      ).toUpperCase(),
      currentAuthorityLevel: _nullableInt(row['current_authority_level']),
    );
  }

  static StoreRouteScopePreview _storeRouteScopeFromRow(
    Map<String, dynamic> row,
  ) {
    return StoreRouteScopePreview(
      departmentId: _nullableString(row['department_id']),
      departmentName: EmployeeDirectoryService._stringValue(
        row['department_name'],
        fallback: 'N/A',
      ).toUpperCase(),
      storeId: EmployeeDirectoryService._stringValue(row['store_id']),
      storeName: EmployeeDirectoryService._stringValue(
        row['store_name'],
        fallback: 'N/A',
      ).toUpperCase(),
      areaId: _nullableString(row['area_id']),
      areaName: EmployeeDirectoryService._stringValue(
        row['area_name'],
        fallback: 'N/A',
      ).toUpperCase(),
      clusterId: _nullableString(row['cluster_id']),
      clusterName: EmployeeDirectoryService._stringValue(
        row['cluster_name'],
        fallback: 'N/A',
      ).toUpperCase(),
      routeApprovers: _routeApproversFromRow(row['route_approvers']),
    );
  }

  static Map<int, List<String>> _routeApproversFromRow(dynamic value) {
    if (value is! Map) return const {};
    final approvers = <int, List<String>>{};
    value.forEach((levelKey, rawNames) {
      final level = int.tryParse(levelKey.toString());
      if (level == null || rawNames is! List) return;
      approvers[level] =
          rawNames
              .map((name) => EmployeeDirectoryService._stringValue(name))
              .where((name) => name.trim().isNotEmpty)
              .map((name) => name.toUpperCase())
              .toSet()
              .toList()
            ..sort();
    });
    return approvers;
  }

  static AdminPositionAuthorityPreview _positionAuthorityFromRow(
    Map<String, dynamic> row,
  ) {
    return AdminPositionAuthorityPreview(
      positionId: EmployeeDirectoryService._stringValue(row['position_id']),
      positionName: EmployeeDirectoryService._stringValue(
        row['position_name'],
      ).toUpperCase(),
      authorityLevel: _nullableInt(row['authority_level']),
      employeeCount: DepartmentDirectoryService._intValue(
        row['employee_count'],
      ),
    );
  }

  static DepartmentLadderPreview _departmentLadderFromRow(
    Map<String, dynamic> row,
  ) {
    final rawLevels = row['route_levels'];
    final levels = rawLevels is List
        ? rawLevels
              .map((level) => int.tryParse(level.toString()))
              .whereType<int>()
              .toList()
        : <int>[];
    final roles = <int, DepartmentRouteRole>{};
    final rawRoles = row['route_roles'];
    if (rawRoles is Map) {
      rawRoles.forEach((levelKey, rawRole) {
        final level = int.tryParse(levelKey.toString());
        if (level == null || rawRole is! Map) return;
        final positionId = _nullableString(rawRole['position_id']);
        if (positionId == null) return;
        roles[level] = DepartmentRouteRole(
          positionId: positionId,
          positionName: EmployeeDirectoryService._stringValue(
            rawRole['position_name'],
          ).toUpperCase(),
        );
      });
    }
    return DepartmentLadderPreview(
      departmentId: EmployeeDirectoryService._stringValue(row['department_id']),
      departmentName: EmployeeDirectoryService._stringValue(
        row['department_name'],
      ).toUpperCase(),
      routeLevels: levels,
      routeRoles: roles,
    );
  }

  static int? _nullableInt(dynamic value) {
    if (value == null) return null;
    return int.tryParse(value.toString());
  }

  static String? _nullableString(dynamic value) {
    final text = EmployeeDirectoryService._stringValue(value, fallback: '');
    return text.isEmpty ? null : text;
  }
}

class LocalSyncService {
  static Database? _db;
  static bool _syncInProgress = false;
  static StreamSubscription<List<ConnectivityResult>>? _connectivitySub;
  static Timer? _periodicSyncTimer;
  static Timer? _connectivityPollTimer;
  static final StreamController<void> _connectionRestoredController =
      StreamController<void>.broadcast();
  static bool? _lastOnline;
  static bool _connectivityStreamSupported = true;

  static Stream<void> get onConnectionRestored =>
      _connectionRestoredController.stream;

  static Future<void> initialize() async {
    await _database;
    if (Platform.isWindows) {
      _connectivityStreamSupported = false;
    }
    if (_connectivitySub == null && _connectivityStreamSupported) {
      try {
        _connectivitySub = Connectivity().onConnectivityChanged.listen(
          (results) {
            if (results.any((r) => r != ConnectivityResult.none)) {
              unawaited(_checkForRestoredConnection());
            } else {
              _lastOnline = false;
            }
          },
          onError: (_) async {
            _connectivityStreamSupported = false;
            await _connectivitySub?.cancel();
            _connectivitySub = null;
          },
          cancelOnError: false,
        );
      } catch (_) {
        _connectivityStreamSupported = false;
      }
    }
    _periodicSyncTimer ??= Timer.periodic(const Duration(seconds: 25), (_) {
      unawaited(syncNow());
    });
    // connectivity_plus does not provide a reliable change stream on every
    // Windows setup. A lightweight reachability poll closes that gap.
    _connectivityPollTimer ??= Timer.periodic(const Duration(seconds: 5), (_) {
      unawaited(_checkForRestoredConnection());
    });
    unawaited(_checkForRestoredConnection());
  }

  static Future<void> _checkForRestoredConnection() async {
    final online = await isOnline();
    final wasOnline = _lastOnline;
    _lastOnline = online;
    if (online && wasOnline == false) {
      _connectionRestoredController.add(null);
      unawaited(syncNow());
    }
  }

  static Future<void> syncNow() async {
    if (_syncInProgress) {
      return;
    }
    if (!await isOnline()) {
      return;
    }
    _syncInProgress = true;
    try {
      final db = await _database;
      final rows = await db.query(
        'sync_outbox',
        where: 'status = ?',
        whereArgs: ['pending'],
        orderBy: 'id ASC',
        limit: 50,
      );
      for (final row in rows) {
        final id = row['id'] as int;
        final entity = (row['entity'] ?? '').toString();
        final action = (row['action'] ?? '').toString();
        final payloadRaw = (row['payload'] ?? '{}').toString();
        try {
          final payload = jsonDecode(payloadRaw);
          if (payload is! Map<String, dynamic>) {
            throw Exception('Invalid payload format');
          }
          await _applyOutboxItem(
            entity: entity,
            action: action,
            payload: payload,
          );
          await db.update(
            'sync_outbox',
            {
              'status': 'done',
              'last_error': null,
              'synced_at': DateTime.now().toIso8601String(),
            },
            where: 'id = ?',
            whereArgs: [id],
          );
        } catch (error) {
          await db.update(
            'sync_outbox',
            {'status': 'pending', 'last_error': error.toString()},
            where: 'id = ?',
            whereArgs: [id],
          );
        }
      }
    } finally {
      _syncInProgress = false;
    }
  }

  static Future<void> cacheRows(
    String table,
    List<Map<String, dynamic>> rows,
  ) async {
    final db = await _database;
    await db.execute(
      'CREATE TABLE IF NOT EXISTS $table (id INTEGER PRIMARY KEY AUTOINCREMENT, payload TEXT NOT NULL)',
    );
    await db.transaction((txn) async {
      await txn.delete(table);
      for (final row in rows) {
        await txn.insert(table, {'payload': jsonEncode(row)});
      }
    });
  }

  static Future<void> setCacheTimestamp(String key, DateTime time) async {
    try {
      final db = await _database;
      await db.insert(
        'cache_metadata',
        {
          'cache_key': key,
          'updated_at': time.toIso8601String(),
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    } catch (_) {}
  }

  static Future<DateTime?> getCacheTimestamp(String key) async {
    try {
      final db = await _database;
      final rows = await db.query(
        'cache_metadata',
        where: 'cache_key = ?',
        whereArgs: [key],
        limit: 1,
      );
      if (rows.isNotEmpty) {
        final str = rows.first['updated_at']?.toString();
        if (str != null && str.isNotEmpty) {
          return DateTime.tryParse(str);
        }
      }
    } catch (_) {}
    return null;
  }

  static Future<List<Map<String, dynamic>>> loadCachedRows(String table) async {
    try {
      final db = await _database;
      await db.execute(
        'CREATE TABLE IF NOT EXISTS $table (id INTEGER PRIMARY KEY AUTOINCREMENT, payload TEXT NOT NULL)',
      );
      final rows = await db.query(table, orderBy: 'id ASC');
      return rows
          .map(
            (r) => (jsonDecode((r['payload'] ?? '{}').toString()) as Map)
                .cast<String, dynamic>(),
          )
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  static Future<void> cacheProfile(
    String employeeId,
    Map<String, dynamic> row,
  ) async {
    final db = await _database;
    await db.insert('employee_profile_cache', {
      'employee_id': employeeId,
      'payload': jsonEncode(row),
      'updated_at': DateTime.now().toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  static Future<void> purgeCachedProfile(String employeeId) async {
    try {
      final db = await _database;
      await db.delete(
        'employee_profile_cache',
        where: 'employee_id = ?',
        whereArgs: [employeeId],
      );
    } catch (_) {}
  }

  static Future<Map<String, dynamic>?> loadCachedProfile(
    String employeeId,
  ) async {
    final db = await _database;
    final rows = await db.query(
      'employee_profile_cache',
      where: 'employee_id = ?',
      whereArgs: [employeeId],
      limit: 1,
    );
    if (rows.isEmpty) {
      return null;
    }
    return (jsonDecode((rows.first['payload'] ?? '{}').toString()) as Map)
        .cast<String, dynamic>();
  }

  static Future<Map<String, EmployeeProfileDetails>>
  loadCachedProfileDetailsByEmployeeId() async {
    final db = await _database;
    final rows = await db.query(
      'employee_profile_cache',
      columns: <String>['employee_id', 'payload'],
      orderBy: 'updated_at DESC',
    );
    final result = <String, EmployeeProfileDetails>{};
    for (final row in rows) {
      final employeeId = (row['employee_id'] ?? '').toString().trim();
      if (employeeId.isEmpty || result.containsKey(employeeId)) {
        continue;
      }
      final payloadRaw = (row['payload'] ?? '{}').toString();
      try {
        final payload = (jsonDecode(payloadRaw) as Map).cast<String, dynamic>();
        result[employeeId] = EmployeeDirectoryService._profileFromRow(payload);
      } catch (_) {
        continue;
      }
    }
    return result;
  }

  static Future<void> enqueue({
    required String entity,
    required String action,
    required Map<String, dynamic> payload,
  }) async {
    final db = await _database;
    await db.insert('sync_outbox', {
      'entity': entity,
      'action': action,
      'payload': jsonEncode(payload),
      'status': 'pending',
      'created_at': DateTime.now().toIso8601String(),
    });
    unawaited(syncNow());
  }

  static Future<bool> isOnline() async {
    try {
      final result = await Connectivity().checkConnectivity();
      if (result.contains(ConnectivityResult.none)) {
        return false;
      }
    } catch (_) {
      // On some desktop platforms, connectivity stream/check may throw.
      // Fall back to DNS reachability test below.
    }
    try {
      final lookup = await InternetAddress.lookup(
        'supabase.co',
      ).timeout(const Duration(seconds: 2));
      return lookup.isNotEmpty && lookup.first.rawAddress.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  static Future<void> _applyOutboxItem({
    required String entity,
    required String action,
    required Map<String, dynamic> payload,
  }) async {
    if (entity == 'employee' && action == 'create') {
      await EmployeeDirectoryService._createEmployeeRemote(
        EmployeeProfilePayload(
          firstName: (payload['firstName'] ?? '').toString(),
          middleName: (payload['middleName'] ?? '').toString(),
          lastName: (payload['lastName'] ?? '').toString(),
          suffix: (payload['suffix'] ?? '').toString(),
          birthDate: payload['birthDate']?.toString(),
          gender: payload['gender']?.toString(),
          civilStatus: payload['civilStatus']?.toString(),
          phone: payload['phone']?.toString(),
          email: (payload['email'] ?? '').toString(),
          company: payload['company']?.toString(),
          department: payload['department']?.toString(),
          store: payload['store']?.toString(),
          position: payload['position']?.toString(),
          dateHired: payload['dateHired']?.toString(),
          employeeType: (payload['employeeType'] ?? '').toString(),
          employmentStatus: (payload['employmentStatus'] ?? 'pending')
              .toString(),
          schedule: (payload['schedule'] ?? '09:00 AM - 06:00 PM').toString(),
          dayOffDay: (payload['dayOffDay'] ?? 'Sunday').toString(),
          reasonOfInactivity: (payload['reasonOfInactivity'] ?? '').toString(),
          dateInactive: (payload['dateInactive'] ?? '').toString(),
          payrollClass: (payload['payrollClass'] ?? '').toString(),
          tin: (payload['tin'] ?? '').toString(),
          sss: (payload['sss'] ?? '').toString(),
          pagibig: (payload['pagibig'] ?? '').toString(),
          philhealth: (payload['philhealth'] ?? '').toString(),
          bankType: (payload['bankType'] ?? '').toString(),
          accountNo: (payload['accountNo'] ?? '').toString(),
          presentAddress: (payload['presentAddress'] ?? '').toString(),
          emergencyContact: (payload['emergencyContact'] ?? '').toString(),
          emergencyContactNo: (payload['emergencyContactNo'] ?? '').toString(),
          zipCode: (payload['zipCode'] ?? '').toString(),
          socialMediaType: (payload['socialMediaType'] ?? '').toString(),
          socialMediaDetail: (payload['socialMediaDetail'] ?? '').toString(),
          otherPhone: (payload['otherPhone'] ?? '').toString(),
          permanentAddress: (payload['permanentAddress'] ?? '').toString(),
          religion: (payload['religion'] ?? '').toString(),
          height: (payload['height'] ?? '').toString(),
          weight: (payload['weight'] ?? '').toString(),
          elementarySchool: (payload['elementarySchool'] ?? '').toString(),
          elementaryYear: (payload['elementaryYear'] ?? '').toString(),
          secondarySchool: (payload['secondarySchool'] ?? '').toString(),
          secondaryYear: (payload['secondaryYear'] ?? '').toString(),
          collegeSchool: (payload['collegeSchool'] ?? '').toString(),
          collegeYear: (payload['collegeYear'] ?? '').toString(),
          collegeCourse: (payload['collegeCourse'] ?? '').toString(),
          yearGraduated: (payload['yearGraduated'] ?? '').toString(),
          fatherName: (payload['fatherName'] ?? '').toString(),
          fatherOccupation: (payload['fatherOccupation'] ?? '').toString(),
          motherMaidenName: (payload['motherMaidenName'] ?? '').toString(),
          motherOccupation: (payload['motherOccupation'] ?? '').toString(),
          numberOfSiblings: (payload['numberOfSiblings'] ?? '').toString(),
          birthOrder: (payload['birthOrder'] ?? '').toString(),
          spouseName: (payload['spouseName'] ?? '').toString(),
          spouseOccupation: (payload['spouseOccupation'] ?? '').toString(),
          spouseContact: (payload['spouseContact'] ?? '').toString(),
          childrenNames: (payload['childrenNames'] ?? '').toString(),
          childrenCount: (payload['childrenCount'] ?? '').toString(),
        ),
      );
      return;
    }
    if (entity == 'employee' && action == 'update') {
      await EmployeeDirectoryService._updateEmployeeRemote(
        id: (payload['id'] ?? '').toString(),
        payload: EmployeeProfilePayload(
          firstName: (payload['firstName'] ?? '').toString(),
          middleName: (payload['middleName'] ?? '').toString(),
          lastName: (payload['lastName'] ?? '').toString(),
          suffix: (payload['suffix'] ?? '').toString(),
          birthDate: payload['birthDate']?.toString(),
          gender: payload['gender']?.toString(),
          civilStatus: payload['civilStatus']?.toString(),
          phone: payload['phone']?.toString(),
          email: (payload['email'] ?? '').toString(),
          company: payload['company']?.toString(),
          department: payload['department']?.toString(),
          store: payload['store']?.toString(),
          position: payload['position']?.toString(),
          dateHired: payload['dateHired']?.toString(),
          employeeType: (payload['employeeType'] ?? '').toString(),
          employmentStatus: (payload['employmentStatus'] ?? 'pending')
              .toString(),
          schedule: (payload['schedule'] ?? '09:00 AM - 06:00 PM').toString(),
          dayOffDay: (payload['dayOffDay'] ?? 'Sunday').toString(),
          reasonOfInactivity: (payload['reasonOfInactivity'] ?? '').toString(),
          dateInactive: (payload['dateInactive'] ?? '').toString(),
          payrollClass: (payload['payrollClass'] ?? '').toString(),
          tin: (payload['tin'] ?? '').toString(),
          sss: (payload['sss'] ?? '').toString(),
          pagibig: (payload['pagibig'] ?? '').toString(),
          philhealth: (payload['philhealth'] ?? '').toString(),
          bankType: (payload['bankType'] ?? '').toString(),
          accountNo: (payload['accountNo'] ?? '').toString(),
          presentAddress: (payload['presentAddress'] ?? '').toString(),
          emergencyContact: (payload['emergencyContact'] ?? '').toString(),
          emergencyContactNo: (payload['emergencyContactNo'] ?? '').toString(),
          zipCode: (payload['zipCode'] ?? '').toString(),
          socialMediaType: (payload['socialMediaType'] ?? '').toString(),
          socialMediaDetail: (payload['socialMediaDetail'] ?? '').toString(),
          otherPhone: (payload['otherPhone'] ?? '').toString(),
          permanentAddress: (payload['permanentAddress'] ?? '').toString(),
          religion: (payload['religion'] ?? '').toString(),
          height: (payload['height'] ?? '').toString(),
          weight: (payload['weight'] ?? '').toString(),
          elementarySchool: (payload['elementarySchool'] ?? '').toString(),
          elementaryYear: (payload['elementaryYear'] ?? '').toString(),
          secondarySchool: (payload['secondarySchool'] ?? '').toString(),
          secondaryYear: (payload['secondaryYear'] ?? '').toString(),
          collegeSchool: (payload['collegeSchool'] ?? '').toString(),
          collegeYear: (payload['collegeYear'] ?? '').toString(),
          collegeCourse: (payload['collegeCourse'] ?? '').toString(),
          yearGraduated: (payload['yearGraduated'] ?? '').toString(),
          fatherName: (payload['fatherName'] ?? '').toString(),
          fatherOccupation: (payload['fatherOccupation'] ?? '').toString(),
          motherMaidenName: (payload['motherMaidenName'] ?? '').toString(),
          motherOccupation: (payload['motherOccupation'] ?? '').toString(),
          numberOfSiblings: (payload['numberOfSiblings'] ?? '').toString(),
          birthOrder: (payload['birthOrder'] ?? '').toString(),
          spouseName: (payload['spouseName'] ?? '').toString(),
          spouseOccupation: (payload['spouseOccupation'] ?? '').toString(),
          spouseContact: (payload['spouseContact'] ?? '').toString(),
          childrenNames: (payload['childrenNames'] ?? '').toString(),
          childrenCount: (payload['childrenCount'] ?? '').toString(),
        ),
      );
      return;
    }
    if (entity == 'company' && action == 'create') {
      await CompanyDirectoryService._createCompanyRemote(
        name: (payload['name'] ?? '').toString(),
        contactNumber: (payload['contactNumber'] ?? '').toString(),
        address: (payload['address'] ?? '').toString(),
        logoUrl: (payload['logoUrl'] ?? '').toString(),
      );
      return;
    }
    if (entity == 'company' && action == 'update') {
      await CompanyDirectoryService._updateCompanyRemote(
        id: (payload['id'] ?? '').toString(),
        name: (payload['name'] ?? '').toString(),
        contactNumber: (payload['contactNumber'] ?? '').toString(),
        address: (payload['address'] ?? '').toString(),
        logoUrl: (payload['logoUrl'] ?? '').toString(),
      );
      return;
    }
    if (entity == 'company' && action == 'delete') {
      await CompanyDirectoryService._deleteCompanyRemote(
        (payload['id'] ?? '').toString(),
      );
      return;
    }
  }

  static Future<Database> get _database async {
    if (_db != null) {
      return _db!;
    }
    final localAppData = Platform.environment['LOCALAPPDATA'];
    final baseDir = localAppData == null || localAppData.trim().isEmpty
        ? Directory.current.path
        : p.join(localAppData, 'HYG Admin Desktop');
    await Directory(baseDir).create(recursive: true);
    final dbPath = p.join(baseDir, 'hyg_admin_local.db');
    _db = await openDatabase(
      dbPath,
      version: 1,
      onCreate: (db, version) async {
        await db.execute(
          'CREATE TABLE employee_cache (id INTEGER PRIMARY KEY AUTOINCREMENT, payload TEXT NOT NULL)',
        );
        await db.execute(
          'CREATE TABLE company_cache (id INTEGER PRIMARY KEY AUTOINCREMENT, payload TEXT NOT NULL)',
        );
        await db.execute('''
          CREATE TABLE employee_profile_cache (
            employee_id TEXT PRIMARY KEY,
            payload TEXT NOT NULL,
            updated_at TEXT
          )
        ''');
        await db.execute('''
          CREATE TABLE cache_metadata (
            cache_key TEXT PRIMARY KEY,
            updated_at TEXT NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE sync_outbox (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            entity TEXT NOT NULL,
            action TEXT NOT NULL,
            payload TEXT NOT NULL,
            status TEXT NOT NULL DEFAULT 'pending',
            last_error TEXT,
            created_at TEXT,
            synced_at TEXT
          )
        ''');
      },
    );
    try {
      await _db!.execute('''
        CREATE TABLE IF NOT EXISTS cache_metadata (
          cache_key TEXT PRIMARY KEY,
          updated_at TEXT NOT NULL
        )
      ''');
    } catch (_) {}
    return _db!;
  }
}

class AppConfig {
  static const supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://dkabosehgvldiwtdmvxh.supabase.co',
  );

  static const supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: 'sb_publishable_GPhU0IhaSiDw_VWldGs5ew_I5nG3H18',
  );

  static const hrUsername = String.fromEnvironment(
    'HYG_HR_USERNAME',
    defaultValue: 'hyg_hr',
  );

  static const hrPassword = String.fromEnvironment(
    'HYG_HR_PASSWORD',
    defaultValue: 'hyg_hr2026',
  );

  static const companyLogoBucket = String.fromEnvironment(
    'HYG_COMPANY_LOGO_BUCKET',
    defaultValue: 'company-logos',
  );

  static const employeePhotoBucket = String.fromEnvironment(
    'HYG_EMPLOYEE_PHOTO_BUCKET',
    defaultValue: 'employee-photos',
  );

  static const localModelUrl = String.fromEnvironment(
    'HYG_LOCAL_MODEL_URL',
    defaultValue: 'http://127.0.0.1:11434/api/generate',
  );

  static const localModelName = String.fromEnvironment(
    'HYG_LOCAL_MODEL_NAME',
    defaultValue: 'qwen3.5:0.8b',
  );
}

class LocalHrModelService {
  static Future<String> healthCheck() async {
    final installed = await _installedOllamaModels();
    if (installed != null && installed.isNotEmpty) {
      final target = AppConfig.localModelName.toLowerCase();
      final hasModel = installed.any((m) => m.toLowerCase() == target);
      if (!hasModel) {
        final sample = installed.take(4).join(', ');
        throw Exception(
          'Local server reachable, but model `${AppConfig.localModelName}` is not installed. Installed: $sample',
        );
      }
      final endpoint = _candidateUris().first.toString();
      return 'Local model ready (${AppConfig.localModelName}) via $endpoint.';
    }
    throw Exception(
      'Cannot verify local server/model. Ensure Ollama is running and reachable on localhost.',
    );
  }

  static Future<List<String>?> _installedOllamaModels() async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 3);
    try {
      final uri = Uri.parse(AppConfig.localModelUrl);
      final base = uri.replace(path: '', query: '', fragment: '');
      final tagsUri = base.replace(path: '/api/tags');
      final request = await client.getUrl(tagsUri);
      final response = await request.close().timeout(
        const Duration(seconds: 5),
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return null;
      }
      final body = await response.transform(utf8.decoder).join();
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) {
        final models = decoded['models'];
        if (models is List) {
          return models
              .whereType<Map<String, dynamic>>()
              .map((m) => (m['name'] ?? '').toString())
              .where((name) => name.trim().isNotEmpty)
              .toList(growable: false);
        }
      }
      return null;
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  static List<Uri> _candidateUris() {
    final configured = Uri.parse(AppConfig.localModelUrl);
    final list = <Uri>[configured];
    final base = configured.replace(path: '', query: '', fragment: '');
    final hasGenerate = configured.path.contains('/api/generate');
    final hasChat = configured.path.contains('/v1/chat/completions');
    if (!hasGenerate) {
      list.add(base.replace(path: '/api/generate'));
    }
    if (!hasChat) {
      list.add(base.replace(path: '/v1/chat/completions'));
    }
    final seen = <String>{};
    return list.where((u) => seen.add(u.toString())).toList(growable: false);
  }

  static Future<String?> _callModel({
    required Uri uri,
    required String prompt,
  }) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 3);
    try {
      final request = await client.postUrl(uri);
      request.headers.contentType = ContentType.json;
      if (uri.path.contains('/v1/chat/completions')) {
        request.add(
          utf8.encode(
            jsonEncode({
              'model': AppConfig.localModelName,
              'messages': [
                {'role': 'user', 'content': prompt},
              ],
              'temperature': 0.2,
            }),
          ),
        );
      } else {
        request.add(
          utf8.encode(
            jsonEncode({
              'model': AppConfig.localModelName,
              'stream': false,
              'prompt': prompt,
              'options': {'num_predict': 256},
            }),
          ),
        );
      }
      final response = await request.close().timeout(
        const Duration(seconds: 90),
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return null;
      }
      final body = await response.transform(utf8.decoder).join();
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) {
        if (uri.path.contains('/v1/chat/completions')) {
          final choices = decoded['choices'];
          if (choices is List && choices.isNotEmpty) {
            final first = choices.first;
            if (first is Map<String, dynamic>) {
              final message = first['message'];
              if (message is Map<String, dynamic>) {
                final content = message['content']?.toString().trim();
                if (content != null && content.isNotEmpty) {
                  return content;
                }
              }
            }
          }
        } else {
          final text = decoded['response']?.toString().trim();
          if (text != null && text.isNotEmpty) {
            return text;
          }
        }
      }
      return null;
    } on SocketException {
      return null;
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  static Future<String?> generateReply({
    required String userQuestion,
    required String hrContext,
  }) async {
    final prompt =
        '''
You are HYG Assist for HR analytics. Use the HR context below as source of truth.
Be concise, professional, and practical. If data is insufficient, say so clearly.

HR Context:
$hrContext

User Question:
$userQuestion
''';
    for (final uri in _candidateUris()) {
      final response = await _callModel(uri: uri, prompt: prompt);
      if (response != null) {
        return response;
      }
    }
    return null;
  }
}

class AdminRequestsService {
  static final _client = Supabase.instance.client;
  static List<AdminRequestItem>? _cachedRequests;
  static DateTime? _lastFetchTime;
  static Future<List<AdminRequestItem>>? _inFlightFetch;
  static const Duration _dedupingInterval = Duration(minutes: 2);

  static void invalidateCache() {
    _cachedRequests = null;
    _lastFetchTime = null;
  }

  /// Synchronously or locally access cached requests (0-5ms delay).
  static Future<List<AdminRequestItem>> loadLocalRequests() async {
    if (_cachedRequests != null && _cachedRequests!.isNotEmpty) {
      return _cachedRequests!;
    }
    try {
      final cachedRows = await LocalSyncService.loadCachedRows('requests_cache');
      if (cachedRows.isNotEmpty) {
        final rawRequests = cachedRows.map(AdminRequestItem.fromRow).toList();
        final requests = _groupEsarfRequests(rawRequests);
        _cachedRequests = requests;
        return requests;
      }
    } catch (_) {}
    return const [];
  }

  /// SWR (Stale-While-Revalidate) Loader:
  /// 1. Immediately triggers [onData] with local/cached requests (0ms delay).
  /// 2. If data is fresh (< 2 mins) and [forceRefresh] is false, finishes without querying the database.
  /// 3. Otherwise, revalidates in the background from Supabase RPC, updates local SQLite + memory cache,
  ///    and triggers [onData] with the fresh data.
  static Future<void> loadRequestsSwr({
    required void Function(List<AdminRequestItem> requests, {required bool isFresh}) onData,
    void Function(Object error)? onError,
    bool forceRefresh = false,
  }) async {
    // 1. STALE: Deliver memory or SQLite cache immediately
    List<AdminRequestItem>? current = _cachedRequests;
    if (current == null || current.isEmpty) {
      current = await loadLocalRequests();
    }
    if (current.isNotEmpty) {
      onData(current, isFresh: false);
    }

    _lastFetchTime ??= await LocalSyncService.getCacheTimestamp('requests_cache');

    // 2. DEDUPING:
    final isWithinDeduping = !forceRefresh &&
        current.isNotEmpty &&
        _lastFetchTime != null &&
        DateTime.now().difference(_lastFetchTime!) < _dedupingInterval;

    if (isWithinDeduping) {
      return;
    }

    // 3. REVALIDATE (Background fetch, deduplicated):
    if (_inFlightFetch != null) {
      try {
        final result = await _inFlightFetch!;
        onData(result, isFresh: true);
      } catch (e) {
        if (current.isEmpty && onError != null) onError(e);
      }
      return;
    }

    _inFlightFetch = _performLoadAllRequests();
    try {
      final fresh = await _inFlightFetch!;
      _cachedRequests = fresh;
      _lastFetchTime = DateTime.now();
      await LocalSyncService.setCacheTimestamp('requests_cache', _lastFetchTime!);
      onData(fresh, isFresh: true);
    } catch (e) {
      debugPrint('[AdminRequestsService] SWR revalidation error: $e');
      if (current.isEmpty && onError != null) {
        onError(e);
      }
    } finally {
      _inFlightFetch = null;
    }
  }

  static Future<List<AdminRequestItem>> loadAllRequests({bool forceRefresh = false}) async {
    if (!forceRefresh && _cachedRequests != null && _lastFetchTime != null) {
      if (DateTime.now().difference(_lastFetchTime!) < _dedupingInterval) {
        return _cachedRequests!;
      }
    }

    if (_inFlightFetch != null) {
      return _inFlightFetch!;
    }

    _inFlightFetch = _performLoadAllRequests();
    try {
      final result = await _inFlightFetch!;
      _cachedRequests = result;
      _lastFetchTime = DateTime.now();
      await LocalSyncService.setCacheTimestamp('requests_cache', _lastFetchTime!);
      return result;
    } finally {
      _inFlightFetch = null;
    }
  }

  static Future<List<AdminRequestItem>> _performLoadAllRequests() async {
    if (PositionDirectoryService.isCacheEmpty) {
      try {
        await PositionDirectoryService.loadPositions();
      } catch (_) {}
    }

    final response = await _client.rpc('admin_get_all_requests');
    if (response is! List) {
      return const [];
    }

    final rawRows = response.whereType<Map<String, dynamic>>().toList();
    unawaited(LocalSyncService.cacheRows('requests_cache', rawRows));

    final rawRequests = rawRows.map(AdminRequestItem.fromRow).toList();
    final requests = _groupEsarfRequests(rawRequests);

    try {
      final usersResponse = await _client.rpc('admin_registered_users');
      if (usersResponse is List) {
        final creditMap = <String, double>{};
        final profileMap = <String, String>{};
        for (final u in usersResponse.whereType<Map<String, dynamic>>()) {
          final empNo = u['employee_no']?.toString();
          if (empNo != null && empNo.trim().isNotEmpty) {
            final profileId = u['user_profile_id']?.toString();
            if (profileId != null) profileMap[empNo] = profileId;

            final rem = u['leave_remaining_days'];
            final cred = u['leave_credit_days'];
            double? val;
            if (rem != null) {
              val = rem is num
                  ? rem.toDouble()
                  : double.tryParse(rem.toString());
            } else if (cred != null) {
              val = cred is num
                  ? cred.toDouble()
                  : double.tryParse(cred.toString());
            }
            if (val != null) {
              creditMap[empNo] = val;
            }
          }
        }
        for (final req in requests) {
          if (req.employeeNo != null) {
            if (creditMap.containsKey(req.employeeNo)) {
              req.leaveCredits = creditMap[req.employeeNo];
            }
            if (profileMap.containsKey(req.employeeNo)) {
              req.userProfileId = profileMap[req.employeeNo];
            }
          }
        }
      }
    } catch (_) {}

    requests.sort((a, b) {
      final da = a.submittedDateTime;
      final db = b.submittedDateTime;
      if (da == null && db == null) return 0;
      if (da == null) return 1;
      if (db == null) return -1;
      return db.compareTo(da);
    });

    return requests;
  }

  /// Deletes a request from Supabase.
  /// [isPerk] should be `true` when the request lives in employee_perk_requests.
  static Future<String> deleteRequest({
    required String requestId,
    required bool isPerk,
  }) async {
    invalidateCache();
    try {
      final response = await _client.rpc(
        'admin_delete_request',
        params: {'p_request_id': requestId, 'p_is_perk': isPerk},
      );
      return response?.toString() ?? 'Request deleted.';
    } catch (e) {
      return 'Failed to delete request: $e';
    }
  }

  /// Updates the status of a request.
  /// [isPerk] should be `true` when the request lives in employee_perk_requests.
  /// Validates a leave request, updating paid/unpaid days and deducting/reimbursing credits.
  static Future<String> validateLeaveRequest({
    required String requestId,
    required double newPaidDays,
    required double newUnpaidDays,
    required double oldPaidDays,
    required String? userProfileId,
  }) async {
    invalidateCache();
    try {
      final response = await _client.rpc(
        'admin_validate_leave_request',
        params: {
          'p_request_id': requestId,
          'p_paid_days': newPaidDays,
          'p_unpaid_days': newUnpaidDays,
        },
      );
      return response?.toString() ?? 'Leave request validated successfully.';
    } catch (e) {
      throw Exception('Validation failed: $e');
    }
  }

  /// Validates an ESARF (or offset) request, updating total hours and adjusting offset balance if applicable.
  static Future<String> validateEsarfRequest({
    required String requestId,
    required double newTotalHours,
    required double oldTotalHours,
    required String? userProfileId,
    String? newReason,
  }) async {
    invalidateCache();
    try {
      final response = await _client.rpc(
        'admin_validate_esarf_request',
        params: {
          'p_request_id': requestId,
          'p_total_hours': newTotalHours,
          if (newReason != null && newReason.trim().isNotEmpty)
            'p_reason': newReason.trim(),
        },
      );
      return response?.toString() ?? 'ESARF request validated successfully.';
    } catch (e) {
      throw Exception('Validation failed: $e');
    }
  }

  static Future<String> updateRequestStatus({
    required String requestId,
    required bool isPerk,
    required String newStatus,
  }) async {
    invalidateCache();
    try {
      final response = await _client.rpc(
        'admin_update_request_status',
        params: {
          'p_request_id': requestId,
          'p_is_perk': isPerk,
          'p_new_status': newStatus,
        },
      );
      final result = response?.toString() ?? 'Request updated.';
      if (result.toLowerCase().startsWith('failed')) {
        throw Exception(result);
      }
      return result;
    } catch (e) {
      throw Exception('Failed to update request: $e');
    }
  }

  /// Updates editable data fields of a request row.
  static Future<String> updateRequestData({
    required String requestId,
    required bool isPerk,
    // ESARF / time
    String? dateFrom,
    String? dateTo,
    String? timeFrom,
    String? timeTo,
    double? totalHours,
    // Leave
    String? leaveType,
    String? leaveCategory,
    String? startDate,
    String? endDate,
    double? totalDays,
    // Shared
    String? reason,
    // Perk
    String? productName,
    int? quantity,
    double? amount,
    double? finalAmount,
    String? txnDate,
  }) async {
    invalidateCache();
    try {
      final params = <String, dynamic>{
        'p_request_id': requestId,
        'p_is_perk': isPerk,
      };
      if (dateFrom != null) params['p_date_from'] = dateFrom;
      if (dateTo != null) params['p_date_to'] = dateTo;
      if (timeFrom != null) params['p_time_from'] = timeFrom;
      if (timeTo != null) params['p_time_to'] = timeTo;
      if (totalHours != null) params['p_total_hours'] = totalHours;
      if (leaveType != null) params['p_leave_type'] = leaveType;
      if (leaveCategory != null) params['p_leave_category'] = leaveCategory;
      if (startDate != null) params['p_start_date'] = startDate;
      if (endDate != null) params['p_end_date'] = endDate;
      if (totalDays != null) params['p_total_days'] = totalDays;
      if (reason != null) params['p_reason'] = reason;
      if (productName != null) params['p_product_name'] = productName;
      if (quantity != null) params['p_quantity'] = quantity;
      if (amount != null) params['p_amount'] = amount;
      if (finalAmount != null) params['p_final_amount'] = finalAmount;
      if (txnDate != null) params['p_txn_date'] = txnDate;

      final response = await _client.rpc(
        'admin_update_request_data',
        params: params,
      );
      return response?.toString() ?? 'Request updated.';
    } catch (e) {
      return 'Failed to update request: $e';
    }
  }

  /// Reassigns an approver for a request step.
  static Future<String> reassignApprover({
    required String requestId,
    required String newApproverEmployeeId,
    String? stepId,
  }) async {
    invalidateCache();
    try {
      final params = <String, dynamic>{
        'p_request_id': requestId,
        'p_new_approver_employee_id': newApproverEmployeeId,
        'p_step_id': stepId,
      };
      final response = await _client.rpc(
        'admin_reassign_request_approver',
        params: params,
      );
      return response?.toString() ?? 'Approver reassigned successfully.';
    } catch (e) {
      return 'Failed to reassign approver: $e';
    }
  }

  /// Updates one approval step from the admin request detail modal.
  static Future<String> updateApprovalStepStatus({
    required String requestId,
    required int stepOrder,
    required String status,
  }) async {
    invalidateCache();
    try {
      final response = await _client.rpc(
        'admin_update_approval_step_status',
        params: {
          'p_request_id': requestId,
          'p_step_order': stepOrder,
          'p_status': status,
        },
      );
      return response?.toString() ?? 'Approval status updated successfully.';
    } catch (e) {
      return 'Failed to update approval status: $e';
    }
  }

  /// Refreshes assigned approvers for all pending/active requests based on current organizational hierarchy.
  static Future<String> refreshAssignedApprovers() async {
    invalidateCache();
    try {
      final response = await _client.rpc('admin_refresh_assigned_approvers');
      return response?.toString() ??
          'Assigned approvers refreshed successfully.';
    } catch (e) {
      return 'Failed to refresh assigned approvers: $e';
    }
  }

  static List<AdminRequestItem> _groupEsarfRequests(List<AdminRequestItem> items) {
    final Map<String, AdminRequestItem> groupedMap = {};

    for (final item in items) {
      if (item.category != AdminRequestCategory.esarf) {
        groupedMap[item.requestId] = item;
        continue;
      }

      if (!groupedMap.containsKey(item.requestId)) {
        groupedMap[item.requestId] = item;
      } else {
        final existing = groupedMap[item.requestId]!;
        final newEntries = [...existing.entries, ...item.entries];

        double totalHrs = 0;
        final txTypes = <String>{};
        for (final e in newEntries) {
          if (e.totalHours != null) totalHrs += e.totalHours!;
          if (e.transactionType != null && e.transactionType!.trim().isNotEmpty) {
            txTypes.add(e.transactionType!.trim());
          }
        }

        final combinedTxType = txTypes.isNotEmpty ? txTypes.join(', ') : existing.transactionType;

        groupedMap[item.requestId] = AdminRequestItem(
          requestId: existing.requestId,
          requestTypeCode: existing.requestTypeCode,
          requestTypeName: existing.requestTypeName,
          status: existing.status,
          submittedAt: existing.submittedAt,
          finalApprovedAt: existing.finalApprovedAt,
          rejectedAt: existing.rejectedAt,
          rejectedReason: existing.rejectedReason,
          employeeId: existing.employeeId,
          employeeNo: existing.employeeNo,
          employeeName: existing.employeeName,
          employeePhoto: existing.employeePhoto,
          departmentName: existing.departmentName,
          positionName: existing.positionName,
          companyName: existing.companyName,
          storeName: existing.storeName,
          dateFrom: existing.dateFrom,
          dateTo: item.dateTo ?? existing.dateTo,
          timeFrom: existing.timeFrom,
          timeTo: existing.timeTo,
          timeSchedule: existing.timeSchedule,
          dayOff: existing.dayOff,
          payrollClass: existing.payrollClass,
          transactionType: combinedTxType,
          totalHours: totalHrs > 0 ? totalHrs : existing.totalHours,
          leaveType: existing.leaveType,
          leaveCategory: existing.leaveCategory,
          leaveCredits: existing.leaveCredits,
          startDate: existing.startDate,
          endDate: existing.endDate,
          totalDays: existing.totalDays,
          paidDays: existing.paidDays,
          unpaidDays: existing.unpaidDays,
          reason: existing.reason,
          perkApprovalCode: existing.perkApprovalCode,
          perkAmount: existing.perkAmount,
          perkDiscountAmount: existing.perkDiscountAmount,
          perkFinalAmount: existing.perkFinalAmount,
          perkBenefit: existing.perkBenefit,
          perkProductName: existing.perkProductName,
          perkQuantity: existing.perkQuantity,
          approvalSummary: existing.approvalSummary,
          entries: newEntries,
        );
      }
    }

    return groupedMap.values.toList();
  }
}

class InventoryProductItem {
  const InventoryProductItem({
    required this.id,
    required this.itemName,
    required this.price,
    this.category = '',
  });

  final int id;
  final String itemName;
  final double price;
  final String category;

  factory InventoryProductItem.fromJson(Map<String, dynamic> json) {
    return InventoryProductItem(
      id: (json['id'] as num?)?.toInt() ?? 0,
      itemName: json['item_name']?.toString().trim() ?? '',
      price: (json['price'] as num?)?.toDouble() ?? 0.0,
      category: json['category']?.toString().trim() ?? '',
    );
  }
}

class InventoryProductsService {
  static const String _apiUrl =
      'https://luigiandreyopalia.pythonanywhere.com/inventory/store_inventory_data';

  static Future<List<InventoryProductItem>> fetchStoreInventory() async {
    final request = await HttpClient().getUrl(Uri.parse(_apiUrl));
    final response = await request.close();
    if (response.statusCode == 200) {
      final jsonString = await response.transform(utf8.decoder).join();
      final Map<String, dynamic> body =
          jsonDecode(jsonString) as Map<String, dynamic>;
      final List<dynamic> rawList =
          (body['inventories'] as List<dynamic>?) ?? [];
      final products =
          rawList
              .map(
                (item) =>
                    InventoryProductItem.fromJson(item as Map<String, dynamic>),
              )
              .where((item) => item.itemName.isNotEmpty)
              .toList()
            ..sort((a, b) => a.itemName.compareTo(b.itemName));
      return products;
    } else {
      throw Exception('Failed to load store inventory from server.');
    }
  }
}

class RewardService {
  static final _client = Supabase.instance.client;
  static List<RewardItem>? _cachedRewards;
  static DateTime? _lastFetchTime;
  static Future<List<RewardItem>>? _inFlightFetch;
  static const Duration _dedupingInterval = Duration(minutes: 5);

  static void invalidateCache() {
    _cachedRewards = null;
    _lastFetchTime = null;
  }

  static List<String> _parseCompanyIds(dynamic raw) {
    if (raw is List) {
      return raw
          .map((e) => e?.toString().trim() ?? '')
          .where((e) => e.isNotEmpty)
          .toList(growable: false);
    }
    return const [];
  }

  static RewardItem _fromRow(
    Map<String, dynamic> map, {
    String? fallbackImageUrl,
  }) {
    return RewardItem(
      id: map['id']?.toString() ?? '',
      productName: map['product_name']?.toString() ?? '',
      stocks: (map['stocks'] as num?)?.toInt() ?? 0,
      pointsValue: (map['points_value'] as num?)?.toInt() ?? 0,
      status: map['status']?.toString() ?? 'Active',
      imageUrl: map['image_url']?.toString() ?? fallbackImageUrl,
      companyIds: _parseCompanyIds(map['company_ids']),
      createdAt: map['created_at'] != null
          ? DateTime.tryParse(map['created_at'].toString())
          : null,
    );
  }

  static Future<List<RewardItem>> loadLocalRewards() async {
    if (_cachedRewards != null && _cachedRewards!.isNotEmpty) {
      return _cachedRewards!;
    }
    try {
      final cachedRows = await LocalSyncService.loadCachedRows('rewards_cache');
      if (cachedRows.isNotEmpty) {
        final list = cachedRows.map(_fromRow).toList();
        _cachedRewards = list;
        return list;
      }
    } catch (_) {}
    return const [];
  }

  static Future<void> loadRewardsSwr({
    required void Function(List<RewardItem> rewards, {required bool isFresh}) onData,
    void Function(Object error)? onError,
    bool forceRefresh = false,
  }) async {
    List<RewardItem>? current = _cachedRewards;
    if (current == null || current.isEmpty) {
      current = await loadLocalRewards();
    }
    if (current.isNotEmpty) {
      onData(current, isFresh: false);
    }

    _lastFetchTime ??= await LocalSyncService.getCacheTimestamp('rewards_cache');

    final isWithinDeduping = !forceRefresh &&
        current.isNotEmpty &&
        _lastFetchTime != null &&
        DateTime.now().difference(_lastFetchTime!) < _dedupingInterval;

    if (isWithinDeduping) {
      return;
    }

    if (_inFlightFetch != null) {
      try {
        final result = await _inFlightFetch!;
        onData(result, isFresh: true);
      } catch (e) {
        if (current.isEmpty && onError != null) onError(e);
      }
      return;
    }

    _inFlightFetch = _performRemoteFetch();
    try {
      final fresh = await _inFlightFetch!;
      _cachedRewards = fresh;
      _lastFetchTime = DateTime.now();
      await LocalSyncService.setCacheTimestamp('rewards_cache', _lastFetchTime!);
      onData(fresh, isFresh: true);
    } catch (e) {
      debugPrint('[RewardService] SWR revalidation error: $e');
      if (current.isEmpty && onError != null) onError(e);
    } finally {
      _inFlightFetch = null;
    }
  }

  static Future<List<RewardItem>> fetchRewards({bool forceRefresh = false}) async {
    if (!forceRefresh && _cachedRewards != null && _cachedRewards!.isNotEmpty) {
      if (_lastFetchTime != null && DateTime.now().difference(_lastFetchTime!) < _dedupingInterval) {
        return _cachedRewards!;
      }
    }

    if (_inFlightFetch != null) {
      return _inFlightFetch!;
    }

    _inFlightFetch = _performRemoteFetch();
    try {
      final result = await _inFlightFetch!;
      _cachedRewards = result;
      _lastFetchTime = DateTime.now();
      await LocalSyncService.setCacheTimestamp('rewards_cache', _lastFetchTime!);
      return result;
    } catch (e) {
      if (_cachedRewards != null && _cachedRewards!.isNotEmpty) {
        return _cachedRewards!;
      }
      return await loadLocalRewards();
    } finally {
      _inFlightFetch = null;
    }
  }

  static Future<List<RewardItem>> _performRemoteFetch() async {
    try {
      final response = await _client.rpc('admin_get_rewards');
      if (response is List) {
        final rows = response.whereType<Map<String, dynamic>>().toList();
        unawaited(LocalSyncService.cacheRows('rewards_cache', rows));
        return rows.map(_fromRow).toList();
      }
      return [];
    } catch (_) {
      return [];
    }
  }

  static const String rewardImagesBucket = 'reward-images';

  static Future<String?> _ensureRemoteRewardImageUrl(
    String key,
    String? rawPath,
  ) async {
    final trimmed = rawPath?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    final file = File(trimmed);
    if (!file.existsSync()) return trimmed;
    final bytes = await file.readAsBytes();
    final fileName = trimmed.split(RegExp(r'[/\\]')).last;
    final dotIdx = fileName.lastIndexOf('.');
    final ext = (dotIdx != -1 && dotIdx < fileName.length - 1)
        ? fileName.substring(dotIdx + 1).toLowerCase()
        : 'png';
    final contentType = switch (ext) {
      'png' => 'image/png',
      'webp' => 'image/webp',
      'jpg' || 'jpeg' => 'image/jpeg',
      _ => 'image/png',
    };
    final safeKey = key.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final path = 'rewards/$safeKey/${DateTime.now().millisecondsSinceEpoch}.$ext';

    await _client.storage.from(rewardImagesBucket).uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(
            upsert: true,
            contentType: contentType,
            cacheControl: '3600',
          ),
        );

    return _client.storage.from(rewardImagesBucket).getPublicUrl(path);
  }

  static Future<RewardItem?> createReward({
    required String productName,
    required int stocks,
    required int pointsValue,
    String status = 'Active',
    String? imageUrl,
    List<String> companyIds = const [],
  }) async {
    invalidateCache();
    try {
      final remoteImageUrl = await _ensureRemoteRewardImageUrl(
        productName,
        imageUrl,
      );
      final response = await _client.rpc(
        'admin_create_reward',
        params: {
          'p_product_name': productName,
          'p_stocks': stocks,
          'p_points_value': pointsValue,
          'p_status': status,
          'p_image_url': remoteImageUrl,
          'p_company_ids': companyIds,
        },
      );
      if (response is List && response.isNotEmpty) {
        final map = response.first as Map<String, dynamic>;
        return _fromRow(map, fallbackImageUrl: remoteImageUrl);
      }
      return null;
    } catch (e) {
      throw Exception('Failed to create reward: $e');
    }
  }

  static Future<RewardItem?> updateReward({
    required String id,
    required String productName,
    required int stocks,
    required int pointsValue,
    String status = 'Active',
    String? imageUrl,
    List<String>? companyIds,
  }) async {
    invalidateCache();
    try {
      final remoteImageUrl = await _ensureRemoteRewardImageUrl(id, imageUrl);
      final response = await _client.rpc(
        'admin_update_reward',
        params: {
          'p_reward_id': id,
          'p_product_name': productName,
          'p_stocks': stocks,
          'p_points_value': pointsValue,
          'p_status': status,
          'p_image_url': remoteImageUrl,
          if (companyIds != null) 'p_company_ids': companyIds,
        },
      );
      if (response is List && response.isNotEmpty) {
        final map = response.first as Map<String, dynamic>;
        return _fromRow(map, fallbackImageUrl: remoteImageUrl);
      }
      return null;
    } catch (e) {
      throw Exception('Failed to update reward: $e');
    }
  }

  static Future<bool> deleteReward(String id) async {
    invalidateCache();
    try {
      final response = await _client.rpc(
        'admin_delete_reward',
        params: {'p_reward_id': id},
      );
      return response == true;
    } catch (_) {
      return false;
    }
  }
}

class RewardRedemptionService {
  static final _client = Supabase.instance.client;
  static List<RedemptionRequestRecord>? _cachedRedemptions;
  static DateTime? _lastFetched;
  static const Duration _dedupingInterval = Duration(minutes: 5);

  static List<RedemptionRequestRecord>? get cachedRedemptions =>
      _cachedRedemptions != null
          ? List<RedemptionRequestRecord>.from(_cachedRedemptions!)
          : null;

  static bool get hasValidCache =>
      _cachedRedemptions != null &&
      _lastFetched != null &&
      DateTime.now().difference(_lastFetched!) < _dedupingInterval;

  static void invalidateCache() {
    _cachedRedemptions = null;
    _lastFetched = null;
  }

  static String _normalizeStatus(String? raw) {
    switch ((raw ?? 'pending').trim().toLowerCase()) {
      case 'approved':
        return 'Approved';
      case 'rejected':
        return 'Rejected';
      default:
        return 'Pending';
    }
  }

  static String _initialsForName(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return 'EM';
    if (parts.length == 1) {
      return parts.first.substring(0, parts.first.length >= 2 ? 2 : 1).toUpperCase();
    }
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  static String _formatRedeemedDate(String? iso) {
    if (iso == null || iso.trim().isEmpty) return '—';
    final dt = DateTime.tryParse(iso);
    if (dt == null) return iso;
    final ph = dt.toUtc().add(const Duration(hours: 8));
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final h24 = ph.hour;
    final period = h24 >= 12 ? 'PM' : 'AM';
    final h12 = h24 == 0 ? 12 : (h24 > 12 ? h24 - 12 : h24);
    final min = ph.minute.toString().padLeft(2, '0');
    return '${months[ph.month - 1]} ${ph.day}, ${ph.year} • $h12:$min $period';
  }

  static Future<List<RedemptionRequestRecord>> loadRedemptions({
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && hasValidCache) {
      return List<RedemptionRequestRecord>.from(_cachedRedemptions!);
    }
    try {
      dynamic rows;
      try {
        rows = await _client.rpc('admin_get_reward_redemptions');
      } catch (_) {
        rows = await _client
            .from('reward_redemptions')
            .select()
            .order('redeemed_at', ascending: false);
      }

      final list = <RedemptionRequestRecord>[];
      if (rows is List) {
        for (final raw in rows) {
          if (raw is! Map) continue;
          final m = Map<String, dynamic>.from(raw);
          final id = m['id']?.toString() ?? '';
          final empName = (m['employee_name']?.toString() ?? '').trim();
          final displayName = empName.isNotEmpty ? empName : 'Employee';
          final status = _normalizeStatus(m['status']?.toString());
          list.add(
            RedemptionRequestRecord(
              id: id,
              employeeName: displayName,
              department: (m['department']?.toString() ?? '').trim().isNotEmpty
                  ? m['department'].toString().trim()
                  : 'General',
              itemName: (m['reward_name']?.toString() ?? '').trim().isNotEmpty
                  ? m['reward_name'].toString().trim()
                  : 'Reward Item',
              category: (m['category']?.toString() ?? '').trim().isNotEmpty
                  ? m['category'].toString().trim()
                  : 'General',
              pointsCost: (m['points_cost'] as num?)?.toInt() ?? 0,
              dateRequested: _formatRedeemedDate(m['redeemed_at']?.toString()),
              status: status,
              notes: m['notes']?.toString() ?? '',
              avatarInitials: _initialsForName(displayName),
            ),
          );
        }
      }

      _cachedRedemptions = List<RedemptionRequestRecord>.from(list);
      _lastFetched = DateTime.now();
      return list;
    } catch (e) {
      debugPrint('Error loading reward redemptions: $e');
      if (_cachedRedemptions != null) {
        return List<RedemptionRequestRecord>.from(_cachedRedemptions!);
      }
      return [];
    }
  }

  static Future<bool> updateRedemptionStatus({
    required String id,
    required String status,
    String? notes,
  }) async {
    invalidateCache();
    RewardService.invalidateCache();
    final dbStatus = status.trim().toLowerCase();
    try {
      final res = await _client.rpc(
        'admin_update_reward_redemption_status',
        params: {
          'p_redemption_id': id,
          'p_status': dbStatus,
          'p_notes': notes,
        },
      );
      return res == true;
    } catch (e) {
      debugPrint('RPC admin_update_reward_redemption_status fallback: $e');
      try {
        await _client
            .from('reward_redemptions')
            .update({
              'status': dbStatus,
              if (notes != null) 'notes': notes,
              'reviewed_at': DateTime.now().toIso8601String(),
              'updated_at': DateTime.now().toIso8601String(),
            })
            .eq('id', id);
        return true;
      } catch (err) {
        debugPrint('Direct update reward_redemptions error: $err');
        return false;
      }
    }
  }

  static Future<bool> deleteRedemption(String id) async {
    invalidateCache();
    try {
      final res = await _client.rpc(
        'admin_delete_reward_redemption',
        params: {'p_redemption_id': id},
      );
      if (res == true) return true;
    } catch (_) {}
    try {
      await _client.from('reward_redemptions').delete().eq('id', id);
      return true;
    } catch (e) {
      debugPrint('Error deleting reward redemption: $e');
      return false;
    }
  }
}

// ==========================================
// BADGES DATABASE SERVICE (SUPABASE)
// ==========================================
class BadgesDatabaseService {
  static final _client = Supabase.instance.client;

  // ICON UTILS
  static IconData parseIcon(String iconName) {
    switch (iconName) {
      case 'emoji_events':
        return Icons.emoji_events;
      case 'rocket_launch':
        return Icons.rocket_launch;
      case 'menu_book':
        return Icons.menu_book;
      case 'workspace_premium':
        return Icons.workspace_premium;
      case 'favorite':
        return Icons.favorite;
      case 'verified':
        return Icons.verified;
      case 'lightbulb_outline':
        return Icons.lightbulb_outline;
      case 'star':
        return Icons.star;
      default:
        return Icons.stars;
    }
  }

  static String iconToString(IconData icon) {
    if (icon == Icons.emoji_events) return 'emoji_events';
    if (icon == Icons.rocket_launch) return 'rocket_launch';
    if (icon == Icons.menu_book) return 'menu_book';
    if (icon == Icons.workspace_premium) return 'workspace_premium';
    if (icon == Icons.favorite) return 'favorite';
    if (icon == Icons.verified) return 'verified';
    if (icon == Icons.lightbulb_outline) return 'lightbulb_outline';
    if (icon == Icons.star) return 'star';
    return 'star';
  }

  // COLOR UTILS
  static Color parseColor(String colorHex, Color defaultColor) {
    try {
      final hex = colorHex.replaceAll('#', '');
      if (hex.length == 6) {
        return Color(int.parse('0xFF$hex'));
      } else if (hex.length == 8) {
        return Color(int.parse('0x$hex'));
      }
    } catch (_) {}
    return defaultColor;
  }

  static String colorToHex(Color color) {
    return '#${color.toARGB32().toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}';
  }

  static List<BadgeItem>? _cachedBadges;
  static DateTime? _badgesLastFetched;
  static List<AwardedBadgeRecord>? _cachedAwardedHistory;
  static DateTime? _historyLastFetched;
  static List<BadgeAwardRequisition>? _cachedRequisitions;
  static DateTime? _requisitionsLastFetched;
  static const Duration _dedupingInterval = Duration(minutes: 5);

  static List<BadgeItem>? get cachedBadges =>
      _cachedBadges != null ? List<BadgeItem>.from(_cachedBadges!) : null;

  static List<AwardedBadgeRecord>? get cachedAwardedHistory =>
      _cachedAwardedHistory != null ? List<AwardedBadgeRecord>.from(_cachedAwardedHistory!) : null;

  static List<BadgeAwardRequisition>? get cachedRequisitions =>
      _cachedRequisitions != null ? List<BadgeAwardRequisition>.from(_cachedRequisitions!) : null;

  static bool get hasValidCache =>
      _cachedBadges != null &&
      _badgesLastFetched != null &&
      DateTime.now().difference(_badgesLastFetched!) < _dedupingInterval;

  static void invalidateCache() {
    _cachedBadges = null;
    _badgesLastFetched = null;
    _cachedAwardedHistory = null;
    _historyLastFetched = null;
    _cachedRequisitions = null;
    _requisitionsLastFetched = null;
  }

  // 1. FETCH BADGES CATALOG FROM SUPABASE
  static Future<List<BadgeItem>> loadBadges({bool forceRefresh = false}) async {
    if (!forceRefresh &&
        _cachedBadges != null &&
        _badgesLastFetched != null &&
        DateTime.now().difference(_badgesLastFetched!) < _dedupingInterval) {
      return List<BadgeItem>.from(_cachedBadges!);
    }
    try {
      final List<dynamic> response = await _client
          .from('badges')
          .select()
          .order('created_at', ascending: false);

      final list = response.map((map) {
        final m = map as Map<String, dynamic>;
        return BadgeItem(
          id: m['id']?.toString() ?? '',
          title: m['title']?.toString() ?? '',
          description: m['description']?.toString() ?? '',
          category: m['category']?.toString() ?? 'Milestones',
          iconData: parseIcon(m['icon_data']?.toString() ?? 'star'),
          customImagePath: m['custom_image_path']?.toString(),
          iconBgColor: parseColor(m['icon_bg_color']?.toString() ?? '', const Color(0xFFFEF3C7)),
          iconColor: parseColor(m['icon_color']?.toString() ?? '', const Color(0xFFD97706)),
          points: (m['points'] as num?)?.toInt() ?? 100,
          awardedCount: (m['awarded_count'] as num?)?.toInt() ?? 0,
          status: m['status']?.toString() ?? 'Active',
          createdAt: m['created_at'] != null ? DateTime.tryParse(m['created_at'].toString()) : null,
        );
      }).toList();
      _cachedBadges = List<BadgeItem>.from(list);
      _badgesLastFetched = DateTime.now();
      return list;
    } catch (e) {
      debugPrint('Error loading badges from Supabase: $e');
      if (_cachedBadges != null) return List<BadgeItem>.from(_cachedBadges!);
      return [];
    }
  }

  // 2. FETCH AWARDED HISTORY FROM SUPABASE
  static Future<List<AwardedBadgeRecord>> loadAwardedHistory({bool forceRefresh = false}) async {
    if (!forceRefresh &&
        _cachedAwardedHistory != null &&
        _historyLastFetched != null &&
        DateTime.now().difference(_historyLastFetched!) < _dedupingInterval) {
      return List<AwardedBadgeRecord>.from(_cachedAwardedHistory!);
    }
    try {
      final List<dynamic> response = await _client
          .from('awarded_badges')
          .select()
          .order('awarded_at', ascending: false);

      final list = response.map((map) {
        final m = map as Map<String, dynamic>;
        return AwardedBadgeRecord(
          id: m['id']?.toString() ?? '',
          badgeId: m['badge_id']?.toString() ?? '',
          badgeTitle: m['badge_title']?.toString() ?? '',
          badgeDescription: m['badge_description']?.toString() ?? '',
          badgeIcon: parseIcon(m['badge_icon']?.toString() ?? 'star'),
          customImagePath: m['custom_image_path']?.toString(),
          badgeIconBgColor: parseColor(m['badge_icon_bg_color']?.toString() ?? '', const Color(0xFFFEF3C7)),
          badgeIconColor: parseColor(m['badge_icon_color']?.toString() ?? '', const Color(0xFFD97706)),
          employeeId: m['employee_id']?.toString() ?? '',
          employeeName: m['employee_name']?.toString() ?? '',
          employeeDepartment: m['employee_department']?.toString() ?? 'General',
          employeeAvatarColor: parseColor(m['employee_avatar_color']?.toString() ?? '', const Color(0xFF2563EB)),
          employeePhotoUrl: m['employee_photo_url']?.toString(),
          awardedBy: m['awarded_by']?.toString() ?? 'Super Admin',
          awardedAt: DateTime.tryParse(m['awarded_at']?.toString() ?? '') ?? DateTime.now(),
          note: m['note']?.toString() ?? '',
          pointsAwarded: (m['points_awarded'] as num?)?.toInt() ?? 0,
        );
      }).toList();
      _cachedAwardedHistory = List<AwardedBadgeRecord>.from(list);
      _historyLastFetched = DateTime.now();
      return list;
    } catch (e) {
      debugPrint('Error loading awarded badges from Supabase: $e');
      if (_cachedAwardedHistory != null) return List<AwardedBadgeRecord>.from(_cachedAwardedHistory!);
      return [];
    }
  }

  static const String badgeIconsBucket = 'badge-icons';

  static Future<String> uploadBadgeIcon({
    required String badgeId,
    required Uint8List bytes,
    required String fileName,
  }) async {
    final dotIdx = fileName.lastIndexOf('.');
    final ext = (dotIdx != -1 && dotIdx < fileName.length - 1)
        ? fileName.substring(dotIdx + 1).toLowerCase()
        : 'png';
    final contentType = switch (ext) {
      'png' => 'image/png',
      'svg' => 'image/svg+xml',
      'webp' => 'image/webp',
      'jpg' || 'jpeg' => 'image/jpeg',
      _ => 'image/png',
    };
    final path =
        'badges/$badgeId/${DateTime.now().millisecondsSinceEpoch}.$ext';

    await _client.storage.from(badgeIconsBucket).uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(
            upsert: true,
            contentType: contentType,
            cacheControl: '3600',
          ),
        );

    return _client.storage.from(badgeIconsBucket).getPublicUrl(path);
  }

  static Future<String?> _ensureRemoteBadgeIconUrl(
    String id,
    String? rawPath,
  ) async {
    final trimmed = rawPath?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    final file = File(trimmed);
    if (!file.existsSync()) return trimmed;
    final bytes = await file.readAsBytes();
    final fileName = trimmed.split(RegExp(r'[/\\]')).last;
    return uploadBadgeIcon(badgeId: id, bytes: bytes, fileName: fileName);
  }

  // 3. SAVE / UPDATE BADGE TEMPLATE IN SUPABASE
  static Future<void> saveBadge(BadgeItem badge) async {
    invalidateCache();
    try {
      final remoteUrl = await _ensureRemoteBadgeIconUrl(
        badge.id,
        badge.customImagePath,
      );
      if (remoteUrl != null) {
        badge.customImagePath = remoteUrl;
      }

      final payload = {
        'id': badge.id,
        'title': badge.title,
        'description': badge.description,
        'category': badge.category,
        'icon_data': iconToString(badge.iconData),
        'custom_image_path': badge.customImagePath,
        'icon_bg_color': colorToHex(badge.iconBgColor),
        'icon_color': colorToHex(badge.iconColor),
        'points': badge.points,
        'awarded_count': badge.awardedCount,
        'status': badge.status,
      };

      await _client.from('badges').upsert(payload);
    } catch (e) {
      debugPrint('Error saving badge to Supabase: $e');
    }
  }

  // 4. SAVE AWARDED BADGE RECORD & INCREMENT BADGE COUNT
  static Future<void> saveAwardedRecord(AwardedBadgeRecord record) async {
    invalidateCache();
    try {
      final remoteIconUrl = await _ensureRemoteBadgeIconUrl(
        record.badgeId,
        record.customImagePath,
      );
      final payload = <String, dynamic>{
        'id': record.id,
        'badge_id': record.badgeId,
        'badge_title': record.badgeTitle,
        'badge_icon': iconToString(record.badgeIcon),
        'custom_image_path': remoteIconUrl ?? record.customImagePath,
        'badge_icon_bg_color': colorToHex(record.badgeIconBgColor),
        'badge_icon_color': colorToHex(record.badgeIconColor),
        'employee_id': record.employeeId,
        'employee_name': record.employeeName,
        'employee_department': record.employeeDepartment,
        'employee_avatar_color': colorToHex(record.employeeAvatarColor),
        'awarded_by': record.awardedBy,
        'awarded_at': record.awardedAt.toIso8601String(),
        'note': record.note,
        'points_awarded': record.pointsAwarded,
      };

      if (record.employeePhotoUrl != null && record.employeePhotoUrl!.isNotEmpty) {
        payload['employee_photo_url'] = record.employeePhotoUrl;
      }

      try {
        await _client.from('awarded_badges').insert(payload);
      } catch (insertErr) {
        // Fallback: If employee_photo_url column doesn't exist on remote schema yet, retry without it
        if (payload.containsKey('employee_photo_url')) {
          payload.remove('employee_photo_url');
          await _client.from('awarded_badges').insert(payload);
        } else {
          rethrow;
        }
      }

      // Increment badge awarded_count
      try {
        await _client.rpc('increment_badge_awarded_count', params: {'p_badge_id': record.badgeId});
      } catch (_) {
        final current = await _client.from('badges').select('awarded_count').eq('id', record.badgeId).maybeSingle();
        if (current != null) {
          final count = (current['awarded_count'] as num?)?.toInt() ?? 0;
          await _client.from('badges').update({'awarded_count': count + 1}).eq('id', record.badgeId);
        }
      }

      // Add badge points to employee's HYG point account & transaction log
      await _adjustEmployeePointsForBadge(
        employeeId: record.employeeId,
        pointsDelta: record.pointsAwarded,
        reason: 'Badge Awarded: ${record.badgeTitle}',
      );
    } catch (e) {
      debugPrint('Error saving awarded badge record to Supabase: $e');
    }
  }

  static Future<void> _adjustEmployeePointsForBadge({
    required String employeeId,
    required int pointsDelta,
    required String reason,
  }) async {
    final empId = employeeId.trim();
    if (empId.isEmpty || pointsDelta == 0) return;

    try {
      final existingAcc = await _client
          .from('user_hyg_point_accounts')
          .select('id, balance, user_profile_id, auth_user_id, employee_id')
          .or('employee_id.eq.$empId,user_profile_id.eq.$empId,auth_user_id.eq.$empId')
          .limit(1)
          .maybeSingle();

      if (existingAcc != null && existingAcc['id'] != null) {
        final accId = existingAcc['id'].toString();
        try {
          await _client.rpc(
            'admin_adjust_points',
            params: {
              'p_account_id': accId,
              'p_points_delta': pointsDelta,
              'p_reason': reason,
            },
          );
          return;
        } catch (_) {
          final currentBal =
              (num.tryParse(existingAcc['balance']?.toString() ?? '0') ?? 0)
                  .toInt();
          final newBalance = (currentBal + pointsDelta).clamp(0, 9999999);
          await _client
              .from('user_hyg_point_accounts')
              .update({
                'balance': newBalance,
                'updated_at': DateTime.now().toIso8601String(),
              })
              .eq('id', accId);

          await _client.from('user_hyg_point_transactions').insert({
            'account_id': accId,
            'source': pointsDelta >= 0 ? 'Badge Award' : 'Badge Revoked',
            'points': pointsDelta.abs(),
            'status': 'released',
            'note': reason,
            if (existingAcc['user_profile_id'] != null)
              'user_profile_id': existingAcc['user_profile_id'],
            if (existingAcc['auth_user_id'] != null)
              'auth_user_id': existingAcc['auth_user_id'],
            if (existingAcc['employee_id'] != null)
              'employee_id': existingAcc['employee_id'],
          });
          return;
        }
      }

      if (pointsDelta <= 0) return;

      // Create point account for employee if none exists yet
      Map<String, dynamic>? profileRow;
      try {
        profileRow = await _client
            .from('user_profiles')
            .select('id, auth_user_id')
            .eq('employee_id', empId)
            .limit(1)
            .maybeSingle();
      } catch (_) {}

      final insertData = <String, dynamic>{
        'employee_id': empId,
        'balance': pointsDelta,
        if (profileRow != null && profileRow['id'] != null)
          'user_profile_id': profileRow['id'],
        if (profileRow != null && profileRow['auth_user_id'] != null)
          'auth_user_id': profileRow['auth_user_id'],
      };

      final newAcc = await _client
          .from('user_hyg_point_accounts')
          .insert(insertData)
          .select('id, user_profile_id, auth_user_id, employee_id')
          .maybeSingle();

      if (newAcc != null && newAcc['id'] != null) {
        await _client.from('user_hyg_point_transactions').insert({
          'account_id': newAcc['id'],
          'source': 'Badge Award',
          'points': pointsDelta,
          'status': 'released',
          'note': reason,
          if (newAcc['user_profile_id'] != null)
            'user_profile_id': newAcc['user_profile_id'],
          if (newAcc['auth_user_id'] != null)
            'auth_user_id': newAcc['auth_user_id'],
          if (newAcc['employee_id'] != null)
            'employee_id': newAcc['employee_id'],
        });
      }
    } catch (e) {
      debugPrint('Error adjusting employee points for badge: $e');
    }
  }

  // 5. SAVE MULTIPLE AWARDED BADGE RECORDS (RPC / FALLBACK)
  static Future<void> saveMultipleAwardedRecords({
    required String employeeId,
    required String employeeName,
    required String employeeDepartment,
    required Color employeeAvatarColor,
    String? employeePhotoUrl,
    required String awardedBy,
    required String note,
    required List<BadgeItem> selectedBadges,
  }) async {
    invalidateCache();
    try {
      final badgeIds = selectedBadges.map((b) => b.id).toList();

      // Try RPC first
      try {
        await _client.rpc(
          'award_multiple_badges_to_employee',
          params: {
            'p_employee_id': employeeId,
            'p_employee_name': employeeName,
            'p_employee_department': employeeDepartment,
            'p_employee_avatar_color': colorToHex(employeeAvatarColor),
            'p_employee_photo_url': employeePhotoUrl,
            'p_awarded_by': awardedBy,
            'p_note': note,
            'p_badge_ids': badgeIds,
          },
        );
        for (final badge in selectedBadges) {
          await _adjustEmployeePointsForBadge(
            employeeId: employeeId,
            pointsDelta: badge.points,
            reason: 'Badge Awarded: ${badge.title}',
          );
        }
        return;
      } catch (rpcErr) {
        debugPrint('RPC award_multiple_badges_to_employee fallback: $rpcErr');
      }

      // Fallback: Individual inserts
      for (final badge in selectedBadges) {
        final record = AwardedBadgeRecord(
          id: 'awd_${DateTime.now().millisecondsSinceEpoch}_${badge.id}',
          badgeId: badge.id,
          badgeTitle: badge.title,
          badgeDescription: badge.description,
          badgeIcon: badge.iconData,
          customImagePath: badge.customImagePath,
          badgeIconBgColor: badge.iconBgColor,
          badgeIconColor: badge.iconColor,
          employeeId: employeeId,
          employeeName: employeeName,
          employeeDepartment: employeeDepartment,
          employeeAvatarColor: employeeAvatarColor,
          employeePhotoUrl: employeePhotoUrl,
          awardedBy: awardedBy,
          awardedAt: DateTime.now(),
          note: note,
          pointsAwarded: badge.points,
        );
        await saveAwardedRecord(record);
      }
    } catch (e) {
      debugPrint('Error saving multiple awarded records to Supabase: $e');
    }
  }

  // 6. DELETE BADGE TEMPLATE FROM SUPABASE
  static Future<void> deleteBadge(String badgeId) async {
    invalidateCache();
    try {
      await _client.from('badges').delete().eq('id', badgeId);
    } catch (e) {
      debugPrint('Error deleting badge from Supabase: $e');
    }
  }

  // 7. DELETE AWARDED BADGE RECORD FROM SUPABASE
  static Future<void> deleteAwardedRecord(String recordId) async {
    invalidateCache();
    try {
      final existing = await _client
          .from('awarded_badges')
          .select('employee_id, badge_title, points_awarded')
          .eq('id', recordId)
          .maybeSingle();

      await _client.from('awarded_badges').delete().eq('id', recordId);

      if (existing != null) {
        final empId = existing['employee_id']?.toString() ?? '';
        final title = existing['badge_title']?.toString() ?? 'Badge';
        final pts = (existing['points_awarded'] as num?)?.toInt() ?? 0;
        if (empId.isNotEmpty && pts > 0) {
          await _adjustEmployeePointsForBadge(
            employeeId: empId,
            pointsDelta: -pts,
            reason: 'Badge Revoked: $title',
          );
        }
      }
    } catch (e) {
      debugPrint('Error deleting awarded badge record from Supabase: $e');
    }
  }

  // 8. LOAD AWARD REQUISITIONS FROM SUPABASE
  static Future<List<BadgeAwardRequisition>> loadAwardRequisitions({
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh &&
        _cachedRequisitions != null &&
        _requisitionsLastFetched != null &&
        DateTime.now().difference(_requisitionsLastFetched!) <
            _dedupingInterval) {
      return List<BadgeAwardRequisition>.from(_cachedRequisitions!);
    }
    try {
      final List<dynamic> response = await _client
          .from('badge_award_requisitions')
          .select()
          .order('created_at', ascending: false);

      final list = response.map((map) {
        final m = map as Map<String, dynamic>;
        return BadgeAwardRequisition(
          id: m['id']?.toString() ?? '',
          badgeId: m['badge_id']?.toString(),
          badgeTitle: m['badge_title']?.toString() ?? 'Badge',
          badgeIcon: parseIcon(m['badge_icon']?.toString() ?? 'star'),
          customImagePath: m['custom_image_path']?.toString(),
          badgeIconBgColor: parseColor(
            m['badge_icon_bg_color']?.toString() ?? '',
            const Color(0xFFFEF3C7),
          ),
          badgeIconColor: parseColor(
            m['badge_icon_color']?.toString() ?? '',
            const Color(0xFFD97706),
          ),
          points: (m['points'] as num?)?.toInt() ?? 0,
          employeeId: m['employee_id']?.toString() ?? '',
          employeeName: m['employee_name']?.toString() ?? 'Employee',
          employeeDepartment:
              m['employee_department']?.toString() ?? 'General',
          employeeAvatarColor: parseColor(
            m['employee_avatar_color']?.toString() ?? '',
            const Color(0xFF2563EB),
          ),
          employeePhotoUrl: m['employee_photo_url']?.toString(),
          requestedById: m['requested_by_id']?.toString(),
          requestedByName:
              m['requested_by_name']?.toString() ?? 'Manager',
          requestedByRole: m['requested_by_role']?.toString(),
          reason: m['reason']?.toString() ?? '',
          status: m['status']?.toString() ?? 'pending',
          reviewedBy: m['reviewed_by']?.toString(),
          reviewedAt: m['reviewed_at'] != null
              ? DateTime.tryParse(m['reviewed_at'].toString())
              : null,
          reviewNote: m['review_note']?.toString(),
          createdAt: DateTime.tryParse(m['created_at']?.toString() ?? '') ??
              DateTime.now(),
        );
      }).toList();

      _cachedRequisitions = List<BadgeAwardRequisition>.from(list);
      _requisitionsLastFetched = DateTime.now();
      return list;
    } catch (e) {
      debugPrint('Error loading badge award requisitions: $e');
      if (_cachedRequisitions != null) {
        return List<BadgeAwardRequisition>.from(_cachedRequisitions!);
      }
      return [];
    }
  }

  // 9. APPROVE AWARD REQUISITION (UPDATES STATUS + AWARDS BADGE & POINTS)
  static Future<AwardedBadgeRecord> approveAwardRequisition(
    BadgeAwardRequisition req, {
    String reviewedBy = 'Super Admin',
  }) async {
    invalidateCache();
    final now = DateTime.now();
    await _client
        .from('badge_award_requisitions')
        .update({
          'status': 'approved',
          'reviewed_by': reviewedBy,
          'reviewed_at': now.toIso8601String(),
          'updated_at': now.toIso8601String(),
        })
        .eq('id', req.id);

    final record = AwardedBadgeRecord(
      id: 'awd_${now.millisecondsSinceEpoch}_${req.badgeId ?? req.id}',
      badgeId: req.badgeId ?? '',
      badgeTitle: req.badgeTitle,
      badgeIcon: req.badgeIcon,
      customImagePath: req.customImagePath,
      badgeIconBgColor: req.badgeIconBgColor,
      badgeIconColor: req.badgeIconColor,
      employeeId: req.employeeId,
      employeeName: req.employeeName,
      employeeDepartment: req.employeeDepartment,
      employeeAvatarColor: req.employeeAvatarColor,
      employeePhotoUrl: req.employeePhotoUrl,
      awardedBy: '${req.requestedByName} (Approved by $reviewedBy)',
      awardedAt: now,
      note: req.reason,
      pointsAwarded: req.points,
    );

    await saveAwardedRecord(record);
    return record;
  }

  // 10. REJECT AWARD REQUISITION
  static Future<void> rejectAwardRequisition(
    BadgeAwardRequisition req, {
    String reviewedBy = 'Super Admin',
    String? reviewNote,
  }) async {
    invalidateCache();
    final now = DateTime.now();
    await _client
        .from('badge_award_requisitions')
        .update({
          'status': 'rejected',
          'reviewed_by': reviewedBy,
          'reviewed_at': now.toIso8601String(),
          'review_note': reviewNote,
          'updated_at': now.toIso8601String(),
        })
        .eq('id', req.id);
  }
}

// ==========================================
// PORTAL TUTORIALS SERVICE
// ==========================================
class TutorialService {
  static final _client = Supabase.instance.client;
  static List<PortalTutorialItem>? _cachedTutorials;
  static DateTime? _tutorialsLastFetched;
  static const Duration _dedupingInterval = Duration(minutes: 5);

  static void invalidateCache() {
    _cachedTutorials = null;
    _tutorialsLastFetched = null;
  }

  static String extractYouTubeVideoId(String url) {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return '';

    // Direct 11-char ID
    if (RegExp(r'^[a-zA-Z0-9_-]{11}$').hasMatch(trimmed)) {
      return trimmed;
    }

    // Match full or shortened YouTube URLs, embed, shorts
    final regExp = RegExp(
      r'(?:youtube\.com\/(?:[^\/\n\s]+\/\S+\/|(?:v|e(?:mbed)?)\/|\S*?[?&]v=|(?:shorts)\/)|youtu\.be\/)([a-zA-Z0-9_-]{11})',
      caseSensitive: false,
    );
    final match = regExp.firstMatch(trimmed);
    if (match != null && match.groupCount >= 1) {
      return match.group(1)!;
    }
    return '';
  }

  static String normalizeYouTubeUrl(String url) {
    final id = extractYouTubeVideoId(url);
    if (id.isNotEmpty) {
      return 'https://www.youtube.com/watch?v=$id';
    }
    return url.trim();
  }

  static Future<List<PortalTutorialItem>> getTutorials({
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh &&
        _cachedTutorials != null &&
        _tutorialsLastFetched != null &&
        DateTime.now().difference(_tutorialsLastFetched!) < _dedupingInterval) {
      return List<PortalTutorialItem>.from(_cachedTutorials!);
    }
    try {
      final response = await _client
          .from('portal_tutorials')
          .select()
          .order('sort_order', ascending: true)
          .order('created_at', ascending: false);
      final items = (response as List)
          .map((row) => PortalTutorialItem.fromMap(row as Map<String, dynamic>))
          .toList();
      _cachedTutorials = List<PortalTutorialItem>.from(items);
      _tutorialsLastFetched = DateTime.now();
      return items;
    } catch (e) {
      final errStr = e.toString().toLowerCase();
      if (errStr.contains('portal_tutorials') ||
          errStr.contains('pgrst202') ||
          errStr.contains('pgrst205') ||
          errStr.contains('42p01') ||
          errStr.contains('schema cache')) {
        throw Exception(
          'Database setup required: The "portal_tutorials" table is not created in Supabase yet. '
          'Please execute migration 0184_create_portal_tutorials_table.sql in your Supabase SQL Editor.',
        );
      }
      debugPrint('Direct portal_tutorials select failed, trying RPC: $e');
      try {
        final rpcResponse = await _client.rpc('get_portal_tutorials');
        final items = (rpcResponse as List)
            .map((row) => PortalTutorialItem.fromMap(row as Map<String, dynamic>))
            .toList();
        _cachedTutorials = List<PortalTutorialItem>.from(items);
        _tutorialsLastFetched = DateTime.now();
        return items;
      } catch (rpcErr) {
        final rpcStr = rpcErr.toString().toLowerCase();
        if (rpcStr.contains('pgrst202') ||
            rpcStr.contains('pgrst205') ||
            rpcStr.contains('42p01') ||
            rpcStr.contains('portal_tutorials')) {
          throw Exception(
            'Database setup required: The "portal_tutorials" table is not created in Supabase yet. '
            'Please execute migration 0184_create_portal_tutorials_table.sql in your Supabase SQL Editor.',
          );
        }
        debugPrint('Error fetching tutorials: $rpcErr');
        if (_cachedTutorials != null) {
          return List<PortalTutorialItem>.from(_cachedTutorials!);
        }
        rethrow;
      }
    }
  }

  static Future<PortalTutorialItem> createTutorial({
    required String title,
    required String youtubeUrl,
    String description = '',
    int sortOrder = 0,
    bool isActive = true,
    String category = 'General',
  }) async {
    invalidateCache();
    final videoId = extractYouTubeVideoId(youtubeUrl);
    final normalizedUrl = normalizeYouTubeUrl(youtubeUrl);
    final data = {
      'title': title.trim(),
      'youtube_url': normalizedUrl,
      'video_id': videoId,
      'description': description.trim(),
      'sort_order': sortOrder,
      'is_active': isActive,
      'category': category.trim(),
    };

    try {
      final response = await _client
          .from('portal_tutorials')
          .insert(data)
          .select()
          .single();
      return PortalTutorialItem.fromMap(response);
    } catch (e) {
      debugPrint('Direct insert failed, attempting RPC: $e');
      try {
        final newId = await _client.rpc('admin_save_portal_tutorial', params: {
          'p_title': title.trim(),
          'p_youtube_url': normalizedUrl,
          'p_video_id': videoId,
          'p_description': description.trim(),
          'p_sort_order': sortOrder,
          'p_is_active': isActive,
          'p_category': category.trim(),
        });
        return PortalTutorialItem(
          id: newId?.toString() ?? '',
          title: title.trim(),
          youtubeUrl: normalizedUrl,
          videoId: videoId,
          description: description.trim(),
          sortOrder: sortOrder,
          isActive: isActive,
          category: category.trim(),
          createdAt: DateTime.now(),
        );
      } catch (rpcErr) {
        final newId = await _client.rpc('admin_save_portal_tutorial', params: {
          'p_title': title.trim(),
          'p_youtube_url': normalizedUrl,
          'p_video_id': videoId,
          'p_description': description.trim(),
          'p_sort_order': sortOrder,
          'p_is_active': isActive,
        });
        return PortalTutorialItem(
          id: newId?.toString() ?? '',
          title: title.trim(),
          youtubeUrl: normalizedUrl,
          videoId: videoId,
          description: description.trim(),
          sortOrder: sortOrder,
          isActive: isActive,
          category: category.trim(),
          createdAt: DateTime.now(),
        );
      }
    }
  }

  static Future<void> updateTutorial({
    required String id,
    required String title,
    required String youtubeUrl,
    String description = '',
    int sortOrder = 0,
    bool isActive = true,
    String category = 'General',
  }) async {
    invalidateCache();
    final videoId = extractYouTubeVideoId(youtubeUrl);
    final normalizedUrl = normalizeYouTubeUrl(youtubeUrl);
    final data = {
      'title': title.trim(),
      'youtube_url': normalizedUrl,
      'video_id': videoId,
      'description': description.trim(),
      'sort_order': sortOrder,
      'is_active': isActive,
      'category': category.trim(),
      'updated_at': DateTime.now().toIso8601String(),
    };

    try {
      await _client.from('portal_tutorials').update(data).eq('id', id);
    } catch (e) {
      debugPrint('Direct update failed, attempting RPC: $e');
      try {
        await _client.rpc('admin_save_portal_tutorial', params: {
          'p_id': id,
          'p_title': title.trim(),
          'p_youtube_url': normalizedUrl,
          'p_video_id': videoId,
          'p_description': description.trim(),
          'p_sort_order': sortOrder,
          'p_is_active': isActive,
          'p_category': category.trim(),
        });
      } catch (rpcErr) {
        await _client.rpc('admin_save_portal_tutorial', params: {
          'p_id': id,
          'p_title': title.trim(),
          'p_youtube_url': normalizedUrl,
          'p_video_id': videoId,
          'p_description': description.trim(),
          'p_sort_order': sortOrder,
          'p_is_active': isActive,
        });
      }
    }
  }

  static Future<void> deleteTutorial(String id) async {
    invalidateCache();
    try {
      await _client.from('portal_tutorials').delete().eq('id', id);
    } catch (e) {
      debugPrint('Direct delete failed, attempting RPC: $e');
      await _client.rpc('admin_delete_portal_tutorial', params: {'p_id': id});
    }
  }

  static Future<void> launchUrlInBrowser(String url) async {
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
}

// ==========================================
// PORTAL EVENTS AND ACTIVITIES SERVICE
// ==========================================
class PortalEventActivityService {
  static final _client = Supabase.instance.client;

  static List<PortalEventActivityItem>? _cachedEvents;
  static DateTime? _eventsLastFetched;
  static const Duration _dedupingInterval = Duration(minutes: 5);

  static void invalidateCache() {
    _cachedEvents = null;
    _eventsLastFetched = null;
  }

  static Future<List<PortalEventActivityItem>> getEvents({
    bool onlyActive = false,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh &&
        !onlyActive &&
        _cachedEvents != null &&
        _eventsLastFetched != null &&
        DateTime.now().difference(_eventsLastFetched!) < _dedupingInterval) {
      return List<PortalEventActivityItem>.from(_cachedEvents!);
    }
    try {
      var query = _client.from('portal_events').select();
      if (onlyActive) {
        query = query.eq('is_active', true);
      }
      final response = await query
          .order('event_date', ascending: false)
          .order('time_from', ascending: true);

      final items = (response as List)
          .map((row) => PortalEventActivityItem.fromMap(row as Map<String, dynamic>))
          .toList();
      if (!onlyActive) {
        _cachedEvents = List<PortalEventActivityItem>.from(items);
        _eventsLastFetched = DateTime.now();
      }
      return items;
    } catch (e) {
      final errStr = e.toString().toLowerCase();
      if (errStr.contains('portal_events') ||
          errStr.contains('pgrst202') ||
          errStr.contains('pgrst205') ||
          errStr.contains('42p01') ||
          errStr.contains('schema cache')) {
        throw Exception(
          'Database setup required: The "portal_events" table is not created in Supabase yet. '
          'Please execute migration 0209_create_events_and_activities_table.sql in your Supabase SQL Editor.',
        );
      }
      debugPrint('Direct portal_events select failed, trying RPC: $e');
      try {
        final rpcResponse = await _client.rpc(
          'get_portal_events',
          params: {'p_only_active': onlyActive},
        );
        final items = (rpcResponse as List)
            .map((row) => PortalEventActivityItem.fromMap(row as Map<String, dynamic>))
            .toList();
        if (!onlyActive) {
          _cachedEvents = List<PortalEventActivityItem>.from(items);
          _eventsLastFetched = DateTime.now();
        }
        return items;
      } catch (rpcErr) {
        final rpcStr = rpcErr.toString().toLowerCase();
        if (rpcStr.contains('pgrst202') ||
            rpcStr.contains('pgrst205') ||
            rpcStr.contains('42p01') ||
            rpcStr.contains('portal_events')) {
          throw Exception(
            'Database setup required: The "portal_events" table is not created in Supabase yet. '
            'Please execute migration 0209_create_events_and_activities_table.sql in your Supabase SQL Editor.',
          );
        }
        debugPrint('Error fetching portal events: $rpcErr');
        if (!onlyActive && _cachedEvents != null) {
          return List<PortalEventActivityItem>.from(_cachedEvents!);
        }
        rethrow;
      }
    }
  }

  static Future<PortalEventActivityItem> createEvent({
    required String title,
    required String type,
    String description = '',
    String location = '',
    required DateTime eventDate,
    DateTime? endDate,
    required String timeFrom,
    required String timeTo,
    required double totalHours,
    bool isActive = true,
    String createdBy = '',
    List<String> companyIds = const [],
  }) async {
    invalidateCache();
    final dateStr = eventDate.toIso8601String().split('T').first;
    final endDateStr = (endDate ?? eventDate).toIso8601String().split('T').first;

    try {
      final newId = await _client.rpc('admin_save_portal_event', params: {
        'p_title': title.trim(),
        'p_type': type.trim(),
        'p_description': description.trim(),
        'p_location': location.trim(),
        'p_event_date': dateStr,
        'p_end_date': endDateStr,
        'p_time_from': timeFrom.trim(),
        'p_time_to': timeTo.trim(),
        'p_total_hours': totalHours,
        'p_is_active': isActive,
        'p_created_by': createdBy.trim(),
        'p_company_ids': companyIds,
      });
      return PortalEventActivityItem(
        id: newId?.toString() ?? '',
        title: title.trim(),
        type: type.trim(),
        description: description.trim(),
        location: location.trim(),
        eventDate: eventDate,
        endDate: endDate ?? eventDate,
        timeFrom: timeFrom.trim(),
        timeTo: timeTo.trim(),
        totalHours: totalHours,
        isActive: isActive,
        createdBy: createdBy.trim(),
        companyIds: companyIds,
        createdAt: DateTime.now(),
      );
    } catch (e) {
      debugPrint('RPC admin_save_portal_event failed, trying direct insert: $e');
      final data = {
        'title': title.trim(),
        'type': type.trim(),
        'description': description.trim(),
        'location': location.trim(),
        'event_date': dateStr,
        'end_date': endDateStr,
        'time_from': timeFrom.trim(),
        'time_to': timeTo.trim(),
        'total_hours': totalHours,
        'is_active': isActive,
        if (createdBy.isNotEmpty) 'created_by': createdBy.trim(),
        'company_ids': companyIds,
      };
      final response = await _client
          .from('portal_events')
          .insert(data)
          .select()
          .single();
      return PortalEventActivityItem.fromMap(response);
    }
  }

  static Future<void> updateEvent({
    required String id,
    required String title,
    required String type,
    String description = '',
    String location = '',
    required DateTime eventDate,
    DateTime? endDate,
    required String timeFrom,
    required String timeTo,
    required double totalHours,
    bool isActive = true,
    List<String> companyIds = const [],
  }) async {
    invalidateCache();
    final dateStr = eventDate.toIso8601String().split('T').first;
    final endDateStr = (endDate ?? eventDate).toIso8601String().split('T').first;

    try {
      await _client.rpc('admin_save_portal_event', params: {
        'p_id': id,
        'p_title': title.trim(),
        'p_type': type.trim(),
        'p_description': description.trim(),
        'p_location': location.trim(),
        'p_event_date': dateStr,
        'p_end_date': endDateStr,
        'p_time_from': timeFrom.trim(),
        'p_time_to': timeTo.trim(),
        'p_total_hours': totalHours,
        'p_is_active': isActive,
        'p_company_ids': companyIds,
      });
    } catch (e) {
      debugPrint('RPC admin_save_portal_event failed, trying direct update: $e');
      final data = {
        'title': title.trim(),
        'type': type.trim(),
        'description': description.trim(),
        'location': location.trim(),
        'event_date': dateStr,
        'end_date': endDateStr,
        'time_from': timeFrom.trim(),
        'time_to': timeTo.trim(),
        'total_hours': totalHours,
        'is_active': isActive,
        'company_ids': companyIds,
        'updated_at': DateTime.now().toIso8601String(),
      };
      await _client.from('portal_events').update(data).eq('id', id);
    }
  }

  static Future<void> toggleActive(String id, bool newStatus) async {
    invalidateCache();
    try {
      await _client
          .from('portal_events')
          .update({'is_active': newStatus, 'updated_at': DateTime.now().toIso8601String()})
          .eq('id', id);
    } catch (e) {
      debugPrint('Direct toggle failed: $e');
      rethrow;
    }
  }

  static Future<void> deleteEvent(String id) async {
    invalidateCache();
    try {
      await _client.from('portal_events').delete().eq('id', id);
    } catch (e) {
      debugPrint('Direct delete failed, attempting RPC: $e');
      await _client.rpc('admin_delete_portal_event', params: {'p_id': id});
    }
  }
}

// =============================================================================
// AUDIT TRAIL & SYSTEM ACTIVITY LOG SERVICE
// =============================================================================

class AuditTrailService {
  static final _client = Supabase.instance.client;

  static Future<({List<AuditLogRecord> records, int totalCount})> fetchAuditLogs({
    String? search,
    String? action,
    String? entityType,
    DateTime? startDate,
    DateTime? endDate,
    int limit = 50,
    int offset = 0,
  }) async {
    try {
      final params = <String, dynamic>{
        'p_limit': limit,
        'p_offset': offset,
      };
      if (search != null && search.trim().isNotEmpty) {
        params['p_search'] = search.trim();
      }
      if (action != null && action.isNotEmpty && action != 'all') {
        params['p_action'] = action;
      }
      if (entityType != null && entityType.isNotEmpty && entityType != 'all') {
        params['p_entity_type'] = entityType;
      }
      if (startDate != null) {
        params['p_start_date'] = startDate.toUtc().toIso8601String();
      }
      if (endDate != null) {
        params['p_end_date'] = endDate.toUtc().toIso8601String();
      }

      final response = await _client.rpc(
        'admin_get_audit_logs',
        params: params,
      );

      final List list = response is List ? response : [];
      final records = <AuditLogRecord>[];
      int totalCount = 0;

      for (final item in list) {
        if (item is Map) {
          final map = Map<String, dynamic>.from(item);
          records.add(AuditLogRecord.fromMap(map));
          if (totalCount == 0 && map.containsKey('total_count')) {
            totalCount = (map['total_count'] as num?)?.toInt() ?? 0;
          }
        }
      }

      if (totalCount == 0 && records.isNotEmpty) {
        totalCount = records.length;
      }

      return (records: records, totalCount: totalCount);
    } catch (e) {
      debugPrint('AuditTrailService.fetchAuditLogs rpc error: $e, falling back to direct query');
      return _fetchAuditLogsFallback(
        search: search,
        action: action,
        entityType: entityType,
        startDate: startDate,
        endDate: endDate,
        limit: limit,
        offset: offset,
      );
    }
  }

  static Future<({List<AuditLogRecord> records, int totalCount})> _fetchAuditLogsFallback({
    String? search,
    String? action,
    String? entityType,
    DateTime? startDate,
    DateTime? endDate,
    int limit = 50,
    int offset = 0,
  }) async {
    try {
      var query = _client.from('audit_logs').select('*');

      if (action != null && action.isNotEmpty && action != 'all') {
        query = query.eq('action', action);
      }
      if (entityType != null && entityType.isNotEmpty && entityType != 'all') {
        query = query.eq('entity_type', entityType);
      }
      if (startDate != null) {
        query = query.gte('created_at', startDate.toUtc().toIso8601String());
      }
      if (endDate != null) {
        query = query.lte('created_at', endDate.toUtc().toIso8601String());
      }

      final response = await query
          .order('created_at', ascending: false)
          .range(offset, offset + limit - 1);
      final List list = response is List ? response : [];
      final records = <AuditLogRecord>[];

      for (final item in list) {
        if (item is Map) {
          records.add(AuditLogRecord.fromMap(Map<String, dynamic>.from(item)));
        }
      }

      return (records: records, totalCount: records.length);
    } catch (e) {
      debugPrint('AuditTrailService._fetchAuditLogsFallback error: $e');
      return (records: <AuditLogRecord>[], totalCount: 0);
    }
  }

  static Future<AuditStats> fetchAuditStats() async {
    try {
      final response = await _client.rpc('admin_get_audit_stats');
      if (response is Map) {
        return AuditStats.fromMap(Map<String, dynamic>.from(response));
      }
    } catch (e) {
      debugPrint('AuditTrailService.fetchAuditStats rpc error: $e');
    }

    try {
      final res = await _client.from('audit_logs').select('id');
      final count = (res as List).length;
      return AuditStats(
        totalLogs: count,
        passwordResets: 0,
        userUpdates: 0,
        todayActions: 0,
      );
    } catch (_) {
      return const AuditStats(
        totalLogs: 0,
        passwordResets: 0,
        userUpdates: 0,
        todayActions: 0,
      );
    }
  }
}

// ==========================================
// TRAININGS DATABASE SERVICE (SUPABASE & IN-MEMORY CACHE)
// ==========================================
class TrainingsDatabaseService {
  static final _client = Supabase.instance.client;

  static List<TrainingItem>? _cachedTrainings;
  static DateTime? _trainingsLastFetched;
  static const Duration _dedupingInterval = Duration(minutes: 3);

  static List<TrainingItem>? get cachedTrainings =>
      _cachedTrainings != null ? List<TrainingItem>.from(_cachedTrainings!) : null;

  static bool get hasValidCache =>
      _cachedTrainings != null &&
      _trainingsLastFetched != null &&
      DateTime.now().difference(_trainingsLastFetched!) < _dedupingInterval;

  static void invalidateCache() {
    _cachedTrainings = null;
    _trainingsLastFetched = null;
  }

  // Load trainings with fallback to local state if Supabase table is not yet initialized
  static Future<List<TrainingItem>> loadTrainings({bool forceRefresh = false}) async {
    if (!forceRefresh &&
        _cachedTrainings != null &&
        _trainingsLastFetched != null &&
        DateTime.now().difference(_trainingsLastFetched!) < _dedupingInterval) {
      return List<TrainingItem>.from(_cachedTrainings!);
    }

    try {
      final List<dynamic> response = await _client
          .from('trainings')
          .select()
          .order('training_date', ascending: true);

      final list = response.map((map) {
        return TrainingItem.fromMap(map as Map<String, dynamic>);
      }).toList();

      _cachedTrainings = List<TrainingItem>.from(list);
      _trainingsLastFetched = DateTime.now();
      return list;
    } catch (e) {
      debugPrint('Error loading trainings from Supabase (using memory fallback): $e');
      if (_cachedTrainings != null) {
        return List<TrainingItem>.from(_cachedTrainings!);
      }
      _cachedTrainings = _getInitialTrainings();
      _trainingsLastFetched = DateTime.now();
      return List<TrainingItem>.from(_cachedTrainings!);
    }
  }

  // Save or update training
  static Future<void> saveTraining(TrainingItem item) async {
    invalidateCache();
    _cachedTrainings ??= [];
    final idx = _cachedTrainings!.indexWhere((t) => t.id == item.id);
    if (idx >= 0) {
      _cachedTrainings![idx] = item;
    } else {
      _cachedTrainings!.insert(0, item);
    }

    try {
      await _client.from('trainings').upsert(item.toMap());
    } catch (e) {
      debugPrint('Error upserting training into Supabase: $e');
    }
  }

  // Delete training
  static Future<void> deleteTraining(String id) async {
    invalidateCache();
    _cachedTrainings?.removeWhere((t) => t.id == id);
    try {
      await _client.from('trainings').delete().eq('id', id);
    } catch (e) {
      debugPrint('Error deleting training from Supabase: $e');
    }
  }

  // Conclude training and optionally award badges
  static Future<void> concludeTraining(TrainingItem item, {bool awardBadges = true}) async {
    final updated = item.copyWith(status: 'Concluded');
    if (awardBadges && item.hasBadge && !item.isBadgesAwarded && item.attendees.isNotEmpty) {
      final now = DateTime.now();
      for (final attendee in item.attendees) {
        final record = AwardedBadgeRecord(
          id: 'awd_${now.millisecondsSinceEpoch}_${attendee.id.hashCode}_${item.badgeId.hashCode}',
          badgeId: item.badgeId ?? '',
          badgeTitle: item.badgeTitle ?? 'Training Certification',
          badgeDescription: 'Completed training: ${item.title}',
          badgeIcon: item.badgeIcon ?? Icons.verified,
          customImagePath: null,
          badgeIconBgColor: item.badgeIconBgColor ?? const Color(0xFFFEF3C7),
          badgeIconColor: item.badgeIconColor ?? const Color(0xFFD97706),
          employeeId: attendee.id,
          employeeName: attendee.name,
          employeeDepartment: attendee.department,
          employeeAvatarColor: attendee.avatarColor,
          employeePhotoUrl: attendee.photoUrl,
          awardedBy: 'Training System',
          awardedAt: now,
          note: 'Completed "${item.title}" training on ${item.formattedDate}',
          pointsAwarded: item.badgePoints,
        );
        await BadgesDatabaseService.saveAwardedRecord(record);
      }
      if (item.badgeId != null && item.badgeId!.isNotEmpty) {
        try {
          await _client.rpc('increment_badge_awarded_count', params: {'p_badge_id': item.badgeId!});
        } catch (_) {}
      }
      await saveTraining(updated.copyWith(isBadgesAwarded: true));
    } else {
      await saveTraining(updated);
    }
  }

  // Reopen training back to Upcoming
  static Future<void> reopenTraining(TrainingItem item) async {
    final updated = item.copyWith(status: 'Upcoming');
    await saveTraining(updated);
  }

  static List<TrainingItem> _getInitialTrainings() {
    final now = DateTime.now();
    return [
      TrainingItem(
        id: 'trn_demo_1',
        title: 'Customer Service & Hospitality Excellence',
        description: 'Comprehensive service standards training covering guest interaction, conflict resolution, and hospitality etiquette.',
        trainingDate: now.add(const Duration(days: 4)),
        startTime: '09:00 AM',
        endTime: '12:00 PM',
        location: 'HQ Training Room 2 & Online Stream',
        trainer: 'Maria Garcia (Training Lead)',
        badgeId: 'bdg_customer_excellence',
        badgeTitle: 'Customer Delight Champion',
        badgeIcon: Icons.star,
        badgeIconBgColor: const Color(0xFFFEF3C7),
        badgeIconColor: const Color(0xFFD97706),
        badgePoints: 150,
        status: 'Upcoming',
        isBadgesAwarded: false,
        createdBy: 'Super Admin',
        attendees: [
          TrainingAttendee(
            id: 'emp_1',
            name: 'Juan Dela Cruz',
            department: 'Operations',
            position: 'Service Crew',
            avatarColor: const Color(0xFF2563EB),
          ),
          TrainingAttendee(
            id: 'emp_2',
            name: 'Maria Santos',
            department: 'Retail',
            position: 'Cashier',
            avatarColor: const Color(0xFF059669),
          ),
          TrainingAttendee(
            id: 'emp_3',
            name: 'Angelo Reyes',
            department: 'Customer Support',
            position: 'Associate',
            avatarColor: const Color(0xFF7C3AED),
          ),
        ],
      ),
      TrainingItem(
        id: 'trn_demo_2',
        title: 'Food Safety, Sanitation & HACCP Standards',
        description: 'Mandatory quarterly food hygiene compliance, temperature logs, sanitation checklists, and handling procedures.',
        trainingDate: now.add(const Duration(days: 9)),
        startTime: '01:30 PM',
        endTime: '04:30 PM',
        location: 'Central Commissary Auditorium',
        trainer: 'Chef Roberto Gomez',
        badgeId: 'bdg_safety_first',
        badgeTitle: 'Food Safety Pro',
        badgeIcon: Icons.verified,
        badgeIconBgColor: const Color(0xFFDCFCE7),
        badgeIconColor: const Color(0xFF16A34A),
        badgePoints: 120,
        status: 'Upcoming',
        isBadgesAwarded: false,
        createdBy: 'Super Admin',
        attendees: [
          TrainingAttendee(
            id: 'emp_4',
            name: 'Carlos Mendoza',
            department: 'Kitchen',
            position: 'Line Cook',
            avatarColor: const Color(0xFFEA580C),
          ),
          TrainingAttendee(
            id: 'emp_5',
            name: 'Patricia Lim',
            department: 'Kitchen',
            position: 'Kitchen Supervisor',
            avatarColor: const Color(0xFFDB2777),
          ),
        ],
      ),
      TrainingItem(
        id: 'trn_demo_3',
        title: 'New Store Opening Readiness & POS Operations',
        description: 'Point-of-Sale terminal checkout drills, cash handling reconciliations, and store launch protocols.',
        trainingDate: now.subtract(const Duration(days: 5)),
        startTime: '10:00 AM',
        endTime: '01:00 PM',
        location: 'Branch Store - BGC',
        trainer: 'Karen Diaz (Ops Manager)',
        badgeId: 'bdg_pos_master',
        badgeTitle: 'Point-of-Sale Master',
        badgeIcon: Icons.workspace_premium,
        badgeIconBgColor: const Color(0xFFEDE9FE),
        badgeIconColor: const Color(0xFF7C3AED),
        badgePoints: 200,
        status: 'Concluded',
        isBadgesAwarded: true,
        createdBy: 'Super Admin',
        attendees: [
          TrainingAttendee(
            id: 'emp_1',
            name: 'Juan Dela Cruz',
            department: 'Operations',
            position: 'Service Crew',
            avatarColor: const Color(0xFF2563EB),
          ),
          TrainingAttendee(
            id: 'emp_6',
            name: 'Elena Ramos',
            department: 'Retail',
            position: 'Store Supervisor',
            avatarColor: const Color(0xFF0D9488),
          ),
        ],
      ),
    ];
  }
}

class PerksAccessRecord {
  const PerksAccessRecord({
    required this.employeeId,
    required this.employeeCode,
    required this.employeeName,
    required this.departmentName,
    required this.positionName,
    required this.companyName,
    required this.isBlocked,
    required this.reason,
    this.blockedBy,
    this.blockedAt,
    this.updatedAt,
  });

  final String employeeId;
  final String employeeCode;
  final String employeeName;
  final String departmentName;
  final String positionName;
  final String companyName;
  final bool isBlocked;
  final String reason;
  final String? blockedBy;
  final DateTime? blockedAt;
  final DateTime? updatedAt;

  PerksAccessRecord copyWith({
    bool? isBlocked,
    String? reason,
    String? blockedBy,
    DateTime? blockedAt,
    DateTime? updatedAt,
  }) {
    return PerksAccessRecord(
      employeeId: employeeId,
      employeeCode: employeeCode,
      employeeName: employeeName,
      departmentName: departmentName,
      positionName: positionName,
      companyName: companyName,
      isBlocked: isBlocked ?? this.isBlocked,
      reason: reason ?? this.reason,
      blockedBy: blockedBy ?? this.blockedBy,
      blockedAt: blockedAt ?? this.blockedAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

class PerkReopenWindow {
  const PerkReopenWindow({
    required this.start,
    required this.end,
  });

  final String start; // YYYY-MM-DD
  final String end;   // YYYY-MM-DD

  factory PerkReopenWindow.fromMap(Map<String, dynamic> map) {
    return PerkReopenWindow(
      start: (map['start']?.toString() ?? '').trim(),
      end: (map['end']?.toString() ?? '').trim(),
    );
  }

  Map<String, dynamic> toJson() => {
        'start': start,
        'end': end,
      };

  bool containsYmd(String ymd) =>
      start.isNotEmpty && end.isNotEmpty && ymd.compareTo(start) >= 0 && ymd.compareTo(end) <= 0;

  String formatLabel() {
    final s = DateTime.tryParse(start);
    final e = DateTime.tryParse(end);
    if (s == null || e == null) return '$start – $end';
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final sm = months[s.month - 1];
    final em = months[e.month - 1];
    if (s.year == e.year && s.month == e.month && s.day == e.day) {
      return '$sm ${s.day}, ${s.year}';
    }
    if (s.year == e.year && s.month == e.month) {
      return '$sm ${s.day}–${e.day}, ${s.year}';
    }
    if (s.year == e.year) {
      return '$sm ${s.day} – $em ${e.day}, ${s.year}';
    }
    return '$sm ${s.day}, ${s.year} – $em ${e.day}, ${e.year}';
  }
}

class PerkServiceSettings {
  const PerkServiceSettings({
    required this.isSuspended,
    required this.reopenWindows,
    this.updatedBy,
    this.updatedAt,
  });

  final bool isSuspended;
  final List<PerkReopenWindow> reopenWindows;
  final String? updatedBy;
  final DateTime? updatedAt;

  bool isLiftedForYmd(String ymd) {
    if (!isSuspended) return true;
    return reopenWindows.any((w) => w.containsYmd(ymd));
  }

  String formatWindowsSummary() {
    if (reopenWindows.isEmpty) return '';
    final labels = reopenWindows.map((w) => w.formatLabel()).toList(growable: false);
    if (labels.length == 1) return labels.first;
    if (labels.length == 2) return '${labels[0]} and ${labels[1]}';
    return '${labels.sublist(0, labels.length - 1).join(', ')}, and ${labels.last}';
  }

  PerkServiceSettings copyWith({
    bool? isSuspended,
    List<PerkReopenWindow>? reopenWindows,
    String? updatedBy,
    DateTime? updatedAt,
  }) {
    return PerkServiceSettings(
      isSuspended: isSuspended ?? this.isSuspended,
      reopenWindows: reopenWindows ?? this.reopenWindows,
      updatedBy: updatedBy ?? this.updatedBy,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

class PerksAccessService {
  static final _client = Supabase.instance.client;
  static const String defaultBannerMessage =
      'Product Charging and Discount is currently on hold. You are temporarily suspended from applying perks due to observed abuse of privilege.';

  static List<PerksAccessRecord>? _cachedRecords;
  static PerkServiceSettings? _cachedServiceSettings;
  static DateTime? _lastFetched;
  static const Duration _dedupingInterval = Duration(minutes: 2);

  static bool get hasValidCache =>
      _cachedRecords != null &&
      _lastFetched != null &&
      DateTime.now().difference(_lastFetched!) < _dedupingInterval;

  static List<PerksAccessRecord>? get cachedRecords =>
      _cachedRecords != null ? List<PerksAccessRecord>.from(_cachedRecords!) : null;

  static PerkServiceSettings? get cachedServiceSettings => _cachedServiceSettings;

  static void invalidateCache() {
    _cachedRecords = null;
    _cachedServiceSettings = null;
    _lastFetched = null;
  }

  static PerkServiceSettings _serviceSettingsFromMap(Map<String, dynamic> map) {
    final rawWindows = map['reopen_windows'];
    final windows = <PerkReopenWindow>[];
    if (rawWindows is List) {
      for (final item in rawWindows) {
        if (item is Map) {
          final parsed = PerkReopenWindow.fromMap(Map<String, dynamic>.from(item));
          if (parsed.start.isNotEmpty && parsed.end.isNotEmpty) {
            windows.add(parsed);
          }
        }
      }
    }
    windows.sort((a, b) => a.start.compareTo(b.start));
    return PerkServiceSettings(
      isSuspended: map['is_suspended'] == true,
      reopenWindows: windows,
      updatedBy: map['updated_by']?.toString(),
      updatedAt: map['updated_at'] != null
          ? DateTime.tryParse(map['updated_at'].toString())
          : null,
    );
  }

  static Future<PerkServiceSettings> loadServiceSettings({
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && _cachedServiceSettings != null) {
      return _cachedServiceSettings!;
    }
    final response = await _client.rpc('get_perk_service_settings');
    Map<String, dynamic>? row;
    if (response is List && response.isNotEmpty && response.first is Map) {
      row = Map<String, dynamic>.from(response.first as Map);
    } else if (response is Map) {
      row = Map<String, dynamic>.from(response);
    }
    final settings = row != null
        ? _serviceSettingsFromMap(row)
        : const PerkServiceSettings(isSuspended: false, reopenWindows: []);
    _cachedServiceSettings = settings;
    return settings;
  }

  static Future<PerkServiceSettings> updateServiceSettings({
    required bool isSuspended,
    required List<PerkReopenWindow> reopenWindows,
    String? performedBy,
  }) async {
    final sorted = List<PerkReopenWindow>.from(reopenWindows)
      ..sort((a, b) => a.start.compareTo(b.start));
    final response = await _client.rpc(
      'admin_update_perk_service_settings',
      params: {
        'p_is_suspended': isSuspended,
        'p_reopen_windows': sorted.map((w) => w.toJson()).toList(),
        'p_performed_by': performedBy,
      },
    );
    Map<String, dynamic>? row;
    if (response is List && response.isNotEmpty && response.first is Map) {
      row = Map<String, dynamic>.from(response.first as Map);
    } else if (response is Map) {
      row = Map<String, dynamic>.from(response);
    }
    final updated = row != null
        ? _serviceSettingsFromMap(row)
        : PerkServiceSettings(
            isSuspended: isSuspended,
            reopenWindows: sorted,
            updatedBy: performedBy,
            updatedAt: DateTime.now(),
          );
    _cachedServiceSettings = updated;
    return updated;
  }

  static PerksAccessRecord _fromMap(Map<String, dynamic> map) {
    return PerksAccessRecord(
      employeeId: map['employee_id']?.toString() ?? '',
      employeeCode: map['employee_code']?.toString() ?? '',
      employeeName: map['employee_name']?.toString() ?? 'Employee',
      departmentName: map['department_name']?.toString() ?? 'General',
      positionName: map['position_name']?.toString() ?? 'Staff',
      companyName: map['company_name']?.toString() ?? 'Goldilocks',
      isBlocked: map['is_blocked'] == true,
      reason: (map['reason']?.toString() ?? '').trim().isNotEmpty
          ? map['reason'].toString().trim()
          : defaultBannerMessage,
      blockedBy: map['blocked_by']?.toString(),
      blockedAt: map['blocked_at'] != null
          ? DateTime.tryParse(map['blocked_at'].toString())
          : null,
      updatedAt: map['updated_at'] != null
          ? DateTime.tryParse(map['updated_at'].toString())
          : null,
    );
  }

  static Future<List<PerksAccessRecord>> loadEmployees({
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && hasValidCache) {
      return List<PerksAccessRecord>.from(_cachedRecords!);
    }

    final response = await _client.rpc('admin_get_perks_access_employees');
    final list = <PerksAccessRecord>[];
    if (response is List) {
      for (final raw in response) {
        if (raw is Map) {
          list.add(_fromMap(Map<String, dynamic>.from(raw)));
        }
      }
    }
    _cachedRecords = List<PerksAccessRecord>.from(list);
    _lastFetched = DateTime.now();
    return list;
  }

  static Future<void> setEmployeeBlocked({
    required String employeeId,
    required bool isBlocked,
    String? reason,
    String? performedBy,
  }) async {
    invalidateCache();
    await _client.rpc(
      'admin_set_employee_perk_block',
      params: {
        'p_employee_id': employeeId,
        'p_is_blocked': isBlocked,
        'p_reason': (reason ?? '').trim().isNotEmpty
            ? reason!.trim()
            : defaultBannerMessage,
        'p_performed_by': performedBy,
      },
    );
  }
}



