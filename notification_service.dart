// notification_service.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  final FirebaseMessaging _firebaseMessaging = FirebaseMessaging.instance;
  late FlutterLocalNotificationsPlugin _flutterLocalNotificationsPlugin;

  Future<void> initialize() async {
    print('Initializing notifications...');
    
    try {
      _flutterLocalNotificationsPlugin = FlutterLocalNotificationsPlugin();

      // Android initialization
      const AndroidInitializationSettings initializationSettingsAndroid =
          AndroidInitializationSettings('@mipmap/ic_launcher');
      
      const InitializationSettings initializationSettings =
          InitializationSettings(android: initializationSettingsAndroid);
      
      await _flutterLocalNotificationsPlugin.initialize(
        initializationSettings,
        onDidReceiveNotificationResponse: (details) {
          print('Notification tapped: ${details.payload}');
        },
      );

      // Check if user is authenticated before requesting permissions
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) {
        print('User not authenticated, skipping FCM setup');
        return;
      }

      // Notification permissions
      print('Requesting notification permissions...');
      NotificationSettings settings = await _firebaseMessaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
        provisional: false,
      );

      print('Permission status: ${settings.authorizationStatus}');
      
      // Get and print token
      String? token = await _firebaseMessaging.getToken();
      print("FCM Token: $token");
      
      // Save token to Firestore
      await _saveTokenToFirestore(token);

      // Configure listeners
      _configureFirebaseListeners();
    } catch (e) {
      print('Error initializing notifications: $e');
    }
  }

  Future<void> _saveTokenToFirestore(String? token) async {
    if (token == null) return;
    
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    
    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .update({'fcmToken': token});
      print('FCM token saved to Firestore');
    } catch (e) {
      print('Error saving FCM token: $e');
      // Try to create the document if it doesn't exist
      try {
        await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .set({'fcmToken': token}, SetOptions(merge: true));
        print('FCM token created in Firestore');
      } catch (e2) {
        print('Error creating FCM token document: $e2');
      }
    }
  }

  void _configureFirebaseListeners() {
    print('Configuring Firebase listeners...');
    
    try {
      // Foreground messages
      FirebaseMessaging.onMessage.listen((RemoteMessage message) {
        print('Foreground message received!');
        print('Message data: ${message.data}');
        _showNotification(message);
      });

      // Background messages
      FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
        print('App opened from notification');
        print('Message data: ${message.data}');
      });

      // Terminated state messages
      FirebaseMessaging.instance.getInitialMessage().then((RemoteMessage? message) {
        if (message != null) {
          print('App launched from terminated state by notification');
          print('Message data: ${message.data}');
        }
      });
    } catch (e) {
      print('Error configuring Firebase listeners: $e');
    }
  }

  Future<void> _showNotification(RemoteMessage message) async {
    print('Showing notification...');
    
    try {
      const AndroidNotificationDetails androidPlatformChannelSpecifics =
          AndroidNotificationDetails(
        'high_importance_channel',
        'High Importance Notifications',
        importance: Importance.max,
        priority: Priority.high,
        showWhen: true,
      );

      const NotificationDetails platformChannelSpecifics =
          NotificationDetails(android: androidPlatformChannelSpecifics);

      await _flutterLocalNotificationsPlugin.show(
        0,
        message.notification?.title ?? 'New Notification',
        message.notification?.body ?? 'You have a new notification',
        platformChannelSpecifics,
        payload: message.data.toString(),
      );
      
      print('Notification shown');
    } catch (e) {
      print('Error showing notification: $e');
    }
  }

  Future<void> sendPushNotification({
    required String recipientId,
    required String title,
    required String body,
    required Map<String, dynamic> data,
  }) async {
    print('Attempting to send push notification...');
    
    try {
      // Get recipient's FCM token
      final recipientDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(recipientId)
          .get();
      
      final token = recipientDoc.data()?['fcmToken'];
      
      if (token == null) {
        print('Recipient has no FCM token');
      } else {
        print('Sending to token: $token');
        print('Would send push notification with:');
        print('Title: $title');
        print('Body: $body');
        print('Data: $data');
      }
      
      // Save to Firestore for in-app notifications
      await FirebaseFirestore.instance.collection('notifications').add({
        'userId': recipientId,
        'type': data['type'] ?? 'general',
        'title': title,
        'body': body,
        'data': data,
        'isRead': false,
        'createdAt': FieldValue.serverTimestamp(),
      });
      
      print('Notification saved to Firestore');
    } catch (e) {
      print('Error sending notification: $e');
    }
  }

  // Method to update FCM token when user signs in
  Future<void> updateFCMToken() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return;

      String? token = await _firebaseMessaging.getToken();
      if (token != null) {
        await _saveTokenToFirestore(token);
      }
    } catch (e) {
      print('Error updating FCM token: $e');
    }
  }
}