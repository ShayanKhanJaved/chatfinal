import 'package:cloud_firestore/cloud_firestore.dart';

class NotificationModel {
  final String id;
  final String userId;
  final String type;
  final String content;
  final Map<String, dynamic>? data;
  final bool isRead;
  final Timestamp createdAt;

  NotificationModel({
    required this.id,
    required this.userId,
    required this.type,
    required this.content,
    this.data,
    required this.isRead,
    required this.createdAt,
  });

  factory NotificationModel.fromDocument(DocumentSnapshot doc) {
    return NotificationModel(
      id: doc.id,
      userId: doc['userId'],
      type: doc['type'],
      content: doc['content'],
      data: doc['data'],
      isRead: doc['isRead'],
      createdAt: doc['createdAt'],
    );
  }
}