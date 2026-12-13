import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/auth_provider.dart';
import 'login_screen.dart';
import 'nav_screen.dart';
import 'dispatcher/dispatcher_screen.dart';
import 'customer/customer_booking_screen.dart';
import 'technician/technician_signup_screen.dart';

/// The public customer booking page lives at `/book` (or `?page=book`) and is
/// shown without authentication. Everything else goes through the normal
/// admin/technician login flow.
bool _isCustomerBookingRoute() {
  final uri = Uri.base;
  final path = uri.path.toLowerCase();
  return path == '/book' ||
      path.endsWith('/book') ||
      uri.queryParameters['page'] == 'book';
}

/// Public technician self-registration page at `/join` (or `?page=join`),
/// shown without authentication. New technicians sign up here (pending admin
/// approval).
bool _isTechnicianJoinRoute() {
  final uri = Uri.base;
  final path = uri.path.toLowerCase();
  return path == '/join' ||
      path.endsWith('/join') ||
      uri.queryParameters['page'] == 'join';
}

class AuthWrapper extends StatefulWidget {
  const AuthWrapper({super.key});

  @override
  State<AuthWrapper> createState() => _AuthWrapperState();
}

class _AuthWrapperState extends State<AuthWrapper> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() => context.read<AuthProvider>().tryAutoLogin());
  }

  @override
Widget build(BuildContext context) {
  // Public customer booking route — no login required.
  if (_isCustomerBookingRoute()) {
    return const CustomerBookingScreen();
  }

  // Public technician self-registration route — no login required.
  if (_isTechnicianJoinRoute()) {
    return const TechnicianSignupScreen();
  }

  final auth = context.watch<AuthProvider>();

  if (auth.user != null) {
    // ผู้ดูแล -> หน้า Dispatcher, ช่าง -> แอปช่างเดิม
    return auth.isAdmin ? const DispatcherScreen() : const NavScreen();
  } else {
    return const LoginScreen();
  }
}
}
