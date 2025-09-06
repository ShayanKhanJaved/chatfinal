// notifications_page.dart
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'oil_animation_background.dart';

class NotificationsPage extends StatefulWidget {
  const NotificationsPage({super.key});

  @override
  _NotificationsPageState createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  final userId = FirebaseAuth.instance.currentUser?.uid;

  @override
  Widget build(BuildContext context) {
    if (userId == null) {
      return Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back, color: Colors.white),
            onPressed: () => Navigator.pop(context),
          ),
          title: const Text('Notifications', style: TextStyle(color: Colors.white)),
          backgroundColor: Colors.transparent,
        ),
        body: const Stack(
          children: [
            OilAnimationBackground(),
            Center(
              child: Text(
                'Please login to view notifications',
                style: TextStyle(color: Colors.white, fontSize: 16),
              ),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text('Notifications', style: TextStyle(color: Colors.white)),
        backgroundColor: Colors.transparent,
      ),
      body: Stack(
        children: [
          const OilAnimationBackground(),
          StreamBuilder<QuerySnapshot>(
            stream: FirebaseFirestore.instance
                .collection('notifications')
                .where('userId', isEqualTo: userId)
                .orderBy('createdAt', descending: true)
                .snapshots(),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator(color: Colors.white));
              }

              if (snapshot.hasError) {
                print('Notification stream error: ${snapshot.error}');
                return const Center(
                  child: Text(
                    'Error loading notifications',
                    style: TextStyle(color: Colors.white),
                  ),
                );
              }

              if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                return const Center(
                  child: Text(
                    'No notifications yet',
                    style: TextStyle(color: Colors.white, fontSize: 16),
                  ),
                );
              }

              return ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: snapshot.data!.docs.length,
                itemBuilder: (context, index) {
                  final doc = snapshot.data!.docs[index];
                  final data = doc.data() as Map<String, dynamic>;
                  return _buildNotificationCard(doc.id, data);
                },
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildNotificationCard(String docId, Map<String, dynamic> notification) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: Container(
            decoration: BoxDecoration(
              color: notification['isRead'] ?? false
                  ? Colors.white.withOpacity(0.05)
                  : Colors.white.withOpacity(0.15),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: Colors.white.withOpacity(0.1),
                width: 1,
              ),
            ),
            child: ListTile(
              contentPadding: const EdgeInsets.all(16),
              title: Text(
                notification['title'] ?? 'Notification',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: (notification['isRead'] ?? false) 
                      ? FontWeight.normal 
                      : FontWeight.bold,
                ),
              ),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    notification['body'] ?? '',
                    style: TextStyle(color: Colors.white.withOpacity(0.8)),
                  ),
                  const SizedBox(height: 4.0),
                  Text(
                    _formatTimestamp(notification['createdAt']),
                    style: TextStyle(color: Colors.white.withOpacity(0.6)),
                  ),
                ],
              ),
              onTap: () {
                _markAsRead(docId);
                _handleNotificationTap(notification);
              },
            ),
          ),
        ),
      ),
    );
  }

  String _formatTimestamp(dynamic timestamp) {
    if (timestamp == null) return 'Just now';
    
    try {
      DateTime notificationTime;
      if (timestamp is Timestamp) {
        notificationTime = timestamp.toDate();
      } else if (timestamp is DateTime) {
        notificationTime = timestamp;
      } else {
        return 'Just now';
      }
      
      final now = DateTime.now();
      final difference = now.difference(notificationTime);

      if (difference.inMinutes < 1) return 'Just now';
      if (difference.inHours < 1) return '${difference.inMinutes}m ago';
      if (difference.inDays < 1) return '${difference.inHours}h ago';
      return '${difference.inDays}d ago';
    } catch (e) {
      print('Error formatting timestamp: $e');
      return 'Just now';
    }
  }

  Future<void> _markAsRead(String notificationId) async {
    try {
      await FirebaseFirestore.instance
          .collection('notifications')
          .doc(notificationId)
          .update({'isRead': true});
    } catch (e) {
      print('Error marking notification as read: $e');
    }
  }

  void _handleNotificationTap(Map<String, dynamic> notification) {
    // Handle navigation based on notification type
    final type = notification['data']?['type'] ?? notification['type'];
    switch (type) {
      case 'new_application':
        // Navigate to applications page
        // You can add navigation logic here
        break;
      case 'application_status':
        // Navigate to application status page
        break;
      default:
        break;
    }
  }
}