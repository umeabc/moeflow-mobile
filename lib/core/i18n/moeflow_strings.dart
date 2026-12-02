import 'package:flutter/widgets.dart';

/// Lightweight bilingual (`zh` / `en`) string catalog tailored to `moeflow-irohamod`.
/// Supports runtime overrides from `/v1/site/custom-messages`.
class MoeflowStrings {
  MoeflowStrings(this.localeCode, [this.customOverrides = const {}]);

  final String localeCode;
  final Map<String, String> customOverrides;

  bool get isZh => localeCode.toLowerCase().startsWith('zh');

  static MoeflowStrings of(BuildContext context, [Map<String, String> overrides = const {}]) {
    final locale = Localizations.maybeLocaleOf(context);
    final code = locale?.languageCode ?? 'zh';
    return MoeflowStrings(code, overrides);
  }

  String t(String key, {String? zh, String? en}) {
    final custom = customOverrides[key];
    if (custom != null && custom.trim().isNotEmpty) {
      return custom;
    }
    if (isZh) {
      return zh ?? _zhDefaults[key] ?? en ?? key;
    }
    return en ?? _enDefaults[key] ?? zh ?? key;
  }

  String get siteName => t('site.name', zh: '萌翻', en: 'MoeFlow');
  String get siteSlogan => t('site.slogan', zh: '让漫画翻译协作加速！', en: 'Accelerate Manga Translation!');

  static const Map<String, String> _zhDefaults = {
    'site.name': '萌翻',
    'site.slogan': '让翻译加速！',
    'auth.serverUrl': '服务器地址',
    'auth.serverHint': '例如 https://moeflow.example.com',
    'auth.connectTest': '检测连接',
    'auth.connectedIroha': '已连接 irohamod 服务端',
    'auth.login': '登录',
    'auth.register': '邀请码注册',
    'auth.email': '邮箱',
    'auth.username': '用户名',
    'auth.password': '密码',
    'auth.captcha': '图形验证码',
    'auth.inviteCode': '邀请码（必填，8位）',
    'auth.forgotTip': '忘记密码？请联系站点管理员为您重置密码。',
    'nav.projects': '项目',
    'nav.teams': '团队',
    'nav.search': '检索',
    'nav.me': '我的',
    'project.working': '进行中',
    'project.finishedAndArchived': '已完结 / 归档',
    'project.archived': '已归档',
    'project.finished': '已完结',
    'project.uncategorized': '未分类项目',
    'role.translator': '翻译',
    'role.proofreader': '校对',
    'role.typesetter': '嵌字',
    'role.author': '原作者',
    'editor.modeTranslate': '翻译',
    'editor.modeProofread': '校对',
    'editor.modeOverview': '全局',
    'editor.inside': '框内',
    'editor.outside': '框外',
    'editor.authorReadonly': '作者信息（只读）',
  };

  static const Map<String, String> _enDefaults = {
    'site.name': 'MoeFlow',
    'site.slogan': 'Accelerate Translation!',
    'auth.serverUrl': 'Server URL',
    'auth.serverHint': 'e.g. https://moeflow.example.com',
    'auth.connectTest': 'Verify Server',
    'auth.connectedIroha': 'Connected to irohamod server',
    'auth.login': 'Log In',
    'auth.register': 'Invite Sign Up',
    'auth.email': 'Email',
    'auth.username': 'Username',
    'auth.password': 'Password',
    'auth.captcha': 'Captcha Code',
    'auth.inviteCode': 'Invitation Code (8 chars)',
    'auth.forgotTip': 'Forgot password? Please contact your site administrator to reset it.',
    'nav.projects': 'Projects',
    'nav.teams': 'Teams',
    'nav.search': 'Search',
    'nav.me': 'Account',
    'project.working': 'Working',
    'project.finishedAndArchived': 'Finished / Archived',
    'project.archived': 'Archived',
    'project.finished': 'Finished',
    'project.uncategorized': 'Uncategorized',
    'role.translator': 'Translator',
    'role.proofreader': 'Proofreader',
    'role.typesetter': 'Typesetter',
    'role.author': 'Original Author',
    'editor.modeTranslate': 'Translate',
    'editor.modeProofread': 'Proofread',
    'editor.modeOverview': 'Overview',
    'editor.inside': 'Inside',
    'editor.outside': 'Outside',
    'editor.authorReadonly': 'Author Credit (Read-only)',
  };
}
