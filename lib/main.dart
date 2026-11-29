import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

import 'models/user_model.dart';
import 'screens/home_screen.dart';
import 'screens/login_screen.dart';
import 'services/auth_service.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
  ]);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      statusBarBrightness: Brightness.dark,
    ),
  );

  await dotenv.load(fileName: '.env');

  final authService = AuthService();
  final savedUser = await authService.getSavedUser();

  runApp(CB3App(authService: authService, initialUser: savedUser));
}

class CB3App extends StatelessWidget {
  const CB3App({
    super.key,
    required this.authService,
    this.initialUser,
  });

  final AuthService authService;
  final UserModel? initialUser;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'CB3',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: initialUser != null
          ? HomeScreen(user: initialUser!, authService: authService)
          : LoginScreen(authService: authService),
    );
  }
}
