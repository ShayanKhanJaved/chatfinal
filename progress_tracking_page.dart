import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'oil_animation_background.dart';

class ProgressTrackingPage extends StatefulWidget {
  final String groupChatId;
  final String groupTitle;
  final bool isAdmin;

  const ProgressTrackingPage({
    super.key,
    required this.groupChatId,
    required this.groupTitle,
    required this.isAdmin,
  });

  @override
  _ProgressTrackingPageState createState() => _ProgressTrackingPageState();
}

class _ProgressTrackingPageState extends State<ProgressTrackingPage> with SingleTickerProviderStateMixin {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  
  late AnimationController _animationController;
  late Animation<double> _progressAnimation;
  
  bool _isLoading = true;
  double _progressPercentage = 0.0;
  List<Map<String, dynamic>> _milestones = [];
  final TextEditingController _newMilestoneController = TextEditingController();
  int _selectedMilestonePercentage = 10;
  
  // Color animation states
  
  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );
    _progressAnimation = Tween<double>(begin: 0, end: 0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeInOut),
    );
    _loadProgressData();
  }
  
  @override
  void dispose() {
    _animationController.dispose();
    _newMilestoneController.dispose();
    super.dispose();
  }
  
  Future<void> _loadProgressData() async {
    setState(() {
      _isLoading = true;
    });
    
    try {
      // Load milestones first
      final milestonesCollection = await _firestore
          .collection('groupChats')
          .doc(widget.groupChatId)
          .collection('milestones')
          .orderBy('percentage', descending: false)
          .get();
          
      List<Map<String, dynamic>> loadedMilestones = [];
      
      for (var doc in milestonesCollection.docs) {
        final milestoneData = doc.data();
        loadedMilestones.add({
          'id': doc.id,
          'title': milestoneData['title'] ?? '',
          'percentage': (milestoneData['percentage'] ?? 0).toInt(),
          'completed': milestoneData['completed'] ?? false,
          'timestamp': milestoneData['timestamp'] ?? Timestamp.now(),
        });
      }
      
      // Calculate current progress based on completed milestones
      double currentProgress = 0.0;
      if (loadedMilestones.isNotEmpty) {
        final completedMilestones = loadedMilestones.where((m) => m['completed'] == true);
        if (completedMilestones.isNotEmpty) {
          // Find the highest completed milestone percentage
          currentProgress = completedMilestones
              .reduce((a, b) => (a['percentage'] > b['percentage']) ? a : b)['percentage']
              .toDouble();
        }
      }
      
      // Update the group's progress in Firestore
      await _firestore
          .collection('groupChats')
          .doc(widget.groupChatId)
          .update({
        'progressPercentage': currentProgress,
      });
      
      setState(() {
        _progressPercentage = currentProgress;
        _milestones = loadedMilestones;
        
        // Set up animation
        _progressAnimation = Tween<double>(
          begin: 0,
          end: _progressPercentage / 100,
        ).animate(
          CurvedAnimation(parent: _animationController, curve: Curves.easeInOut),
        );
        _animationController.forward(from: 0);
      });
    } catch (e) {
      print('Error loading progress data: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error loading progress data: $e')),
      );
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
  }
  
  Future<void> _addMilestone() async {
    if (_newMilestoneController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a milestone title')),
      );
      return;
    }
    
    // Check if a milestone already exists at this percentage
    bool duplicatePercentage = _milestones.any((m) => 
      m['percentage'] == _selectedMilestonePercentage);
      
    if (duplicatePercentage) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('A milestone already exists at this percentage')),
      );
      return;
    }
    
    try {
      final newMilestone = {
        'title': _newMilestoneController.text.trim(),
        'percentage': _selectedMilestonePercentage,
        'completed': false, // Always start as incomplete
        'timestamp': Timestamp.now(),
      };
      
      await _firestore
          .collection('groupChats')
          .doc(widget.groupChatId)
          .collection('milestones')
          .add(newMilestone);
      
      // Reset form
      _newMilestoneController.clear();
      setState(() {
        _selectedMilestonePercentage = 10;
      });
      
      // Reload progress data
      _loadProgressData();
      
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Milestone added successfully')),
      );
    } catch (e) {
      print('Error adding milestone: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error adding milestone: $e')),
      );
    }
  }
  
  Future<void> _updateMilestoneStatus(String milestoneId, bool completed) async {
    try {
      await _firestore
          .collection('groupChats')
          .doc(widget.groupChatId)
          .collection('milestones')
          .doc(milestoneId)
          .update({
        'completed': completed,
      });
      
      // Reload progress data to recalculate progress
      _loadProgressData();
    } catch (e) {
      print('Error updating milestone: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error updating milestone: $e')),
      );
    }
  }
  
  Future<void> _deleteMilestone(String milestoneId) async {
    try {
      await _firestore
          .collection('groupChats')
          .doc(widget.groupChatId)
          .collection('milestones')
          .doc(milestoneId)
          .delete();
      
      // Reload progress data to recalculate progress
      _loadProgressData();
      
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Milestone deleted')),
      );
    } catch (e) {
      print('Error deleting milestone: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error deleting milestone: $e')),
      );
    }
  }
  
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Colors.black))
          : SafeArea(
              child: Column(
                children: [
                  _buildHeader(),
                  _buildProgressVisualization(),
                  Expanded(child: _buildMilestonesList()),
                  if (widget.isAdmin) _buildAdminControls(),
                ],
              ),
            ),
    );
  }
  
  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back, color: Colors.black, size: 20),
            onPressed: () => Navigator.of(context).pop(),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
          ),
          const SizedBox(width: 16),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.groupTitle,
                style: const TextStyle(
                  color: Colors.black,
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                  letterSpacing: -0.2,
                ),
              ),
              const SizedBox(height: 2),
              const Text(
                "Progress Tracking",
                style: TextStyle(
                  color: Color(0xFF666666),
                  fontSize: 12,
                  letterSpacing: -0.1,
                ),
              ),
            ],
          ),
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.black,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              "${_progressPercentage.toInt()}% Complete",
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
  
  Widget _buildProgressVisualization() {
    return Container(
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(vertical: 32),
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Progress circle
          SizedBox(
            height: 180,
            width: 180,
            child: AnimatedBuilder(
              animation: _progressAnimation,
              builder: (context, child) {
                return Stack(
                  alignment: Alignment.center,
                  children: [
                    // Progress background
                    Container(
                      height: 180,
                      width: 180,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.grey.shade100,
                      ),
                    ),
                    
                    // Progress fill with oil animation
                    ClipPath(
                      clipper: CircularProgressClipper(_progressAnimation.value),
                      child: const ClipOval(
                        child: SizedBox(
                          height: 180,
                          width: 180,
                          child: OilAnimationBackground(),
                        ),
                      ),
                    ),
                    
                    // Percentage text
                    Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            "${(_progressAnimation.value * 100).toInt()}%",
                            style: const TextStyle(
                              fontSize: 42,
                              fontWeight: FontWeight.w300,
                              color: Colors.black,
                              letterSpacing: -1,
                            ),
                          ),
                          const Text(
                            "COMPLETED",
                            style: TextStyle(
                              fontSize: 9,
                              letterSpacing: 1.5,
                              fontWeight: FontWeight.w400,
                              color: Color(0xFF666666),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
  
  Widget _buildMilestonesList() {
    if (_milestones.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.flag_outlined,
              size: 36,
              color: Colors.grey.shade300,
            ),
            const SizedBox(height: 16),
            Text(
              widget.isAdmin
                  ? "Add milestones to track progress"
                  : "No milestones added yet",
              style: const TextStyle(
                fontSize: 12,
                color: Color(0xFF999999),
                letterSpacing: -0.2,
              ),
            ),
          ],
        ),
      );
    }
    
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 24, 16, 12),
          child: Row(
            children: [
              Container(
                height: 4,
                width: 24,
                decoration: BoxDecoration(
                  color: Colors.black,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 8),
              const Text(
                "MILESTONES",
                style: TextStyle(
                  fontSize: 10,
                  letterSpacing: 1.2,
                  fontWeight: FontWeight.w500,
                  color: Color(0xFF666666),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 0),
            itemCount: _milestones.length,
            itemBuilder: (context, index) {
              final milestone = _milestones[index];
              final bool isCompleted = milestone['completed'] ?? false;
              final int percentage = milestone['percentage'] ?? 0;
              final String title = milestone['title'] ?? '';
              
              return Container(
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.grey.withOpacity(0.05),
                      blurRadius: 10,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  leading: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isCompleted ? Colors.black : Colors.grey.shade50,
                    ),
                    child: Center(
                      child: isCompleted
                          ? const Icon(Icons.check, color: Colors.white, size: 16)
                          : Text(
                              "$percentage%",
                              style: TextStyle(
                                color: Colors.grey.shade800,
                                fontWeight: FontWeight.w500,
                                fontSize: 10,
                              ),
                            ),
                    ),
                  ),
                  title: Text(
                    title,
                    style: TextStyle(
                      fontWeight: FontWeight.w400,
                      fontSize: 14,
                      letterSpacing: -0.2,
                      color: Colors.black,
                      decoration: isCompleted ? TextDecoration.lineThrough : null,
                    ),
                  ),
                  subtitle: Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      isCompleted ? "Completed" : "Not completed",
                      style: TextStyle(
                        color: isCompleted ? Colors.black54 : const Color(0xFF999999),
                        fontSize: 10,
                        letterSpacing: -0.1,
                      ),
                    ),
                  ),
                  trailing: widget.isAdmin
                      ? Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // Toggle completion status
                            IconButton(
                              icon: Icon(
                                isCompleted ? Icons.refresh : Icons.check,
                                color: isCompleted ? Colors.black54 : Colors.black,
                                size: 18,
                              ),
                              onPressed: () => _updateMilestoneStatus(
                                milestone['id'],
                                !isCompleted,
                              ),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                            ),
                            const SizedBox(width: 16),
                            // Delete milestone
                            IconButton(
                              icon: const Icon(Icons.delete_outline, color: Colors.black54, size: 18),
                              onPressed: () => _showDeleteConfirmation(milestone['id']),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                            ),
                          ],
                        )
                      : isCompleted
                          ? Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: Colors.grey.shade100,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: const Text(
                                "DONE",
                                style: TextStyle(
                                  color: Colors.black,
                                  fontSize: 9,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            )
                          : Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: Colors.grey.shade50,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: const Text(
                                "PENDING",
                                style: TextStyle(
                                  color: Colors.black45,
                                  fontSize: 9,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
  
  Widget _buildAdminControls() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                height: 4,
                width: 24,
                decoration: BoxDecoration(
                  color: Colors.black,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 8),
              const Text(
                "ADD NEW MILESTONE",
                style: TextStyle(
                  fontSize: 10,
                  letterSpacing: 1.2,
                  fontWeight: FontWeight.w500,
                  color: Color(0xFF666666),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          // Visual percentage selector
          SizedBox(
            height: 36,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: 10,
              itemBuilder: (context, index) {
                final percentage = (index + 1) * 10;
                return GestureDetector(
                  onTap: () {
                    setState(() {
                      _selectedMilestonePercentage = percentage;
                    });
                  },
                  child: Container(
                    width: 28,
                    margin: const EdgeInsets.only(right: 8),
                    decoration: BoxDecoration(
                      color: _selectedMilestonePercentage == percentage
                          ? Colors.black
                          : Colors.white,
                      border: Border.all(
                        color: Colors.grey.shade200,
                        width: 1,
                      ),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Center(
                      child: Text(
                        "$percentage",
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: _selectedMilestonePercentage == percentage
                              ? Colors.white
                              : Colors.black,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              // Milestone input
              Expanded(
                child: Container(
                  height: 44,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade50,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: TextField(
                    controller: _newMilestoneController,
                    decoration: InputDecoration(
                      hintText: "Milestone description",
                      hintStyle: TextStyle(
                        color: Colors.grey.shade400,
                        fontSize: 12,
                      ),
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                    ),
                    style: const TextStyle(
                      color: Colors.black,
                      fontSize: 13,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              // Add button
              SizedBox(
                height: 44,
                child: ElevatedButton(
                  onPressed: _addMilestone,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.black,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    elevation: 0,
                  ),
                  child: const Text(
                    "ADD",
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
  
  Future<void> _showDeleteConfirmation(String milestoneId) async {
    final bool confirm = await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text(
          "Delete Milestone",
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w500,
            color: Colors.black,
          ),
        ),
        content: const Text(
          "Are you sure you want to delete this milestone?",
          style: TextStyle(
            fontSize: 14,
            color: Color(0xFF666666),
          ),
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text(
              "CANCEL",
              style: TextStyle(
                color: Color(0xFF666666),
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text(
              "DELETE",
              style: TextStyle(
                color: Colors.black,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    ) ?? false;
    
    if (confirm) {
      _deleteMilestone(milestoneId);
    }
  }
}

// Custom clipper for circular progress
class CircularProgressClipper extends CustomClipper<Path> {
  final double progress;
  
  CircularProgressClipper(this.progress);
  
  @override
  Path getClip(Size size) {
    final Path path = Path();
    
    if (progress == 0) {
      // Return empty path if progress is 0
      return path;
    }
    
    if (progress == 1) {
      // Return full circle if progress is 100%
      path.addOval(Rect.fromLTWH(0, 0, size.width, size.height));
      return path;
    }
    
    // Calculate the height based on progress
    final double height = size.height * progress;
    
    // Create rectangle path that fills from bottom
    path.addRect(Rect.fromLTRB(
      0,
      size.height - height,
      size.width,
      size.height,
    ));
    
    return path;
  }
  
  @override
  bool shouldReclip(CustomClipper<Path> oldClipper) => true;
}