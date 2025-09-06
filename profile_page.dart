import 'package:flutter/material.dart';
import 'package:chatnest/HomepageBackground.dart';
import 'dart:ui';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:provider/provider.dart';
import 'package:chatnest/post_model.dart';
import 'package:chatnest/user_provider.dart';
import 'package:chatnest/application_screen.dart';
import 'package:chatnest/post_provider.dart';
import 'package:chatnest/conversation_page.dart';

class ProfilePage extends StatefulWidget {
  final String? userId; // Optional - if null, show current user's profile

  const ProfilePage({super.key, this.userId});

  @override
  _ProfilePageState createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  final TextEditingController _descriptionController = TextEditingController();
  bool _isEditing = false;
  bool _isLoading = true;
  String _username = '';
  String _description = '';
  int _followerCount = 0;
  int _projectCount = 0;
  List<Post> _userPosts = [];
  late String _userId;
  bool _isCurrentUserProfile = false;
  bool _isFollowing = false;
  bool _isBlocked = false; // Track if user is blocked
  List<Map<String, dynamic>> _blockedUsers = []; // List of users that the current user has blocked

  @override
  void initState() {
    super.initState();
    _initializeProfile();
  }

  Future<void> _initializeProfile() async {
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) return;

    setState(() {
      // If userId is provided, use it, otherwise use current user's ID
      _userId = widget.userId ?? currentUser.uid;
      _isCurrentUserProfile = _userId == currentUser.uid;
      _isLoading = true;
    });

    // Check if the profile we're trying to view is from a user that has blocked us
    final isBlockedByUser = await _checkIfBlockedByUser();
    
    if (isBlockedByUser) {
      setState(() {
        _isLoading = false;
      });
      
      // Show a message and navigate back
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("You cannot view this profile")),
        );
        Navigator.of(context).pop();
      }
      return;
    }

    await _loadUserProfile();
    await _loadUserPosts();
    await _checkFollowingStatus();
    await _checkBlockStatus();
    
    if (_isCurrentUserProfile) {
      await _loadBlockedUsers();
    }

    setState(() {
      _isLoading = false;
    });
  }

  Future<bool> _checkIfBlockedByUser() async {
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null || _isCurrentUserProfile) return false;

    try {
      final blockedDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(_userId)
          .collection('blockedUsers')
          .doc(currentUser.uid)
          .get();

      return blockedDoc.exists;
    } catch (e) {
      print('Error checking if blocked by user: $e');
      return false;
    }
  }

  Future<void> _checkBlockStatus() async {
    if (_isCurrentUserProfile) return;

    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) return;

    try {
      final blockDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(currentUser.uid)
          .collection('blockedUsers')
          .doc(_userId)
          .get();

      setState(() {
        _isBlocked = blockDoc.exists;
      });
    } catch (e) {
      print('Error checking block status: $e');
    }
  }

  Future<void> _loadBlockedUsers() async {
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) return;

    try {
      final blockedDocs = await FirebaseFirestore.instance
          .collection('users')
          .doc(currentUser.uid)
          .collection('blockedUsers')
          .get();

      final List<Map<String, dynamic>> blockedUsersList = [];

      for (var doc in blockedDocs.docs) {
        final userId = doc.id;
        
        // Get user details
        final userDoc = await FirebaseFirestore.instance
            .collection('users')
            .doc(userId)
            .get();
        
        if (userDoc.exists) {
          final userData = userDoc.data() as Map<String, dynamic>;
          blockedUsersList.add({
            'userId': userId,
            'username': userData['username'] ?? 'Unknown User',
            'timestamp': doc.data()['timestamp'] ?? Timestamp.now(),
          });
        }
      }

      setState(() {
        _blockedUsers = blockedUsersList;
      });
    } catch (e) {
      print('Error loading blocked users: $e');
    }
  }

  Future<void> _loadUserProfile() async {
    try {
      final docSnapshot = await FirebaseFirestore.instance
          .collection('users')
          .doc(_userId)
          .get();

      if (docSnapshot.exists) {
        final data = docSnapshot.data() as Map<String, dynamic>;
        setState(() {
          _username = data['username'] ?? '';
          _description = data['description'] ?? 'No description available.';
          _followerCount = data['followerCount'] ?? 0;
          _projectCount = data['projectCount'] ?? 0;
          _descriptionController.text = _description;
        });
      }
    } catch (e) {
      print('Error loading user profile: $e');
    }
  }

  Future<void> _loadUserPosts() async {
    try {
      print('DEBUG: Loading posts for user: $_userId');

      // Fetch posts from Firestore
      final querySnapshot = await FirebaseFirestore.instance
          .collection('posts')
          .where('userId', isEqualTo: _userId)
          .orderBy('createdAt', descending: true)
          .get();

      print('DEBUG: Found ${querySnapshot.docs.length} posts for user: $_userId');

      // Process the fetched posts
      final List<Post> posts = [];
      for (var doc in querySnapshot.docs) {
        final data = doc.data();
        print('DEBUG: Post data: $data');

        // Check if userId is valid
        if (data['userId'] == null || data['userId'].isEmpty) {
          print('DEBUG: Skipping post ${doc.id} - userId is null or empty');
          continue;
        }

        if (data['userId'].length < 20) {
          print('DEBUG: Skipping post ${doc.id} - userId is incomplete: ${data['userId']}');
          continue;
        }

        if (data['userId'] != _userId) {
          print('DEBUG: Skipping post ${doc.id} - userId does not match: ${data['userId']}');
          continue;
        }

        posts.add(Post.fromFirestore(doc));
      }

      if (mounted) {
        setState(() {
          _userPosts = posts;
          _projectCount = _userPosts.length;
        });
      }

      print('DEBUG: Loaded ${_userPosts.length} posts for user: $_userId');
    } catch (e) {
      print('DEBUG: Error loading user posts: $e');
    }
  }

  Future<void> _checkFollowingStatus() async {
    if (_isCurrentUserProfile) return;

    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) return;

    try {
      final followDoc = await FirebaseFirestore.instance
          .collection('followers')
          .doc(_userId)
          .collection('userFollowers')
          .doc(currentUser.uid)
          .get();

      setState(() {
        _isFollowing = followDoc.exists;
      });
    } catch (e) {
      print('Error checking follow status: $e');
    }
  }

  Future<void> _toggleFollow() async {
    if (_isCurrentUserProfile) return;

    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) return;

    setState(() {
      _isLoading = true;
    });

    try {
      final batch = FirebaseFirestore.instance.batch();
      final followersRef = FirebaseFirestore.instance
          .collection('followers')
          .doc(_userId)
          .collection('userFollowers')
          .doc(currentUser.uid);

      final followingRef = FirebaseFirestore.instance
          .collection('following')
          .doc(currentUser.uid)
          .collection('userFollowing')
          .doc(_userId);

      final userRef = FirebaseFirestore.instance
          .collection('users')
          .doc(_userId);

      if (_isFollowing) {
        // Unfollow
        batch.delete(followersRef);
        batch.delete(followingRef);
        batch.update(userRef, {
          'followerCount': FieldValue.increment(-1)
        });
      } else {
        // Follow
        final currentUserDoc = await FirebaseFirestore.instance
            .collection('users')
            .doc(currentUser.uid)
            .get();

        final currentUsername = currentUserDoc.data()?['username'] ?? '';

        batch.set(followersRef, {
          'userId': currentUser.uid,
          'username': currentUsername,
          'timestamp': FieldValue.serverTimestamp()
        });

        batch.set(followingRef, {
          'userId': _userId,
          'username': _username,
          'timestamp': FieldValue.serverTimestamp()
        });

        batch.update(userRef, {
          'followerCount': FieldValue.increment(1)
        });
      }

      await batch.commit();

      setState(() {
        _isFollowing = !_isFollowing;
        _followerCount = _isFollowing ? _followerCount + 1 : _followerCount - 1;
      });

    } catch (e) {
      print('Error toggling follow status: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error updating follow status: $e'))
      );
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
  }

  Future<void> _toggleBlock() async {
    if (_isCurrentUserProfile) return;

    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) return;

    if (_isBlocked) {
      // Unblock flow
      await _unblockUser();
    } else {
      // Block flow
      await _blockUser();
    }
  }

  Future<void> _blockUser() async {
    if (_isCurrentUserProfile) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.black.withOpacity(0.9),
        title: const Text('Block User', style: TextStyle(color: Colors.white)),
        content: Text(
          'Blocking $_username will prevent them from messaging you or seeing your profile. Continue?',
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

    if (!confirmed) return;

    setState(() {
      _isLoading = true;
    });

    try {
      final currentUser = FirebaseAuth.instance.currentUser;
      if (currentUser == null) return;

      final batch = FirebaseFirestore.instance.batch();
      
      // Add to blocked users
      batch.set(
        FirebaseFirestore.instance.collection('users').doc(currentUser.uid).collection('blockedUsers').doc(_userId),
        {
          'timestamp': FieldValue.serverTimestamp(),
          'username': _username
        },
      );
      
      // Remove from followers/following
      if (_isFollowing) {
        // Remove from user's following
        batch.delete(
          FirebaseFirestore.instance.collection('following').doc(currentUser.uid).collection('userFollowing').doc(_userId),
        );
        
        // Remove from other user's followers
        batch.delete(
          FirebaseFirestore.instance.collection('followers').doc(_userId).collection('userFollowers').doc(currentUser.uid),
        );
        
        // Update follower counts - check if it would go negative first
        final userDoc = await FirebaseFirestore.instance.collection('users').doc(_userId).get();
        final currentFollowerCount = userDoc.data()?['followerCount'] ?? 0;
        
        // Ensure follower count won't go below zero
        if (currentFollowerCount > 0) {
          batch.update(
            FirebaseFirestore.instance.collection('users').doc(_userId),
            {'followerCount': FieldValue.increment(-1)},
          );
        } else {
          batch.update(
            FirebaseFirestore.instance.collection('users').doc(_userId),
            {'followerCount': 0},
          );
        }
      }
      
      // Delete any existing conversations between the users
      final querySnapshot = await FirebaseFirestore.instance
          .collection('conversations')
          .where('participants', arrayContains: currentUser.uid)
          .get();
      
      for (var doc in querySnapshot.docs) {
        final participants = List<String>.from(doc.data()['participants'] ?? []);
        if (participants.contains(_userId)) {
          batch.delete(doc.reference);
          
          // Also delete messages
          final messagesSnapshot = await FirebaseFirestore.instance
              .collection('conversations')
              .doc(doc.id)
              .collection('messages')
              .get();
              
          for (var msgDoc in messagesSnapshot.docs) {
            batch.delete(msgDoc.reference);
          }
        }
      }
      
      await batch.commit();
      
      setState(() {
        _isBlocked = true;
        if (_isFollowing) {
          _isFollowing = false;
          // Ensure follower count doesn't display as negative
          _followerCount = _followerCount > 0 ? _followerCount - 1 : 0;
        }
        if (_isCurrentUserProfile) {
          _loadBlockedUsers(); // Refresh blocked users list
        }
      });
      
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$_username has been blocked')),
      );
      
      // Navigate back if we're viewing their profile
      Navigator.of(context).pop();
    } catch (e) {
      setState(() {
        _isLoading = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error blocking user: $e')),
      );
    }
  }

  Future<void> _unblockUser() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.black.withOpacity(0.9),
        title: const Text('Unblock User', style: TextStyle(color: Colors.white)),
        content: Text(
          'Unblocking $_username will allow them to see your profile and send you messages. Continue?',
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

    if (!confirmed) return;

    setState(() {
      _isLoading = true;
    });

    try {
      final currentUser = FirebaseAuth.instance.currentUser;
      if (currentUser == null) return;

      // Remove from blocked users collection
      await FirebaseFirestore.instance
          .collection('users')
          .doc(currentUser.uid)
          .collection('blockedUsers')
          .doc(_userId)
          .delete();

      setState(() {
        _isBlocked = false;
        _isLoading = false;
        if (_isCurrentUserProfile) {
          _loadBlockedUsers(); // Refresh blocked users list
        }
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$_username has been unblocked')),
      );
    } catch (e) {
      setState(() {
        _isLoading = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error unblocking user: $e')),
      );
    }
  }

  void _showBlockedUsersList() {
    if (_blockedUsers.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('You haven\'t blocked any users yet')),
      );
      return;
    }

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => DraggableScrollableSheet(
        initialChildSize: 0.6,
        minChildSize: 0.4,
        maxChildSize: 0.8,
        builder: (_, controller) => Container(
          decoration: BoxDecoration(
            color: Colors.black.withOpacity(0.8),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            children: [
              const Padding(
                padding: EdgeInsets.all(16.0),
                child: Text(
                  'Blocked Users',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Expanded(
                child: ListView.builder(
                  controller: controller,
                  itemCount: _blockedUsers.length,
                  itemBuilder: (context, index) {
                    final blockedUser = _blockedUsers[index];
                    return ListTile(
                      title: Text(
                        blockedUser['username'] as String,
                        style: const TextStyle(color: Colors.white),
                      ),
                      trailing: ElevatedButton(
                        onPressed: () async {
                          final currentUser = FirebaseAuth.instance.currentUser;
                          if (currentUser == null) return;
                          
                          // Unblock this user
                          try {
                            await FirebaseFirestore.instance
                                .collection('users')
                                .doc(currentUser.uid)
                                .collection('blockedUsers')
                                .doc(blockedUser['userId'] as String)
                                .delete();
                                
                            // Update the local list
                            setState(() {
                              _blockedUsers.removeAt(index);
                            });
                            
                            // Close bottom sheet if empty
                            if (_blockedUsers.isEmpty) {
                              Navigator.pop(context);
                            }
                            
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('${blockedUser['username']} has been unblocked')),
                            );
                          } catch (e) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('Error unblocking user: $e')),
                            );
                          }
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.green.withOpacity(0.3),
                          foregroundColor: Colors.white,
                        ),
                        child: const Text('Unblock'),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showFollowersList() async {
    setState(() {
      _isLoading = true;
    });

    try {
      final querySnapshot = await FirebaseFirestore.instance
          .collection('followers')
          .doc(_userId)
          .collection('userFollowers')
          .get();

      final followers = querySnapshot.docs.map((doc) {
        final data = doc.data();
        return {
          'userId': data['userId'] as String,
          'username': data['username'] as String,
        };
      }).toList();

      setState(() {
        _isLoading = false;
      });

      if (followers.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No followers yet'))
        );
        return;
      }

      showModalBottomSheet(
        context: context,
        backgroundColor: Colors.transparent,
        isScrollControlled: true,
        builder: (context) => DraggableScrollableSheet(
          initialChildSize: 0.6,
          minChildSize: 0.4,
          maxChildSize: 0.8,
          builder: (_, controller) => Container(
            decoration: BoxDecoration(
              color: Colors.black.withOpacity(0.8),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
            ),
            child: Column(
              children: [
                const Padding(
                  padding: EdgeInsets.all(16.0),
                  child: Text(
                    'Followers',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    controller: controller,
                    itemCount: followers.length,
                    itemBuilder: (context, index) {
                      final follower = followers[index];
                      return ListTile(
                        title: Text(
                          follower['username'] as String,
                          style: const TextStyle(color: Colors.white),
                        ),
                        onTap: () {
                          Navigator.pop(context);
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => ProfilePage(userId: follower['userId'] as String),
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    } catch (e) {
      print('Error loading followers: $e');
      setState(() {
        _isLoading = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error loading followers: $e'))
      );
    }
  }

  Future<void> _saveDescription() async {
    if (_descriptionController.text.length > 160) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Description must be 160 characters or less')),
      );
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(_userId)
          .update({
        'description': _descriptionController.text,
      });

      setState(() {
        _description = _descriptionController.text;
        _isEditing = false;
      });

      // Refresh user data in provider
      await Provider.of<UserProvider>(context, listen: false).loadUserData(_userId);

    } catch (e) {
      print('Error saving description: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error saving description: $e')),
      );
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
  }

  void _showDeleteConfirmation(BuildContext context, String postId) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.black.withOpacity(0.8),
        title: const Text('Delete Post?', style: TextStyle(color: Colors.white)),
        content: const Text(
          'Are you sure you want to delete this post? This action cannot be undone.',
          style: TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(context).pop();
              _deletePost(context, postId);
            },
            child: const Text('Delete', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }

  void _deletePost(BuildContext context, String postId) async {
    try {
      // Delete the post using FirebaseFirestore
      await FirebaseFirestore.instance
          .collection('posts')
          .doc(postId)
          .delete();

      // Update the local posts list
      setState(() {
        _userPosts.removeWhere((post) => post.id == postId);
        _projectCount = _userPosts.length;
      });

      // If you're using a PostProvider, update it too
      try {
        final postProvider = Provider.of<PostProvider>(context, listen: false);
        postProvider.deletePost(postId);
      } catch (e) {
        print("Error updating post provider: $e");
      }

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Post deleted successfully')),
      );
    } catch (e) {
      print('Error deleting post: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error deleting post: $e')),
      );
    }
  }

  @override
  void dispose() {
    _descriptionController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onHorizontalDragEnd: (DragEndDetails details) {
        if (details.primaryVelocity! > 0) {
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        body: Stack(
          fit: StackFit.expand,
          children: [
            const HomePageBackground(),

            // Blurred App bar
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
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            IconButton(
                              icon: const Icon(Icons.arrow_back, color: Colors.white),
                              onPressed: () => Navigator.of(context).pop(),
                            ),
                            const Text(
                              'PROFILE',
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                        // Show blocked users button only on user's own profile
                        if (_isCurrentUserProfile)
                          IconButton(
                            icon: const Icon(Icons.block, color: Colors.white),
                            onPressed: _showBlockedUsersList,
                            tooltip: 'Blocked Users',
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            // Content
            Positioned(
              top: MediaQuery.of(context).padding.top + 70,
              left: 0,
              right: 0,
              bottom: 0,
              child: _isLoading
                  ? const Center(
                      child: CircularProgressIndicator(color: Colors.white),
                    )
                  : RefreshIndicator(
                      onRefresh: () async {
                        await _loadUserProfile();
                        await _loadUserPosts();
                        await _checkFollowingStatus();
                        await _checkBlockStatus();
                        if (_isCurrentUserProfile) {
                          await _loadBlockedUsers();
                        }
                      },
                      child: SingleChildScrollView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.all(16.0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Profile header
                            ClipRRect(
                              borderRadius: BorderRadius.circular(16),
                              child: BackdropFilter(
                                filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                                child: Container(
                                  padding: const EdgeInsets.all(20),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withOpacity(0.6),
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                      color: Colors.white.withOpacity(0.1),
                                      width: 1,
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          // Username
                                          Text(
                                            _username,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 24,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),

                                          // Stats row
                                          Row(
                                            children: [
                                              // Followers - Now clickable
                                              InkWell(
                                                onTap: () => _showFollowersList(),
                                                child: Column(
                                                  children: [
                                                    Text(
                                                      _followerCount.toString(),
                                                      style: const TextStyle(
                                                        color: Colors.white,
                                                        fontSize: 18,
                                                        fontWeight: FontWeight.bold,
                                                      ),
                                                    ),
                                                    Text(
                                                      'Followers',
                                                      style: TextStyle(
                                                        color: Colors.white.withOpacity(0.7),
                                                        fontSize: 12,
                                                        decoration: TextDecoration.underline,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),

                                              const SizedBox(width: 16),

                                              // Projects
                                              Column(
                                                children: [
                                                  Text(
                                                    _projectCount.toString(),
                                                    style: const TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 18,
                                                      fontWeight: FontWeight.bold,
                                                    ),
                                                  ),
                                                  Text(
                                                    'Projects',
                                                    style: TextStyle(
                                                      color: Colors.white.withOpacity(0.7),
                                                      fontSize: 12,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),

                                      const SizedBox(height: 20),

                                      // Description
                                      _isEditing
                                          ? Column(
                                              children: [
                                                TextField(
                                                  controller: _descriptionController,
                                                  style: const TextStyle(color: Colors.white),
                                                  maxLines: 3,
                                                  maxLength: 160,
                                                  decoration: InputDecoration(
                                                    hintText: 'Enter your description...',
                                                    hintStyle: TextStyle(color: Colors.white.withOpacity(0.5)),
                                                    border: OutlineInputBorder(
                                                      borderRadius: BorderRadius.circular(8),
                                                      borderSide: BorderSide(color: Colors.white.withOpacity(0.3)),
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(height: 10.0),
                                                Row(
                                                  mainAxisAlignment: MainAxisAlignment.end,
                                                  children: [
                                                    TextButton(
                                                      onPressed: () {
                                                        setState(() {
                                                          _isEditing = false;
                                                          _descriptionController.text = _description;
                                                        });
                                                      },
                                                      child: const Text('Cancel'),
                                                    ),
                                                    const SizedBox(width: 10),
                                                    ElevatedButton(
                                                      onPressed: _saveDescription,
                                                      child: const Text('Save'),
                                                    ),
                                                  ],
                                                ),
                                              ],
                                            )
                                          : Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  _description,
                                                  style: TextStyle(
                                                    color: Colors.white.withOpacity(0.9),
                                                    fontSize: 16,
                                                  ),
                                                ),
                                                if (_isCurrentUserProfile) ... [
                                                  const SizedBox(height: 10),
                                                  Align(
                                                    alignment: Alignment.topRight,
                                                    child: TextButton.icon(
                                                      icon: const Icon(Icons.edit, size: 16),
                                                      label: const Text('Edit'),
                                                      onPressed: () {
                                                        setState(() {
                                                          _isEditing = true;
                                                        });
                                                      },
                                                    ),
                                                  ),
                                                  ]
                                              ],
                                            ),

                                      const SizedBox(height: 20),

                                      // Action buttons
                                      if (!_isCurrentUserProfile)
                                        Row(
                                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                                          children: [
                                            Expanded(
                                              child: ElevatedButton.icon(
                                                icon: Icon(_isFollowing ? Icons.person_remove : Icons.person_add),
                                                label: Text(_isFollowing ? 'Unfollow' : 'Follow'),
                                                style: ElevatedButton.styleFrom(
                                                  backgroundColor: _isFollowing
                                                      ? Colors.red.withOpacity(0.3)
                                                      : Colors.white.withOpacity(0.2),
                                                  foregroundColor: Colors.white,
                                                ),
                                                onPressed: _toggleFollow,
                                              ),
                                            ),
                                            const SizedBox(width: 10),
                                            Expanded(
                                              child: ElevatedButton.icon(
                                                icon: const Icon(Icons.message),
                                                label: const Text('Message'),
                                                style: ElevatedButton.styleFrom(
                                                  backgroundColor: const Color.fromARGB(255, 11, 56, 92).withOpacity(0.2),
                                                  foregroundColor: Colors.white,
                                                ),
                                                onPressed: () async {
                                                  final currentUser = FirebaseAuth.instance.currentUser;
                                                  if (currentUser == null) {
                                                    ScaffoldMessenger.of(context).showSnackBar(
                                                      const SnackBar(content: Text('You need to be logged in to send messages')),
                                                    );
                                                    return;
                                                  }

                                                  // Show loading indicator
                                                  setState(() {
                                                    _isLoading = true;
                                                  });

                                                  try {
                                                    // Check if conversation already exists
                                                    final querySnapshot = await FirebaseFirestore.instance
                                                        .collection('conversations')
                                                        .where('participants', arrayContains: currentUser.uid)
                                                        .get();

                                                    String? conversationId;

                                                    // Find if there's already a conversation with this user
                                                    for (var doc in querySnapshot.docs) {
                                                      final participants = List<String>.from(doc.data()['participants'] ?? []);
                                                      if (participants.contains(_userId)) {
                                                        conversationId = doc.id;
                                                        break;
                                                      }
                                                    }

                                                    // If no conversation exists, create one
                                                    if (conversationId == null) {
                                                      final docRef = await FirebaseFirestore.instance
                                                          .collection('conversations')
                                                          .add({
                                                            'participants': [currentUser.uid, _userId],
                                                            'lastMessage': '',
                                                            'lastMessageTime': Timestamp.now(),
                                                            'unreadCount_${currentUser.uid}': 0,
                                                            'unreadCount_$_userId': 0,
                                                          });

                                                      conversationId = docRef.id;
                                                    }

                                                    setState(() {
                                                      _isLoading = false;
                                                    });

                                                    // Navigate to conversation page
                                                    if (!mounted) return;
                                                    Navigator.push(
                                                      context,
                                                      MaterialPageRoute(
                                                        builder: (context) => ConversationPage(
                                                          conversationId: conversationId!,
                                                          otherUserId: _userId,
                                                          otherUsername: _username,
                                                           isBlocked: false,
                                                            hasBlockedMe: false,
                                                        ),
                                                      ),
                                                    );
                                                  } catch (e) {
                                                    setState(() {
                                                      _isLoading = false;
                                                    });
                                                    ScaffoldMessenger.of(context).showSnackBar(
                                                      SnackBar(content: Text('Error starting conversation: $e')),
                                                    );
                                                  }
                                                },
                                              ),
                                            ),
                                            const SizedBox(width: 10),
                                            Expanded(
                                              child: ElevatedButton.icon(
                                                icon: Icon(_isBlocked ? Icons.block_flipped : Icons.block),
                                                label: Text(_isBlocked ? 'Blocked' : 'Block'),
                                                style: ElevatedButton.styleFrom(
                                                  backgroundColor: _isBlocked 
                                                      ? Colors.grey.withOpacity(0.4)
                                                      : Colors.red.withOpacity(0.2),
                                                  foregroundColor: Colors.white,
                                                ),
                                                onPressed: _toggleBlock,
                                              ),
                                            ),
                                          ],
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            ),

                            const SizedBox(height: 20),

                            // Posts Section
                            const Text(
                              'POSTS',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),

                            const SizedBox(height: 10),

                            // User posts
                            _userPosts.isEmpty
                                ? Container(
                                    padding: const EdgeInsets.all(20),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withOpacity(0.1),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Center(
                                      child: Text(
                                        _isCurrentUserProfile
                                            ? 'You haven\'t created any posts yet'
                                            : 'This user hasn\'t created any posts yet',
                                        style: TextStyle(
                                          color: Colors.white.withOpacity(0.7),
                                          fontSize: 16,
                                        ),
                                      ),
                                    ),
                                  )
                                : ListView.builder(
                                    shrinkWrap: true,
                                    physics: const NeverScrollableScrollPhysics(),
                                    itemCount: _userPosts.length,
                                    itemBuilder: (context, index) {
                                      final post = _userPosts[index];
                                      return _buildPostCard(post);
                                    },
                                  ),
                          ],
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPostCard(Post post) {
    final currentUserId = FirebaseAuth.instance.currentUser?.uid;
    final isOwner = currentUserId == post.userId;

    return Padding(
      padding: const EdgeInsets.only(bottom: 16.0),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.1),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      post.category,
                      style: const TextStyle(color: Colors.white),
                    ),
                  ),
                  _isCurrentUserProfile || isOwner
                      ? ElevatedButton(
                          onPressed: () {
                            _showDeleteConfirmation(context, post.id);
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.red.withOpacity(0.3),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: const Text('Delete'),
                        )
                      : ElevatedButton(
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => ApplicationScreen(post: post),
                              ),
                            );
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.white.withOpacity(0.2),
                            foregroundColor: Colors.white,
                          ),
                          child: const Text('Join'),
                        ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                post.title,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                post.description,
                style: TextStyle(
                  color: Colors.white.withOpacity(0.7),
                  fontSize: 14,
                ),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    _getTimeDifference(post.createdAt),
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.5),
                      fontSize: 12,
                    ),
                  ),
                  Text(
                    post.username,
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.7),
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              if (post.isEdited)
                Padding(
                  padding: const EdgeInsets.only(top: 8.0),
                  child: Text(
                    'Edited',
                    style: TextStyle(
                      color: Colors.grey.withOpacity(0.7),
                      fontSize: 10,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  String _getTimeDifference(Timestamp timestamp) {
    final now = DateTime.now();
    final postTime = timestamp.toDate();
    final difference = now.difference(postTime);

    if (difference.inHours < 1) {
      return '${difference.inMinutes} min ago';
    } else if (difference.inHours < 24) {
      return '${difference.inHours} hr ago';
    } else {
      return '${difference.inDays} days ago';
    }
  }
}