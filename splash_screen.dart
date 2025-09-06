import 'dart:async';
import 'package:flutter/material.dart';
import 'auth_wrapper.dart';
import 'dart:math' as math;

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  _SplashScreenState createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;

  @override
  void initState() {
    super.initState();
    
    // Simplified animation - just one controller
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 2000),
      vsync: this,
    );
    
    _fadeAnimation = CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeIn,
    );
    
    _animationController.forward();

    // Navigate to AuthWrapper after 3 seconds
    Timer(const Duration(milliseconds: 3000), () {
      Navigator.pushReplacement(
        context,
        PageRouteBuilder(
          pageBuilder: (context, animation, secondaryAnimation) => const AuthWrapper(),
          transitionDuration: const Duration(milliseconds: 400),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            return FadeTransition(
              opacity: animation,
              child: child,
            );
          },
        ),
      );
    });
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // Simplified animation background
          const SimplifiedOilAnimation(),
          
          // App logo with simple fade in
          Center(
            child: FadeTransition(
              opacity: _fadeAnimation,
              child: const Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // Logo text
                  Text(
                    'CHAT NEST',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 42,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 2.0,
                    ),
                  ),
                  SizedBox(height: 40),
                  
                  // Simple loading indicator
                  SizedBox(
                    width: 32,
                    height: 32,
                    child: CircularProgressIndicator(
                      valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                      strokeWidth: 2.5,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class SimplifiedOilAnimation extends StatefulWidget {
  const SimplifiedOilAnimation({super.key});

  @override
  _SimplifiedOilAnimationState createState() => _SimplifiedOilAnimationState();
}

class _SimplifiedOilAnimationState extends State<SimplifiedOilAnimation> with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();

    // Just one animation controller for smoother performance
    _controller = AnimationController(
      duration: const Duration(seconds: 10),
      vsync: this,
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return CustomPaint(
          painter: SimplifiedOilPainter(
            progress: _controller.value,
          ),
          child: Container(),
        );
      },
    );
  }
}

class SimplifiedOilPainter extends CustomPainter {
  final double progress;

  SimplifiedOilPainter({
    required this.progress,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.fill;

    // Background
    paint.color = Colors.black;
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, size.height), paint);

    // Draw simplified blobs - fewer calculations
    drawSimplifiedBlobs(canvas, size, paint);
  }

  void drawSimplifiedBlobs(Canvas canvas, Size size, Paint paint) {
    // Use fewer blobs to reduce rendering load
    const blobCount = 10;
    
    for (int i = 0; i < blobCount; i++) {
      // Calculate position based on progress
      final angle = 2 * math.pi * ((i / blobCount) + progress);
      final xOffset = math.cos(angle) * 0.3;
      final yOffset = math.sin(angle * 0.7) * 0.3;
      
      final xCenter = size.width * (0.5 + xOffset);
      final yCenter = size.height * (0.5 + yOffset);
      
      // Simplified size calculation
      final blobSize = size.width * (0.1 + 0.05 * math.sin(angle * 2));
      
      // Simpler color transitions - just a few shades
      final colorVal = 80 + (i * 16) % 100;
      paint.color = Color.fromRGBO(colorVal, colorVal, colorVal, 0.5);

      // Draw simple blob with fewer points
      final path = Path();
      final radius = blobSize / 2;
      
      // Use fewer points but still make it somewhat organic
      const pointCount = 6;
      
      for (int j = 0; j <= pointCount; j++) {
        final pointAngle = 2 * math.pi * j / pointCount;
        final radiusVariation = 1.0 + 0.2 * math.sin(pointAngle * 3 + progress * 2 * math.pi);
        final pointRadius = radius * radiusVariation;
        
        final x = xCenter + pointRadius * math.cos(pointAngle);
        final y = yCenter + pointRadius * math.sin(pointAngle);
        
        if (j == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      
      path.close();
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(SimplifiedOilPainter oldDelegate) {
    return oldDelegate.progress != progress;
  }
}