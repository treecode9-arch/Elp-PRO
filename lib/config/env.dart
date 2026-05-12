import 'package:flutter_dotenv/flutter_dotenv.dart';

class Env {
  Env._();

  static String get googlePlacesApiKey =>
      (dotenv.env['GOOGLE_PLACES_API_KEY'] ?? '').trim();

  static String get emailjsServiceId =>
      (dotenv.env['EMAILJS_SERVICE_ID'] ?? '').trim();

  static String get emailjsTemplateId =>
      (dotenv.env['EMAILJS_TEMPLATE_ID'] ?? '').trim();

  static String get emailjsPublicKey =>
      (dotenv.env['EMAILJS_PUBLIC_KEY'] ?? '').trim();

  static String get fcmVapidKey =>
      (dotenv.env['FCM_VAPID_KEY'] ?? '').trim();

  /// URL de téléchargement de l'APK Android (utilisée par la vitrine).
  /// Par défaut : `/downloads/express-logistics-pro.apk` relatif au domaine
  /// du site (placez le fichier sous `web/downloads/` pour qu'il soit servi
  /// par Firebase Hosting). Surchargez via la clé `ANDROID_APK_URL` du `.env`.
  static String get androidApkUrl {
    final raw = (dotenv.env['ANDROID_APK_URL'] ?? '').trim();
    if (raw.isNotEmpty) return raw;
    return '/downloads/express-logistics-pro.apk';
  }
}
