import 'package:material_ui/material_ui.dart';

import 'core/state/app_controller.dart';
import 'core/theme/moeflow_theme.dart';
import 'features/auth/server_and_login_screen.dart';
import 'features/workspace/workspace_shell.dart';

class MoeflowMobileApp extends StatelessWidget {
  const MoeflowMobileApp({
    super.key,
    required this.controller,
  });

  final MoeflowAppController controller;

  @override
  Widget build(BuildContext context) {
    return MoeflowScope(
      controller: controller,
      child: AnimatedBuilder(
        animation: controller,
        builder: (context, _) {
          return MaterialApp(
            title: controller.strings.siteName,
            debugShowCheckedModeBanner: false,
            locale: controller.flutterLocale,
            supportedLocales: const [
              Locale('zh', 'CN'),
              Locale('en', 'US'),
            ],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            themeMode: controller.themeMode,
            theme: buildMoeflowTheme(
              palette: controller.palette,
              brightness: Brightness.light,
            ),
            darkTheme: buildMoeflowTheme(
              palette: controller.palette,
              brightness: Brightness.dark,
            ),
            home: controller.isInitializing
                ? Scaffold(
                    body: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const CircularProgressIndicator(),
                          const SizedBox(height: 16),
                          Text(
                            controller.isZh ? '正在恢复登录状态…' : 'Restoring session…',
                          ),
                          const SizedBox(height: 12),
                          TextButton(
                            onPressed: controller.logout,
                            child: Text(
                              controller.isZh ? '返回登录页' : 'Back to Login',
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : controller.isAuthenticated
                    ? const WorkspaceShell()
                    : const ServerAndLoginScreen(),
          );
        },
      ),
    );
  }
}
