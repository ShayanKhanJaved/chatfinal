import 'package:flutter/material.dart';
import 'package:chatnest/HomepageBackground.dart';
import 'dart:ui';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:chatnest/conversation_page.dart';
import 'package:chatnest/group_chat.dart';
import 'package:chatnest/blocked_users_page.dart';

class ChatPage extends StatefulWidget {
  const ChatPage({super.key});

  @override
  _ChatPageState createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  bool _isLoading = true;
  List<Map<String, dynamic>> _allChats = [];
  final Map<String, Map<String, dynamic>> _userCache = {};
  Set<String> _blockedUsers = {};
  final Set<String> _usersWhoBlockedMe = {};

  @override
  void initState() {
    super.initState();
    _loadInitialData();
  }

  Future<void> _loadInitialData() async {
    setState(() {
      _isLoading = true;
    });

    try {
      final currentUserId = _auth.currentUser?.uid;
      if (currentUserId == null) return;

      await Future.wait([
        _loadBlockedUsers(currentUserId),
        _loadAllChats(currentUserId),
      ]);
    } catch (e) {
      print('Error loading initial data: $e');
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
  }

  Future<void> _loadBlockedUsers(String currentUserId) async {
    try {
      final snapshot = await _firestore
          .collection('users')
          .doc(currentUserId)
          .collection('blockedUsers')
          .get();
      
      _blockedUsers = Set.from(snapshot.docs.map((doc) => doc.id));
    } catch (e) {
      print('Error loading blocked users: $e');
    }
  }

  Future<void> _loadAllChats(String currentUserId) async {
    try {
      final List<Map<String, dynamic>> allChats = [];
      final List<Future> futures = [];

      // Load direct message conversations
      final conversationsFuture = _firestore
          .collection('conversations')
          .where('participants', arrayContains: currentUserId)
          .orderBy('lastMessageTime', descending: true)
          .get()
          .then((snapshot) async {
        for (var doc in snapshot.docs) {
          final data = doc.data();
          
          if (data['hiddenFor_$currentUserId'] == true) {
            continue;
          }
          
          final participantIds = List<String>.from(data['participants'] ?? []);
          final otherUserId = participantIds.firstWhere(
            (id) => id != currentUserId,
            orElse: () => '',
          );

          if (otherUserId.isNotEmpty) {
            allChats.add({
              'id': doc.id,
              'type': 'direct',
              'otherUserId': otherUserId,
              'title': 'Loading...',
              'lastMessage': data['lastMessage'] ?? '',
              'lastMessageTime': data['lastMessageTime'] ?? Timestamp.now(),
              'unreadCount': data['unreadCount_$currentUserId'] ?? 0,
              'lastMessageSender': '',
              'isBlocked': _blockedUsers.contains(otherUserId),
              'hasBlockedMe': false,
            });

            if (!_userCache.containsKey(otherUserId)) {
              futures.add(_loadUserData(otherUserId));
            }
          }
        }
      });

      // Load group chats
      final groupChatsFuture = _firestore
          .collection('groupChats')
          .where('memberIds', arrayContains: currentUserId)
          .orderBy('lastMessageTime', descending: true)
          .get()
          .then((snapshot) {
        for (var doc in snapshot.docs) {
          final data = doc.data();
          allChats.add({
            'id': doc.id,
            'type': 'group',
            'title': data['title'] ?? 'Unnamed Group',
            'lastMessage': data['lastMessage'] ?? '',
            'lastMessageTime': data['lastMessageTime'] ?? Timestamp.now(),
            'unreadCount': data['unreadCount_$currentUserId'] ?? 0,
            'lastMessageSender': data['lastMessageSender'] ?? '',
            'memberCount': (data['memberIds'] as List<dynamic>?)?.length ?? 0,
          });
        }
      });

      await Future.wait([conversationsFuture, groupChatsFuture]);

      // Update usernames from cache
      for (var chat in allChats) {
        if (chat['type'] == 'direct') {
          final userId = chat['otherUserId'];
          if (_userCache.containsKey(userId)) {
            chat['title'] = _userCache[userId]!['username'] ?? 'Unknown User';
          }
        }
      }

      // Sort all chats by last message time
      allChats.sort((a, b) {
        final aTime = a['lastMessageTime'] as Timestamp;
        final bTime = b['lastMessageTime'] as Timestamp;
        return bTime.compareTo(aTime);
      });

      setState(() {
        _allChats = allChats;
      });
    } catch (e) {
      print('Error loading chats: $e');
    }
  }

  Future<void> _loadUserData(String userId) async {
    if (_userCache.containsKey(userId)) return;

    try {
      final userDoc = await _firestore.collection('users').doc(userId).get();
      if (userDoc.exists) {
        _userCache[userId] = userDoc.data() ?? {};
      }
    } catch (e) {
      print('Error loading user data: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onHorizontalDragEnd: (DragEndDetails details) {
        if (details.primaryVelocity! < 0) {
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        body: Stack(
          fit: StackFit.expand,
          children: [
            const HomePageBackground(),

            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: ClipRRect(
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 15, sigmaY: 15),
                  child: Container(
                    color: Colors.black.withOpacity(0.4),
                    padding: EdgeInsets.only(
                      top: MediaQuery.of(context).padding.top,
                      left: 16,
                      right: 16,
                      bottom: 16,
                    ),
                    child: Row(
                      children: [
                        IconButton(
                          icon: const Icon(Icons.arrow_back, color: Colors.white),
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                        const Expanded(
                          child: Text(
                            'MESSAGES',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.block, color: Colors.white),
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => const BlockedUsersPage(),
                              ),
                            ).then((_) => _loadInitialData());
                          },
                        ),
                        IconButton(
                          icon: const Icon(Icons.refresh, color: Colors.white),
                          onPressed: _loadInitialData,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            Positioned(
              top: MediaQuery.of(context).padding.top + 70,
              left: 0,
              right: 0,
              bottom: 0,
              child: _isLoading
                  ? const Center(
                      child: CircularProgressIndicator(color: Colors.white),
                    )
                  : _allChats.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(20),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.chat_bubble_outline,
                                  size: 80,
                                  color: Colors.white.withOpacity(0.5),
                                ),
                                const SizedBox(height: 16),
                                Text(
                                  'No messages yet',
                                  style: TextStyle(
                                    color: Colors.white.withOpacity(0.8),
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'Visit a user\'s profile to start a conversation',
                                  style: TextStyle(
                                    color: Colors.white.withOpacity(0.6),
                                    fontSize: 14,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                              ],
                            ),
                          ),
                        )
                      : _buildChatsList(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChatsList() {
    return RefreshIndicator(
      onRefresh: () async {
        final currentUserId = _auth.currentUser?.uid;
        if (currentUserId != null) {
          await _loadAllChats(currentUserId);
        }
      },
      color: Colors.white,
      backgroundColor: Colors.black.withOpacity(0.4),
      child: ListView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: _allChats.length,
        itemBuilder: (context, index) {
          final chat = _allChats[index];
          final isGroupChat = chat['type'] == 'group';
          final isBlocked = chat['isBlocked'] == true;
          final hasBlockedMe = chat['hasBlockedMe'] == true;
          
          return GestureDetector(
            onTap: () {
              if (isGroupChat) {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => GroupChatPage(
                      groupChatId: chat['id'],
                      groupTitle: chat['title'],
                    ),
                  ),
                ).then((_) => _loadInitialData());
              } else if (!isBlocked && !hasBlockedMe) {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => ConversationPage(
                      conversationId: chat['id'],
                      otherUserId: chat['otherUserId'],
                      otherUsername: chat['title'],
                      isBlocked: false,
                      hasBlockedMe: false,
                    ),
                  ),
                ).then((_) => _loadInitialData());
              }
            },
            onLongPress: () => _showChatOptions(context, chat),
            child: _buildChatItem(chat),
          );
        },
      ),
    );
  }

  Widget _buildChatItem(Map<String, dynamic> chat) {
    final isGroupChat = chat['type'] == 'group';
    final lastMessageTime = chat['lastMessageTime'] as Timestamp;
    final timeAgo = _getTimeAgo(lastMessageTime.toDate());
    final isBlocked = chat['isBlocked'] == true;
    final hasBlockedMe = chat['hasBlockedMe'] == true;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: isBlocked || hasBlockedMe 
                  ? Colors.red.withOpacity(0.2) 
                  : Colors.black.withOpacity(0.5),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isBlocked || hasBlockedMe
                    ? Colors.red.withOpacity(0.3)
                    : Colors.white.withOpacity(0.1),
                width: 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.2),
                  blurRadius: 10,
                  spreadRadius: 0,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(
                    color: isGroupChat
                        ? const Color.fromARGB(255, 11, 56, 92).withOpacity(0.6)
                        : isBlocked
                            ? Colors.red.withOpacity(0.3)
                            : hasBlockedMe
                                ? Colors.grey.withOpacity(0.3)
                                : Colors.white.withOpacity(0.15),
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: Icon(
                      isGroupChat 
                          ? Icons.group 
                          : isBlocked 
                              ? Icons.block
                              : hasBlockedMe
                                  ? Icons.person_off
                                  : Icons.person,
                      color: Colors.white,
                      size: 24,
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              chat['title'],
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (isBlocked)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: Colors.red.withOpacity(0.6),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Text(
                                'Blocked',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          if (hasBlockedMe && !isBlocked)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: Colors.grey.withOpacity(0.6),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Text(
                                'Blocked You',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          const SizedBox(width: 8),
                          Text(
                            timeAgo,
                            style: TextStyle(
                              color: Colors.white.withOpacity(0.6),
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Expanded(
                            child: RichText(
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              text: TextSpan(
                                children: [
                                  if (isGroupChat && chat['lastMessageSender'] != null && chat['lastMessageSender'].isNotEmpty)
                                    TextSpan(
                                      text: "${chat['lastMessageSender']}: ",
                                      style: TextStyle(
                                        color: Colors.white.withOpacity(0.9),
                                        fontSize: 13,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  TextSpan(
                                    text: chat['lastMessage'] ?? '',
                                    style: TextStyle(
                                      color: Colors.white.withOpacity(0.7),
                                      fontSize: 14,
                                      fontWeight: chat['unreadCount'] > 0
                                          ? FontWeight.bold
                                          : FontWeight.normal,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          if (chat['unreadCount'] > 0)
                            Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: Colors.blue.withOpacity(0.8),
                                shape: BoxShape.circle,
                              ),
                              child: Text(
                                chat['unreadCount'].toString(),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                        ],
                      ),
                      if (isGroupChat)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            "${chat['memberCount']} members",
                            style: TextStyle(
                              color: Colors.white.withOpacity(0.5),
                              fontSize: 12,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showChatOptions(BuildContext context, Map<String, dynamic> chat) {
    final isGroupChat = chat['type'] == 'group';
    final isBlocked = chat['isBlocked'] == true;
    
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        decoration: BoxDecoration(
          color: Colors.black.withOpacity(0.8),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!isGroupChat && !isBlocked)
              ListTile(
                leading: const Icon(Icons.block, color: Colors.red),
                title: const Text('Block User', style: TextStyle(color: Colors.red)),
                onTap: () {
                  Navigator.pop(context);
                  _showBlockConfirmation(context, chat['otherUserId'], chat['title']);
                },
              ),
            if (!isGroupChat && isBlocked)
              ListTile(
                leading: const Icon(Icons.person_add, color: Colors.green),
                title: const Text('Unblock User', style: TextStyle(color: Colors.green)),
                onTap: () {
                  Navigator.pop(context);
                  _showUnblockConfirmation(context, chat['otherUserId'], chat['title']);
                },
              ),
            if (isGroupChat)
              ListTile(
                leading: const Icon(Icons.exit_to_app, color: Colors.red),
                title: const Text('Leave Group', style: TextStyle(color: Colors.red)),
                onTap: () {
                  Navigator.pop(context);
                  _showLeaveGroupConfirmation(context, chat['id'], chat['title']);
                },
              ),
            ListTile(
              leading: const Icon(Icons.delete, color: Colors.red),
              title: const Text('Delete Chat', style: TextStyle(color: Colors.red)),
              onTap: () {
                Navigator.pop(context);
                _showDeleteConfirmation(context, chat['id'], isGroupChat);
              },
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showBlockConfirmation(BuildContext context, String userId, String username) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.black.withOpacity(0.9),
        title: const Text('Block User', style: TextStyle(color: Colors.white)),
        content: Text(
          'Blocking $username will prevent them from messaging you or seeing your profile. You will still be able to see your message history but cannot send new messages. Continue?',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Block', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    ) ?? false;

    if (confirmed) {
      await _blockUser(userId);
      _loadInitialData();
    }
  }

  Future<void> _showUnblockConfirmation(BuildContext context, String userId, String username) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.black.withOpacity(0.9),
        title: const Text('Unblock User', style: TextStyle(color: Colors.white)),
        content: Text(
          'Unblocking $username will allow them to send you messages again. Continue?',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Unblock', style: TextStyle(color: Colors.green)),
          ),
        ],
      ),
    ) ?? false;

    if (confirmed) {
      await _unblockUser(userId);
      _loadInitialData();
    }
  }

  Future<void> _blockUser(String userId) async {
    final currentUserId = _auth.currentUser?.uid;
    if (currentUserId == null) return;

    try {
      final batch = _firestore.batch();
      
      batch.set(
        _firestore.collection('users').doc(currentUserId).collection('blockedUsers').doc(userId),
        {'timestamp': FieldValue.serverTimestamp()},
      );
      
      batch.delete(
        _firestore.collection('following').doc(currentUserId).collection('userFollowing').doc(userId),
      );
      
      batch.delete(
        _firestore.collection('followers').doc(userId).collection('userFollowers').doc(currentUserId),
      );
      
      batch.update(
        _firestore.collection('users').doc(currentUserId),
        {'followingCount': FieldValue.increment(-1)},
      );
      
      batch.update(
        _firestore.collection('users').doc(userId),
        {'followerCount': FieldValue.increment(-1)},
      );
      
      await batch.commit();
      
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('User blocked successfully')),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error blocking user: $e')),
      );
    }
  }
  
  Future<void> _unblockUser(String userId) async {
    final currentUserId = _auth.currentUser?.uid;
    if (currentUserId == null) return;

    try {
      await _firestore
          .collection('users')
          .doc(currentUserId)
          .collection('blockedUsers')
          .doc(userId)
          .delete();
      
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('User unblocked successfully')),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error unblocking user: $e')),
      );
    }
  }

  Future<void> _showLeaveGroupConfirmation(BuildContext context, String groupId, String groupName) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.black.withOpacity(0.9),
        title: const Text('Leave Group', style: TextStyle(color: Colors.white)),
        content: Text(
          'Are you sure you want to leave $groupName?',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Leave', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    ) ?? false;

    if (confirmed) {
      await _leaveGroup(groupId);
      _loadInitialData();
    }
  }

  Future<void> _leaveGroup(String groupId) async {
    final currentUserId = _auth.currentUser?.uid;
    if (currentUserId == null) return;

    try {
      await _firestore.collection('groupChats').doc(groupId).update({
        'memberIds': FieldValue.arrayRemove([currentUserId]),
        'members': FieldValue.arrayRemove([{'id': currentUserId}]),
      });
      
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Left group successfully')),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error leaving group: $e')),
      );
    }
  }

  Future<void> _showDeleteConfirmation(BuildContext context, String chatId, bool isGroupChat) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.black.withOpacity(0.9),
        title: const Text('Delete Chat', style: TextStyle(color: Colors.white)),
        content: Text(
          isGroupChat 
            ? 'This will delete the group chat history for you only. Other members will still see it.'
            : 'This will delete the chat history for you only. The other person will still see it.',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    ) ?? false;

    if (confirmed) {
      await _deleteChat(chatId, isGroupChat);
      _loadInitialData();
    }
  }

  Future<void> _deleteChat(String chatId, bool isGroupChat) async {
    final currentUserId = _auth.currentUser?.uid;
    if (currentUserId == null) return;

    try {
      if (isGroupChat) {
        await _firestore.collection('groupChats').doc(chatId).update({
          'memberIds': FieldValue.arrayRemove([currentUserId]),
          'members': FieldValue.arrayRemove([{'id': currentUserId}]),
        });
      } else {
        await _firestore.collection('conversations').doc(chatId).update({
          'hiddenFor_$currentUserId': true,
        });
      }
      
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Chat deleted successfully')),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error deleting chat: $e')),
      );
    }
  }

  String _getTimeAgo(DateTime dateTime) {
    final now = DateTime.now();
    final difference = now.difference(dateTime);

    if (difference.inSeconds < 60) {
      return 'just now';
    } else if (difference.inMinutes < 60) {
      return '${difference.inMinutes}m ago';
    } else if (difference.inHours < 24) {
      return '${difference.inHours}h ago';
    } else if (difference.inDays < 7) {
      return '${difference.inDays}d ago';
    } else {
      final day = dateTime.day.toString().padLeft(2, '0');
      final month = dateTime.month.toString().padLeft(2, '0');
      return '$day/$month';
    }
  }
}