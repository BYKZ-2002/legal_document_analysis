import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

class RegisterPage extends StatefulWidget {
  final VoidCallback showLoginPage;

  const RegisterPage({
    super.key,
    required this.showLoginPage,
  });

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  bool isChecked = false;
  final _fullNameController = TextEditingController();
  final _ageController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  bool _isLoading = false;

  @override
  void dispose() {
    _fullNameController.dispose();
    _ageController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future register() async {
    if (_validateInputs()) {
      setState(() {
        _isLoading = true;
      });

      try {
        // Register user with Firebase Authentication
        await FirebaseAuth.instance.createUserWithEmailAndPassword(
          email: _emailController.text.trim(),
          password: _passwordController.text.trim(),
        );

        // Fetch the newly created user
        final user = FirebaseAuth.instance.currentUser;

        // Add user details to Firestore
        await addUserDetails(
          _fullNameController.text.trim(),
          _ageController.text.trim(),
          _emailController.text.trim(),
          user?.uid,
        );

        _successfulDialogBuilder(context);
      } on FirebaseAuthException catch (e) {
        // Display Firebase Authentication errors
        _showErrorDialog(context, 'Registration Failed', e.message);
      } catch (e) {
        _showErrorDialog(context, 'Error', 'An unexpected error occurred.');
      } finally {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future addUserDetails(String fullName, String age, String email, String? userId) async {
    if (userId != null) {
      await FirebaseFirestore.instance.collection('users').doc(userId).set({
        'full name': fullName,
        'age': age,
        'email': email,
      });
    }
  }

  bool _validateInputs() {
    if (_fullNameController.text.isEmpty ||
        _ageController.text.isEmpty ||
        _emailController.text.isEmpty ||
        _passwordController.text.isEmpty ||
        _confirmPasswordController.text.isEmpty) {
      _showErrorDialog(context, 'Input Error', 'All fields must be filled.');
      return false;
    }

    if (_passwordController.text.trim() != _confirmPasswordController.text.trim()) {
      _passwordDialogBuilder(context);
      return false;
    }

    if (!isChecked) {
      _showErrorDialog(context, 'Terms & Conditions', 'You must agree to the terms and conditions.');
      return false;
    }

    return true;
  }

  Future<void> _successfulDialogBuilder(BuildContext context) {
    return showDialog<void>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text(
            'Successfully Registered',
            style: TextStyle(color: Colors.green),
          ),
          content: const Text("Your Account has been successfully created and will automatically Login"),
          actions: <Widget>[
            TextButton(
              style: TextButton.styleFrom(
                textStyle: Theme.of(context).textTheme.labelLarge,
              ),
              child: const Text('Confirm'),
              onPressed: () {
                Navigator.of(context).pop();
              },
            ),
          ],
        );
      },
    );
  }

  Future<void> _passwordDialogBuilder(BuildContext context) {
    return showDialog<void>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text(
            'Registration Failed',
            style: TextStyle(color: Colors.red),
          ),
          content: const Text("The password and confirm password do not match!"),
          actions: <Widget>[
            TextButton(
              style: TextButton.styleFrom(
                textStyle: Theme.of(context).textTheme.labelLarge,
              ),
              child: const Text('Try Again'),
              onPressed: () {
                Navigator.of(context).pop();
              },
            ),
          ],
        );
      },
    );
  }

  Future<void> _showErrorDialog(BuildContext context, String title, String? message) {
    return showDialog<void>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text(
            title,
            style: TextStyle(color: Colors.red),
          ),
          content: Text(message ?? 'An error occurred'),
          actions: <Widget>[
            TextButton(
              style: TextButton.styleFrom(
                textStyle: Theme.of(context).textTheme.labelLarge,
              ),
              child: const Text('Close'),
              onPressed: () {
                Navigator.of(context).pop();
              },
            ),
          ],
        );
      },
    );
  }

  // Function to show the terms and conditions dialog
  Future<void> _showTermsAndConditions(BuildContext context) {
    return showDialog<void>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text(
            'Terms and Conditions',
            style: TextStyle(color: Colors.blue),
          ),
          content: const Text(
            '1. You must provide accurate information during registration.\n\n'
            '2. You agree to comply with all applicable laws and regulations.\n\n'
            '3. You are responsible for keeping your account credentials secure.\n\n'
            '4. Your personal data will be processed in accordance with our privacy policy.\n\n'
            '5. The service is provided "as is", without any guarantees.\n\n'
            '6. We reserve the right to terminate accounts that violate our policies.',
            textAlign: TextAlign.left,
          ),
          actions: <Widget>[
            TextButton(
              style: TextButton.styleFrom(
                textStyle: Theme.of(context).textTheme.labelLarge,
              ),
              child: const Text('Close'),
              onPressed: () {
                Navigator.of(context).pop();
              },
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.blueGrey,
      body: DecoratedBox(
        decoration: const BoxDecoration(
          image: DecorationImage(
            image: AssetImage('lib/images/backgroundImage.jpg'),
            fit: BoxFit.cover,
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Image.asset('lib/images/registerLogo.png', height: 150),
                  const SizedBox(height: 10),
                  const Text(
                    'ALD Register',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 45, color: Colors.white),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'Please Fill the below Information!',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white, fontSize: 20),
                  ),
                  const SizedBox(height: 20),
                  // Full Name Field
                  _buildTextField(_fullNameController, 'Enter Full Name'),
                  const SizedBox(height: 20),
                  // Age Field
                  _buildTextField(_ageController, 'Enter Age'),
                  const SizedBox(height: 20),
                  // Email Field
                  _buildTextField(_emailController, 'Enter Email'),
                  const SizedBox(height: 20),
                  // Password Field
                  _buildTextField(_passwordController, 'Enter Password', isPassword: true),
                  const SizedBox(height: 20),
                  // Confirm Password Field
                  _buildTextField(_confirmPasswordController, 'Confirm Password', isPassword: true),
                  const SizedBox(height: 5),
                  // Terms and Conditions Checkbox
                  _buildTermsAndConditions(),
                  const SizedBox(height: 10),
                  // Register Button
                  _isLoading ? const CircularProgressIndicator() : _buildRegisterButton(),
                  const SizedBox(height: 10),
                  // Already Registered
                  _buildLoginText(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTextField(TextEditingController controller, String hintText, {bool isPassword = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 25.0),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.grey[200],
          border: Border.all(color: Colors.white),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Padding(
          padding: const EdgeInsets.only(left: 20.0),
          child: TextField(
            controller: controller,
            obscureText: isPassword,
            decoration: InputDecoration(
              border: InputBorder.none,
              hintText: hintText,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTermsAndConditions() {
    return Row(
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 15),
          child: Checkbox(
            activeColor: Colors.green,
            value: isChecked,
            onChanged: (bool? value) {
              setState(() {
                isChecked = value ?? false;
              });
            },
          ),
        ),
        GestureDetector(
          onTap: () {
            _showTermsAndConditions(context);
          },
          child: const Row(
            children: [
              Text(
                "I Agree to all the ",
                style: TextStyle(color: Colors.white, decoration: TextDecoration.underline),
              ),
              Text(
                "Terms and Conditions",
                style: TextStyle(color: Colors.blue, decoration: TextDecoration.underline),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildRegisterButton() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 100.0),
      child: GestureDetector(
        onTap: register,
        child: Container(
          padding: const EdgeInsets.only(left: 10, right: 10, top: 15, bottom: 15),
          decoration: BoxDecoration(
            color: Colors.green,
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Center(
            child: Text(
              'Register',
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLoginText() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Text("Already Registered? ", style: TextStyle(color: Colors.white)),
        GestureDetector(
          onTap: widget.showLoginPage,
          child: const Text(
            "Back to Login",
            style: TextStyle(color: Colors.deepOrange),
          ),
        ),
      ],
    );
  }
}
