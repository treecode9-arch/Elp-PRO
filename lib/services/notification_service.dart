import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb, defaultTargetPlatform, TargetPlatform;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../config/app_constants.dart';
import '../config/env.dart';
import '../models/notification.dart';
import 'web_notification_stub.dart'
    if (dart.library.html) 'web_notification_web.dart' as web_notif;

// ── Background message handler (must be top-level) ──────────────────────────

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  if (kIsWeb) return;
  await Firebase.initializeApp();
  if (!await NotificationService.shouldHandleMessage(message.data)) {
    return;
  }
  final flutterLocalNotificationsPlugin = FlutterLocalNotificationsPlugin();
  await flutterLocalNotificationsPlugin.initialize(
    settings: const InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      iOS: DarwinInitializationSettings(),
    ),
  );

  final notification = message.notification;
  if (notification != null) {
    await flutterLocalNotificationsPlugin.show(
      id: message.hashCode,
      title: notification.title,
      body: notification.body,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'express_logistics_channel',
          'Express Logistics Pro',
          channelDescription: 'Notifications de livraison et commandes',
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: DarwinNotificationDetails(),
      ),
    );
  }
}

class NotificationService {
  static const String _activeNotificationUserIdKey =
      'active_notification_user_id';

  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseMessaging _messaging = FirebaseMessaging.instance;

  // ── Local notification plugin (for foreground) ──
  final FlutterLocalNotificationsPlugin _localNotif =
      FlutterLocalNotificationsPlugin();

  // ── Callbacks for foreground & tap ──
  static void Function(RemoteMessage)? onForegroundMessage;
  static void Function(RemoteMessage)? onMessageOpenedApp;
  static void Function(Map<String, dynamic>)? onLocalNotificationTap;

  CollectionReference get _notificationsRef =>
      _firestore.collection(AppConstants.notificationsCollection);

  static Future<void> setActiveNotificationUser(String? userId) async {
    final prefs = await SharedPreferences.getInstance();
    if (userId == null || userId.trim().isEmpty) {
      await prefs.remove(_activeNotificationUserIdKey);
      return;
    }
    await prefs.setString(_activeNotificationUserIdKey, userId.trim());
  }

  static Future<bool> shouldHandleMessage(Map<String, dynamic> data) async {
    final targetUserId = (data['targetUserId'] ?? '').toString().trim();
    if (targetUserId.isEmpty) return true;
    final prefs = await SharedPreferences.getInstance();
    final activeUserId =
        prefs.getString(_activeNotificationUserIdKey)?.trim() ?? '';
    return activeUserId.isNotEmpty && activeUserId == targetUserId;
  }

  // Initialize FCM + local notifications + listeners
  Future<String?> initFCM() async {
    try {
      await _messaging.requestPermission(alert: true, badge: true, sound: true);
    } catch (_) {
      // Permission request may fail on some web browsers
    }

    // ── Local notifications init (not supported on web) ──
    if (!kIsWeb) {
      await _localNotif.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          iOS: DarwinInitializationSettings(),
        ),
        onDidReceiveNotificationResponse: (response) {
          final payload = response.payload;
          if (payload == null || payload.isEmpty) return;
          () async {
            try {
            final decoded = jsonDecode(payload);
            if (decoded is Map<String, dynamic>) {
                if (!await shouldHandleMessage(decoded)) return;
              onLocalNotificationTap?.call(decoded);
            }
          } catch (_) {
            // Ignore malformed payload
          }
          }();
        },
      );

      // ── Create Android notification channel ──
      if (defaultTargetPlatform == TargetPlatform.android) {
        const channel = AndroidNotificationChannel(
          'express_logistics_channel',
          'Express Logistics Pro',
          description: 'Notifications de livraison et commandes',
          importance: Importance.high,
        );
        await _localNotif
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >()
            ?.createNotificationChannel(channel);
      }
    }

    // ── Foreground listener ──
    FirebaseMessaging.onMessage.listen((message) async {
      if (!await shouldHandleMessage(message.data)) return;
      _showForegroundNotification(message);
      onForegroundMessage?.call(message);
    });

    // ── Background / terminated tap listener ──
    FirebaseMessaging.onMessageOpenedApp.listen((message) async {
      if (!await shouldHandleMessage(message.data)) return;
      onMessageOpenedApp?.call(message);
    });

    // ── Check if app was opened from terminated state via notification ──
    final initialMessage = await _messaging.getInitialMessage();
    if (initialMessage != null &&
        await shouldHandleMessage(initialMessage.data)) {
      onMessageOpenedApp?.call(initialMessage);
    }

    // ── Get FCM token (web requires vapidKey) ──
    try {
      final vapidKey = kIsWeb ? Env.fcmVapidKey : null;
      return await _messaging.getToken(vapidKey: vapidKey);
    } catch (_) {
      return null;
    }
  }

  // ── Token refresh stream ──
  Stream<String> get onTokenRefresh => _messaging.onTokenRefresh;

  Future<String?> getCurrentToken() async {
    try {
      final vapidKey = kIsWeb ? Env.fcmVapidKey : null;
      return await _messaging.getToken(vapidKey: vapidKey);
    } catch (_) {
      return null;
    }
  }

  // ── Show local notification for foreground messages ──
  void _showForegroundNotification(RemoteMessage message) {
    final notification = message.notification;
    if (notification == null) return;

    if (kIsWeb) {
      // Use browser Notification API on web
      web_notif.showWebNotification(
        title: notification.title ?? 'Notification',
        body: notification.body ?? '',
        data: message.data,
        onTap: (data) async {
          if (!await shouldHandleMessage(data)) return;
          onLocalNotificationTap?.call(data);
        },
      );
      return;
    }

    _localNotif.show(
      id: message.hashCode,
      title: notification.title,
      body: notification.body,
      payload: jsonEncode(message.data),
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'express_logistics_channel',
          'Express Logistics Pro',
          channelDescription: 'Notifications de livraison et commandes',
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: DarwinNotificationDetails(),
      ),
    );
  }

  // Save notification to Firestore
  Future<void> sendNotification({
    required String userId,
    required String title,
    required String body,
    required String type,
    Map<String, dynamic> data = const {},
  }) async {
    final payload = _withTargetUser(data, userId);
    await _notificationsRef.add(
      AppNotification(
        id: '',
        userId: userId,
        title: title,
        body: body,
        type: type,
        data: payload,
        createdAt: DateTime.now(),
      ).toFirestore(),
    );
  }

  // Send to multiple users
  Future<void> sendToMultiple({
    required List<String> userIds,
    required String title,
    required String body,
    required String type,
    Map<String, dynamic> data = const {},
  }) async {
    final batch = _firestore.batch();
    for (final userId in userIds) {
      final ref = _notificationsRef.doc();
      final payload = _withTargetUser(data, userId);
      batch.set(
        ref,
        AppNotification(
          id: '',
          userId: userId,
          title: title,
          body: body,
          type: type,
          data: payload,
          createdAt: DateTime.now(),
        ).toFirestore(),
      );
    }
    await batch.commit();
  }

  // Get notifications for user
  Stream<List<AppNotification>> getUserNotifications(String userId) {
    return _notificationsRef
        .where('userId', isEqualTo: userId)
        .orderBy('createdAt', descending: true)
        .limit(50)
        .snapshots()
        .map(
          (s) => s.docs.map((d) => AppNotification.fromFirestore(d)).toList(),
        );
  }

  // Get unread count
  Stream<int> getUnreadCount(String userId) {
    return _notificationsRef
        .where('userId', isEqualTo: userId)
        .where('isRead', isEqualTo: false)
        .snapshots()
        .map((s) => s.docs.length);
  }

  // Mark as read
  Future<void> markAsRead(String notificationId) async {
    await _notificationsRef.doc(notificationId).update({'isRead': true});
  }

  // Mark all as read
  Future<void> markAllAsRead(String userId) async {
    final unread = await _notificationsRef
        .where('userId', isEqualTo: userId)
        .where('isRead', isEqualTo: false)
        .get();

    final batch = _firestore.batch();
    for (final doc in unread.docs) {
      batch.update(doc.reference, {'isRead': true});
    }
    await batch.commit();
  }

  Map<String, dynamic> _withTargetUser(
    Map<String, dynamic> data,
    String userId,
  ) {
    return {
      ...data,
      'targetUserId': userId,
    };
  }
}
