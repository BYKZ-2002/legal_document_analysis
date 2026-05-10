import 'package:flutter/material.dart';
import 'package:legal_document_analysis/login_page.dart';
import 'package:legal_document_analysis/register_page.dart';

class AuthPage extends StatefulWidget {
  const AuthPage({super.key});

  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  // Initially, show the Login Page
  bool showLoginPage = true;

  void toggleScreens() {
    setState(() {
      showLoginPage = !showLoginPage;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 300),
          child: showLoginPage
              ? LoginPage(showRegisterPage: toggleScreens)
              : RegisterPage(showLoginPage: toggleScreens),
          transitionBuilder: (Widget child, Animation<double> animation) {
            // Add a fade transition
            return FadeTransition(
              opacity: animation,
              child: child,
            );
          },
        ),
      ),
    );
  }
}
