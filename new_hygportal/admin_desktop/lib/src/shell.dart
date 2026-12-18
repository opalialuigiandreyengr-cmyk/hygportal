part of '../main.dart';

class AdminShell extends StatefulWidget {
  const AdminShell({required this.session, required this.onSignOut, super.key});

  final AdminLoginSession session;
  final VoidCallback onSignOut;

  @override
  State<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends State<AdminShell> with WidgetsBindingObserver {
  static const Duration _directoryAutoRefreshInterval = Duration(minutes: 5);
  static const Duration _networkRequestTimeout = Duration(seconds: 15);
  late HrSection _activeSection;
  var _allRequests = <AdminRequestItem>[];
  String? _requestsError;
  bool _isLoadingRequests = false;
  var _employees = <EmployeePreview>[];
  var _companies = <CompanyPreview>[];
  var _departments = <DepartmentPreview>[];
  var _stores = <StorePreview>[];
  var _clusters = <ClusterPreview>[];
  var _areas = <AreaPreview>[];
  var _authorityCandidates = <AuthorityCandidatePreview>[];
  var _storeRouteScopes = <StoreRouteScopePreview>[];
  var _adminPositionLevels = <AdminPositionAuthorityPreview>[];
  var _departmentLadders = <DepartmentLadderPreview>[];
  Map<String, List<DepartmentLadderPreview>> _companyDepartmentLadders = {};
  var _positions = <PositionPreview>[];
  var _departmentPositionCatalog = <DepartmentPositionCatalogPreview>[];
  var _positionCatalog = <AdminPositionCatalogPreview>[];
  var _registeredUsers = <RegisteredUserPreview>[];
  String? _employeeError;
  String? _companyError;
  String? _departmentError;
  String? _storeError;
  String? _clusterError;
  String? _areaError;
  String? _adminWorkflowError;
  String? _positionError;
  String? _usersError;
  bool _isLoadingEmployees = false;
  bool _isExportingEmployees = false;
  bool _isLoadingCompanies = false;
  bool _isLoadingDepartments = false;
  bool _isLoadingStores = false;
  bool _isLoadingClusters = false;
  bool _isLoadingAreas = false;
  bool _isLoadingAdminWorkflow = false;
  bool _isLoadingPositions = false;
  bool _isLoadingUsers = false;
  bool _isLoadingRewards = false;
  final _rewardsSearchController = TextEditingController();
  final _pointsSearchController = TextEditingController();
  final List<RewardItem> _rewardsList = [];
  List<InventoryProductItem> _storeInventoryProducts = [];
  String _selectedRewardCategory = 'All Categories';
  String _selectedRewardCompanyTabKey = 'all';
  Timer? _directoryRefreshTimer;
  StreamSubscription<void>? _connectionRestoredSubscription;
  final LayerLink _notificationsLayerLink = LayerLink();
  OverlayEntry? _notificationsOverlayEntry;
  bool _isNotificationsOpen = false;
  int _requestsInitialTab = 0;

  void _onUnreadNotifsChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AdminNotificationsService.initialize();
    AdminNotificationsService.unreadCountNotifier.addListener(_onUnreadNotifsChanged);
    final canAccessRequests = widget.session.isSuperAdmin ||
        widget.session.isAdmin ||
        widget.session.isHr;
    _activeSection = canAccessRequests
        ? HrSection.dashboard
        : HrSection.employees;
    if (canAccessRequests) {
      if (widget.session.isSuperAdmin || widget.session.isAdmin) {
        _loadAllRequests();
      }
      _loadEmployees(silent: true);
      _loadUsers(silent: true);
      _loadStores();
      _loadDepartments();
    } else {
      _loadEmployees();
    }
    if (!widget.session.isAdmin) {
      _loadRewards();
    }
    _connectionRestoredSubscription = LocalSyncService.onConnectionRestored
        .listen((_) => _refreshActiveSection());
    _directoryRefreshTimer = Timer.periodic(_directoryAutoRefreshInterval, (_) {
      if (!mounted) {
        return;
      }
      if (_activeSection == HrSection.employees && !_isLoadingEmployees) {
        unawaited(_loadEmployees(silent: true));
      } else if (_activeSection == HrSection.users && !_isLoadingUsers) {
        unawaited(_loadUsers(silent: true));
      }
    });
  }

  @override
  void dispose() {
    _rewardsSearchController.dispose();
    _pointsSearchController.dispose();
    AdminNotificationsService.unreadCountNotifier.removeListener(_onUnreadNotifsChanged);
    _closeNotificationsPopover();
    WidgetsBinding.instance.removeObserver(this);
    _directoryRefreshTimer?.cancel();
    unawaited(_connectionRestoredSubscription?.cancel());
    super.dispose();
  }

  Future<T> _withNetworkTimeout<T>(Future<T> operation) {
    return operation.timeout(
      _networkRequestTimeout,
      onTimeout: () => throw TimeoutException(
        'The server did not respond. Check your internet connection; this page will refresh automatically when it returns.',
      ),
    );
  }

  void _refreshActiveSection() {
    if (!mounted) return;
    switch (_activeSection) {
      case HrSection.dashboard:
        unawaited(_loadAllRequests(forceRefresh: true));
        unawaited(_loadEmployees(silent: true, forceRefresh: true));
        unawaited(_loadUsers(silent: true, forceRefresh: true));
        unawaited(_loadStores(forceRefresh: true));
        unawaited(_loadDepartments(forceRefresh: true));
      case HrSection.requests:
        unawaited(_loadAllRequests(forceRefresh: true));
      case HrSection.employees:
        unawaited(_loadEmployees(silent: true, forceRefresh: true));
      case HrSection.companies:
        unawaited(_loadCompanies(forceRefresh: true));
      case HrSection.departments:
        unawaited(_loadDepartments(forceRefresh: true));
      case HrSection.positions:
        unawaited(_loadPositions(forceRefresh: true));
      case HrSection.users:
        unawaited(_loadUsers(silent: true, forceRefresh: true));
      case HrSection.stores:
        unawaited(_loadStores(forceRefresh: true));
      case HrSection.clusters:
        unawaited(_loadClusters(forceRefresh: true));
        unawaited(_loadAreas(forceRefresh: true));
      case HrSection.approvalRoutes:
      case HrSection.authorityLevels:
      case HrSection.approverAssignments:
        unawaited(_loadAdminWorkflow(forceRefresh: true));
      case HrSection.rewards:
        unawaited(_loadRewards(forceRefresh: true));
      case HrSection.pointsManagement:
      case HrSection.redemptionRequests:
      case HrSection.badges:
      case HrSection.trainings:
      case HrSection.rewardsReports:
      case HrSection.perksAccess:
      case HrSection.eventsAndActivities:
      case HrSection.auditTrail:
        break;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        mounted &&
        (_activeSection == HrSection.employees ||
            _activeSection == HrSection.users)) {
      if (_activeSection == HrSection.employees) {
        unawaited(_loadEmployees(silent: true));
      } else {
        unawaited(_loadUsers(silent: true));
      }
    }
  }

  Future<void> _loadAllRequests({bool forceRefresh = false}) async {
    setState(() {
      if (_allRequests.isEmpty) {
        _isLoadingRequests = true;
      }
      _requestsError = null;
    });
    try {
      await AdminRequestsService.loadRequestsSwr(
        forceRefresh: forceRefresh,
        onData: (items, {required bool isFresh}) {
          if (!mounted) return;
          setState(() {
            _allRequests = items;
            _isLoadingRequests = false;
          });
        },
        onError: (error) {
          if (!mounted) return;
          if (_allRequests.isEmpty) {
            setState(() {
              _requestsError = error.toString().replaceFirst('Exception: ', '');
              _isLoadingRequests = false;
            });
          }
        },
      );
    } catch (error) {
      if (!mounted) return;
      if (_allRequests.isEmpty) {
        setState(() {
          _requestsError = error.toString().replaceFirst('Exception: ', '');
          _isLoadingRequests = false;
        });
      }
    }
  }

  Future<void> _loadEmployees({
    bool silent = false,
    bool forceRefresh = false,
  }) async {
    setState(() {
      if (!silent && _employees.isEmpty) {
        _isLoadingEmployees = true;
      }
      _employeeError = null;
    });

    try {
      await EmployeeDirectoryService.loadEmployeesSwr(
        forceRefresh: forceRefresh,
        onData: (employees, {required bool isFresh}) {
          if (!mounted) return;
          setState(() {
            _employees = employees;
            _isLoadingEmployees = false;
          });
        },
        onError: (error) {
          if (!mounted) return;
          if (_employees.isEmpty) {
            setState(() {
              _employeeError = error.toString().replaceFirst('Exception: ', '');
              _isLoadingEmployees = false;
            });
          }
        },
      );
    } catch (error) {
      if (!mounted) return;
      if (_employees.isEmpty) {
        setState(() {
          _employeeError = error.toString().replaceFirst('Exception: ', '');
          _isLoadingEmployees = false;
        });
      }
    }
  }

  Future<void> _loadCompanies({bool forceRefresh = false}) async {
    setState(() {
      if (_companies.isEmpty) {
        _isLoadingCompanies = true;
      }
      _companyError = null;
    });

    try {
      await CompanyDirectoryService.loadCompaniesSwr(
        forceRefresh: forceRefresh,
        onData: (companies, {required bool isFresh}) {
          if (!mounted) return;
          setState(() {
            _companies = companies;
            _isLoadingCompanies = false;
          });
        },
        onError: (error) {
          if (!mounted) return;
          if (_companies.isEmpty) {
            setState(() {
              _companyError = error.toString().replaceFirst('Exception: ', '');
              _isLoadingCompanies = false;
            });
          }
        },
      );
    } catch (error) {
      if (!mounted) return;
      if (_companies.isEmpty) {
        setState(() {
          _companyError = error.toString().replaceFirst('Exception: ', '');
          _isLoadingCompanies = false;
        });
      }
    }
  }

  Future<void> _loadDepartments({bool forceRefresh = false}) async {
    setState(() {
      if (_departments.isEmpty) {
        _isLoadingDepartments = true;
      }
      _departmentError = null;
    });

    try {
      await DepartmentDirectoryService.loadDepartmentsSwr(
        forceRefresh: forceRefresh,
        onData: (departments, {required bool isFresh}) {
          if (!mounted) return;
          setState(() {
            _departments = departments;
            _isLoadingDepartments = false;
          });
        },
        onError: (error) {
          if (!mounted) return;
          if (_departments.isEmpty) {
            setState(() {
              _departmentError = error.toString().replaceFirst('Exception: ', '');
              _isLoadingDepartments = false;
            });
          }
        },
      );
      if (_departmentPositionCatalog.isEmpty || _positionCatalog.isEmpty || forceRefresh) {
        final results = await _withNetworkTimeout(Future.wait([
          DepartmentPositionCatalogService.loadDepartmentPositionCatalog(),
          DepartmentPositionCatalogService.loadPositionCatalog(),
        ]));
        if (!mounted) return;
        setState(() {
          _departmentPositionCatalog =
              results[0] as List<DepartmentPositionCatalogPreview>;
          _positionCatalog = results[1] as List<AdminPositionCatalogPreview>;
        });
      }
    } catch (error) {
      if (!mounted) return;
      if (_departments.isEmpty) {
        setState(() {
          _departmentError = error.toString().replaceFirst('Exception: ', '');
          _isLoadingDepartments = false;
        });
      }
    }
  }

  Future<void> _loadPositions({bool forceRefresh = false}) async {
    setState(() {
      if (_positions.isEmpty) {
        _isLoadingPositions = true;
      }
      _positionError = null;
    });

    try {
      await PositionDirectoryService.loadPositionsSwr(
        forceRefresh: forceRefresh,
        onData: (positions, {required bool isFresh}) {
          if (!mounted) return;
          setState(() {
            _positions = positions;
            _isLoadingPositions = false;
          });
        },
        onError: (error) {
          if (!mounted) return;
          if (_positions.isEmpty) {
            setState(() {
              _positionError = error.toString().replaceFirst('Exception: ', '');
              _isLoadingPositions = false;
            });
          }
        },
      );
    } catch (error) {
      if (!mounted) return;
      if (_positions.isEmpty) {
        setState(() {
          _positionError = error.toString().replaceFirst('Exception: ', '');
          _isLoadingPositions = false;
        });
      }
    }
  }

  Future<void> _loadUsers({bool silent = false, bool forceRefresh = false}) async {
    setState(() {
      if (!silent && _registeredUsers.isEmpty) {
        _isLoadingUsers = true;
      }
      _usersError = null;
    });

    try {
      if (_companies.isEmpty && !_isLoadingCompanies) {
        unawaited(_loadCompanies());
      }
      if (_employees.isEmpty && !_isLoadingEmployees) {
        unawaited(_loadEmployees(silent: silent));
      }
      await RegisteredUsersService.loadUsersSwr(
        forceRefresh: forceRefresh,
        onData: (users, {required bool isFresh}) {
          if (!mounted) return;
          setState(() {
            _registeredUsers = users;
            _isLoadingUsers = false;
          });
        },
        onError: (error) {
          if (!mounted) return;
          if (_registeredUsers.isEmpty) {
            setState(() {
              _usersError = error.toString().replaceFirst('Exception: ', '');
              _isLoadingUsers = false;
            });
          }
        },
      );
    } catch (error) {
      if (!mounted) return;
      if (_registeredUsers.isEmpty) {
        setState(() {
          _usersError = error.toString().replaceFirst('Exception: ', '');
          _isLoadingUsers = false;
        });
      }
    }
  }

  Future<void> _setUserBan(RegisteredUserPreview user, bool isBanned) async {
    try {
      await RegisteredUsersService.setUserBan(
        userProfileId: user.userProfileId,
        isBanned: isBanned,
      );
      await _loadUsers();
      _showDepartmentMessage(
        isBanned ? 'User banned successfully.' : 'User unbanned successfully.',
      );
    } catch (error) {
      _showDepartmentMessage(
        error.toString().replaceFirst('Exception: ', ''),
        isError: true,
      );
    }
  }

  Future<void> _setUserRole(
    RegisteredUserPreview user,
    String appRole, {
    List<String>? companyIds,
  }) async {
    try {
      await RegisteredUsersService.setUserRole(
        userProfileId: user.userProfileId,
        appRole: appRole,
        companyIds: companyIds,
      );
      await _loadUsers();
      _showDepartmentMessage('User role updated successfully.');
    } catch (error) {
      _showDepartmentMessage(
        error.toString().replaceFirst('Exception: ', ''),
        isError: true,
      );
    }
  }

  Future<void> _resetUserPassword(
    RegisteredUserPreview user,
    String newPassword,
  ) async {
    try {
      await RegisteredUsersService.resetUserPassword(
        userProfileId: user.userProfileId,
        newPassword: newPassword,
      );
      await _loadUsers();
      _showDepartmentMessage('User password updated successfully.');
    } catch (error) {
      _showDepartmentMessage(
        error.toString().replaceFirst('Exception: ', ''),
        isError: true,
      );
    }
  }

  Future<void> _setUserLeaveCredits(
    RegisteredUserPreview user,
    double amount, [
    LeaveCreditMode mode = LeaveCreditMode.set,
  ]) async {
    try {
      switch (mode) {
        case LeaveCreditMode.set:
          if (amount < 0) {
            await RegisteredUsersService.deductLeaveCredits(
              userProfileId: user.userProfileId,
              deductDays: -amount,
            );
            _showDepartmentMessage('Leave credits deducted successfully.');
          } else {
            await RegisteredUsersService.setLeaveCredits(
              userProfileId: user.userProfileId,
              annualCreditDays: amount,
            );
            _showDepartmentMessage('Leave credits updated successfully.');
          }
          break;
        case LeaveCreditMode.deduct:
          await RegisteredUsersService.deductLeaveCredits(
            userProfileId: user.userProfileId,
            deductDays: amount,
          );
          _showDepartmentMessage('Leave credits deducted successfully.');
          break;
        case LeaveCreditMode.reimburse:
          await RegisteredUsersService.reimburseLeaveCredits(
            userProfileId: user.userProfileId,
            reimburseDays: amount,
          );
          _showDepartmentMessage('Leave credits reimbursed successfully.');
          break;
      }
      await _loadUsers();
    } catch (error) {
      _showDepartmentMessage(
        error.toString().replaceFirst('Exception: ', ''),
        isError: true,
      );
    }
  }

  Future<void> _setUserOffsetBalance(
    RegisteredUserPreview user,
    double amount, [
    OffsetBalanceMode mode = OffsetBalanceMode.set,
    String? reason,
  ]) async {
    try {
      switch (mode) {
        case OffsetBalanceMode.set:
          await RegisteredUsersService.setOffsetBalance(
            userProfileId: user.userProfileId,
            balanceHours: amount,
            reason: reason,
          );
          _showDepartmentMessage('Offset balance updated successfully.');
          break;
        case OffsetBalanceMode.add:
          await RegisteredUsersService.addOffsetBalance(
            userProfileId: user.userProfileId,
            addHours: amount,
            reason: reason,
          );
          _showDepartmentMessage('Offset balance added successfully.');
          break;
        case OffsetBalanceMode.deduct:
          await RegisteredUsersService.deductOffsetBalance(
            userProfileId: user.userProfileId,
            deductHours: amount,
            reason: reason,
          );
          _showDepartmentMessage('Offset balance deducted successfully.');
          break;
      }
      await _loadUsers();
    } catch (error) {
      _showDepartmentMessage(
        error.toString().replaceFirst('Exception: ', ''),
        isError: true,
      );
    }
  }

  Future<void> _deleteUser(RegisteredUserPreview user) async {
    try {
      await RegisteredUsersService.deleteUser(
        userProfileId: user.userProfileId,
      );
      await _loadUsers();
      _showDepartmentMessage('User deleted successfully.');
    } catch (error) {
      _showDepartmentMessage(
        error.toString().replaceFirst('Exception: ', ''),
        isError: true,
      );
    }
  }

  Future<void> _createUnlinkedUser(AddUserRequest request) async {
    try {
      await RegisteredUsersService.createUnlinkedUser(
        username: request.username,
        email: request.email,
        password: request.password,
        appRole: request.appRole,
        employeeId: request.employeeId,
        companyIds: request.companyIds,
      );
      await _loadUsers();
      _showDepartmentMessage('User created successfully.');
    } catch (error) {
      _showDepartmentMessage(
        error.toString().replaceFirst('Exception: ', ''),
        isError: true,
      );
    }
  }

  Future<void> _assignDepartmentPosition(
    DepartmentPreview department,
    AdminPositionCatalogPreview position,
  ) async {
    try {
      await DepartmentPositionCatalogService.assignDepartmentPosition(
        departmentId: department.id,
        positionId: position.positionId,
      );
      if (!mounted) return;
      final authorityLevel = _adminPositionLevels
          .where((item) => item.positionId == position.positionId)
          .map((item) => item.authorityLevel)
          .whereType<int>()
          .firstOrNull;
      setState(() {
        final exists = _departmentPositionCatalog.any(
          (item) =>
              item.departmentId == department.id &&
              item.positionId == position.positionId,
        );
        if (!exists) {
          _departmentPositionCatalog =
              [
                ..._departmentPositionCatalog,
                DepartmentPositionCatalogPreview(
                  departmentId: department.id,
                  departmentName: department.name,
                  positionId: position.positionId,
                  positionName: position.positionName,
                  authorityLevel: authorityLevel,
                  employeeCount: 0,
                ),
              ]..sort((a, b) {
                final departmentCompare = a.departmentName.compareTo(
                  b.departmentName,
                );
                if (departmentCompare != 0) return departmentCompare;
                return (a.positionName ?? '').compareTo(b.positionName ?? '');
              });
        }
      });
      unawaited(_loadAdminWorkflow());
      _showDepartmentMessage('Position assigned successfully.');
    } catch (error) {
      _showDepartmentMessage(
        error.toString().replaceFirst('Exception: ', ''),
        isError: true,
      );
    }
  }

  Future<void> _removeDepartmentPosition(
    DepartmentPreview department,
    AdminPositionCatalogPreview position,
  ) async {
    try {
      await DepartmentPositionCatalogService.removeDepartmentPosition(
        departmentId: department.id,
        positionId: position.positionId,
      );
      if (!mounted) return;
      setState(() {
        _departmentPositionCatalog = _departmentPositionCatalog
            .where(
              (item) =>
                  item.departmentId != department.id ||
                  item.positionId != position.positionId,
            )
            .toList();
      });
      unawaited(_loadAdminWorkflow());
      _showDepartmentMessage('Position removed successfully.');
    } catch (error) {
      _showDepartmentMessage(
        error.toString().replaceFirst('Exception: ', ''),
        isError: true,
      );
    }
  }

  Future<void> _loadStores({bool forceRefresh = false}) async {
    setState(() {
      if (_stores.isEmpty) {
        _isLoadingStores = true;
      }
      _storeError = null;
    });
    try {
      await StoreDirectoryService.loadStoresSwr(
        forceRefresh: forceRefresh,
        onData: (stores, {required bool isFresh}) {
          if (!mounted) return;
          setState(() {
            _stores = stores;
            _isLoadingStores = false;
          });
        },
        onError: (error) {
          if (!mounted) return;
          if (_stores.isEmpty) {
            setState(() {
              _storeError = error.toString().replaceFirst('Exception: ', '');
              _isLoadingStores = false;
            });
          }
        },
      );
    } catch (error) {
      if (!mounted) return;
      if (_stores.isEmpty) {
        setState(() {
          _storeError = error.toString().replaceFirst('Exception: ', '');
          _isLoadingStores = false;
        });
      }
    }
  }

  Future<void> _loadClusters({bool forceRefresh = false}) async {
    setState(() {
      if (_clusters.isEmpty) {
        _isLoadingClusters = true;
      }
      _clusterError = null;
    });
    try {
      await ClusterDirectoryService.loadClustersSwr(
        forceRefresh: forceRefresh,
        onData: (clusters, {required bool isFresh}) {
          if (!mounted) return;
          setState(() {
            _clusters = clusters;
            _isLoadingClusters = false;
          });
        },
        onError: (error) {
          if (!mounted) return;
          if (_clusters.isEmpty) {
            setState(() {
              _clusterError = error.toString().replaceFirst('Exception: ', '');
              _isLoadingClusters = false;
            });
          }
        },
      );
    } catch (error) {
      if (!mounted) return;
      if (_clusters.isEmpty) {
        setState(() {
          _clusterError = error.toString().replaceFirst('Exception: ', '');
          _isLoadingClusters = false;
        });
      }
    }
  }

  Future<void> _loadAreas({bool forceRefresh = false}) async {
    setState(() {
      if (_areas.isEmpty) {
        _isLoadingAreas = true;
      }
      _areaError = null;
    });
    try {
      await AreaDirectoryService.loadAreasSwr(
        forceRefresh: forceRefresh,
        onData: (areas, {required bool isFresh}) {
          if (!mounted) return;
          setState(() {
            _areas = areas;
            _isLoadingAreas = false;
          });
        },
        onError: (error) {
          if (!mounted) return;
          if (_areas.isEmpty) {
            setState(() {
              _areaError = error.toString().replaceFirst('Exception: ', '');
              _isLoadingAreas = false;
            });
          }
        },
      );
    } catch (error) {
      if (!mounted) return;
      if (_areas.isEmpty) {
        setState(() {
          _areaError = error.toString().replaceFirst('Exception: ', '');
          _isLoadingAreas = false;
        });
      }
    }
  }

  static bool _isStandaloneBrandCompany(String name) {
    final lower = name.trim().toLowerCase();
    return lower.contains('du99') ||
        lower.contains('7-eleven') ||
        lower.contains('7 eleven') ||
        lower.contains('chatime') ||
        lower.contains('icebergs') ||
        lower.contains('taters') ||
        lower.contains('savore');
  }

  List<CompanyPreview> get _standaloneBrandCompanies => _companies
      .where((c) => _isStandaloneBrandCompany(c.name))
      .toList();

  Future<void> _loadAdminWorkflow({bool forceRefresh = false}) async {
    setState(() {
      _isLoadingAdminWorkflow =
          _authorityCandidates.isEmpty &&
          _adminPositionLevels.isEmpty &&
          _departmentLadders.isEmpty;
      _adminWorkflowError = null;
    });
    try {
      if (_companies.isEmpty) {
        try {
          _companies = await CompanyDirectoryService.loadCompanies();
        } catch (_) {}
      }
      final brandCompanies = _standaloneBrandCompanies;
      final results = await _withNetworkTimeout(Future.wait([
        AdminWorkflowService.loadAuthorityCandidates(forceRefresh: forceRefresh),
        AdminWorkflowService.loadStoreRouteScopes(forceRefresh: forceRefresh),
        AdminWorkflowService.loadPositionAuthorityLevels(forceRefresh: forceRefresh),
        AdminWorkflowService.loadDepartmentApprovalLadders(forceRefresh: forceRefresh),
        DepartmentPositionCatalogService.loadDepartmentPositionCatalog(),
        ClusterDirectoryService.loadClusters(forceRefresh: forceRefresh),
        AreaDirectoryService.loadAreas(forceRefresh: forceRefresh),
        ...brandCompanies.map(
          (company) => AdminWorkflowService.loadDepartmentApprovalLadders(
            forceRefresh: forceRefresh,
            companyId: company.id,
          ),
        ),
      ]));
      final candidates = results[0] as List<AuthorityCandidatePreview>;
      final storeRouteScopes =
          results[1] as List<StoreRouteScopePreview>;
      final positions = results[2] as List<AdminPositionAuthorityPreview>;
      final ladders = results[3] as List<DepartmentLadderPreview>;
      final departmentPositions =
          results[4] as List<DepartmentPositionCatalogPreview>;
      final clusters = results[5] as List<ClusterPreview>;
      final areas = results[6] as List<AreaPreview>;
      final brandLaddersMap = <String, List<DepartmentLadderPreview>>{};
      for (int i = 0; i < brandCompanies.length; i++) {
        brandLaddersMap[brandCompanies[i].id] =
            results[7 + i] as List<DepartmentLadderPreview>;
      }
      if (!mounted) return;
      setState(() {
        _authorityCandidates = candidates;
        _storeRouteScopes = storeRouteScopes;
        _adminPositionLevels = positions;
        _departmentLadders = ladders;
        _companyDepartmentLadders = brandLaddersMap;
        _departmentPositionCatalog = departmentPositions;
        _clusters = clusters;
        _areas = areas;
        _isLoadingAdminWorkflow = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _adminWorkflowError = error.toString().replaceFirst('Exception: ', '');
        _isLoadingAdminWorkflow = false;
      });
    }
  }

  void _selectSection(HrSection section) {
    if (widget.session.isAdmin &&
        {
          HrSection.companies,
          HrSection.approvalRoutes,
          HrSection.authorityLevels,
          HrSection.approverAssignments,
          HrSection.departments,
          HrSection.positions,
          HrSection.clusters,
          HrSection.stores,
          HrSection.rewards,
          HrSection.pointsManagement,
          HrSection.redemptionRequests,
          HrSection.badges,
          HrSection.trainings,
          HrSection.rewardsReports,
          HrSection.perksAccess,
          HrSection.eventsAndActivities,
          HrSection.auditTrail,
        }.contains(section)) {
      section = HrSection.dashboard;
    } else if (!widget.session.isSuperAdmin &&
        !widget.session.isAdmin &&
        {
          HrSection.requests,
          HrSection.companies,
          HrSection.approvalRoutes,
          HrSection.authorityLevels,
          HrSection.approverAssignments,
          HrSection.users,
          HrSection.departments,
          HrSection.auditTrail,
        }.contains(section)) {
      section = HrSection.dashboard;
    }

    setState(() => _activeSection = section);
    if (section == HrSection.dashboard) {
      if (_allRequests.isEmpty) unawaited(_loadAllRequests());
      if (_employees.isEmpty) unawaited(_loadEmployees(silent: true));
      if (_registeredUsers.isEmpty) unawaited(_loadUsers(silent: true));
      if (_stores.isEmpty) unawaited(_loadStores());
      if (_departments.isEmpty) unawaited(_loadDepartments());
    }
    if (section == HrSection.requests) {
      unawaited(_loadAllRequests());
      if (_stores.isEmpty) unawaited(_loadStores());
    }
    if (section == HrSection.employees) {
      unawaited(_loadEmployees(silent: true));
    }
    if (section == HrSection.users) {
      unawaited(_loadUsers(silent: true));
    }
    if ({
          HrSection.approverAssignments,
          HrSection.authorityLevels,
          HrSection.approvalRoutes,
        }.contains(section)) {
      unawaited(_loadAdminWorkflow());
      if (_stores.isEmpty) unawaited(_loadStores());
    }
    if (section == HrSection.companies ||
        section == HrSection.eventsAndActivities) {
      if (_companies.isEmpty) unawaited(_loadCompanies());
    }
    if (section == HrSection.departments) {
      unawaited(_loadDepartments());
    }
    if (section == HrSection.positions) {
      unawaited(_loadPositions());
    }
    if (section == HrSection.stores) {
      unawaited(_loadStores());
    }
    if (section == HrSection.clusters) {
      unawaited(_loadClusters());
      unawaited(_loadAreas());
    }
    if (section == HrSection.rewards) {
      unawaited(_loadRewards());
    }
  }

  Future<void> _openAddEmployeeModal() async {
    final created = await _openEmployeeProfileModal(
      const AddEmployeeProfileModal(),
    );
    if (created == true) {
      await _loadEmployees(forceRefresh: true);
      _showDepartmentMessage('Employee created successfully.');
    }
  }

  Future<void> _exportEmployeesExcel() async {
    if (_isExportingEmployees) return;
    if (_employees.isEmpty) {
      if (_isLoadingEmployees) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Employee records are loading. Please wait...'),
            duration: Duration(seconds: 2),
          ),
        );
        return;
      }
      await _loadEmployees();
      if (_employees.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No employees found to export.'),
            duration: Duration(seconds: 2),
          ),
        );
        return;
      }
    }

    setState(() => _isExportingEmployees = true);
    try {
      await EmployeeExportService.exportToExcel(
        context: context,
        employees: _employees,
      );
    } finally {
      if (mounted) {
        setState(() => _isExportingEmployees = false);
      }
    }
  }

  Future<void> _openEditEmployeeModal(EmployeePreview employee) async {
    final updated = await _openEmployeeProfileModal(
      AddEmployeeProfileModal(
        employee: employee,
        readOnly: widget.session.isAdmin,
      ),
    );
    if (updated == true) {
      await _loadEmployees(forceRefresh: true);
      _showDepartmentMessage('Employee updated successfully.');
    }
  }

  Future<void> _confirmDeleteEmployee(EmployeePreview employee) async {
    final mode = await showDialog<EmployeeDeleteMode>(
      context: context,
      barrierDismissible: false,
      builder: (context) => EmployeeDeleteDialog(employee: employee),
    );

    if (mode == null) {
      return;
    }

    try {
      await EmployeeDirectoryService.deleteEmployee(
        id: employee.id,
        mode: mode,
      );
      await _loadEmployees(forceRefresh: true);
      _showDepartmentMessage(
        mode == EmployeeDeleteMode.soft
            ? 'Employee set to inactive successfully.'
            : 'Employee and related data deleted permanently.',
      );
    } catch (error) {
      if (!mounted) return;
      final message = error.toString().replaceFirst('Exception: ', '');
      if (message.contains('Employee profile was not found')) {
        await EmployeeDirectoryService.purgeCachedEmployee(employee.id);
        await _loadEmployees(forceRefresh: true);
        _showDepartmentMessage(
          'Employee was already deleted from the database and has now been removed from your local table.',
        );
        return;
      }
      _showDepartmentMessage(
        message.contains('hr_delete_employee') || message.contains('PGRST202')
            ? 'Employee delete function is missing. Apply migration 0069_hr_employee_delete.sql, then retry.'
            : message,
        isError: true,
      );
    }
  }

  Future<bool?> _openEmployeeProfileModal(Widget modal) {
    return Navigator.of(context).push<bool>(
      PageRouteBuilder<bool>(
        fullscreenDialog: true,
        opaque: true,
        pageBuilder: (context, animation, secondaryAnimation) => modal,
        transitionDuration: const Duration(milliseconds: 220),
        reverseTransitionDuration: const Duration(milliseconds: 170),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          final curvedAnimation = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
            reverseCurve: Curves.easeInCubic,
          );

          return FadeTransition(
            opacity: curvedAnimation,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, 0.015),
                end: Offset.zero,
              ).animate(curvedAnimation),
              child: child,
            ),
          );
        },
      ),
    );
  }

  Future<void> _openAddCompanyModal() async {
    final created = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => const CompanyDialog(),
    );

    if (created == true) {
      await Future<void>.delayed(const Duration(milliseconds: 300));
      await _loadCompanies(forceRefresh: true);
      _showDepartmentMessage('Company created successfully.');
    }
  }

  Future<void> _openEditCompanyModal(CompanyPreview company) async {
    final updated = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => CompanyDialog(company: company),
    );

    if (updated == true) {
      await Future<void>.delayed(const Duration(milliseconds: 300));
      await _loadCompanies(forceRefresh: true);
      _showDepartmentMessage('Company updated successfully.');
    }
  }

  Future<void> _confirmDeleteCompany(CompanyPreview company) async {
    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => CompanyDeleteDialog(company: company),
    );

    if (confirmed != true) {
      return;
    }

    try {
      await CompanyDirectoryService.deleteCompany(company.id);
      if (mounted) {
        setState(() {
          _companies = _companies.where((c) => c.id != company.id).toList();
        });
      }
      await _loadCompanies(forceRefresh: true);
      _showDepartmentMessage('Company deleted successfully.');
    } catch (error) {
      if (!mounted) return;
      _showDepartmentMessage(_companyErrorMessage(error), isError: true);
    }
  }

  Future<void> _openAddDepartmentModal() async {
    final created = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => const AddDepartmentDialog(),
    );

    if (created == true) {
      await _loadDepartments();
      _showDepartmentMessage('Department created successfully.');
    }
  }

  Future<void> _openAddPositionModal() async {
    final created = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => const AddPositionDialog(),
    );

    if (created == true) {
      await _loadPositions();
      _showDepartmentMessage('Position created successfully.');
    }
  }

  Future<void> _openAddStoreModal() async {
    final created = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => const AddStoreDialog(),
    );
    if (created == true) {
      await _loadStores();
      _showDepartmentMessage('Store created successfully.');
    }
  }

  Future<void> _openAddRewardModal([RewardItem? reward]) async {
    if (_companies.isEmpty) {
      await _loadCompanies();
    }
    if (!mounted) return;
    final tabs = buildSuperAdminRewardTabs(_companies);
    final activeTab = tabs.firstWhere(
      (t) => t.key == _selectedRewardCompanyTabKey,
      orElse: () => tabs.first,
    );
    final initialCompanyIds = widget.session.isSuperAdmin &&
            activeTab.key != 'all'
        ? activeTab.companyIds
        : const <String>[];

    final result = await showDialog<RewardItem>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AddRewardDialog(
        reward: reward,
        session: widget.session,
        companies: _companies,
        initialCompanyIds: initialCompanyIds,
      ),
    );
    if (result != null) {
      setState(() {
        final index = _rewardsList.indexWhere((r) => r.id == result.id);
        if (index >= 0) {
          _rewardsList[index] = result;
          _showDepartmentMessage('Reward updated successfully.');
        } else {
          _rewardsList.add(result);
          _showDepartmentMessage('Reward created successfully.');
        }
      });
    }
  }

  Future<void> _openAddPointsModal({PointsMemberRecord? record, bool isDeduct = false}) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => GrantPointsDialog(
        record: record,
        isDeduct: isDeduct,
        onSaved: (addedPoints, reason) async {
          if (record == null) return;
          final client = Supabase.instance.client;
          final newBalance = (record.pointsBalance + addedPoints).clamp(0, 9999999);
          try {
            await client.rpc('admin_adjust_points', params: {
              'p_account_id': record.id,
              'p_points_delta': addedPoints,
              'p_reason': reason,
            });
          } catch (_) {
            try {
              if (record.id.length > 10 && record.id.contains('-')) {
                await client
                    .from('user_hyg_point_accounts')
                    .update({
                      'balance': newBalance,
                      'updated_at': DateTime.now().toIso8601String(),
                    })
                    .eq('id', record.id);
              } else {
                final insertData = <String, dynamic>{'balance': newBalance};
                if (record.employeeId.isNotEmpty) insertData['employee_id'] = record.employeeId;
                if (record.userProfileId.isNotEmpty) insertData['user_profile_id'] = record.userProfileId;
                if (record.authUserId.isNotEmpty) insertData['auth_user_id'] = record.authUserId;

                final newAcc = await client.from('user_hyg_point_accounts').insert(insertData).select('id').maybeSingle();
                if (newAcc != null && newAcc['id'] != null) record.id = newAcc['id'].toString();
              }

              try {
                await client.from('user_hyg_point_transactions').insert({
                  'account_id': record.id,
                  'source': addedPoints >= 0 ? 'Admin Award' : 'Admin Deduction',
                  'points': addedPoints,
                  'status': 'released',
                  'note': reason,
                  if (record.userProfileId.isNotEmpty) 'user_profile_id': record.userProfileId,
                  if (record.authUserId.isNotEmpty) 'auth_user_id': record.authUserId,
                  if (record.employeeId.isNotEmpty) 'employee_id': record.employeeId,
                });
              } catch (_) {}
            } catch (_) {}
          }
          record.pointsBalance = newBalance;
        },
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> _openAwardAllPointsModal() async {
    var emps = _employees;
    if (emps.isEmpty) {
      try {
        emps = await EmployeeDirectoryService.loadEmployees();
        if (mounted) {
          setState(() {
            _employees = emps;
          });
        }
      } catch (_) {}
    }

    if (!mounted) return;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AwardAllPointsDialog(
        employeeCount: emps.length,
        onConfirmed: (pts, reason) async {
          final client = Supabase.instance.client;
          try {
            await client.rpc('admin_bulk_award_points', params: {
              'p_points_delta': pts,
              'p_reason': reason,
            });
          } catch (_) {
            for (final emp in emps) {
              try {
                final accResponse = await client
                    .from('user_hyg_point_accounts')
                    .select('id, balance')
                    .eq('employee_id', emp.id)
                    .maybeSingle();

                final curBal = accResponse != null && accResponse['balance'] != null
                    ? (num.tryParse(accResponse['balance'].toString()) ?? 0).toInt()
                    : 0;
                final newBal = curBal + pts;

                String? accId = accResponse != null ? accResponse['id']?.toString() : null;

                if (accId != null && accId.isNotEmpty) {
                  await client
                      .from('user_hyg_point_accounts')
                      .update({
                        'balance': newBal,
                        'updated_at': DateTime.now().toIso8601String(),
                      })
                      .eq('id', accId);
                } else {
                  await client
                      .from('user_hyg_point_accounts')
                      .insert({
                        'employee_id': emp.id,
                        'balance': newBal,
                      });
                }
              } catch (_) {}
            }

            // Insert single summary transaction row for the bulk award action
            try {
              await client.from('user_hyg_point_transactions').insert({
                'source': 'Bulk HR Award',
                'points': pts,
                'status': 'released',
                'note': '$reason (${emps.length} Accounts)',
              });
            } catch (_) {}
          }
        },
      ),
    );
    setState(() {});
  }

  Future<void> _loadRewards({bool forceRefresh = false}) async {
    setState(() => _isLoadingRewards = true);
    if (_companies.isEmpty) {
      unawaited(_loadCompanies());
    }
    try {
      await RewardService.loadRewardsSwr(
        forceRefresh: forceRefresh,
        onData: (list, {required bool isFresh}) {
          if (!mounted) return;
          setState(() {
            _rewardsList.clear();
            _rewardsList.addAll(list);
            if (isFresh) _isLoadingRewards = false;
          });
        },
      );
      if (_storeInventoryProducts.isEmpty || forceRefresh) {
        final inventory = await InventoryProductsService.fetchStoreInventory();
        if (!mounted) return;
        setState(() {
          _storeInventoryProducts = inventory;
        });
      }
    } catch (_) {
      final list = await RewardService.fetchRewards(forceRefresh: forceRefresh);
      if (!mounted) return;
      setState(() {
        _rewardsList.clear();
        _rewardsList.addAll(list);
      });
    } finally {
      if (mounted) setState(() => _isLoadingRewards = false);
    }
  }

  Future<void> _toggleRewardStatus(RewardItem item) async {
    final nextStatus = item.status == 'Active' ? 'Inactive' : 'Active';
    try {
      final updated = await RewardService.updateReward(
        id: item.id,
        productName: item.productName,
        stocks: item.stocks,
        pointsValue: item.pointsValue,
        status: nextStatus,
        imageUrl: item.imageUrl,
      );
      if (!mounted) return;
      setState(() {
        final idx = _rewardsList.indexWhere((r) => r.id == item.id);
        if (idx != -1) {
          _rewardsList[idx] = updated ??
              RewardItem(
                id: item.id,
                productName: item.productName,
                stocks: item.stocks,
                pointsValue: item.pointsValue,
                status: nextStatus,
                imageUrl: item.imageUrl,
                createdAt: item.createdAt,
              );
        }
      });
      _showDepartmentMessage(
        nextStatus == 'Active' ? 'Reward activated.' : 'Reward deactivated.',
      );
    } catch (error) {
      if (!mounted) return;
      _showDepartmentMessage(
        error.toString().replaceFirst('Exception: ', ''),
        isError: true,
      );
    }
  }

  void _confirmDeleteReward(RewardItem item) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Reward'),
        content: Text('Are you sure you want to delete "${item.productName}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              Navigator.of(context).pop();
              await RewardService.deleteReward(item.id);
              if (!mounted) return;
              setState(() {
                _rewardsList.removeWhere((r) => r.id == item.id);
              });
              _showDepartmentMessage('Reward deleted.');
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  Future<void> _openAddClusterModal() async {
    final created = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => const AddClusterDialog(),
    );
    if (created == true) {
      await _loadClusters();
      await _loadAreas();
      await _loadStores();
      _showDepartmentMessage('Cluster created successfully.');
    }
  }

  Future<void> _openAddAreaModal() async {
    final created = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => const AddAreaDialog(),
    );
    if (created == true) {
      await _loadAreas();
      await _loadClusters();
      await _loadStores();
      _showDepartmentMessage('Area created successfully.');
    }
  }

  Future<void> _openEditClusterModal(ClusterPreview cluster) async {
    final updated = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AddClusterDialog(cluster: cluster),
    );
    if (updated == true) {
      await _loadClusters();
      await _loadAreas();
      await _loadStores();
      _showDepartmentMessage('Cluster updated successfully.');
    }
  }

  Future<void> _openEditAreaModal(AreaPreview area) async {
    final updated = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AddAreaDialog(area: area),
    );
    if (updated == true) {
      await _loadAreas();
      await _loadClusters();
      await _loadStores();
      _showDepartmentMessage('Area updated successfully.');
    }
  }

  Future<void> _confirmDeleteCluster(ClusterPreview cluster) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete cluster?'),
        content: Text(
          'Delete "${cluster.name}"? Clusters referenced by stores or approvals cannot be deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete Cluster'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ClusterDirectoryService.deleteCluster(cluster.id);
      await _loadClusters();
      await _loadAreas();
      await _loadStores();
      _showDepartmentMessage('Cluster deleted successfully.');
    } catch (error) {
      if (!mounted) return;
      _showDepartmentMessage(
        error.toString().replaceFirst('Exception: ', ''),
        isError: true,
      );
    }
  }

  Future<void> _confirmDeleteArea(AreaPreview area) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete area?'),
        content: Text(
          'Delete "${area.name}"? Its clusters will move back to the default area.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete Area'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await AreaDirectoryService.deleteArea(area.id);
      await _loadAreas();
      await _loadClusters();
      await _loadStores();
      _showDepartmentMessage('Area deleted successfully.');
    } catch (error) {
      if (!mounted) return;
      _showDepartmentMessage(
        error.toString().replaceFirst('Exception: ', ''),
        isError: true,
      );
    }
  }

  Future<void> _openEditStoreModal(StorePreview store) async {
    final updated = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AddStoreDialog(store: store),
    );
    if (updated == true) {
      await _loadStores();
      _showDepartmentMessage('Store updated successfully.');
    }
  }

  Future<void> _confirmDeleteStore(StorePreview store) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete store?'),
        content: Text(
          'Delete "${store.name}"? Stores referenced by employees or requests cannot be deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete Store'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await StoreDirectoryService.deleteStore(store.id);
      await _loadStores();
      _showDepartmentMessage('Store deleted successfully.');
    } catch (error) {
      if (!mounted) return;
      _showDepartmentMessage(
        error.toString().replaceFirst('Exception: ', ''),
        isError: true,
      );
    }
  }

  Future<void> _openEditDepartmentModal(DepartmentPreview department) async {
    final updated = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AddDepartmentDialog(department: department),
    );

    if (updated == true) {
      await _loadDepartments();
      _showDepartmentMessage('Department updated successfully.');
    }
  }

  Future<void> _confirmDeleteDepartment(DepartmentPreview department) async {
    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => DepartmentDeleteDialog(department: department),
    );

    if (confirmed != true) {
      return;
    }

    try {
      await DepartmentDirectoryService.deleteDepartment(department.id);
      await _loadDepartments();
      _showDepartmentMessage('Department deleted successfully.');
    } catch (error) {
      if (!mounted) return;
      _showDepartmentMessage(_departmentErrorMessage(error), isError: true);
    }
  }

  Future<void> _openEditPositionModal(PositionPreview position) async {
    final updated = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AddPositionDialog(position: position),
    );

    if (updated == true) {
      await _loadPositions();
      _showDepartmentMessage('Position updated successfully.');
    }
  }

  Future<void> _confirmDeletePosition(PositionPreview position) async {
    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => PositionDeleteDialog(position: position),
    );

    if (confirmed != true) {
      return;
    }

    try {
      await PositionDirectoryService.deletePosition(position.id);
      await _loadPositions();
      _showDepartmentMessage('Position deleted successfully.');
    } catch (error) {
      if (!mounted) return;
      _showDepartmentMessage(_positionErrorMessage(error), isError: true);
    }
  }

  Future<void> _setAuthorityLevel(
    AuthorityCandidatePreview candidate,
    int level, {
    String? clusterId,
    String? areaId,
  }) async {
    try {
      await AdminWorkflowService.setAuthorityAssignment(
        employeeId: candidate.employeeId,
        functionId: candidate.functionId,
        authorityLevel: level,
        clusterId: clusterId,
        areaId: areaId,
      );
      if (!mounted) return;
      final selectedClusterName = clusterId == null
          ? null
          : _clusters
                .where((cluster) => cluster.id == clusterId)
                .map((cluster) => cluster.name)
                .firstOrNull;
      final selectedAreaName = areaId == null
          ? null
          : _areas
                .where((area) => area.id == areaId)
                .map((area) => area.name)
                .firstOrNull;
      setState(() {
        _authorityCandidates = _authorityCandidates.map((item) {
          if (item.employeeId != candidate.employeeId ||
              item.functionId != candidate.functionId) {
            return item;
          }
          return AuthorityCandidatePreview(
            employeeId: item.employeeId,
            employeeNo: item.employeeNo,
            fullName: item.fullName,
            positionId: item.positionId,
            positionName: item.positionName,
            positionLevel: item.positionLevel,
            functionId: item.functionId,
            functionName: item.functionName,
            areaId: areaId ?? item.areaId,
            areaName: selectedAreaName ?? item.areaName,
            clusterId: clusterId ?? item.clusterId,
            clusterName: selectedClusterName ?? item.clusterName,
            storeId: item.storeId,
            storeName: item.storeName,
            companyName: item.companyName,
            departmentId: item.departmentId,
            departmentName: item.departmentName,
            currentAuthorityLevel: level,
          );
        }).toList();
      });
      unawaited(_loadAdminWorkflow());
      _showDepartmentMessage('Approver level updated successfully.');
    } catch (error) {
      if (!mounted) return;
      _showDepartmentMessage(
        error.toString().replaceFirst('Exception: ', ''),
        isError: true,
      );
    }
  }

  Future<void> _setPositionAuthorityLevel(
    AdminPositionAuthorityPreview position,
    int level,
  ) async {
    try {
      await AdminWorkflowService.setPositionAuthorityLevel(
        positionId: position.positionId,
        authorityLevel: level,
      );
      if (!mounted) return;
      setState(() {
        _adminPositionLevels = _adminPositionLevels.map((item) {
          if (item.positionId != position.positionId) return item;
          return AdminPositionAuthorityPreview(
            positionId: item.positionId,
            positionName: item.positionName,
            authorityLevel: level,
            employeeCount: item.employeeCount,
          );
        }).toList();
        _departmentPositionCatalog = _departmentPositionCatalog.map((item) {
          if (item.positionId != position.positionId) return item;
          return DepartmentPositionCatalogPreview(
            departmentId: item.departmentId,
            departmentName: item.departmentName,
            positionId: item.positionId,
            positionName: item.positionName,
            authorityLevel: level,
            employeeCount: item.employeeCount,
          );
        }).toList();
      });
      unawaited(_loadAdminWorkflow());
      _showDepartmentMessage('Position level updated successfully.');
    } catch (error) {
      if (!mounted) return;
      _showDepartmentMessage(
        error.toString().replaceFirst('Exception: ', ''),
        isError: true,
      );
    }
  }

  Future<void> _clearPositionAuthorityLevel(
    AdminPositionAuthorityPreview position,
  ) async {
    try {
      await AdminWorkflowService.clearPositionAuthorityLevel(
        position.positionId,
      );
      if (!mounted) return;
      setState(() {
        _adminPositionLevels = _adminPositionLevels.map((item) {
          if (item.positionId != position.positionId) return item;
          return AdminPositionAuthorityPreview(
            positionId: item.positionId,
            positionName: item.positionName,
            authorityLevel: 1,
            employeeCount: item.employeeCount,
          );
        }).toList();
        _departmentPositionCatalog = _departmentPositionCatalog.map((item) {
          if (item.positionId != position.positionId) return item;
          return DepartmentPositionCatalogPreview(
            departmentId: item.departmentId,
            departmentName: item.departmentName,
            positionId: item.positionId,
            positionName: item.positionName,
            authorityLevel: 1,
            employeeCount: item.employeeCount,
          );
        }).toList();
      });
      unawaited(_loadAdminWorkflow());
      _showDepartmentMessage('Position level cleared successfully.');
    } catch (error) {
      if (!mounted) return;
      _showDepartmentMessage(
        error.toString().replaceFirst('Exception: ', ''),
        isError: true,
      );
    }
  }

  Future<void> _setDepartmentApprovalLadder(
    DepartmentLadderPreview ladder,
    DepartmentLadderUpdate update, {
    String? companyId,
  }) async {
    try {
      await AdminWorkflowService.setDepartmentApprovalLadder(
        departmentId: ladder.departmentId,
        levels: update.levels,
        roles: update.roles,
        companyId: companyId,
      );
      if (!mounted) return;
      List<DepartmentLadderPreview> updateList(
        List<DepartmentLadderPreview> source,
      ) {
        return source.map((item) {
          if (item.departmentId != ladder.departmentId) return item;
          return DepartmentLadderPreview(
            departmentId: item.departmentId,
            departmentName: item.departmentName,
            routeLevels: update.levels,
            routeRoles: {
              for (final entry in update.roles.entries)
                entry.key: DepartmentRouteRole(
                  positionId: entry.value,
                  positionName:
                      _departmentPositionCatalog
                          .where(
                            (position) =>
                                position.departmentId == item.departmentId &&
                                position.positionId == entry.value,
                          )
                          .map((position) => position.positionName)
                          .whereType<String>()
                          .firstOrNull ??
                      item.routeRoles[entry.key]?.positionName ??
                      'SELECTED ROLE',
                ),
            },
          );
        }).toList();
      }

      setState(() {
        if (companyId != null) {
          final current = _companyDepartmentLadders[companyId] ?? const [];
          _companyDepartmentLadders = {
            ..._companyDepartmentLadders,
            companyId: updateList(current),
          };
        } else {
          _departmentLadders = updateList(_departmentLadders);
        }
      });
      unawaited(_loadAdminWorkflow(forceRefresh: true));
      _showDepartmentMessage('Department route updated successfully.');
    } catch (error) {
      if (!mounted) return;
      _showDepartmentMessage(
        error.toString().replaceFirst('Exception: ', ''),
        isError: true,
      );
    }
  }

  void _showDepartmentMessage(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          width: 620,
          duration: const Duration(seconds: 4),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          backgroundColor: isError
              ? const Color(0xFFB91C1C)
              : const Color(0xFF166534),
          content: Row(
            children: [
              Icon(
                isError ? Icons.error_outline : Icons.check_circle_outline,
                color: Colors.white,
                size: 18,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  message,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
  }

  String _departmentErrorMessage(Object error) {
    final message = error.toString().replaceFirst('Exception: ', '');

    if (message.contains('PGRST202') ||
        message.contains('hr_delete_department')) {
      return 'Department delete is not installed yet. Run the latest 0049 SQL, then retry.';
    }

    if (message.contains('employee references') ||
        message.contains('23503') ||
        message.contains('foreign key constraint')) {
      return 'This department is still in use and cannot be deleted.';
    }

    return message;
  }

  String _positionErrorMessage(Object error) {
    final message = error.toString().replaceFirst('Exception: ', '');

    if (message.contains('PGRST202') ||
        message.contains('hr_delete_position')) {
      return 'Position delete is not installed yet. Run the latest position SQL, then retry.';
    }

    if (message.contains('references') ||
        message.contains('23503') ||
        message.contains('foreign key constraint')) {
      return 'This position is still in use and cannot be deleted.';
    }

    return message;
  }

  String _companyErrorMessage(Object error) {
    final message = error.toString().replaceFirst('Exception: ', '');

    if (message.contains('PGRST202') || message.contains('hr_delete_company')) {
      return 'Company delete is not installed yet. Run the latest company SQL, then retry.';
    }

    if (message.contains('references') ||
        message.contains('23503') ||
        message.contains('foreign key constraint')) {
      return 'This company is still in use and cannot be deleted.';
    }

    return message;
  }

  void _openHygAssistScreen() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const HygAssistScreen()));
  }

  void _openHygBirthdaysScreen() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const HygBirthdaysScreen()));
  }

  void _openPhotoProofs() {
    if (widget.session.isHr) return;
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const HygPhotoProofsScreen()));
  }

  void _openTutorials() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const HygTutorialsScreen()));
  }

  void _toggleNotificationsPopover() {
    if (_isNotificationsOpen) {
      _closeNotificationsPopover();
    } else {
      _showNotificationsPopover();
    }
  }

  void _closeNotificationsPopover() {
    if (_notificationsOverlayEntry != null) {
      _notificationsOverlayEntry?.remove();
      _notificationsOverlayEntry = null;
    }
    if (mounted && _isNotificationsOpen) {
      setState(() => _isNotificationsOpen = false);
    }
  }

  void _showNotificationsPopover() {
    _closeNotificationsPopover();

    _notificationsOverlayEntry = OverlayEntry(
      builder: (context) => Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _closeNotificationsPopover,
              child: const SizedBox.expand(),
            ),
          ),
          Positioned(
            child: CompositedTransformFollower(
              link: _notificationsLayerLink,
              showWhenUnlinked: false,
              targetAnchor: Alignment.bottomRight,
              followerAnchor: Alignment.topRight,
              offset: const Offset(0, 10),
              child: AdminNotificationsPopover(
                onClose: _closeNotificationsPopover,
                onSelectNotification: _handleNotificationSelected,
                onOpenFullScreen: _openNotificationsScreen,
              ),
            ),
          ),
        ],
      ),
    );

    Overlay.of(context).insert(_notificationsOverlayEntry!);
    setState(() => _isNotificationsOpen = true);
  }

  void _handleNotificationSelected(AdminNotificationItem item) {
    _closeNotificationsPopover();

    switch (item.category) {
      case NotificationCategory.esarf:
        setState(() {
          _requestsInitialTab = 0;
          _selectSection(HrSection.requests);
        });
        break;
      case NotificationCategory.leave:
        setState(() {
          _requestsInitialTab = 1;
          _selectSection(HrSection.requests);
        });
        break;
      case NotificationCategory.travelOrder:
        setState(() {
          _requestsInitialTab = 2;
          _selectSection(HrSection.requests);
        });
        break;
      case NotificationCategory.perk:
        setState(() {
          _requestsInitialTab = 3;
          _selectSection(HrSection.requests);
        });
        break;
      case NotificationCategory.user:
        _selectSection(HrSection.users);
        break;
      case NotificationCategory.photoProof:
        _openPhotoProofs();
        break;
      case NotificationCategory.system:
      case NotificationCategory.all:
        setState(() {
          _requestsInitialTab = 0;
          _selectSection(HrSection.requests);
        });
        break;
    }
  }

  void _openNotificationsScreen() {
    _closeNotificationsPopover();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => HygNotificationsScreen(
          onNavigateToRequests: (tabIndex) {
            setState(() {
              _requestsInitialTab = tabIndex;
              _selectSection(HrSection.requests);
            });
          },
          onNavigateToUsers: () => _selectSection(HrSection.users),
          onNavigateToProofs: _openPhotoProofs,
        ),
      ),
    );
  }

  Future<void> _confirmSignOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
        contentPadding: const EdgeInsets.fromLTRB(24, 14, 24, 0),
        actionsPadding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
        title: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: const Color(0xFFFEE2E2),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.logout_rounded,
                color: Color(0xFFEF4444),
                size: 22,
              ),
            ),
            const SizedBox(width: 14),
            const Text(
              'Sign Out',
              style: TextStyle(
                color: Color(0xFF0F172A),
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        content: const Text(
          'Are you sure you want to sign out of your account?',
          style: TextStyle(
            color: Color(0xFF64748B),
            fontSize: 14,
            height: 1.4,
          ),
        ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFF475569),
              side: const BorderSide(color: Color(0xFFCBD5E1)),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: const Text('Cancel', style: TextStyle(fontWeight: FontWeight.w600)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: const Text('Sign Out', style: TextStyle(fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      widget.onSignOut();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: HygColors.background,
      body: Row(
        children: [
          HrSidebar(
            activeSection: _activeSection,
            session: widget.session,
            onSelectSection: _selectSection,
            onSignOut: _confirmSignOut,
          ),
          Expanded(
            child: Column(
              children: [
                HrTopBar(
                  onOpenAssist: _openHygAssistScreen,
                  onOpenBirthdays: widget.session.isAdmin ? null : _openHygBirthdaysScreen,
                  onOpenPhotoProofs: widget.session.isHr ? null : _openPhotoProofs,
                  onOpenTutorials: widget.session.isAdmin ? null : _openTutorials,
                  onOpenNotifications: _toggleNotificationsPopover,
                  notificationCount: AdminNotificationsService.unreadCountNotifier.value,
                  notificationsLayerLink: _notificationsLayerLink,
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_activeSection == HrSection.dashboard) ...[
                          DashboardPanel(
                            requests: _allRequests,
                            employees: _employees,
                            users: _registeredUsers,
                            rewards: _rewardsList,
                            stores: _stores,
                            departments: _departments,
                            isLoadingRequests: _isLoadingRequests,
                            isLoadingEmployees: _isLoadingEmployees,
                            onRefreshAll: _refreshActiveSection,
                            onNavigateSection: _selectSection,
                            onOpenRequestsTab: (tabIndex) {
                              _requestsInitialTab = tabIndex;
                              _selectSection(HrSection.requests);
                            },
                            showRedemptions: !widget.session.isAdmin,
                            showRequests: !widget.session.isHr,
                          ),
                        ] else if (_activeSection == HrSection.requests) ...[
                          RequestsHeader(
                            onRefresh: () => _loadAllRequests(forceRefresh: true),
                            requests: _allRequests,
                            stores: _stores,
                            canEditApprovalAndProof: widget.session.isSuperAdmin,
                          ),
                          const SizedBox(height: 14),
                          RequestsPanel(
                            requests: _allRequests,
                            stores: _stores,
                            isLoading: _isLoadingRequests,
                            error: _requestsError,
                            onRefresh: () => _loadAllRequests(forceRefresh: true),
                            initialTabIndex: _requestsInitialTab,
                            showDeleteAction: widget.session.isSuperAdmin,
                            showReassignAction: widget.session.isSuperAdmin,
                            showExcelExport: !widget.session.isAdmin,
                            canEditApprovalAndProof: widget.session.isSuperAdmin,
                            onDeleteRequest: (String id, bool isPerk) async =>
                                await AdminRequestsService.deleteRequest(
                                    requestId: id, isPerk: isPerk),
                          ),
                        ] else if (_activeSection ==
                            HrSection.approverAssignments) ...[
                          const AdminWorkflowHeader(
                            title: 'Approver Assignments',
                            subtitle:
                                'Assign employees to approval authority levels.',
                            icon: Icons.verified_user_outlined,
                          ),
                          const SizedBox(height: 14),
                          AdminWorkflowPanel(
                            view: AdminWorkflowView.approverAssignments,
                            candidates: _authorityCandidates,
                            storeRouteScopes: _storeRouteScopes,
                            clusters: _clusters,
                            areas: _areas,
                            positions: _adminPositionLevels,
                            departmentPositions: _departmentPositionCatalog,
                            ladders: _departmentLadders,
                            isLoading: _isLoadingAdminWorkflow,
                            error: _adminWorkflowError,
                            onRefresh: () => _loadAdminWorkflow(forceRefresh: true),
                            onSetAuthority: _setAuthorityLevel,
                            onSetPositionLevel: _setPositionAuthorityLevel,
                            onClearPositionLevel: _clearPositionAuthorityLevel,
                            onSetDepartmentLadder: _setDepartmentApprovalLadder,
                          ),
                        ] else if (_activeSection ==
                            HrSection.authorityLevels) ...[
                          const AdminWorkflowHeader(
                            title: 'Authority Levels',
                            subtitle:
                                'Set the authority level for each position.',
                            icon: Icons.badge_outlined,
                          ),
                          const SizedBox(height: 14),
                          AdminWorkflowPanel(
                            view: AdminWorkflowView.authorityLevels,
                            candidates: _authorityCandidates,
                            storeRouteScopes: _storeRouteScopes,
                            clusters: _clusters,
                            areas: _areas,
                            positions: _adminPositionLevels,
                            departmentPositions: _departmentPositionCatalog,
                            ladders: _departmentLadders,
                            isLoading: _isLoadingAdminWorkflow,
                            error: _adminWorkflowError,
                            onRefresh: () => _loadAdminWorkflow(forceRefresh: true),
                            onSetAuthority: _setAuthorityLevel,
                            onSetPositionLevel: _setPositionAuthorityLevel,
                            onClearPositionLevel: _clearPositionAuthorityLevel,
                            onSetDepartmentLadder: _setDepartmentApprovalLadder,
                          ),
                        ] else if (_activeSection ==
                            HrSection.approvalRoutes) ...[
                          const AdminWorkflowHeader(
                            title: 'Approval Routes',
                            subtitle:
                                'Configure department approval ladders by level.',
                            icon: Icons.route_outlined,
                          ),
                          const SizedBox(height: 14),
                          AdminWorkflowPanel(
                            view: AdminWorkflowView.approvalRoutes,
                            candidates: _authorityCandidates,
                            storeRouteScopes: _storeRouteScopes,
                            stores: _stores,
                            companies: _companies,
                            clusters: _clusters,
                            areas: _areas,
                            positions: _adminPositionLevels,
                            departmentPositions: _departmentPositionCatalog,
                            ladders: _departmentLadders,
                            companyLadders: _companyDepartmentLadders,
                            isLoading: _isLoadingAdminWorkflow,
                            error: _adminWorkflowError,
                            onRefresh: () => _loadAdminWorkflow(forceRefresh: true),
                            onSetAuthority: _setAuthorityLevel,
                            onSetPositionLevel: _setPositionAuthorityLevel,
                            onClearPositionLevel: _clearPositionAuthorityLevel,
                            onSetDepartmentLadder: _setDepartmentApprovalLadder,
                          ),
                        ] else if (_activeSection == HrSection.employees) ...[
                          EmployeesHeader(
                            onAddEmployee: widget.session.isAdmin
                                ? null
                                : _openAddEmployeeModal,
                            onRefresh: () => _loadEmployees(forceRefresh: true),
                            isRefreshing: _isLoadingEmployees,
                            onExportEmployees: _exportEmployeesExcel,
                            isExporting: _isExportingEmployees,
                          ),
                          const SizedBox(height: 14),
                          EmployeesPanel(
                            employees: _employees,
                            isLoading: _isLoadingEmployees,
                            error: _employeeError,
                            onRefresh: () => _loadEmployees(forceRefresh: true),
                            onEditEmployee: _openEditEmployeeModal,
                            onDeleteEmployee: _confirmDeleteEmployee,
                            readOnly: widget.session.isAdmin,
                          ),
                        ] else if (_activeSection == HrSection.companies) ...[
                          CompaniesHeader(onAddCompany: _openAddCompanyModal),
                          const SizedBox(height: 14),
                          CompaniesPanel(
                            companies: _companies,
                            isLoading: _isLoadingCompanies,
                            error: _companyError,
                            onRefresh: () => _loadCompanies(forceRefresh: true),
                            onEditCompany: _openEditCompanyModal,
                            onDeleteCompany: _confirmDeleteCompany,
                          ),
                        ] else if (_activeSection == HrSection.users) ...[
                          const UsersHeader(),
                          const SizedBox(height: 14),
                          UsersPanel(
                            users: _registeredUsers,
                            employees: _employees,
                            companies: _companies,
                            isLoading: _isLoadingUsers,
                            error: _usersError,
                            onRefresh: () => _loadUsers(forceRefresh: true),
                            onSetBan: _setUserBan,
                            onSetRole: _setUserRole,
                            onResetPassword: _resetUserPassword,
                            onSetLeaveCredits: _setUserLeaveCredits,
                            onSetOffsetBalance: _setUserOffsetBalance,
                            onCreateUser: _createUnlinkedUser,
                            onDeleteUser: _deleteUser,
                            readOnly: widget.session.isAdmin,
                          ),
                        ] else if (_activeSection == HrSection.departments) ...[
                          DepartmentsHeader(
                            onAddDepartment: _openAddDepartmentModal,
                          ),
                          const SizedBox(height: 14),
                          DepartmentsPanel(
                            departments: _departments,
                            departmentPositions: _departmentPositionCatalog,
                            positions: _positionCatalog,
                            isLoading: _isLoadingDepartments,
                            error: _departmentError,
                            onRefresh: () => _loadDepartments(forceRefresh: true),
                            onEditDepartment: _openEditDepartmentModal,
                            onDeleteDepartment: _confirmDeleteDepartment,
                            onAssignPosition: _assignDepartmentPosition,
                            onRemovePosition: _removeDepartmentPosition,
                          ),
                        ] else if (_activeSection == HrSection.positions) ...[
                          PositionsHeader(onAddPosition: _openAddPositionModal),
                          const SizedBox(height: 14),
                          PositionsPanel(
                            positions: _positions,
                            isLoading: _isLoadingPositions,
                            error: _positionError,
                            onRefresh: () => _loadPositions(forceRefresh: true),
                            onEditPosition: _openEditPositionModal,
                            onDeletePosition: _confirmDeletePosition,
                            canEditAndDelete: widget.session.canEditAndDeleteMasterData,
                          ),
                        ] else if (_activeSection == HrSection.clusters) ...[
                          ClustersHeader(
                            onAddCluster: _openAddClusterModal,
                            onAddArea: _openAddAreaModal,
                          ),
                          const SizedBox(height: 14),
                          AreasPanel(
                            areas: _areas,
                            isLoading: _isLoadingAreas,
                            error: _areaError,
                            onRefresh: () => _loadAreas(forceRefresh: true),
                            onEditArea: _openEditAreaModal,
                            onDeleteArea: _confirmDeleteArea,
                            canEditAndDelete: widget.session.canEditAndDeleteMasterData,
                          ),
                          const SizedBox(height: 14),
                          ClustersPanel(
                            clusters: _clusters,
                            isLoading: _isLoadingClusters,
                            error: _clusterError,
                            onRefresh: () => _loadClusters(forceRefresh: true),
                            onEditCluster: _openEditClusterModal,
                            onDeleteCluster: _confirmDeleteCluster,
                            canEditAndDelete: widget.session.canEditAndDeleteMasterData,
                          ),
                        ] else if (_activeSection == HrSection.stores) ...[
                          StoresHeader(onAddStore: _openAddStoreModal),
                          const SizedBox(height: 14),
                          StoresPanel(
                            stores: _stores,
                            isLoading: _isLoadingStores,
                            error: _storeError,
                            onRefresh: () => _loadStores(forceRefresh: true),
                            onEditStore: _openEditStoreModal,
                            onDeleteStore: _confirmDeleteStore,
                            canEditAndDelete: widget.session.canEditAndDeleteMasterData,
                          ),
                        ] else if (_activeSection == HrSection.rewards) ...[
                          Builder(
                            builder: (context) {
                              final isSuperAdmin = widget.session.isSuperAdmin;
                              final tabs = isSuperAdmin
                                  ? buildSuperAdminRewardTabs(_companies)
                                  : const <RewardCompanyTab>[];
                              final selectedTab = tabs.isNotEmpty
                                  ? tabs.firstWhere(
                                      (t) => t.key == _selectedRewardCompanyTabKey,
                                      orElse: () => tabs.first,
                                    )
                                  : null;

                              final List<RewardItem> scopedRewards;
                              if (isSuperAdmin && selectedTab != null) {
                                if (selectedTab.key == 'all') {
                                  scopedRewards = _rewardsList;
                                } else if (selectedTab.isGoldilocks) {
                                  final idSet = selectedTab.companyIds.toSet();
                                  scopedRewards = _rewardsList
                                      .where((r) =>
                                          r.companyIds.isEmpty ||
                                          r.companyIds.any(idSet.contains))
                                      .toList(growable: false);
                                } else {
                                  final idSet = selectedTab.companyIds.toSet();
                                  scopedRewards = _rewardsList
                                      .where((r) => r.companyIds.any(idSet.contains))
                                      .toList(growable: false);
                                }
                              } else if (widget.session.isHr && _companies.isNotEmpty) {
                                final hrCompanyIds = _companies.map((c) => c.id).toSet();
                                scopedRewards = _rewardsList
                                    .where((r) => r.companyIds.any(hrCompanyIds.contains))
                                    .toList(growable: false);
                              } else {
                                scopedRewards = _rewardsList;
                              }

                              final showGoldilocksCategories = isSuperAdmin
                                  ? (selectedTab?.isGoldilocks ?? true)
                                  : (widget.session.username.toLowerCase() == 'hyg_hr' ||
                                      _companies.any((c) => isGoldilocksCompanyName(c.name)));

                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  RewardsHeader(
                                    onAddReward: _openAddRewardModal,
                                    onRefresh: () => _loadRewards(forceRefresh: true),
                                    isRefreshing: _isLoadingRewards,
                                  ),
                                  if (isSuperAdmin && tabs.length > 1) ...[
                                    const SizedBox(height: 14),
                                    RewardsCompanyTabs(
                                      tabs: tabs,
                                      selectedKey: selectedTab?.key ?? 'all',
                                      rewards: _rewardsList,
                                      onSelected: (tab) {
                                        setState(() {
                                          _selectedRewardCompanyTabKey = tab.key;
                                          _selectedRewardCategory = 'All Categories';
                                        });
                                      },
                                    ),
                                  ],
                                  const SizedBox(height: 14),
                                  RewardsSearchBar(
                                    controller: _rewardsSearchController,
                                    selectedCategory: _selectedRewardCategory,
                                    categories: showGoldilocksCategories
                                        ? [
                                            'All Categories',
                                            ...{
                                              for (final item in _storeInventoryProducts)
                                                if (item.category.isNotEmpty) item.category
                                            }.toList()
                                              ..sort(),
                                          ]
                                        : const [],
                                    onChanged: (query) {
                                      setState(() {});
                                    },
                                    onCategoryChanged: (cat) {
                                      if (cat != null) {
                                        setState(() {
                                          _selectedRewardCategory = cat;
                                        });
                                      }
                                    },
                                  ),
                                  const SizedBox(height: 14),
                                  RewardsPanel(
                                    rewards: scopedRewards,
                                    searchQuery: _rewardsSearchController.text,
                                    selectedCategory: showGoldilocksCategories
                                        ? _selectedRewardCategory
                                        : 'All Categories',
                                    inventoryProducts: _storeInventoryProducts,
                                    companies: _companies,
                                    showCompanyBadges: isSuperAdmin &&
                                        _selectedRewardCompanyTabKey == 'all',
                                    isLoading: _isLoadingRewards,
                                    onRefresh: () => _loadRewards(forceRefresh: true),
                                    onEditReward: (item) => _openAddRewardModal(item),
                                    onDeleteReward: _confirmDeleteReward,
                                    onToggleStatus: _toggleRewardStatus,
                                  ),
                                ],
                              );
                            },
                          ),
                        ] else if (_activeSection == HrSection.pointsManagement) ...[
                          PointsManagementHeader(
                            onAwardPointsAll: () => _openAwardAllPointsModal(),
                          ),
                          const SizedBox(height: 14),
                          PointsManagementPanel(
                            employees: _employees,
                            onAdjustPoints: (item) => _openAddPointsModal(record: item),
                          ),
                        ] else if (_activeSection == HrSection.redemptionRequests) ...[
                          RedemptionRequestsScreen(employees: _employees),
                        ] else if (_activeSection == HrSection.badges) ...[
                          BadgesScreen(employees: _employees),
                        ] else if (_activeSection == HrSection.trainings) ...[
                          TrainingsScreen(employees: _employees),
                        ] else if (_activeSection == HrSection.rewardsReports) ...[
                          const RewardsReportsScreen(),
                        ] else if (_activeSection == HrSection.perksAccess) ...[
                          PerksAccessScreen(session: widget.session),
                        ] else if (_activeSection == HrSection.eventsAndActivities) ...[
                          EventsAndActivitiesScreen(
                            session: widget.session,
                            companies: _companies,
                          ),
                        ] else if (_activeSection == HrSection.auditTrail) ...[
                          AuditTrailScreen(session: widget.session),
                        ],
                      ],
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
}

class HrSidebar extends StatelessWidget {
  const HrSidebar({
    required this.activeSection,
    required this.session,
    required this.onSelectSection,
    required this.onSignOut,
    super.key,
  });

  final HrSection activeSection;
  final AdminLoginSession session;
  final ValueChanged<HrSection> onSelectSection;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 250,
      color: HygColors.ink,
      padding: const EdgeInsets.fromLTRB(18, 22, 18, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                padding: const EdgeInsets.all(2.5),
                decoration: BoxDecoration(
                  color: HygColors.gold,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Image.asset('assets/hyg_icon.png'),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'HYG Employee Portal',
                  maxLines: 2,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    height: 1.15,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 28),
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (session.isSuperAdmin ||
                      session.isAdmin ||
                      session.isHr)
                    HrNavItem(
                      icon: Icons.dashboard_outlined,
                      label: 'Dashboard',
                      active: activeSection == HrSection.dashboard,
                      onTap: () => onSelectSection(HrSection.dashboard),
                    ),
                  if (session.isSuperAdmin || session.isAdmin)
                    HrNavItem(
                      icon: Icons.inbox_outlined,
                      label: 'All Requests',
                      active: activeSection == HrSection.requests,
                      onTap: () => onSelectSection(HrSection.requests),
                    ),
                  HrNavItem(
                    icon: Icons.group_outlined,
                    label: 'Employees',
                    active: activeSection == HrSection.employees,
                    onTap: () => onSelectSection(HrSection.employees),
                  ),
                  if (session.canManageAdminSettings)
                    HrNavItem(
                      icon: Icons.business_outlined,
                      label: 'Companies',
                      active: activeSection == HrSection.companies,
                      onTap: () => onSelectSection(HrSection.companies),
                    ),
                  if (session.canManageAdminSettings) ...[
                    HrNavItem(
                      icon: Icons.route_outlined,
                      label: 'Approval Routes',
                      active: activeSection == HrSection.approvalRoutes,
                      onTap: () => onSelectSection(HrSection.approvalRoutes),
                    ),
                    HrNavItem(
                      icon: Icons.badge_outlined,
                      label: 'Authority Levels',
                      active: activeSection == HrSection.authorityLevels,
                      onTap: () => onSelectSection(HrSection.authorityLevels),
                    ),
                    HrNavItem(
                      icon: Icons.verified_user_outlined,
                      label: 'Approver Assignments',
                      active: activeSection == HrSection.approverAssignments,
                      onTap: () =>
                          onSelectSection(HrSection.approverAssignments),
                    ),
                  ],
                  if (session.canManageAdminSettings || session.isAdmin)
                    HrNavItem(
                      icon: Icons.manage_accounts_outlined,
                      label: 'Users',
                      active: activeSection == HrSection.users,
                      onTap: () => onSelectSection(HrSection.users),
                    ),
                  if (session.canManageAdminSettings || session.isHr)
                    HrNavItem(
                      icon: Icons.event_available_outlined,
                      label: 'Events and Activities',
                      active: activeSection == HrSection.eventsAndActivities,
                      onTap: () => onSelectSection(HrSection.eventsAndActivities),
                    ),
                  if (!session.isAdmin) ...[
                    HrNavDropdown(
                      icon: Icons.inventory_2_outlined,
                      label: 'Master Data',
                      active: {
                        if (session.canManageAdminSettings) HrSection.departments,
                        HrSection.positions,
                        HrSection.stores,
                        HrSection.clusters,
                      }.contains(activeSection),
                      items: [
                        if (session.canManageAdminSettings)
                          HrDropdownItem(
                            icon: Icons.account_tree_outlined,
                            label: 'Departments',
                            active: activeSection == HrSection.departments,
                            onTap: () => onSelectSection(HrSection.departments),
                          ),
                        HrDropdownItem(
                          icon: Icons.badge_outlined,
                          label: 'Positions',
                          active: activeSection == HrSection.positions,
                          onTap: () => onSelectSection(HrSection.positions),
                        ),
                        HrDropdownItem(
                          icon: Icons.store_mall_directory_outlined,
                          label: 'Stores',
                          active: activeSection == HrSection.stores,
                          onTap: () => onSelectSection(HrSection.stores),
                        ),
                        HrDropdownItem(
                          icon: Icons.hub_outlined,
                          label: 'Cluster / Area',
                          active: activeSection == HrSection.clusters,
                          onTap: () => onSelectSection(HrSection.clusters),
                        ),
                      ],
                    ),
                    HrNavDropdown(
                      icon: Icons.redeem_outlined,
                      label: 'Rewards System',
                      active: {
                        HrSection.rewards,
                        HrSection.pointsManagement,
                        HrSection.redemptionRequests,
                        HrSection.badges,
                        HrSection.trainings,
                        HrSection.rewardsReports,
                        HrSection.perksAccess,
                      }.contains(activeSection),
                      items: [
                        HrDropdownItem(
                          icon: Icons.toll_outlined,
                          label: 'Points Management',
                          active: activeSection == HrSection.pointsManagement,
                          onTap: () => onSelectSection(HrSection.pointsManagement),
                        ),
                        HrDropdownItem(
                          icon: Icons.emoji_events_outlined,
                          label: 'Rewards',
                          active: activeSection == HrSection.rewards,
                          onTap: () => onSelectSection(HrSection.rewards),
                        ),
                        HrDropdownItem(
                          icon: Icons.card_giftcard_outlined,
                          label: 'Redemption Requests',
                          active: activeSection == HrSection.redemptionRequests,
                          onTap: () => onSelectSection(HrSection.redemptionRequests),
                        ),
                        HrDropdownItem(
                          icon: Icons.verified_outlined,
                          label: 'Badges',
                          active: activeSection == HrSection.badges,
                          onTap: () => onSelectSection(HrSection.badges),
                        ),
                        HrDropdownItem(
                          icon: Icons.school_outlined,
                          label: 'Trainings',
                          active: activeSection == HrSection.trainings,
                          onTap: () => onSelectSection(HrSection.trainings),
                        ),
                        HrDropdownItem(
                          icon: Icons.bar_chart_outlined,
                          label: 'Reports',
                          active: activeSection == HrSection.rewardsReports,
                          onTap: () => onSelectSection(HrSection.rewardsReports),
                        ),
                        if (session.isSuperAdmin ||
                            session.username.toLowerCase() == 'hyg_hr')
                          HrDropdownItem(
                            icon: Icons.shield_outlined,
                            label: 'Perks Access',
                            active: activeSection == HrSection.perksAccess,
                            onTap: () => onSelectSection(HrSection.perksAccess),
                          ),
                      ],
                    ),
                  ],
                  if (session.canManageAdminSettings)
                    HrNavItem(
                      icon: Icons.manage_search_outlined,
                      label: 'Audit Trail',
                      active: activeSection == HrSection.auditTrail,
                      onTap: () => onSelectSection(HrSection.auditTrail),
                    ),
                ],
              ),
            ),
          ),
          const Divider(color: Color(0xFF1E293B)),
          const SizedBox(height: 14),
          Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: const Color(0xFF475569),
                child: Text(
                  session.username.isEmpty
                      ? 'H'
                      : session.username.substring(0, 1).toUpperCase(),
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      session.username,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      session.appRole.toUpperCase(),
                      style: const TextStyle(
                        color: Color(0xFFCBD5E1),
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        letterSpacing: 0,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Sign out',
                onPressed: onSignOut,
                icon: const Icon(Icons.logout, color: Colors.white, size: 18),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class HrNavItem extends StatelessWidget {
  const HrNavItem({
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
    this.enabled = true,
    this.tooltip,
    super.key,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;
  final bool enabled;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: _SidebarHoverItem(
        active: active,
        enabled: enabled,
        tooltip: tooltip,
        onTap: enabled ? onTap : null,
        child: Row(
          children: [
            Icon(icon, color: active ? HygColors.ink : Colors.white, size: 19),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: HygTypography.nav.copyWith(
                  color: active ? HygColors.ink : Colors.white,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class HrDropdownItem {
  const HrDropdownItem({
    required this.icon,
    required this.label,
    required this.onTap,
    required this.active,
    this.enabled = true,
    this.tooltip,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;
  final bool enabled;
  final String? tooltip;
}

class HrNavDropdown extends StatefulWidget {
  const HrNavDropdown({
    required this.icon,
    required this.label,
    required this.items,
    this.active = false,
    this.enabled = true,
    this.tooltip,
    super.key,
  });

  final IconData icon;
  final String label;
  final List<HrDropdownItem> items;
  final bool active;
  final bool enabled;
  final String? tooltip;

  @override
  State<HrNavDropdown> createState() => _HrNavDropdownState();
}

class _HrNavDropdownState extends State<HrNavDropdown> {
  late bool _expanded = widget.enabled && widget.active;

  @override
  void didUpdateWidget(covariant HrNavDropdown oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.enabled && widget.active && !oldWidget.active) {
      _expanded = true;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEnabled = widget.enabled;
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Column(
        children: [
          _SidebarHoverItem(
            active: widget.active,
            enabled: isEnabled,
            tooltip: widget.tooltip,
            onTap: isEnabled ? () => setState(() => _expanded = !_expanded) : null,
            child: Row(
              children: [
                Icon(
                  widget.icon,
                  color: widget.active
                      ? HygColors.ink
                      : (isEnabled ? Colors.white : const Color(0xFF94A3B8)),
                  size: 19,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    widget.label,
                    style: HygTypography.nav.copyWith(
                      color: widget.active
                          ? HygColors.ink
                          : (isEnabled ? Colors.white : const Color(0xFF94A3B8)),
                      fontWeight: widget.active
                          ? FontWeight.w700
                          : FontWeight.w500,
                    ),
                  ),
                ),
                Icon(
                  _expanded
                      ? Icons.keyboard_arrow_up
                      : Icons.keyboard_arrow_down,
                  color: widget.active
                      ? HygColors.ink
                      : (isEnabled ? Colors.white : const Color(0xFF94A3B8)),
                  size: 18,
                ),
              ],
            ),
          ),
          if (isEnabled)
            AnimatedCrossFade(
              firstChild: const SizedBox.shrink(),
              secondChild: Padding(
                padding: const EdgeInsets.only(top: 8, left: 12),
                child: Column(
                  children: widget.items
                      .map(
                        (item) => Padding(
                          padding: const EdgeInsets.only(bottom: 7),
                          child: _SidebarHoverItem(
                            active: item.active,
                            enabled: item.enabled,
                            tooltip: item.tooltip,
                            onTap: item.enabled ? item.onTap : null,
                            child: Row(
                              children: [
                                Icon(
                                  item.icon,
                                  color: item.active
                                      ? HygColors.ink
                                      : const Color(0xFFCBD5E1),
                                  size: 17,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    item.label,
                                    overflow: TextOverflow.ellipsis,
                                    style: HygTypography.nav.copyWith(
                                      color: item.active
                                          ? HygColors.ink
                                          : const Color(0xFFCBD5E1),
                                      fontSize: 12,
                                      fontWeight: item.active
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      )
                      .toList(),
                ),
              ),
              crossFadeState: _expanded
                  ? CrossFadeState.showSecond
                  : CrossFadeState.showFirst,
              duration: const Duration(milliseconds: 140),
            ),
        ],
      ),
    );
  }
}

class _SidebarHoverItem extends StatefulWidget {
  const _SidebarHoverItem({
    required this.active,
    required this.onTap,
    required this.child,
    this.enabled = true,
    this.tooltip,
  });

  final bool active;
  final VoidCallback? onTap;
  final Widget child;
  final bool enabled;
  final String? tooltip;

  @override
  State<_SidebarHoverItem> createState() => _SidebarHoverItemState();
}

class _SidebarHoverItemState extends State<_SidebarHoverItem> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final isInteractive = widget.enabled && widget.onTap != null;
    final backgroundColor = widget.active
        ? HygColors.gold
        : (_hovered && isInteractive)
        ? const Color(0xFF1E293B)
        : Colors.transparent;

    Widget item = MouseRegion(
      cursor: isInteractive ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 130),
        height: 46,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: backgroundColor,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: !widget.active && _hovered && isInteractive
                ? const Color(0xFF334155)
                : Colors.transparent,
          ),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            hoverColor: Colors.transparent,
            splashColor: widget.active ? Colors.black12 : Colors.white10,
            highlightColor: Colors.transparent,
            onTap: isInteractive ? widget.onTap : null,
            child: Opacity(
              opacity: widget.enabled ? 1.0 : 0.45,
              child: Align(
                alignment: Alignment.centerLeft,
                child: AnimatedPadding(
                  duration: const Duration(milliseconds: 130),
                  padding: EdgeInsets.only(
                    left: !widget.active && _hovered && isInteractive ? 3 : 0,
                  ),
                  child: widget.child,
                ),
              ),
            ),
          ),
        ),
      ),
    );

    if (widget.tooltip != null && widget.tooltip!.isNotEmpty) {
      item = Tooltip(
        message: widget.tooltip!,
        child: item,
      );
    }

    return item;
  }
}

enum HrSection {
  dashboard,
  requests,
  approvalRoutes,
  authorityLevels,
  approverAssignments,
  users,
  employees,
  companies,
  departments,
  positions,
  clusters,
  stores,
  rewards,
  pointsManagement,
  redemptionRequests,
  badges,
  trainings,
  rewardsReports,
  perksAccess,
  eventsAndActivities,
  auditTrail,
}

class HrTopBar extends StatelessWidget {
  const HrTopBar({
    required this.onOpenAssist,
    this.onOpenBirthdays,
    this.onOpenPhotoProofs,
    this.onOpenTutorials,
    this.onOpenNotifications,
    this.notificationCount = 0,
    this.notificationsLayerLink,
    super.key,
  });

  final VoidCallback onOpenAssist;
  final VoidCallback? onOpenBirthdays;
  final VoidCallback? onOpenPhotoProofs;
  final VoidCallback? onOpenTutorials;
  final VoidCallback? onOpenNotifications;
  final int notificationCount;
  final LayerLink? notificationsLayerLink;

  String _philippineDateLabel() {
    const monthNames = <String>[
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    final phNow = DateTime.now().toUtc().add(const Duration(hours: 8));
    return '${monthNames[phNow.month - 1]} ${phNow.day}, ${phNow.year}';
  }

  @override
  Widget build(BuildContext context) {
    final phDateLabel = _philippineDateLabel();
    return Container(
      height: 74,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: HygColors.border)),
      ),
      child: Row(
        children: [
          const Spacer(),
          if (onOpenPhotoProofs != null) ...[
            TopIconButton(
              icon: Icons.photo_library_outlined,
              tooltip: 'Photo Proofs',
              onTap: onOpenPhotoProofs,
            ),
            const SizedBox(width: 10),
          ],
          if (onOpenBirthdays != null) ...[
            TopIconButton(
              icon: Icons.cake_outlined,
              tooltip: 'Upcoming Birthdays',
              onTap: onOpenBirthdays,
            ),
            const SizedBox(width: 10),
          ],
          TopIconButton(
            icon: Icons.auto_awesome,
            filled: true,
            tooltip: 'HYG Assist',
            onTap: onOpenAssist,
          ),
          if (onOpenTutorials != null) ...[
            const SizedBox(width: 10),
            TopIconButton(
              customIcon: const HygTutorialsIcon(),
              tooltip: 'HYG Portal Tutorials',
              onTap: onOpenTutorials,
            ),
          ],
          const SizedBox(width: 10),
          Container(
            height: 38,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              border: Border.all(color: const Color(0xFFCBD5E1)),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.calendar_today,
                  size: 16,
                  color: Color(0xFF334155),
                ),
                const SizedBox(width: 8),
                Text(
                  phDateLabel,
                  style: const TextStyle(
                    color: Color(0xFF334155),
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    letterSpacing: 0,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          const TopIconButton(
            icon: Icons.chat_bubble_outline,
            tooltip: 'Messages',
          ),
          const SizedBox(width: 10),
          if (notificationsLayerLink != null)
            CompositedTransformTarget(
              link: notificationsLayerLink!,
              child: TopIconButton(
                icon: Icons.notifications_none,
                tooltip: notificationCount > 0
                    ? 'Notifications ($notificationCount unread)'
                    : 'Notifications',
                badgeCount: notificationCount,
                onTap: onOpenNotifications,
              ),
            )
          else
            TopIconButton(
              icon: Icons.notifications_none,
              tooltip: notificationCount > 0
                  ? 'Notifications ($notificationCount unread)'
                  : 'Notifications',
              badgeCount: notificationCount,
              onTap: onOpenNotifications,
            ),
        ],
      ),
    );
  }
}

class TopIconButton extends StatefulWidget {
  const TopIconButton({
    this.icon,
    this.customIcon,
    this.filled = false,
    this.onTap,
    this.tooltip,
    this.badgeCount,
    this.hasBadge = false,
    super.key,
  }) : assert(icon != null || customIcon != null);

  final IconData? icon;
  final Widget? customIcon;
  final bool filled;
  final VoidCallback? onTap;
  final String? tooltip;
  final int? badgeCount;
  final bool hasBadge;

  @override
  State<TopIconButton> createState() => _TopIconButtonState();
}

class _TopIconButtonState extends State<TopIconButton> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final isFilled = widget.filled;
    final isCake = widget.icon == Icons.cake_outlined || widget.icon == Icons.cake;
    final isPhotoProof = widget.icon == Icons.photo_library_outlined ||
        widget.icon == Icons.photo_library ||
        widget.icon == Icons.photo_camera_outlined ||
        widget.tooltip == 'Photo Proofs';
    final isTutorial = widget.tooltip == 'HYG Portal Tutorials' ||
        widget.customIcon is HygTutorialsIcon;

    Color bgColor;
    Color borderColor;
    Color iconColor;

    if (isFilled) {
      bgColor = _isHovered ? HygColors.goldStrong : HygColors.gold;
      borderColor = _isHovered ? const Color(0xFFCA8A04) : const Color(0xFFCBD5E1);
      iconColor = HygColors.ink;
    } else if (isCake) {
      bgColor = _isHovered ? const Color(0xFFFCE7F3) : Colors.white;
      borderColor = _isHovered ? const Color(0xFFF472B6) : const Color(0xFFCBD5E1);
      iconColor = _isHovered ? const Color(0xFFDB2777) : HygColors.ink;
    } else if (isPhotoProof) {
      bgColor = _isHovered ? const Color(0xFFE0F2FE) : Colors.white;
      borderColor = _isHovered ? const Color(0xFF38BDF8) : const Color(0xFFCBD5E1);
      iconColor = _isHovered ? const Color(0xFF0284C7) : HygColors.ink;
    } else if (isTutorial) {
      bgColor = _isHovered ? const Color(0xFFEEF2FF) : Colors.white;
      borderColor = _isHovered ? const Color(0xFF818CF8) : const Color(0xFFCBD5E1);
      iconColor = _isHovered ? const Color(0xFF4F46E5) : HygColors.ink;
    } else {
      bgColor = _isHovered ? const Color(0xFFF1F5F9) : Colors.white;
      borderColor = _isHovered ? const Color(0xFF94A3B8) : const Color(0xFFCBD5E1);
      iconColor = _isHovered ? const Color(0xFF0F172A) : HygColors.ink;
    }

    Widget buttonWidget = MouseRegion(
      cursor: widget.onTap != null ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _isHovered ? 1.08 : 1.0,
          duration: const Duration(milliseconds: 150),
          curve: Curves.easeOutCubic,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: bgColor,
                  border: Border.all(color: borderColor, width: _isHovered ? 1.5 : 1.0),
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: _isHovered
                      ? [
                          BoxShadow(
                            color: (isCake
                                    ? const Color(0xFFEC4899)
                                    : isPhotoProof
                                        ? const Color(0xFF0284C7)
                                        : isFilled
                                            ? const Color(0xFFEAB308)
                                            : Colors.black)
                                .withValues(alpha: 0.18),
                            blurRadius: 8,
                            offset: const Offset(0, 3),
                          ),
                        ]
                      : const [],
                ),
                child: Center(
                  child: widget.customIcon != null
                      ? IconTheme(
                          data: IconThemeData(size: 19, color: iconColor),
                          child: widget.customIcon!,
                        )
                      : Icon(
                          widget.icon!,
                          size: 19,
                          color: iconColor,
                        ),
                ),
              ),
              if ((widget.badgeCount != null && widget.badgeCount! > 0) || widget.hasBadge)
                Positioned(
                  top: -4,
                  right: -4,
                  child: Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: (widget.badgeCount ?? 0) > 9 ? 5 : 4,
                      vertical: 1.5,
                    ),
                    constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEF4444),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.white, width: 1.5),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFFEF4444).withValues(alpha: 0.4),
                          blurRadius: 4,
                          offset: const Offset(0, 1),
                        ),
                      ],
                    ),
                    child: Center(
                      child: Text(
                        widget.badgeCount != null && widget.badgeCount! > 99
                            ? '99+'
                            : '${widget.badgeCount ?? ''}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          height: 1,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );

    if (widget.tooltip != null && widget.tooltip!.isNotEmpty) {
      buttonWidget = Tooltip(
        message: widget.tooltip!,
        child: buttonWidget,
      );
    }

    return buttonWidget;
  }
}

/// Custom clapperboard tutorial icon matching the film slate with diagonal slashes and play button.
class HygTutorialsIcon extends StatelessWidget {
  const HygTutorialsIcon({
    super.key,
    this.size = 19,
    this.color,
  });

  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final effectiveColor = color ?? IconTheme.of(context).color ?? const Color(0xFF0F172A);
    final effectiveSize = IconTheme.of(context).size ?? size;
    return CustomPaint(
      size: Size(effectiveSize, effectiveSize),
      painter: _TutorialsIconPainter(color: effectiveColor),
    );
  }
}

class _TutorialsIconPainter extends CustomPainter {
  const _TutorialsIconPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 24.0;
    canvas.save();
    canvas.scale(scale, scale);

    final strokePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;

    // Outer rounded rectangle
    final outerRRect = RRect.fromRectAndRadius(
      const Rect.fromLTWH(2.5, 2.5, 19.0, 19.0),
      const Radius.circular(4.5),
    );

    // Draw internal clapperboard lines inside the clipped area
    canvas.save();
    canvas.clipRRect(outerRRect);

    // Top horizontal divider
    canvas.drawLine(
      const Offset(2.0, 8.0),
      const Offset(22.0, 8.0),
      strokePaint,
    );

    // Diagonal slashes in the clapperboard top header
    canvas.drawLine(
      const Offset(7.5, 2.0),
      const Offset(11.5, 8.0),
      strokePaint,
    );
    canvas.drawLine(
      const Offset(13.5, 2.0),
      const Offset(17.5, 8.0),
      strokePaint,
    );

    canvas.restore();

    // Draw the outer rounded rectangle outline
    canvas.drawRRect(outerRRect, strokePaint);

    // Centered hollow play triangle in the bottom portion
    final playPath = Path()
      ..moveTo(10.0, 11.5)
      ..lineTo(16.0, 14.75)
      ..lineTo(10.0, 18.0)
      ..close();

    canvas.drawPath(playPath, strokePaint);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _TutorialsIconPainter oldDelegate) {
    return oldDelegate.color != color;
  }
}

