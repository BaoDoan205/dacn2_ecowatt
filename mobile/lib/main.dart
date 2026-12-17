import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'api.dart';
import 'auth_screen.dart';
import 'household.dart';
import 'onboarding_screen.dart';

void main() {
  LicenseRegistry.addLicense(() async* {
    final license = await rootBundle.loadString('assets/fonts/Inter-OFL.txt');
    yield LicenseEntryWithLineBreaks(['Inter'], license);
  });
  runApp(const EcoWattApp());
}

class EcoWattApp extends StatefulWidget {
  const EcoWattApp({super.key, this.api});

  final Api? api;

  @override
  State<EcoWattApp> createState() => _EcoWattAppState();
}

class _EcoWattAppState extends State<EcoWattApp> {
  late final api = widget.api ?? Api();
  late Future<Map<String, dynamic>?> session = api.restore();
  bool welcome = false;
  int initialPage = 0;
  Map<String, dynamic>? updatedProfile;

  void showSignIn() {
    setState(() {
      updatedProfile = null;
      session = Future.value(null);
    });
  }

  @override
  void dispose() {
    if (widget.api == null) api.http.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const primary = Color(0xFF167D57);
    final corners = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(10),
    );
    return MaterialApp(
      title: 'Ecowatt AI',
      debugShowCheckedModeBanner: false,
      locale: const Locale('vi'),
      supportedLocales: const [Locale('vi')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: ThemeData(
        fontFamily: 'Inter',
        colorScheme: ColorScheme.fromSeed(
          seedColor: primary,
          primary: primary,
          secondary: const Color(0xFF2864A0),
        ),
        scaffoldBackgroundColor: const Color(0xFFE8F9F1),
        appBarTheme: const AppBarTheme(backgroundColor: Colors.transparent),
        navigationBarTheme: const NavigationBarThemeData(
          backgroundColor: Colors.white,
          indicatorColor: Color(0xFFDCEFE4),
          height: 68,
        ),
        cardTheme: CardThemeData(
          color: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: Color(0xFFD3E6DA)),
          ),
          margin: const EdgeInsets.only(bottom: 10),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            shape: corners,
            minimumSize: const Size(48, 48),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: Color(0xFFD3E6DA)),
          ),
        ),
      ),
      home: FutureBuilder(
        future: session,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          }
          if (snapshot.hasError) {
            return Scaffold(
              body: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(errorMessage(snapshot.error)),
                    TextButton(
                      onPressed: () => setState(() {
                        session = api.restore();
                      }),
                      child: const Text('Thử lại'),
                    ),
                    TextButton(
                      onPressed: () async {
                        await api.clear();
                        if (mounted) showSignIn();
                      },
                      child: const Text('Đăng xuất trên máy này'),
                    ),
                  ],
                ),
              ),
            );
          }
          final account = updatedProfile ?? snapshot.data;
          if (account == null) {
            return AuthScreen(
              api: api,
              onSignedIn: (user, created) => setState(() {
                updatedProfile = null;
                welcome = created;
                initialPage = 0;
                session = Future.value(user);
              }),
            );
          }
          if (welcome) {
            return OnboardingScreen(
              api: api,
              onHome: () => setState(() {
                initialPage = 0;
                welcome = false;
              }),
              onScan: () => setState(() {
                initialPage = 2;
                welcome = false;
              }),
            );
          }
          return Household(
            key: ValueKey(account['id']),
            api: api,
            account: account,
            initialPage: initialPage,
            onOpenOnboarding: () => setState(() => welcome = true),
            onProfileUpdated: (profile) =>
                setState(() => updatedProfile = profile),
            onSignedOut: showSignIn,
          );
        },
      ),
    );
  }
}
