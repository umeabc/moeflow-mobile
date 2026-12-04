import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../core/models/moeflow_models.dart';
import '../../core/network/moeflow_api_exception.dart';
import '../../core/state/app_controller.dart';
import '../../core/theme/moeflow_palette.dart';
import '../../shared/widgets/moeflow_chrome.dart';
import '../../shared/widgets/theme_picker_sheet.dart';

class ServerAndLoginScreen extends StatefulWidget {
  const ServerAndLoginScreen({super.key});

  @override
  State<ServerAndLoginScreen> createState() => _ServerAndLoginScreenState();
}

class _ServerAndLoginScreenState extends State<ServerAndLoginScreen> {
  late final TextEditingController _serverUrlCtrl;
  final TextEditingController _proxyCtrl = TextEditingController();
  final TextEditingController _emailCtrl = TextEditingController();
  final TextEditingController _usernameCtrl = TextEditingController();
  final TextEditingController _passwordCtrl = TextEditingController();
  final TextEditingController _captchaCtrl = TextEditingController();
  final TextEditingController _inviteCodeCtrl = TextEditingController();
  final TextEditingController _emailVCodeCtrl = TextEditingController();

  bool _showProxyEditor = false;
  bool _isRegisterTab = false;
  bool _obscurePassword = true;
  bool _probingServer = false;
  bool _submitting = false;
  bool _loadingCaptcha = false;
  bool _sendingEmailCode = false;
  int _emailCodeCooldown = 0;
  Timer? _emailCooldownTimer;

  CaptchaChallenge? _captcha;
  Uint8List? _captchaBytes;
  String? _errorBanner;
  String? _serverProbeSuccess;

  @override
  void initState() {
    super.initState();
    _serverUrlCtrl = TextEditingController();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ctrl = MoeflowScope.read(context);
      _serverUrlCtrl.text = ctrl.serverConfig.origin;
      _proxyCtrl.text = ctrl.httpProxyRaw;
      if (ctrl.httpProxy.isEnabled) {
        setState(() => _showProxyEditor = true);
      }
    });
  }

  @override
  void dispose() {
    _emailCooldownTimer?.cancel();
    _serverUrlCtrl.dispose();
    _proxyCtrl.dispose();
    _emailCtrl.dispose();
    _usernameCtrl.dispose();
    _passwordCtrl.dispose();
    _captchaCtrl.dispose();
    _inviteCodeCtrl.dispose();
    _emailVCodeCtrl.dispose();
    super.dispose();
  }

  Uint8List? _decodeDataUrl(String dataUrl) {
    final commaIdx = dataUrl.indexOf(',');
    if (commaIdx < 0) return null;
    try {
      return base64Decode(dataUrl.substring(commaIdx + 1));
    } catch (_) {
      return null;
    }
  }

  Future<bool> _applyProxyFromInput({bool showFeedback = false}) async {
    final ctrl = MoeflowScope.read(context);
    final isZh = ctrl.isZh;
    try {
      await ctrl.setHttpProxy(_proxyCtrl.text);
      if (!mounted) return false;
      _proxyCtrl.text = ctrl.httpProxyRaw;
      setState(() => _errorBanner = null);
      if (showFeedback) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              ctrl.httpProxy.isEnabled
                  ? (isZh
                      ? '已启用 HTTP 代理：${ctrl.httpProxy.rawUrl}'
                      : 'HTTP proxy enabled: ${ctrl.httpProxy.rawUrl}')
                  : (isZh ? '已清除代理（恢复直连）' : 'HTTP proxy cleared (direct mode)'),
            ),
          ),
        );
      }
      return true;
    } on FormatException catch (e) {
      if (!mounted) return false;
      setState(() => _errorBanner = e.message);
      return false;
    } catch (e) {
      if (!mounted) return false;
      setState(() => _errorBanner = e.toString());
      return false;
    }
  }

  Future<void> _refreshCaptcha({bool reportError = false}) async {
    if (_loadingCaptcha) return;
    final ctrl = MoeflowScope.read(context);
    final typedServer = _serverUrlCtrl.text.trim();
    if (typedServer.isEmpty && !ctrl.serverConfig.isConfigured) {
      if (reportError) {
        setState(() {
          _errorBanner = ctrl.isZh ? '请先输入服务器地址' : 'Please enter a server URL first.';
        });
      }
      return;
    }
    setState(() {
      _loadingCaptcha = true;
      if (reportError) _errorBanner = null;
    });
    try {
      if (typedServer.isNotEmpty) {
        ctrl.setServerUrlDraft(typedServer);
      }
      final cap = await ctrl.api.createCaptcha();
      if (!mounted) return;
      setState(() {
        _captcha = cap;
        _captchaBytes = _decodeDataUrl(cap.imageDataUrl);
        _captchaCtrl.clear();
      });
    } on MoeflowApiException catch (e) {
      if (reportError && mounted) {
        setState(() => _errorBanner = e.message);
      }
    } catch (e) {
      if (reportError && mounted) {
        setState(() => _errorBanner = e.toString());
      }
    } finally {
      if (mounted) setState(() => _loadingCaptcha = false);
    }
  }

  Future<void> _probeServer([String? presetUrl]) async {
    final ctrl = MoeflowScope.read(context);
    final raw = (presetUrl ?? _serverUrlCtrl.text).trim();
    if (raw.isEmpty) {
      setState(() {
        _errorBanner = ctrl.isZh ? '请先输入服务器地址' : 'Please enter a server URL first.';
      });
      return;
    }
    if (presetUrl != null) {
      _serverUrlCtrl.text = presetUrl;
    }
    setState(() {
      _probingServer = true;
      _errorBanner = null;
      _serverProbeSuccess = null;
    });
    try {
      if (_proxyCtrl.text.trim() != ctrl.httpProxyRaw) {
        final proxyOk = await _applyProxyFromInput();
        if (!proxyOk || !mounted) return;
      }
      final info = await ctrl.connectToServer(raw);
      if (!mounted) return;
      setState(() {
        _serverUrlCtrl.text = ctrl.serverConfig.origin;
        _serverProbeSuccess =
            '${info.name} (${info.flavor}${info.version.isNotEmpty ? ' · ${info.version}' : ''})';
      });
      await _refreshCaptcha();
    } on MoeflowApiException catch (e) {
      if (!mounted) return;
      setState(() => _errorBanner = e.message);
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorBanner = e.toString());
    } finally {
      if (mounted) setState(() => _probingServer = false);
    }
  }

  Future<void> _sendEmailVCode() async {
    final ctrl = MoeflowScope.read(context);
    final isZh = ctrl.isZh;
    if (_emailCtrl.text.trim().isEmpty) {
      setState(() {
        _errorBanner = isZh ? '请先输入注册邮箱' : 'Please enter your email first.';
      });
      return;
    }
    if (_captcha == null || _captchaCtrl.text.trim().isEmpty) {
      setState(() {
        _errorBanner = isZh
            ? '请先加载并输入右侧图片验证码，再发送邮箱验证码'
            : 'Please load and enter the image captcha before sending an email code.';
      });
      return;
    }

    setState(() {
      _sendingEmailCode = true;
      _errorBanner = null;
    });
    try {
      final typedServer = _serverUrlCtrl.text.trim();
      if (typedServer.isNotEmpty && typedServer != ctrl.serverConfig.origin) {
        await ctrl.connectToServer(typedServer);
      }
      final waitSecs = await ctrl.api.sendConfirmEmailCode(
        email: _emailCtrl.text,
        captchaInfo: _captcha!.info,
        captchaCode: _captchaCtrl.text,
      );
      if (!mounted) return;
      _emailCooldownTimer?.cancel();
      setState(() => _emailCodeCooldown = waitSecs);
      _emailCooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (!mounted || _emailCodeCooldown <= 1) {
          timer.cancel();
          if (mounted) setState(() => _emailCodeCooldown = 0);
        } else {
          setState(() => _emailCodeCooldown--);
        }
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(isZh ? '邮箱验证码已发送，请查收邮件' : 'Verification email sent.'),
        ),
      );
    } on MoeflowApiException catch (e) {
      if (mounted) {
        setState(() => _errorBanner = e.message);
        await _refreshCaptcha();
      }
    } catch (e) {
      if (mounted) setState(() => _errorBanner = e.toString());
    } finally {
      if (mounted) setState(() => _sendingEmailCode = false);
    }
  }

  Future<void> _handleSubmit() async {
    final ctrl = MoeflowScope.read(context);
    final isZh = ctrl.isZh;

    setState(() {
      _submitting = true;
      _errorBanner = null;
    });

    try {
      if (_proxyCtrl.text.trim() != ctrl.httpProxyRaw) {
        final proxyOk = await _applyProxyFromInput();
        if (!proxyOk || !mounted) return;
      }
      // Ensure a server URL is provided and matches the input field before auth
      final typedServer = _serverUrlCtrl.text.trim();
      if (typedServer.isEmpty && !ctrl.serverConfig.isConfigured) {
        throw MoeflowApiException(
          message: isZh ? '请先输入服务器地址' : 'Please enter a server URL first.',
        );
      }
      if (typedServer.isNotEmpty && typedServer != ctrl.serverConfig.origin) {
        await ctrl.connectToServer(typedServer);
      }

      if (_isRegisterTab) {
        if (ctrl.isOriginalMoeflow) {
          final vCode = _emailVCodeCtrl.text.trim();
          if (vCode.isEmpty) {
            await _refreshCaptcha();
            throw MoeflowApiException(
              message: isZh
                  ? '该服务器为 MoeFlow 原版，请先发送并填写邮箱验证码'
                  : 'Upstream MoeFlow detected: please send and enter the email verification code.',
            );
          }
          final tok = await ctrl.api.registerWithEmailVCode(
            email: _emailCtrl.text,
            name: _usernameCtrl.text,
            password: _passwordCtrl.text,
            vCode: vCode,
          );
          await ctrl.completeAuthentication(tok);
        } else {
          final invite = _inviteCodeCtrl.text.trim().toUpperCase();
          if (invite.length != 8) {
            throw MoeflowApiException(
              message: isZh ? '请输入 8 位邀请码（必填）' : 'An 8-character invitation code is required.',
            );
          }
          final tok = await ctrl.api.registerWithInvite(
            email: _emailCtrl.text,
            name: _usernameCtrl.text,
            password: _passwordCtrl.text,
            inviteCode: invite,
          );
          await ctrl.completeAuthentication(tok);
        }
      } else {
        final tok = await ctrl.api.login(
          email: _emailCtrl.text,
          password: _passwordCtrl.text,
          captchaInfo: _captcha?.info,
          captchaCode: _captchaCtrl.text,
        );
        await ctrl.completeAuthentication(tok);
      }
    } on MoeflowApiException catch (e) {
      if (!mounted) return;
      setState(() => _errorBanner = e.message);
      if (!_isRegisterTab || ctrl.isOriginalMoeflow) {
        await _refreshCaptcha();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorBanner = e.toString());
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = MoeflowScope.of(context);
    final tokens = MoeflowThemeTokens.of(context);
    final strings = ctrl.strings;
    final isZh = ctrl.isZh;
    final screenSize = MediaQuery.sizeOf(context);
    final isWideLandscape = screenSize.width >= 760 && screenSize.width > screenSize.height;

    return MoeflowHaloScaffold(
      scrollable: true,
      topRightAction: LoginQuickSettingsPill(
        currentPalette: ctrl.palette,
        currentThemeMode: ctrl.themeMode,
        currentLocaleCode: ctrl.localeCode,
        onPaletteChanged: ctrl.setPalette,
        onThemeModeChanged: ctrl.setThemeMode,
        onLocaleChanged: ctrl.setLocaleCode,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 72, 20, 36),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Brand Header
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 52,
                      height: 52,
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: tokens.border, width: 1.2),
                        boxShadow: [
                          BoxShadow(
                            color: tokens.primaryAccent.withValues(alpha: 0.22),
                            blurRadius: 16,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: Image.asset(
                        'assets/icon/moeflow_logo.png',
                        fit: BoxFit.contain,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Flexible(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            strings.siteName,
                            style: TextStyle(
                              color: tokens.textPrimary,
                              fontSize: 26,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.3,
                            ),
                          ),
                          Text(
                            strings.siteSlogan,
                            style: TextStyle(
                              color: tokens.textSecondary,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),

                // Main Login / Register Card with Edition Top Ribbon
                MoeflowPrismCard(
                  showTopRibbon: true,
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Self-Hosted Server URL Section
                      Text(
                        strings.t('auth.serverUrl'),
                        style: TextStyle(
                          color: tokens.textSecondary,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              key: const Key('server_url_input'),
                              controller: _serverUrlCtrl,
                              keyboardType: TextInputType.url,
                              autocorrect: false,
                              decoration: InputDecoration(
                                hintText: strings.t('auth.serverHint'),
                                prefixIcon: const Icon(Icons.dns_outlined, size: 19),
                                isDense: true,
                              ),
                              onSubmitted: (_) => _probeServer(),
                            ),
                          ),
                          const SizedBox(width: 8),
                          OutlinedButton.icon(
                            onPressed: _probingServer ? null : () => _probeServer(),
                            icon: _probingServer
                                ? const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  )
                                : const Icon(Icons.radar_rounded, size: 17),
                            label: Text(isZh ? '测速' : 'Check'),
                          ),
                        ],
                      ),
                      if (ctrl.recentServers.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final srv in ctrl.recentServers)
                              InputChip(
                                label: Text(
                                  srv.replaceFirst(RegExp(r'^https?://'), ''),
                                  style: const TextStyle(fontSize: 11.5),
                                ),
                                onPressed: () => _probeServer(srv),
                                onDeleted: () => ctrl.removeRecentServer(srv),
                                deleteButtonTooltipMessage: isZh ? '移除已保存地址' : 'Remove saved URL',
                              ),
                          ],
                        ),
                      ],
                      if (isWideLandscape) ...[
                        const SizedBox(height: 10),
                        Container(
                          key: const Key('server_proxy_section'),
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          decoration: BoxDecoration(
                            color: tokens.elevated,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: ctrl.httpProxy.isEnabled ? tokens.focusRing : tokens.border,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              InkWell(
                                key: const Key('server_proxy_toggle_btn'),
                                borderRadius: BorderRadius.circular(8),
                                onTap: () =>
                                    setState(() => _showProxyEditor = !_showProxyEditor),
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.alt_route_rounded,
                                      size: 16,
                                      color: ctrl.httpProxy.isEnabled
                                          ? tokens.primaryAccent
                                          : tokens.textSecondary,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      isZh ? 'HTTP 代理设置' : 'HTTP Proxy',
                                      style: TextStyle(
                                        color: tokens.textPrimary,
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        ctrl.httpProxy.isEnabled
                                            ? ctrl.httpProxy.rawUrl
                                            : (isZh ? '直连（未配置）' : 'Direct (None)'),
                                        textAlign: TextAlign.right,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: ctrl.httpProxy.isEnabled
                                              ? tokens.primaryAccent
                                              : tokens.textMuted,
                                          fontSize: 11.5,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    Icon(
                                      _showProxyEditor
                                          ? Icons.expand_less_rounded
                                          : Icons.expand_more_rounded,
                                      size: 18,
                                      color: tokens.textSecondary,
                                    ),
                                  ],
                                ),
                              ),
                              if (_showProxyEditor) ...[
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    Expanded(
                                      child: TextField(
                                        key: const Key('server_proxy_input'),
                                        controller: _proxyCtrl,
                                        autocorrect: false,
                                        decoration: InputDecoration(
                                          hintText: 'http://127.0.0.1:7890',
                                          prefixIcon: const Icon(
                                            Icons.vpn_lock_outlined,
                                            size: 18,
                                          ),
                                          isDense: true,
                                          labelText: isZh ? '代理地址' : 'Proxy URL',
                                        ),
                                        onSubmitted: (_) =>
                                            _applyProxyFromInput(showFeedback: true),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    FilledButton.tonal(
                                      key: const Key('server_proxy_apply_btn'),
                                      onPressed: () =>
                                          _applyProxyFromInput(showFeedback: true),
                                      child: Text(isZh ? '应用' : 'Apply'),
                                    ),
                                    if (_proxyCtrl.text.trim().isNotEmpty ||
                                        ctrl.httpProxy.isEnabled) ...[
                                      const SizedBox(width: 4),
                                      IconButton(
                                        key: const Key('server_proxy_clear_btn'),
                                        visualDensity: VisualDensity.compact,
                                        tooltip: isZh ? '清除代理' : 'Clear Proxy',
                                        onPressed: () {
                                          _proxyCtrl.clear();
                                          _applyProxyFromInput(showFeedback: true);
                                        },
                                        icon: const Icon(Icons.clear_rounded, size: 18),
                                      ),
                                    ],
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                      if (_serverProbeSuccess != null) ...[
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: tokens.typesetDoneSurface,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: tokens.typesetDoneBorder),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.verified_rounded, size: 17, color: tokens.successColor),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _serverProbeSuccess!,
                                  style: TextStyle(
                                    color: tokens.textPrimary,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 18),

                      // Calm Floating Pill Tabs (Login vs Invite Register, matching iroha16-fix17)
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: tokens.elevated,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: tokens.border),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: _CalmAuthSegmentTab(
                                label: strings.t('auth.login'),
                                selected: !_isRegisterTab,
                                onTap: () => setState(() {
                                  _isRegisterTab = false;
                                  _errorBanner = null;
                                }),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: _CalmAuthSegmentTab(
                                key: const Key('auth_mode_register'),
                                label: ctrl.isOriginalMoeflow
                                    ? (isZh ? '邮箱验证码注册' : 'Email Sign Up')
                                    : strings.t('auth.register'),
                                selected: _isRegisterTab,
                                onTap: () => setState(() {
                                  _isRegisterTab = true;
                                  _errorBanner = null;
                                }),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),

                      if (_errorBanner != null) ...[
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: tokens.errorColor.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: tokens.errorColor.withValues(alpha: 0.4)),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(Icons.error_outline_rounded, size: 18, color: tokens.errorColor),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _errorBanner!,
                                  style: TextStyle(color: tokens.textPrimary, fontSize: 13),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                      ],

                      // Email
                      TextField(
                        key: const Key('auth_email_input'),
                        controller: _emailCtrl,
                        keyboardType: TextInputType.emailAddress,
                        autocorrect: false,
                        decoration: InputDecoration(
                          labelText: strings.t('auth.email'),
                          prefixIcon: const Icon(Icons.alternate_email_rounded),
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Username + (Invite Code on irohamod OR Email VCode on original MoeFlow)
                      if (_isRegisterTab) ...[
                        TextField(
                          key: const Key('auth_username_input'),
                          controller: _usernameCtrl,
                          decoration: InputDecoration(
                            labelText: strings.t('auth.username'),
                            helperText: isZh
                                ? '2–18 位中/日/韩/英/数字/下划线'
                                : '2–18 CJK/alphanumeric/underscore characters',
                            prefixIcon: const Icon(Icons.person_outline_rounded),
                          ),
                        ),
                        const SizedBox(height: 12),
                        if (ctrl.isOriginalMoeflow) ...[
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  key: const Key('auth_vcode_input'),
                                  controller: _emailVCodeCtrl,
                                  decoration: InputDecoration(
                                    labelText: isZh ? '邮箱验证码' : 'Email Verification Code',
                                    prefixIcon: const Icon(Icons.mark_email_read_outlined),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              OutlinedButton(
                                key: const Key('auth_send_vcode_btn'),
                                onPressed:
                                    (_sendingEmailCode || _emailCodeCooldown > 0)
                                        ? null
                                        : _sendEmailVCode,
                                child: Text(
                                  _emailCodeCooldown > 0
                                      ? '${_emailCodeCooldown}s'
                                      : (isZh ? '发送验证码' : 'Send Code'),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                        ] else ...[
                          TextField(
                            key: const Key('auth_invite_input'),
                            controller: _inviteCodeCtrl,
                            textCapitalization: TextCapitalization.characters,
                            decoration: InputDecoration(
                              labelText: strings.t('auth.inviteCode'),
                              prefixIcon: const Icon(Icons.confirmation_number_outlined),
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],
                      ],

                      // Password
                      TextField(
                        key: const Key('auth_password_input'),
                        controller: _passwordCtrl,
                        obscureText: _obscurePassword,
                        decoration: InputDecoration(
                          labelText: strings.t('auth.password'),
                          prefixIcon: const Icon(Icons.lock_outline_rounded),
                          suffixIcon: IconButton(
                            onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                            icon: Icon(
                              _obscurePassword
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                          ),
                        ),
                        onSubmitted: (_) => _handleSubmit(),
                      ),

                      // Captcha row (Login tab + Original MoeFlow Register email-code guard)
                      if (!_isRegisterTab || ctrl.isOriginalMoeflow) ...[
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                key: const Key('auth_captcha_input'),
                                controller: _captchaCtrl,
                                decoration: InputDecoration(
                                  labelText: strings.t('auth.captcha'),
                                  prefixIcon: const Icon(Icons.shield_outlined),
                                ),
                                onSubmitted: (_) => _handleSubmit(),
                              ),
                            ),
                            const SizedBox(width: 10),
                            InkWell(
                              key: const Key('captcha_refresh_btn'),
                              onTap: () => _refreshCaptcha(reportError: true),
                              borderRadius: BorderRadius.circular(10),
                              child: Container(
                                width: 116,
                                height: 48,
                                decoration: BoxDecoration(
                                  color: tokens.elevated,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: tokens.border),
                                ),
                                alignment: Alignment.center,
                                child: _loadingCaptcha
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(strokeWidth: 2),
                                      )
                                    : _captchaBytes != null
                                        ? ClipRRect(
                                            borderRadius: BorderRadius.circular(9),
                                            child: Image.memory(
                                              _captchaBytes!,
                                              fit: BoxFit.cover,
                                              width: 114,
                                              height: 46,
                                            ),
                                          )
                                        : Row(
                                            mainAxisAlignment: MainAxisAlignment.center,
                                            children: [
                                              Icon(
                                                Icons.refresh_rounded,
                                                size: 16,
                                                color: tokens.textSecondary,
                                              ),
                                              const SizedBox(width: 4),
                                              Text(
                                                isZh ? '加载验证码' : 'Load',
                                                style: TextStyle(
                                                  color: tokens.textSecondary,
                                                  fontSize: 11.5,
                                                ),
                                              ),
                                            ],
                                          ),
                              ),
                            ),
                          ],
                        ),
                      ],

                      const SizedBox(height: 20),
                      MoeflowGradientButton(
                        label: _isRegisterTab
                            ? (isZh ? '注册并进入工作台' : 'Sign Up & Continue')
                            : strings.t('auth.login'),
                        icon: _isRegisterTab ? Icons.person_add_alt_1_rounded : Icons.login_rounded,
                        isLoading: _submitting,
                        expanded: true,
                        onPressed: _handleSubmit,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        strings.t('auth.forgotTip'),
                        textAlign: TextAlign.center,
                        style: TextStyle(color: tokens.textMuted, fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CalmAuthSegmentTab extends StatelessWidget {
  const _CalmAuthSegmentTab({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = MoeflowThemeTokens.of(context);
    return Material(
      color: selected
          ? (tokens.brightness == Brightness.dark ? tokens.componentSelected : Colors.white)
          : Colors.transparent,
      borderRadius: BorderRadius.circular(9),
      elevation: selected && tokens.brightness == Brightness.light ? 1 : 0,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(9),
        child: Container(
          height: 40,
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              color: selected ? tokens.textPrimary : tokens.textSecondary,
              fontSize: 13.5,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}
