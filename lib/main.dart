import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/state/app_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final controller = MoeflowAppController(prefs: prefs);
  // Kick off async session/site metadata bootstrap without blocking first frame
  controller.bootstrap();
  runApp(MoeflowMobileApp(controller: controller));
}
