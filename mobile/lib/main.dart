import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'core/config/app_config.dart';
import 'core/theme/app_theme.dart';
import 'core/router/app_router.dart';
import 'core/providers/auth_providers.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: AppConfig.supabaseUrl,
    anonKey: AppConfig.supabaseAnonKey,
  );
  runApp(const ProviderScope(child: GhoomiiApp()));
}

class GhoomiiApp extends ConsumerStatefulWidget {
  const GhoomiiApp({super.key});

  @override
  ConsumerState<GhoomiiApp> createState() => _GhoomiiAppState();
}

class _GhoomiiAppState extends ConsumerState<GhoomiiApp> {
  late final GoRouter _router;
  late final GoRouterAuthNotifier _authNotifier;

  @override
  void initState() {
    super.initState();
    _authNotifier = GoRouterAuthNotifier();
    _router = AppRouter.createRouter(ref, _authNotifier);
  }

  @override
  void dispose() {
    _authNotifier.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(userProfileProvider, (_, __) => _authNotifier.refresh());
    return MaterialApp.router(
      title: 'ghoomii',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      routerConfig: _router,
    );
  }
}
