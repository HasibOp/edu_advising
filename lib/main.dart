import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'firebase_options.dart';
import 'providers/admin_provider.dart';
import 'providers/advising_provider.dart';
import 'providers/auth_provider.dart';
import 'providers/notification_provider.dart';
import 'providers/staff_provider.dart';
import 'screens/login/login_screen.dart';
import 'services/api_service.dart';
import 'services/app_mode.dart';
import 'services/firebase_api_service.dart';
import 'services/mock_api_service.dart';
import 'utils/app_config.dart';
import 'utils/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  runApp(EduAdvisingApp(api: FirebaseApiService(), offlineApi: MockApiService.new));
}

class EduAdvisingApp extends StatelessWidget {
  const EduAdvisingApp({super.key, required this.api, this.offlineApi});

  /// The main backend (Firebase in the real app, the dummy data in tests).
  final ApiService api;

  /// Creates the offline demo backend for the hidden switch on the login screen.
  final ApiService Function()? offlineApi;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => AppMode(online: api, offline: offlineApi),
      child: Consumer<AppMode>(
        // Switching the backend rebuilds every provider and returns to the login screen.
        builder: (context, mode, _) {
          final api = mode.api;
          return MultiProvider(
            key: ValueKey(mode.isOffline),
            providers: [
              Provider<ApiService>.value(value: api),
              ChangeNotifierProvider(create: (_) => AuthProvider(api)),
              ChangeNotifierProvider(create: (_) => AdvisingProvider(api)),
              ChangeNotifierProvider(create: (_) => StaffProvider(api)),
              ChangeNotifierProvider(create: (_) => AdminProvider(api)),
              ChangeNotifierProvider(create: (_) => NotificationProvider(api)),
            ],
            child: MaterialApp(
              title: AppConfig.appName,
              debugShowCheckedModeBanner: false,
              theme: AppTheme.light,
              themeMode: ThemeMode.light,
              home: const LoginScreen(),
            ),
          );
        },
      ),
    );
  }
}
