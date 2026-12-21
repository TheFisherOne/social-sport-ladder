
import 'Utilities/location_button.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import '../Utilities/html_none.dart'
if (dart.library.html) '../Utilities/html_only.dart';
import 'package:social_sport_ladder/screens/login_page.dart';
import 'Utilities/helper_icon.dart';
import 'Utilities/user_stream.dart';
import 'constants/firebase_setup2.dart';
import 'package:timezone/timezone.dart' as tz_data;
import 'package:timezone/data/latest.dart' as tz;

String loggedInUser = '';
DocumentSnapshot<Object?>? loggedInUserDoc;

dynamic testFirestore; // included for test code normally null
late FirebaseFirestore firestore;

String xorString(String s1,String s2){
  if (s2.length > s1.length){
    if (kDebugMode) {
      print('xorString: ERROR second string too long ${s2.length} > ${s1.length} "$s1"');
    }
    return "s1 too short";
  }
  if (s2.length < 4 ){
    if (kDebugMode) {
      print('xorString: ERROR second string too short ${s2.length} < 4 "$s2"');
    }
    return "s2 keyString too short";
  }
  // Get the length of s1
  int n = s1.length;

  // Repeat s2 to match or exceed the length of s1
  String s2Repeated = (s2 * (n ~/ s2.length + 1)).substring(0, n);

  // Perform XOR on ASCII values
  List<int> xorResult = List.generate(
    n,
        (i) => s1.codeUnitAt(i) ^ s2Repeated.codeUnitAt(i),
  );

  // Convert to a copyable string literal with escaped hex for non-printable characters
  String result = xorResult.map((code) {
    if ((code!=92) && (code!=96) && (code >= 37 && code <= 126)) {
      // Printable ASCII characters
      return String.fromCharCode(code);
    } else {
      // Non-printable characters as \xHH
      return '\\x${code.toRadixString(16).padLeft(2, '0')}';
    }
  }).join('');
  return result;
}
List<String> allTimezones = [];
void initTimeZone() {
  if (allTimezones.isNotEmpty) return;
  tz.initializeTimeZones();
  allTimezones = tz_data.timeZoneDatabase.locations.keys.toList()
    ..sort();
}
void main() async {

  WidgetsFlutterBinding.ensureInitialized();
  await initLocationButtonSupport();
  if (kDebugMode) {
    doDebugEncrypt();
    // print('apiKey:${xorString(encodedApiKey, keyString)}');
  }


  changeLoadingMessage('Initializing App as Google Firebase');

    try {
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
        await Firebase.initializeApp();
      } else {
        await Firebase.initializeApp(options: FirebaseOptions(
          apiKey: xorString(encodedApiKey, keyString),
          authDomain: xorString(encodedAuthDomain, keyString),
          appId: xorString(encodedAppId, keyString),
          messagingSenderId: xorString(encodedMessagingSenderId, keyString),
          projectId: xorString(encodedProjectId, keyString),
          storageBucket: xorString(encodedStorageBucket, keyString),
          measurementId: xorString(encodedMeasurementId, keyString),
        ),);
      }
    } on FirebaseException catch (e) {
      // Safely swallow the error if the native side already initialized [DEFAULT]
      if (e.code == 'duplicate-app') {
        debugPrint('Firebase [DEFAULT] already initialized by native Android for Analytics.');
      } else {
        rethrow;
      }
    } catch (e) {
      if (kDebugMode) {
        print('Firebase.initializeApp ERROR: $e');
      }
      return;
    }
    changeLoadingMessage('Finished Firebase initialize, starting app');
    runApp(
        const MyApp()
    );
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  static final FirebaseAnalytics _analytics = FirebaseAnalytics.instance;


  // This widget is the root of your application.
  @override
  Widget build(BuildContext context) {
    firestore = testFirestore??FirebaseFirestore.instance;
    if (kIsWeb) {
      firestore.settings = const Settings(
          persistenceEnabled: true,
          webExperimentalAutoDetectLongPolling: true,
      );
    }
    initTimeZone();

    loggedInUser = '';
    if (FirebaseAuth.instance.currentUser != null){
      if (FirebaseAuth.instance.currentUser!.email != null ){
        loggedInUser = FirebaseAuth.instance.currentUser!.email!.toLowerCase();
        activeUser.id = loggedInUser;
        if (kDebugMode) {
          print('logged in already as: ${activeUser.id}');
        }
      }
    }
    // print('MyApp build: with email: $loggedInUser');
    if (loggedInUser.isEmpty) {
      changeLoadingMessage('Loading login page');
    } else {
      changeLoadingMessage('Loading user stream');
    }
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Social Sport Ladder',
      navigatorObservers: [FirebaseAnalyticsObserver(analytics: _analytics)],
      builder: (context, child) {
        // Keep content above Android's bottom system navigation buttons.
        return SafeArea(
          top: false,
          left: false,
          right: false,
          bottom: true,
          child: child ?? const SizedBox.shrink(),
        );
      },
      // theme: Provider.of<ThemeProvider>(context).themeData,
      home: loggedInUser.isEmpty?LoginPage( ):const UserStream(),
    );
  }
}


