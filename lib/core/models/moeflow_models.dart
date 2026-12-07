// Wire-accurate (`snake_case`) data models and domain rules for `moeflow-irohamod`.

class PaginatedList<T> {
  const PaginatedList({
    required this.items,
    required this.totalCount,
    required this.page,
    required this.limit,
    required this.pageCount,
  });

  final List<T> items;
  final int totalCount;
  final int page;
  final int limit;
  final int pageCount;

  bool get hasMore => page < pageCount;
}

/// Group & Project RBAC permission IDs matching `backend/app/constants/role.py`.
class MoeflowPermissions {
  static const int access = 1;
  static const int deleteGroup = 5;
  static const int changeGroup = 10;
  static const int checkUser = 101;
  static const int inviteUser = 105;
  static const int deleteUser = 110;
  static const int changeUserRole = 115;

  // Team permissions
  static const int autoBecomeProjectAdmin = 1010;
  static const int createProject = 1090;
  static const int createProjectSet = 1100;
  static const int changeProjectSet = 1110;
  static const int deleteProjectSet = 1120;

  // Project permissions
  static const int finishProject = 1010;
  static const int addFile = 1020;
  static const int moveFile = 1030;
  static const int renameFile = 1040;
  static const int deleteFile = 1050;
  static const int outputTra = 1060;
  static const int addLabel = 1080;
  static const int moveLabel = 1090;
  static const int deleteLabel = 1100;
  static const int addTra = 1110;
  static const int deleteTra = 1120;
  static const int proofreadTra = 1130;
  static const int checkTra = 1140;
  static const int addTarget = 1150;
}

class PermissionEntry {
  const PermissionEntry({
    required this.id,
    required this.name,
    this.intro = '',
  });

  final int id;
  final String name;
  final String intro;

  factory PermissionEntry.fromJson(Map<String, dynamic> json) {
    return PermissionEntry(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: json['name']?.toString() ?? '',
      intro: json['intro']?.toString() ?? '',
    );
  }
}

class MoeflowRole {
  const MoeflowRole({
    required this.id,
    required this.name,
    required this.level,
    required this.system,
    required this.systemCode,
    required this.permissions,
  });

  final String id;
  final String name;
  final int level;
  final bool system;
  final String systemCode;
  final List<PermissionEntry> permissions;

  bool hasPermission(int permId) => permissions.any((p) => p.id == permId);

  factory MoeflowRole.fromJson(Map<String, dynamic> json) {
    final permsRaw = json['permissions'];
    return MoeflowRole(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      level: (json['level'] as num?)?.toInt() ?? 0,
      system: json['system'] == true,
      systemCode: json['system_code']?.toString() ?? '',
      permissions: permsRaw is List
          ? permsRaw
              .whereType<Map>()
              .map((e) => PermissionEntry.fromJson(Map<String, dynamic>.from(e)))
              .toList()
          : const [],
    );
  }
}

class MoeflowUser {
  const MoeflowUser({
    required this.id,
    required this.name,
    this.signature = '',
    this.avatar,
    this.hasAvatar = false,
    this.localeId = 'auto',
    this.admin = false,
    this.email,
    this.lastActiveTime,
    this.role,
  });

  final String id;
  final String name;
  final String signature;
  final String? avatar;
  final bool hasAvatar;
  final String localeId;
  final bool admin;
  final String? email;
  final String? lastActiveTime;
  final MoeflowRole? role;

  factory MoeflowUser.fromJson(Map<String, dynamic> json) {
    final localeObj = json['locale'];
    final localeId = localeObj is Map
        ? (localeObj['id']?.toString() ?? 'auto')
        : (localeObj?.toString() ?? 'auto');
    return MoeflowUser(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      signature: json['signature']?.toString() ?? '',
      avatar: json['avatar']?.toString(),
      hasAvatar: json['has_avatar'] == true,
      localeId: localeId,
      admin: json['admin'] == true,
      email: json['email']?.toString(),
      lastActiveTime: json['last_active_time']?.toString(),
      role: json['role'] is Map
          ? MoeflowRole.fromJson(Map<String, dynamic>.from(json['role'] as Map))
          : null,
    );
  }
}

class CaptchaChallenge {
  const CaptchaChallenge({
    required this.info,
    required this.imageDataUrl,
  });

  final String info;
  final String imageDataUrl;

  factory CaptchaChallenge.fromJson(Map<String, dynamic> json) {
    return CaptchaChallenge(
      info: json['info']?.toString() ?? '',
      imageDataUrl: json['image']?.toString() ?? '',
    );
  }
}

class SiteFlavorInfo {
  const SiteFlavorInfo({
    required this.flavor,
    required this.name,
    required this.version,
    this.mascotUrl = '',
    this.faviconUrl = '',
  });

  final String flavor;
  final String name;
  final String version;
  final String mascotUrl;
  final String faviconUrl;

  bool get isIrohaMod => flavor.toLowerCase().contains('iroha');

  factory SiteFlavorInfo.fromJson(Map<String, dynamic> json, {String mascotUrl = '', String faviconUrl = ''}) {
    return SiteFlavorInfo(
      flavor: json['flavor']?.toString() ?? 'moeflow',
      name: json['name']?.toString() ?? 'MoeFlow',
      version: json['version']?.toString() ?? '',
      mascotUrl: mascotUrl,
      faviconUrl: faviconUrl,
    );
  }
}

class MoeflowLanguage {
  const MoeflowLanguage({
    required this.id,
    required this.code,
    required this.enName,
    required this.loName,
    required this.i18nName,
    this.noSpace = false,
  });

  final String id;
  final String code;
  final String enName;
  final String loName;
  final String i18nName;
  final bool noSpace;

  String displayName(bool isZh) => i18nName.isNotEmpty ? i18nName : (isZh ? loName : enName);

  factory MoeflowLanguage.fromJson(Map<String, dynamic> json) {
    return MoeflowLanguage(
      id: json['id']?.toString() ?? '',
      code: json['code']?.toString() ?? '',
      enName: json['en_name']?.toString() ?? '',
      loName: json['lo_name']?.toString() ?? '',
      i18nName: json['i18n_name']?.toString() ?? '',
      noSpace: json['no_space'] == true,
    );
  }
}

class MoeflowTeam {
  const MoeflowTeam({
    required this.id,
    required this.name,
    this.intro = '',
    this.avatar,
    this.hasAvatar = false,
    this.userCount = 0,
    this.defaultRole = '',
    this.allowApplyType = 2,
    this.applicationCheckType = 2,
    this.role,
  });

  final String id;
  final String name;
  final String intro;
  final String? avatar;
  final bool hasAvatar;
  final int userCount;
  final String defaultRole;
  final int allowApplyType;
  final int applicationCheckType;
  final MoeflowRole? role;

  bool can(int permId, {bool isSiteAdmin = false}) =>
      isSiteAdmin || (role?.hasPermission(permId) ?? false);

  factory MoeflowTeam.fromJson(Map<String, dynamic> json) {
    return MoeflowTeam(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      intro: json['intro']?.toString() ?? '',
      avatar: json['avatar']?.toString(),
      hasAvatar: json['has_avatar'] == true,
      userCount: (json['user_count'] as num?)?.toInt() ?? 0,
      defaultRole: json['default_role']?.toString() ?? '',
      allowApplyType: (json['allow_apply_type'] as num?)?.toInt() ?? 2,
      applicationCheckType: (json['application_check_type'] as num?)?.toInt() ?? 2,
      role: json['role'] is Map
          ? MoeflowRole.fromJson(Map<String, dynamic>.from(json['role'] as Map))
          : null,
    );
  }
}

class MoeflowProjectSet {
  const MoeflowProjectSet({
    required this.id,
    required this.name,
    required this.isDefault,
    this.intro = '',
  });

  final String id;
  final String name;
  final bool isDefault;
  final String intro;

  String displayName(bool isZh) {
    if (isDefault) {
      return isZh ? '未分类项目' : 'Uncategorized';
    }
    return name;
  }

  factory MoeflowProjectSet.fromJson(Map<String, dynamic> json) {
    return MoeflowProjectSet(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      isDefault: json['default'] == true,
      intro: json['intro']?.toString() ?? '',
    );
  }
}

class MoeflowTarget {
  const MoeflowTarget({
    required this.id,
    required this.language,
    this.translatedSourceCount = 0,
    this.checkedSourceCount = 0,
  });

  final String id;
  final MoeflowLanguage language;
  final int translatedSourceCount;
  final int checkedSourceCount;

  factory MoeflowTarget.fromJson(Map<String, dynamic> json) {
    return MoeflowTarget(
      id: json['id']?.toString() ?? '',
      language: json['language'] is Map
          ? MoeflowLanguage.fromJson(Map<String, dynamic>.from(json['language'] as Map))
          : const MoeflowLanguage(id: '', code: 'zh-CN', enName: 'Chinese', loName: '中文', i18nName: '中文'),
      translatedSourceCount: (json['translated_source_count'] as num?)?.toInt() ?? 0,
      checkedSourceCount: (json['checked_source_count'] as num?)?.toInt() ?? 0,
    );
  }
}

class MoeflowProject {
  const MoeflowProject({
    required this.id,
    required this.name,
    this.intro = '',
    this.status = 0,
    this.archived = false,
    this.withProofread = true,
    this.withAuthor = false,
    this.authorLabelTemplate = '',
    this.sourceCount = 0,
    this.translatedSourceCount = 0,
    this.checkedSourceCount = 0,
    this.typesetFileCount = 0,
    this.imageFileCount = 0,
    this.hasOutput = false,
    this.userCount = 1,
    this.allowApplyType = 3,
    this.applicationCheckType = 1,
    this.defaultRole = '',
    this.sourceLanguage,
    this.role,
    this.team,
    this.projectSet,
    this.editTime,
  });

  final String id;
  final String name;
  final String intro;
  final int status; // 0 = WORKING, 1 = FINISHED, 5 = ARCHIVED
  final bool archived;
  final bool withProofread;
  final bool withAuthor;
  final String authorLabelTemplate;
  final int sourceCount;
  final int translatedSourceCount;
  final int checkedSourceCount;
  final int typesetFileCount;
  final int imageFileCount;
  final bool hasOutput;
  final int userCount;
  final int allowApplyType;
  final int applicationCheckType;
  final String defaultRole;
  final MoeflowLanguage? sourceLanguage;
  final MoeflowRole? role;
  final MoeflowTeam? team;
  final MoeflowProjectSet? projectSet;
  final String? editTime;

  bool get isWorking => status == 0 && !archived;
  bool get isFinished => status == 1 && !archived;
  bool get isArchived => archived || status == 5;

  double get translationProgress =>
      sourceCount <= 0 ? 0.0 : (translatedSourceCount / sourceCount).clamp(0.0, 1.0);

  double get proofreadProgress =>
      sourceCount <= 0 ? 0.0 : (checkedSourceCount / sourceCount).clamp(0.0, 1.0);

  double get typesetProgress =>
      imageFileCount <= 0 ? 0.0 : (typesetFileCount / imageFileCount).clamp(0.0, 1.0);

  bool can(int permId, {bool isSiteAdmin = false}) =>
      isSiteAdmin || (role?.hasPermission(permId) ?? false);

  String get roleCode => role?.systemCode ?? '';

  bool canEditTranslatorOrProofreader({bool isSiteAdmin = false}) {
    if (!isWorking) return false;
    if (isSiteAdmin) return true;
    return const {'creator', 'admin', 'coordinator', 'translator', 'proofreader'}
        .contains(roleCode);
  }

  bool canEditTypesetter({bool isSiteAdmin = false}) {
    if (!isWorking) return false;
    if (isSiteAdmin) return true;
    return const {'creator', 'admin', 'coordinator', 'picture_editor'}
        .contains(roleCode);
  }

  bool canEditOriginalAuthor({bool isSiteAdmin = false}) {
    if (!isWorking || !withAuthor) return false;
    if (isSiteAdmin) return true;
    return const {'creator', 'admin', 'coordinator', 'translator', 'proofreader'}
        .contains(roleCode);
  }

  bool canUndoCompletion({bool isSiteAdmin = false}) {
    if (!isWorking) return false;
    if (isSiteAdmin) return true;
    return const {'creator', 'admin', 'coordinator'}.contains(roleCode);
  }

  factory MoeflowProject.fromJson(Map<String, dynamic> json) {
    return MoeflowProject(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      intro: json['intro']?.toString() ?? '',
      status: (json['status'] as num?)?.toInt() ?? 0,
      archived: json['archived'] == true || (json['status'] as num?)?.toInt() == 5,
      withProofread: json['with_proofread'] != false,
      withAuthor: json['with_author'] == true,
      authorLabelTemplate: json['author_label_template']?.toString() ?? '',
      sourceCount: (json['source_count'] as num?)?.toInt() ?? 0,
      translatedSourceCount: (json['translated_source_count'] as num?)?.toInt() ?? 0,
      checkedSourceCount: (json['checked_source_count'] as num?)?.toInt() ?? 0,
      typesetFileCount: (json['typeset_file_count'] as num?)?.toInt() ?? 0,
      imageFileCount: (json['image_file_count'] as num?)?.toInt() ?? 0,
      hasOutput: json['has_output'] == true,
      userCount: (json['user_count'] as num?)?.toInt() ?? 1,
      allowApplyType: (json['allow_apply_type'] as num?)?.toInt() ?? 3,
      applicationCheckType: (json['application_check_type'] as num?)?.toInt() ?? 1,
      defaultRole: json['default_role']?.toString() ?? '',
      sourceLanguage: json['source_language'] is Map
          ? MoeflowLanguage.fromJson(Map<String, dynamic>.from(json['source_language'] as Map))
          : null,
      role: json['role'] is Map
          ? MoeflowRole.fromJson(Map<String, dynamic>.from(json['role'] as Map))
          : null,
      team: json['team'] is Map
          ? MoeflowTeam.fromJson(Map<String, dynamic>.from(json['team'] as Map))
          : null,
      projectSet: json['project_set'] is Map
          ? MoeflowProjectSet.fromJson(Map<String, dynamic>.from(json['project_set'] as Map))
          : null,
      editTime: json['edit_time']?.toString(),
    );
  }
}

/// Exact implementation of `renderAuthorTemplatePreview` / `render_author_label`
/// in `moeflow-irohamod`:
/// - Allowed placeholders: `{翻译}`, `{嵌字}`, `{原作者}`
/// - Lines containing placeholders where ALL referenced placeholders are empty are omitted.
/// - Pure-text lines (e.g. `B站@BA校委会`) are always preserved.
class AuthorTemplateHelper {
  static const Set<String> allowedPlaceholders = {'{翻译}', '{嵌字}', '{原作者}'};
  static final RegExp _tokenRegex = RegExp(r'\{[^}]*\}');

  /// Returns list of invalid `{...}` tokens if any exist; empty if valid.
  static List<String> findInvalidTokens(String template) {
    final invalid = <String>[];
    for (final match in _tokenRegex.allMatches(template)) {
      final token = match.group(0)!;
      if (!allowedPlaceholders.contains(token) && !invalid.contains(token)) {
        invalid.add(token);
      }
    }
    return invalid;
  }

  static String renderPreview({
    required String template,
    required String translator,
    required String typesetter,
    required String originalAuthor,
  }) {
    final normalized = template.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final cleanTranslator = translator.trim();
    final cleanTypesetter = typesetter.trim();
    final cleanAuthor = originalAuthor.trim();

    if (normalized.trim().isEmpty) {
      return cleanAuthor;
    }

    final values = <String, String>{
      '{翻译}': cleanTranslator,
      '{嵌字}': cleanTypesetter,
      '{原作者}': cleanAuthor,
    };

    final outputLines = <String>[];
    for (final rawLine in normalized.split('\n')) {
      final referenced = allowedPlaceholders.where((tok) => rawLine.contains(tok)).toList();
      if (referenced.isNotEmpty) {
        final allEmpty = referenced.every((tok) => (values[tok] ?? '').isEmpty);
        if (allEmpty) {
          continue;
        }
      }
      var rendered = rawLine;
      values.forEach((tok, val) {
        rendered = rendered.replaceAll(tok, val);
      });
      outputLines.add(rendered.replaceFirst(RegExp(r'\s+$'), ''));
    }

    return outputLines.join('\n').replaceAll(RegExp(r'^\n+|\n+$'), '');
  }
}

class MoeflowFile {
  const MoeflowFile({
    required this.id,
    required this.name,
    this.saveName = '',
    this.type = 2,
    this.availableInProject = true,
    this.sourceCount = 0,
    this.translatedSourceCount = 0,
    this.checkedSourceCount = 0,
    this.targetTranslatedCount,
    this.targetCheckedCount,
    this.fileNotExistReason = 0,
    this.safeStatus = 4,
    this.translator = '',
    this.proofreader = '',
    this.typesetter = '',
    this.originalAuthor = '',
    this.url = '',
    this.coverUrl = '',
    this.safeCheckUrl = '',
    this.projectId,
    this.prevImageId,
    this.nextImageId,
  });

  final String id;
  final String name;
  final String saveName;
  final int type; // 1=FOLDER, 2=IMAGE, 3=TEXT
  final bool availableInProject;
  final int sourceCount;
  final int translatedSourceCount;
  final int checkedSourceCount;
  final int? targetTranslatedCount;
  final int? targetCheckedCount;
  final int fileNotExistReason; // 1=NOT_UPLOAD, 2=FINISH, 4=BLOCK
  final int safeStatus; // 3=NEED_HUMAN_CHECK, 4=SAFE, 5=BLOCK
  final String translator;
  final String proofreader;
  final String typesetter;
  final String originalAuthor;
  final String url;
  final String coverUrl;
  final String safeCheckUrl;
  final String? projectId;
  final String? prevImageId;
  final String? nextImageId;

  bool get isImage => type == 2;
  bool get isGeneratingCover => coverUrl == 'generating';
  bool get isBlocked => safeStatus == 5 || fileNotExistReason == 4;
  bool get isPendingReview => safeStatus == 3;
  bool get isWaitingUpload => fileNotExistReason == 1;
  bool get isTypesetCompleted => typesetter.trim().isNotEmpty;

  int get effectiveTranslatedCount => targetTranslatedCount ?? translatedSourceCount;
  int get effectiveCheckedCount => targetCheckedCount ?? checkedSourceCount;

  MoeflowFile copyWith({
    String? name,
    String? translator,
    String? proofreader,
    String? typesetter,
    String? originalAuthor,
    int? sourceCount,
    int? targetTranslatedCount,
    int? targetCheckedCount,
  }) {
    return MoeflowFile(
      id: id,
      name: name ?? this.name,
      saveName: saveName,
      type: type,
      availableInProject: availableInProject,
      sourceCount: sourceCount ?? this.sourceCount,
      translatedSourceCount: translatedSourceCount,
      checkedSourceCount: checkedSourceCount,
      targetTranslatedCount: targetTranslatedCount ?? this.targetTranslatedCount,
      targetCheckedCount: targetCheckedCount ?? this.targetCheckedCount,
      fileNotExistReason: fileNotExistReason,
      safeStatus: safeStatus,
      translator: translator ?? this.translator,
      proofreader: proofreader ?? this.proofreader,
      typesetter: typesetter ?? this.typesetter,
      originalAuthor: originalAuthor ?? this.originalAuthor,
      url: url,
      coverUrl: coverUrl,
      safeCheckUrl: safeCheckUrl,
      projectId: projectId,
      prevImageId: prevImageId,
      nextImageId: nextImageId,
    );
  }

  factory MoeflowFile.fromJson(Map<String, dynamic> json) {
    final cache = json['file_target_cache'];
    return MoeflowFile(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      saveName: json['save_name']?.toString() ?? '',
      type: (json['type'] as num?)?.toInt() ?? 2,
      availableInProject: json['available_in_project'] != false,
      sourceCount: (json['source_count'] as num?)?.toInt() ?? 0,
      translatedSourceCount: (json['translated_source_count'] as num?)?.toInt() ?? 0,
      checkedSourceCount: (json['checked_source_count'] as num?)?.toInt() ?? 0,
      targetTranslatedCount: cache is Map
          ? (cache['translated_source_count'] as num?)?.toInt()
          : null,
      targetCheckedCount: cache is Map
          ? (cache['checked_source_count'] as num?)?.toInt()
          : null,
      fileNotExistReason: (json['file_not_exist_reason'] as num?)?.toInt() ?? 0,
      safeStatus: (json['safe_status'] as num?)?.toInt() ?? 4,
      translator: json['translator']?.toString() ?? '',
      proofreader: json['proofreader']?.toString() ?? '',
      typesetter: json['typesetter']?.toString() ?? '',
      originalAuthor: json['original_author']?.toString() ?? '',
      url: json['url']?.toString() ?? '',
      coverUrl: json['cover_url']?.toString() ?? '',
      safeCheckUrl: json['safe_check_url']?.toString() ?? '',
      projectId: json['project_id']?.toString(),
      prevImageId: json['prev_image'] is Map ? json['prev_image']['id']?.toString() : null,
      nextImageId: json['next_image'] is Map ? json['next_image']['id']?.toString() : null,
    );
  }
}

class TranslationItem {
  const TranslationItem({
    required this.id,
    required this.sourceId,
    this.content = '',
    this.proofreadContent = '',
    this.selected = false,
    this.mt = false,
    this.user,
    this.proofreader,
    this.editTime = '',
  });

  final String id;
  final String sourceId;
  final String content;
  final String proofreadContent;
  final bool selected;
  final bool mt;
  final MoeflowUser? user;
  final MoeflowUser? proofreader;
  final String editTime;

  String get displayText => proofreadContent.isNotEmpty ? proofreadContent : content;

  bool get hasAnyText => content.trim().isNotEmpty || proofreadContent.trim().isNotEmpty;

  TranslationItem copyWith({
    String? content,
    String? proofreadContent,
    bool? selected,
  }) {
    return TranslationItem(
      id: id,
      sourceId: sourceId,
      content: content ?? this.content,
      proofreadContent: proofreadContent ?? this.proofreadContent,
      selected: selected ?? this.selected,
      mt: mt,
      user: user,
      proofreader: proofreader,
      editTime: editTime,
    );
  }

  factory TranslationItem.fromJson(Map<String, dynamic> json) {
    return TranslationItem(
      id: json['id']?.toString() ?? '',
      sourceId: json['source_id']?.toString() ?? '',
      content: json['content']?.toString() ?? '',
      proofreadContent: json['proofread_content']?.toString() ?? '',
      selected: json['selected'] == true,
      mt: json['mt'] == true,
      user: json['user'] is Map
          ? MoeflowUser.fromJson(Map<String, dynamic>.from(json['user'] as Map))
          : null,
      proofreader: json['proofreader'] is Map
          ? MoeflowUser.fromJson(Map<String, dynamic>.from(json['proofreader'] as Map))
          : null,
      editTime: json['edit_time']?.toString() ?? '',
    );
  }
}

class SourceTip {
  const SourceTip({
    required this.id,
    required this.content,
    this.user,
  });

  final String id;
  final String content;
  final MoeflowUser? user;

  factory SourceTip.fromJson(Map<String, dynamic> json) {
    return SourceTip(
      id: json['id']?.toString() ?? '',
      content: json['content']?.toString() ?? '',
      user: json['user'] is Map
          ? MoeflowUser.fromJson(Map<String, dynamic>.from(json['user'] as Map))
          : null,
    );
  }
}

class SourceMarker {
  const SourceMarker({
    required this.id,
    required this.x,
    required this.y,
    required this.rank,
    this.content = '',
    this.positionType = 1,
    this.kind = 'text',
    this.myTranslation,
    this.translations = const [],
    this.tips = const [],
    this.hasOtherLanguageTranslation = false,
  });

  final String id;
  final double x; // normalized [0.0, 1.0]
  final double y; // normalized [0.0, 1.0]
  final int rank;
  final String content;
  final int positionType; // 1 = inside (框内), 2 = outside (框外)
  final String kind; // 'text' | 'author'
  final TranslationItem? myTranslation;
  final List<TranslationItem> translations;
  final List<SourceTip> tips;
  final bool hasOtherLanguageTranslation;

  bool get isAuthor => kind == 'author';
  bool get isInside => positionType == 1;
  bool get isOutside => positionType == 2;

  List<TranslationItem> get allTranslations {
    final combined = <TranslationItem>[
      ?myTranslation,
      ...translations,
    ];
    return combined;
  }

  /// Mirrors `getBestTranslation` in `frontend/src/utils/source.ts`.
  TranslationItem? get bestTranslation {
    final valid = allTranslations
        .where((t) => t.content.isNotEmpty || t.proofreadContent.isNotEmpty || t.selected)
        .toList();
    if (valid.isEmpty) return null;
    valid.sort((a, b) {
      if (a.selected != b.selected) {
        return a.selected ? -1 : 1;
      }
      return b.editTime.compareTo(a.editTime);
    });
    return valid.first;
  }

  bool get isChecked => allTranslations.any((t) => t.selected);
  bool get isTranslated => bestTranslation != null && bestTranslation!.displayText.trim().isNotEmpty;

  SourceMarker copyWith({
    double? x,
    double? y,
    int? rank,
    String? content,
    int? positionType,
    TranslationItem? myTranslation,
    List<TranslationItem>? translations,
  }) {
    return SourceMarker(
      id: id,
      x: x ?? this.x,
      y: y ?? this.y,
      rank: rank ?? this.rank,
      content: content ?? this.content,
      positionType: positionType ?? this.positionType,
      kind: kind,
      myTranslation: myTranslation ?? this.myTranslation,
      translations: translations ?? this.translations,
      tips: tips,
      hasOtherLanguageTranslation: hasOtherLanguageTranslation,
    );
  }

  /// Orders `[...textSources, ...authorSources]` preserving relative `rank` order.
  static List<SourceMarker> orderForDisplay(List<SourceMarker> raw) {
    final sorted = [...raw]..sort((a, b) => a.rank.compareTo(b.rank));
    final textItems = sorted.where((s) => !s.isAuthor).toList();
    final authorItems = sorted.where((s) => s.isAuthor).toList();
    return [...textItems, ...authorItems];
  }

  factory SourceMarker.fromJson(Map<String, dynamic> json) {
    final trList = json['translations'];
    final tipList = json['tips'];
    return SourceMarker(
      id: json['id']?.toString() ?? '',
      x: ((json['x'] as num?)?.toDouble() ?? 0.5).clamp(0.0, 1.0),
      y: ((json['y'] as num?)?.toDouble() ?? 0.5).clamp(0.0, 1.0),
      rank: (json['rank'] as num?)?.toInt() ?? 0,
      content: json['content']?.toString() ?? '',
      positionType: (json['position_type'] as num?)?.toInt() ?? 1,
      kind: json['kind']?.toString() ?? 'text',
      myTranslation: json['my_translation'] is Map
          ? TranslationItem.fromJson(Map<String, dynamic>.from(json['my_translation'] as Map))
          : null,
      translations: trList is List
          ? trList
              .whereType<Map>()
              .map((e) => TranslationItem.fromJson(Map<String, dynamic>.from(e)))
              .toList()
          : const [],
      tips: tipList is List
          ? tipList
              .whereType<Map>()
              .map((e) => SourceTip.fromJson(Map<String, dynamic>.from(e)))
              .toList()
          : const [],
      hasOtherLanguageTranslation: json['has_other_language_translation'] == true,
    );
  }
}

class OutputJob {
  const OutputJob({
    required this.id,
    required this.type,
    required this.status,
    this.createTime = '',
    this.link,
    this.typesetterMarkedCount,
  });

  final String id;
  final int type; // 0 = ALL (ZIP), 1 = ONLY_TEXT (LabelPlus TXT)
  final int status; // 0=QUEUING, 1=DOWNLOADING, 2=TRANSLATION_OUTPUTING, 3=ZIPING, 4=SUCCEEDED, 5=ERROR
  final String createTime;
  final String? link;
  final int? typesetterMarkedCount;

  bool get isSucceeded => status == 4;
  bool get isError => status == 5;
  bool get isRunning => status != 4 && status != 5;

  String statusLabel(bool isZh) {
    switch (status) {
      case 0:
        return isZh ? '排队中' : 'Queued';
      case 1:
        return isZh ? '拉取图片中' : 'Fetching images';
      case 2:
        return isZh ? '生成译文中' : 'Generating LabelPlus';
      case 3:
        return isZh ? '打包压缩中' : 'Packaging ZIP';
      case 4:
        return isZh ? '已完成' : 'Ready';
      case 5:
        return isZh ? '导出失败' : 'Failed';
      default:
        return isZh ? '处理中' : 'Processing';
    }
  }

  factory OutputJob.fromJson(Map<String, dynamic> json) {
    return OutputJob(
      id: json['id']?.toString() ?? '',
      type: (json['type'] as num?)?.toInt() ?? 0,
      status: (json['status'] as num?)?.toInt() ?? 0,
      createTime: json['create_time']?.toString() ?? '',
      link: json['link']?.toString(),
      typesetterMarkedCount: (json['typesetter_marked_count'] as num?)?.toInt(),
    );
  }
}

class MediaImportTaskStatus {
  const MediaImportTaskStatus({
    required this.taskId,
    required this.total,
    required this.done,
    required this.imported,
    required this.duplicated,
    required this.failed,
    required this.finished,
    this.error = '',
    this.failures = const [],
  });

  final String taskId;
  final int total;
  final int done;
  final int imported;
  final int duplicated;
  final int failed;
  final bool finished;
  final String error;
  final List<String> failures;

  double get progress => total <= 0 ? 0.0 : (done / total).clamp(0.0, 1.0);

  factory MediaImportTaskStatus.fromJson(Map<String, dynamic> json) {
    final rawFailures = json['failures'];
    return MediaImportTaskStatus(
      taskId: json['task_id']?.toString() ?? '',
      total: (json['total'] as num?)?.toInt() ?? 0,
      done: (json['done'] as num?)?.toInt() ?? 0,
      imported: (json['imported'] as num?)?.toInt() ?? 0,
      duplicated: (json['duplicated'] as num?)?.toInt() ?? 0,
      failed: (json['failed'] as num?)?.toInt() ?? 0,
      finished: json['finished'] == true,
      error: json['error']?.toString() ?? '',
      failures: rawFailures is List
          ? rawFailures.map((f) {
              if (f is Map) {
                return '#${f['index'] ?? '?'}: ${f['reason'] ?? 'failed'}';
              }
              return f.toString();
            }).toList()
          : const [],
    );
  }
}

class FileSearchHit {
  const FileSearchHit({
    required this.id,
    required this.name,
    required this.projectId,
    required this.projectName,
    required this.projectSetId,
    required this.projectSetName,
    required this.teamId,
    required this.teamName,
    required this.canAccess,
  });

  final String id;
  final String name;
  final String projectId;
  final String projectName;
  final String projectSetId;
  final String projectSetName;
  final String teamId;
  final String teamName;
  final bool canAccess;

  factory FileSearchHit.fromJson(Map<String, dynamic> json) {
    return FileSearchHit(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      projectId: json['project_id']?.toString() ?? '',
      projectName: json['project_name']?.toString() ?? '',
      projectSetId: json['project_set_id']?.toString() ?? '',
      projectSetName: json['project_set_name']?.toString() ?? '',
      teamId: json['team_id']?.toString() ?? '',
      teamName: json['team_name']?.toString() ?? '',
      canAccess: json['can_access'] != false,
    );
  }
}

class MoeflowNotice {
  const MoeflowNotice({
    required this.id,
    required this.title,
    required this.content,
    this.enabled = true,
    this.createTime,
    this.createUserName = '',
    this.read = false,
  });

  final String id;
  final String title;
  final String content;
  final bool enabled;
  final String? createTime;
  final String createUserName;
  final bool read;

  MoeflowNotice copyWith({bool? read, bool? enabled}) {
    return MoeflowNotice(
      id: id,
      title: title,
      content: content,
      enabled: enabled ?? this.enabled,
      createTime: createTime,
      createUserName: createUserName,
      read: read ?? this.read,
    );
  }

  factory MoeflowNotice.fromJson(Map<String, dynamic> json) {
    return MoeflowNotice(
      id: json['id']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      content: json['content']?.toString() ?? '',
      enabled: json['enabled'] != false,
      createTime: json['create_time']?.toString(),
      createUserName: json['create_user_name']?.toString() ?? '',
      read: json['read'] == true,
    );
  }
}

enum AiTranslateBackend {
  openaiApi,
  codexCli,
  dshCli,
  agyAcp,
}

extension AiTranslateBackendExt on AiTranslateBackend {
  String get wireName => switch (this) {
        AiTranslateBackend.openaiApi => 'openai_api',
        AiTranslateBackend.codexCli => 'codex',
        AiTranslateBackend.dshCli => 'dsh',
        AiTranslateBackend.agyAcp => 'agy_acp',
      };

  static AiTranslateBackend fromWireName(String? raw) => switch (raw?.trim()) {
        'codex' => AiTranslateBackend.codexCli,
        'dsh' => AiTranslateBackend.dshCli,
        'agy_acp' || 'agy-acp' => AiTranslateBackend.agyAcp,
        _ => AiTranslateBackend.openaiApi,
      };

  String shortLabel(bool isZh) => switch (this) {
        AiTranslateBackend.openaiApi => isZh ? 'API 接口' : 'HTTP API',
        AiTranslateBackend.codexCli => 'Codex',
        AiTranslateBackend.dshCli => 'DSH',
        AiTranslateBackend.agyAcp => 'AGY-ACP',
      };

  String defaultCommandHint() => switch (this) {
        AiTranslateBackend.openaiApi => '',
        AiTranslateBackend.codexCli => 'codex',
        AiTranslateBackend.dshCli => 'dsh',
        AiTranslateBackend.agyAcp => 'agy',
      };
}

class LlmPresetConfig {
  const LlmPresetConfig({
    required this.provider,
    required this.model,
    required this.baseUrl,
    this.apiKey = '',
    this.extraPrompt = '',
    this.useAdminKey = false,
    this.backend = AiTranslateBackend.openaiApi,
    this.cliCommand = '',
  });

  final String provider;
  final String model;
  final String baseUrl;
  final String apiKey;
  final String extraPrompt;
  final bool useAdminKey;
  final AiTranslateBackend backend;
  final String cliCommand;

  bool get isLocalAgent => backend != AiTranslateBackend.openaiApi;

  bool get isConfigured => isLocalAgent
      ? true
      : (model.trim().isNotEmpty && baseUrl.trim().isNotEmpty && apiKey.trim().isNotEmpty);

  LlmPresetConfig copyWith({
    String? provider,
    String? model,
    String? baseUrl,
    String? apiKey,
    String? extraPrompt,
    bool? useAdminKey,
    AiTranslateBackend? backend,
    String? cliCommand,
  }) {
    return LlmPresetConfig(
      provider: provider ?? this.provider,
      model: model ?? this.model,
      baseUrl: baseUrl ?? this.baseUrl,
      apiKey: apiKey ?? this.apiKey,
      extraPrompt: extraPrompt ?? this.extraPrompt,
      useAdminKey: useAdminKey ?? this.useAdminKey,
      backend: backend ?? this.backend,
      cliCommand: cliCommand ?? this.cliCommand,
    );
  }

  Map<String, dynamic> toJson() => {
        'provider': provider,
        'model': model,
        'base_url': baseUrl,
        'api_key': apiKey,
        'extra_prompt': extraPrompt,
        'use_admin_key': useAdminKey,
        'backend': backend.wireName,
        'cli_command': cliCommand,
      };

  factory LlmPresetConfig.fromJson(Map<String, dynamic> json) {
    return LlmPresetConfig(
      provider: json['provider']?.toString() ?? 'Custom',
      model: json['model']?.toString() ?? '',
      baseUrl: (json['base_url'] ?? json['baseUrl'])?.toString() ?? '',
      apiKey: (json['api_key'] ?? json['apiKey'])?.toString() ?? '',
      extraPrompt: (json['extra_prompt'] ?? json['extraPrompt'])?.toString() ?? '',
      useAdminKey: json['use_admin_key'] == true || json['useAdminKey'] == true,
      backend: AiTranslateBackendExt.fromWireName(json['backend']?.toString()),
      cliCommand: (json['cli_command'] ?? json['cliCommand'])?.toString() ?? '',
    );
  }

  static const List<LlmPresetConfig> builtinFallbacks = [
    LlmPresetConfig(
      provider: 'Google',
      model: 'gemini-3.5-flash',
      baseUrl: 'https://generativelanguage.googleapis.com/v1beta/openai/',
    ),
    LlmPresetConfig(
      provider: 'OpenAI',
      model: 'gpt-5.6-sol',
      baseUrl: 'https://api.openai.com/v1/',
    ),
    LlmPresetConfig(
      provider: 'Anthropic',
      model: 'claude-sonnet-4-6',
      baseUrl: 'https://api.anthropic.com/v1/',
    ),
    LlmPresetConfig(
      provider: 'Deepseek',
      model: 'deepseek-v4-flash-vision-exp',
      baseUrl: 'https://api.deepseek.com/v1/',
    ),
  ];
}

// ---------------------------------------------------------------------------
// Admin Backend Models (Site Administrator Console)
// ---------------------------------------------------------------------------

class AdminTeamSummary {
  const AdminTeamSummary({
    required this.id,
    required this.name,
    this.projectSetCount = 0,
    this.projectCount = 0,
    this.imageCount = 0,
  });

  final String id;
  final String name;
  final int projectSetCount;
  final int projectCount;
  final int imageCount;

  factory AdminTeamSummary.fromJson(Map<String, dynamic> json) {
    return AdminTeamSummary(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      projectSetCount: (json['project_set_count'] as num?)?.toInt() ?? 0,
      projectCount: (json['project_count'] as num?)?.toInt() ?? 0,
      imageCount: (json['image_count'] as num?)?.toInt() ?? 0,
    );
  }
}

class AdminStorageUsage {
  const AdminStorageUsage({
    this.storageType = '',
    this.total = 0,
    this.used = 0,
    this.free = 0,
  });

  final String storageType;
  final int total;
  final int used;
  final int free;

  factory AdminStorageUsage.fromJson(Map<String, dynamic> json) {
    return AdminStorageUsage(
      storageType: json['storage_type']?.toString() ?? '',
      total: (json['total'] as num?)?.toInt() ?? 0,
      used: (json['used'] as num?)?.toInt() ?? 0,
      free: (json['free'] as num?)?.toInt() ?? 0,
    );
  }
}

class AdminSystemStatus {
  const AdminSystemStatus({
    this.cpuPercent,
    this.memoryPercent,
    this.diskPercent,
    this.systemVersion,
    this.storageType = '',
  });

  final double? cpuPercent;
  final double? memoryPercent;
  final double? diskPercent;
  final String? systemVersion;
  final String storageType;

  factory AdminSystemStatus.fromJson(Map<String, dynamic> json) {
    return AdminSystemStatus(
      cpuPercent: (json['cpu_percent'] as num?)?.toDouble(),
      memoryPercent: (json['memory_percent'] as num?)?.toDouble(),
      diskPercent: (json['disk_percent'] as num?)?.toDouble(),
      systemVersion: json['system_version']?.toString(),
      storageType: json['storage_type']?.toString() ?? '',
    );
  }
}

class AdminContributionStat {
  const AdminContributionStat({
    required this.userId,
    required this.name,
    this.email = '',
    this.translatorCount = 0,
    this.proofreaderCount = 0,
    this.typesetterCount = 0,
    this.total = 0,
  });

  final String userId;
  final String name;
  final String email;
  final int translatorCount;
  final int proofreaderCount;
  final int typesetterCount;
  final int total;

  factory AdminContributionStat.fromJson(Map<String, dynamic> json) {
    return AdminContributionStat(
      userId: json['user_id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      email: json['email']?.toString() ?? '',
      translatorCount: (json['translator_count'] as num?)?.toInt() ?? 0,
      proofreaderCount: (json['proofreader_count'] as num?)?.toInt() ?? 0,
      typesetterCount: (json['typesetter_count'] as num?)?.toInt() ?? 0,
      total: (json['total'] as num?)?.toInt() ?? 0,
    );
  }
}

class AdminInviteCode {
  const AdminInviteCode({
    required this.id,
    required this.code,
    this.teamId,
    this.teamName = '',
    this.role = '',
    this.enabled = true,
    this.useCount = 0,
    this.createTime,
  });

  final String id;
  final String code;
  final String? teamId;
  final String teamName;
  final String role;
  final bool enabled;
  final int useCount;
  final String? createTime;

  factory AdminInviteCode.fromJson(Map<String, dynamic> json) {
    return AdminInviteCode(
      id: json['id']?.toString() ?? '',
      code: json['code']?.toString() ?? '',
      teamId: json['team_id']?.toString(),
      teamName: json['team_name']?.toString() ?? '',
      role: json['role']?.toString() ?? '',
      enabled: json['enabled'] != false,
      useCount: (json['use_count'] as num?)?.toInt() ?? 0,
      createTime: json['create_time']?.toString(),
    );
  }
}

class AdminSiteSetting {
  const AdminSiteSetting({
    this.onlyAllowAdminCreateTeam = false,
    this.autoJoinTeamIds = const [],
    this.downloadProxy = '',
    this.blueskyAnonymous = true,
    this.blueskyHandle = '',
    this.blueskyAppPassword = '',
    this.twitterAuth = '',
    this.twitterCt0 = '',
    this.pixivSession = '',
    this.llmPresets = const [],
  });

  final bool onlyAllowAdminCreateTeam;
  final List<String> autoJoinTeamIds;
  final String downloadProxy;
  final bool blueskyAnonymous;
  final String blueskyHandle;
  final String blueskyAppPassword;
  final String twitterAuth;
  final String twitterCt0;
  final String pixivSession;
  final List<LlmPresetConfig> llmPresets;

  Map<String, dynamic> toJson() => {
        'only_allow_admin_create_team': onlyAllowAdminCreateTeam,
        'auto_join_team_ids': autoJoinTeamIds,
        'download_proxy': downloadProxy,
        'bluesky_anonymous': blueskyAnonymous,
        'bluesky_handle': blueskyHandle,
        'bluesky_app_password': blueskyAppPassword,
        'twitter_auth': twitterAuth,
        'twitter_ct0': twitterCt0,
        'pixiv_session': pixivSession,
        'llm_presets': [
          for (final p in llmPresets)
            {
              'provider': p.provider,
              'model': p.model,
              'base_url': p.baseUrl,
              'api_key': p.apiKey,
              'use_admin_key': p.useAdminKey,
            },
        ],
      };

  factory AdminSiteSetting.fromJson(Map<String, dynamic> json) {
    final rawTeams = json['auto_join_team_ids'];
    final rawPresets = json['llm_presets'];
    return AdminSiteSetting(
      onlyAllowAdminCreateTeam: json['only_allow_admin_create_team'] == true,
      autoJoinTeamIds: rawTeams is List ? rawTeams.map((e) => e.toString()).toList() : const [],
      downloadProxy: json['download_proxy']?.toString() ?? '',
      blueskyAnonymous: json['bluesky_anonymous'] != false,
      blueskyHandle: json['bluesky_handle']?.toString() ?? '',
      blueskyAppPassword: json['bluesky_app_password']?.toString() ?? '',
      twitterAuth: json['twitter_auth']?.toString() ?? '',
      twitterCt0: json['twitter_ct0']?.toString() ?? '',
      pixivSession: json['pixiv_session']?.toString() ?? '',
      llmPresets: rawPresets is List
          ? rawPresets
              .whereType<Map>()
              .map((e) => LlmPresetConfig.fromJson(Map<String, dynamic>.from(e)))
              .toList()
          : const [],
    );
  }
}

class AdminActionLog {
  const AdminActionLog({
    required this.id,
    this.userName = '',
    this.actionType = '',
    this.resourceType = '',
    this.resourceName = '',
    this.method = '',
    this.path = '',
    this.ip = '',
    this.statusCode = 200,
    this.createTime = '',
  });

  final String id;
  final String userName;
  final String actionType;
  final String resourceType;
  final String resourceName;
  final String method;
  final String path;
  final String ip;
  final int statusCode;
  final String createTime;

  factory AdminActionLog.fromJson(Map<String, dynamic> json) {
    return AdminActionLog(
      id: json['id']?.toString() ?? '',
      userName: json['user_name']?.toString() ?? '',
      actionType: json['action_type']?.toString() ?? '',
      resourceType: json['resource_type']?.toString() ?? '',
      resourceName: json['resource_name']?.toString() ?? '',
      method: json['method']?.toString() ?? '',
      path: json['path']?.toString() ?? '',
      ip: json['ip']?.toString() ?? '',
      statusCode: (json['status_code'] as num?)?.toInt() ?? 200,
      createTime: json['create_time']?.toString() ?? '',
    );
  }
}

class AdminErrorLog {
  const AdminErrorLog({
    required this.id,
    this.errorType = '',
    this.errorClass = '',
    this.errorMessage = '',
    this.userName = '',
    this.method = '',
    this.path = '',
    this.statusCode = 500,
    this.resolved = false,
    this.resolvedNote = '',
    this.createTime = '',
  });

  final String id;
  final String errorType;
  final String errorClass;
  final String errorMessage;
  final String userName;
  final String method;
  final String path;
  final int statusCode;
  final bool resolved;
  final String resolvedNote;
  final String createTime;

  factory AdminErrorLog.fromJson(Map<String, dynamic> json) {
    return AdminErrorLog(
      id: json['id']?.toString() ?? '',
      errorType: json['error_type']?.toString() ?? '',
      errorClass: json['error_class']?.toString() ?? '',
      errorMessage: json['error_message']?.toString() ?? '',
      userName: json['user_name']?.toString() ?? '',
      method: json['method']?.toString() ?? '',
      path: json['path']?.toString() ?? '',
      statusCode: (json['status_code'] as num?)?.toInt() ?? 500,
      resolved: json['resolved'] == true,
      resolvedNote: json['resolved_note']?.toString() ?? '',
      createTime: json['create_time']?.toString() ?? '',
    );
  }
}
