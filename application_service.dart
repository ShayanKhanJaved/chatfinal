import 'package:cloud_firestore/cloud_firestore.dart';
import 'group_chat_model.dart';

class ApplicationService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // Accept an application and add user to group chat
  Future<void> acceptApplication({
    required String applicationId,
    required String postId,
    required String postTitle,
    required String applicantId,
    required String applicantUsername,
    required String ownerId,
    required String ownerUsername,
  }) async {
    try {
      // First, update application status to 'accepted'
      await _firestore
          .collection('applications')
          .doc(applicationId)
          .update({'status': 'accepted'});

      // Check if a group chat already exists for this post
      final groupChatQuery = await _firestore
          .collection('groupChats')
          .where('postId', isEqualTo: postId)
          .limit(1)
          .get();

      String groupChatId;
      
      if (groupChatQuery.docs.isEmpty) {
        // No group chat exists, create a new one
        final groupChatRef = _firestore.collection('groupChats').doc();
        groupChatId = groupChatRef.id;
        
        // Initialize with owner and applicant
        final GroupChat newGroupChat = GroupChat(
          id: groupChatId,
          title: "Project: $postTitle",
          postId: postId,
          adminId: ownerId,
          adminUsername: ownerUsername,
          memberIds: [ownerId, applicantId],
          members: [
            {
              'id': ownerId,
              'username': ownerUsername,
              'isAdmin': true,
              'joinedAt': Timestamp.now(),
            },
            {
              'id': applicantId,
              'username': applicantUsername,
              'isAdmin': false,
              'joinedAt': Timestamp.now(),
            }
          ],
          createdAt: DateTime.now(),
        );
        
        // Save to Firestore
        await groupChatRef.set(newGroupChat.toFirestore());
        
        // Add welcome message
        await _firestore
            .collection('groupChats')
            .doc(groupChatId)
            .collection('messages')
            .add({
          'senderId': 'system',
          'senderUsername': 'System',
          'content': 'Group chat created for "$postTitle"',
          'timestamp': Timestamp.now(),
          'isSystem': true,
        });
        
        // Add first member joined message
        await _firestore
            .collection('groupChats')
            .doc(groupChatId)
            .collection('messages')
            .add({
          'senderId': 'system',
          'senderUsername': 'System',
          'content': '$applicantUsername has joined the group',
          'timestamp': Timestamp.now(),
          'isSystem': true,
        });
      } else {
        // Group chat exists, add the new member
        groupChatId = groupChatQuery.docs[0].id;
        final existingChat = GroupChat.fromFirestore(groupChatQuery.docs[0]);
        
        // Check if user is already a member
        if (!existingChat.memberIds.contains(applicantId)) {
          // Add member to the lists
          final List<String> updatedMemberIds = [...existingChat.memberIds, applicantId];
          final List<Map<String, dynamic>> updatedMembers = [
            ...existingChat.members,
            {
              'id': applicantId,
              'username': applicantUsername,
              'isAdmin': false,
              'joinedAt': Timestamp.now(),
            }
          ];
          
          // Update the document
          await _firestore
              .collection('groupChats')
              .doc(groupChatId)
              .update({
            'memberIds': updatedMemberIds,
            'members': updatedMembers,
          });
          
          // Add member joined message
          await _firestore
              .collection('groupChats')
              .doc(groupChatId)
              .collection('messages')
              .add({
            'senderId': 'system',
            'senderUsername': 'System',
            'content': '$applicantUsername has joined the group',
            'timestamp': Timestamp.now(),
            'isSystem': true,
          });
        }
      }
      
      // Create a notification for the applicant
      await _firestore.collection('notifications').add({
        'userId': applicantId,
        'title': 'Application Accepted',
        'body': 'Your application for "$postTitle" has been accepted!',
        'type': 'application_accepted',
        'data': {
          'postId': postId,
          'groupChatId': groupChatId,
          'groupTitle': "Project: $postTitle",
        },
        'read': false,
        'createdAt': Timestamp.now(),
      });
      
    } catch (e) {
      print('Error accepting application: $e');
      rethrow;
    }
  }
  
  // Reject an application
  Future<void> rejectApplication({
    required String applicationId,
    required String postTitle,
    required String applicantId,
  }) async {
    try {
      // Update application status to 'rejected'
      await _firestore
          .collection('applications')
          .doc(applicationId)
          .update({'status': 'rejected'});
      
      // Create a notification for the applicant
      await _firestore.collection('notifications').add({
        'userId': applicantId,
        'title': 'Application Not Accepted',
        'body': 'Your application for "$postTitle" was not accepted.',
        'type': 'application_rejected',
        'data': {},
        'read': false,
        'createdAt': Timestamp.now(),
      });
      
    } catch (e) {
      print('Error rejecting application: $e');
      rethrow;
    }
  }
}