import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_pdfview/flutter_pdfview.dart';
import 'package:pdf/pdf.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'dart:convert';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as path;

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final user = FirebaseAuth.instance.currentUser!;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  int _selectedIndex = 0;
  String? _pdfFilePath;
  bool _pdfReady = false;
  String? _imageFilePath;
  String? _extractedText;
  String? _summarizedText;
  String? _translatedText; // To store translated text
// For translation loading

  @override
  void initState() {
    super.initState();
  }

  // Function to handle navigation between pages
  void _onPageSelected(int index) {
    setState(() {
      _selectedIndex = index;
    });
  }

  // Function to pick a PDF file
  Future<void> _pickPDF() async {
    FilePickerResult? result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );

    if (result != null) {
      setState(() {
        _pdfFilePath = result.files.single.path;
        _pdfReady = false;
      });
    }
  }

  // Function to remove the currently displayed PDF
  void _removePDF() {
    setState(() {
      _pdfFilePath = null; // Clear the PDF file path
      _pdfReady = false; // Reset readiness flag
      _imageFilePath = null; // Clear any generated images
      _extractedText = null; // Clear the extracted text
      _summarizedText = null;
    });
  }

  Future<void> _performCompleteSummarisation() async {
    if (_pdfFilePath == null) {
      _showPDFNotImportedDialog();
      return;
    } else {
      _showPDFAlreadyImportedDialog(); // Show dialog if PDF has already been imported
    }

    _showLoadingDialog(); // Show loading dialog during summarization

    setState(() {
      _extractedText = null;
      _summarizedText = null;
      _translatedText = null; // Reset translated text when starting new summarization
    });

    // Create the request URL. Replace 'localhost' with your Flask server IP if hosted remotely.
    final url = Uri.http('192.168.100.46:5000', '/summarize_pdf');

    // Create a multipart request
    var request = http.MultipartRequest('POST', url);

    try {
      // Attach the PDF file to the request
      request.files.add(await http.MultipartFile.fromPath(
        'file',
        _pdfFilePath!,
        filename: path.basename(_pdfFilePath!), // Use the base name of the file
      ));

      // Send the request to the server
      var response = await request.send();
      print("Status Code: ${response.statusCode}");

      // Read the response stream once and store it in a variable
      var responseData = await response.stream.bytesToString();
      print("Response: $responseData");

      // Check the response status
      if (response.statusCode == 200) {
        // Convert the response data to a JSON object
        var jsonResponse = json.decode(responseData);
        print("Parsed JSON: $jsonResponse");

        if (jsonResponse.containsKey('summary') && jsonResponse['summary'] != null) {
          setState(() {
            _summarizedText = jsonResponse['summary']; // Store the summarized text
          });

          Navigator.of(context).pop(); // Close loading dialog

          // Show the summary dialog
          _showSummarizedTextDialog();
        } else {
          print("No summary found in the response: $jsonResponse");
          Navigator.of(context).pop(); // Close loading dialog if no summary
          _showNoSummaryDialog();
        }
      } else {
        print("Failed to get summary: ${response.statusCode}");
        Navigator.of(context).pop(); // Close loading dialog in case of error
      }
    } catch (e) {
      print("Error during summarization: $e");
      Navigator.of(context).pop(); // Close loading dialog in case of error
    }
  }

  void _showPDFAlreadyImportedDialog() {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('PDF Already Imported'),
          content: const Text('The PDF has already been imported. Would you like to summarize it now?'),
          actions: <Widget>[
            TextButton(
              child: const Text('Cancel'),
              onPressed: () {
                Navigator.of(context).pop(); // Close the dialog
              },
            ),
          ],
        );
      },
    );
  }

  Future<void> _translateSummarizedText() async {
    if (_summarizedText == null || _summarizedText!.isEmpty) {
      print("No summarized text available for translation.");
      return;
    }

    _showTranslationLoadingDialog(); // Show loading dialog while translating

    try {
      // Create the request URL for the translation endpoint
      final url = Uri.http('192.168.100.46:5000', '/translate_text');

      // Create the JSON payload with the summarized text
      var requestPayload = {
        'text': _summarizedText,
      };

      // Send the POST request to the server with the summarized text
      var response = await http.post(
        url,
        headers: {"Content-Type": "application/json"},
        body: json.encode(requestPayload),
      );

      print("Status Code: ${response.statusCode}");
      print("Response: ${response.body}");

      // Check if the response is successful
      if (response.statusCode == 200) {
        var jsonResponse = json.decode(response.body);
        print("Parsed JSON: $jsonResponse");

        // Check if the translated text is present in the response
        if (jsonResponse.containsKey('translated_text') && jsonResponse['translated_text'] != null) {
          setState(() {
            _translatedText = jsonResponse['translated_text']; // Store the translated text
          });

          Navigator.of(context).pop(); // Close loading dialog

          // Save summarized and translated text to Firestore
          if (_pdfFilePath != null && _summarizedText != null && _translatedText != null) {
            await _saveToFirestore(_pdfFilePath!, _summarizedText!, _translatedText!);
          }
        } else {
          print("No translated text found in the response: $jsonResponse");
          Navigator.of(context).pop(); // Close loading dialog if no translated text
        }
      } else {
        print("Failed to translate: ${response.statusCode}");
        Navigator.of(context).pop(); // Close loading dialog in case of error
      }
    } catch (e) {
      print("Error during translation: $e");
      Navigator.of(context).pop(); // Close loading dialog in case of error
    }
  }

  Future<void> _saveToFirestore(String pdfPath, String summarizedText, String translatedText) async {
    try {
      await _firestore.collection('users').doc(user.uid).collection('history').add({
        'pdfPath': pdfPath,
        'summarizedText': summarizedText,
        'translatedText': translatedText, // Save the translated text as well
        'timestamp': FieldValue.serverTimestamp(),
      });
      print("PDF, summarized text, and translated text saved to Firestore.");
    } catch (e) {
      print("Error saving to Firestore: $e");
    }
  }

// Function to show loading dialog during summarization
  void _showLoadingDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return const AlertDialog(
          content: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircularProgressIndicator(),
              SizedBox(width: 20),
              Text("Summarising..."),
            ],
          ),
        );
      },
    );
  }

// Function to show loading dialog during translation
  void _showTranslationLoadingDialog() {
    showDialog(
      context: context,
      barrierDismissible: false, // Prevent closing the dialog by tapping outside
      builder: (BuildContext context) {
        return const AlertDialog(
          content: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircularProgressIndicator(),
              SizedBox(width: 20),
              Text("Translating..."),
            ],
          ),
        );
      },
    );
  }

// Function to show no summary available dialog
  void _showNoSummaryDialog() {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('No Summary Available'),
          content: const Text('The model was unable to generate a summary.'),
          actions: <Widget>[
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
              },
              child: const Text('Close'),
            ),
          ],
        );
      },
    );
  }

// Function to show summarized text dialog with translation button
  void _showSummarizedTextDialog() {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setState) {
            return AlertDialog(
              title: const Text('Summarised Text'),
              content: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _summarizedText ?? 'Failed to summarise.',
                      style: const TextStyle(fontSize: 16),
                    ),
                    const SizedBox(height: 20),
                    ElevatedButton(
                      onPressed: _translatedText == null
                          ? () async {
                              await _translateSummarizedText(); // Call the translation function
                              setState(() {}); // Update the UI after translation is complete
                            }
                          : null,
                      style: ElevatedButton.styleFrom(backgroundColor: Colors.blueGrey),
                      child: const Text(
                        'Translate to Chinese',
                        style: TextStyle(color: Colors.white),
                      ),
                    ),
                    const SizedBox(height: 20),
                    if (_translatedText != null) ...[
                      const Text(
                        'Translated Text (Chinese):',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        _translatedText!,
                        style: const TextStyle(fontSize: 16),
                      ),
                    ],
                  ],
                ),
              ),
              actions: <Widget>[
                TextButton(
                  onPressed: () {
                    Navigator.of(context).pop();
                  },
                  child: const Text('Close'),
                ),
              ],
            );
          },
        );
      },
    );
  }

// Function to show no PDF imported dialog
  void _showPDFNotImportedDialog() {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('PDF Not Imported'),
          content: const Text('Please import a PDF to use this feature.'),
          actions: <Widget>[
            TextButton(
              onPressed: () {
                Navigator.of(context).pop(); // Close the dialog
              },
              child: const Text('Close'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Scaffold(
        body: IndexedStack(
          index: _selectedIndex,
          children: [
            // Add different screens as children
            _buildHomePage(),
            _buildHistoryPage(),
            const ProfileScreen(), // Profile screen as the 3rd page
          ],
        ),
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back, color: Colors.white),
            onPressed: () => Navigator.of(context).pop(),
          ),
          backgroundColor: Colors.black87,
          title: const Text(
            "ALD System Page",
            style: TextStyle(
              color: Colors.white,
            ),
          ),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 20),
              child: MaterialButton(
                onPressed: () {
                  FirebaseAuth.instance.signOut();
                },
                color: Colors.amber,
                child: const Text("Logout"),
              ),
            ),
          ],
        ),
        bottomNavigationBar: BottomNavigationBar(
          backgroundColor: Colors.blueGrey,
          items: const [
            BottomNavigationBarItem(
              icon: Icon(Icons.home),
              label: 'Home',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.history),
              label: 'History',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.person),
              label: 'Profile',
            ),
          ],
          currentIndex: _selectedIndex,
          selectedItemColor: Colors.lime,
          onTap: _onPageSelected, // Change the page index based on tab selection
        ),
      ),
    );
  }

  Widget _buildHomePage() {
    return Scaffold(
      body: DecoratedBox(
        decoration: const BoxDecoration(
          image: DecorationImage(
            image: AssetImage(
              'lib/images/backgroundImage.jpg',
            ),
            fit: BoxFit.cover,
          ),
        ),
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              // Use AnimatedSwitcher to animate between the PDF preview and no PDF state
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 500),
                // Animation duration
                transitionBuilder: (Widget child, Animation<double> animation) {
                  return FadeTransition(
                    opacity: animation,
                    child: child,
                  );
                },
                child: _pdfFilePath != null
                    ? SizedBox(
                        key: const ValueKey(1),
                        height: 400,
                        width: 300, // Height of PDF preview
                        child: PDFView(
                          filePath: _pdfFilePath,
                          onViewCreated: (PDFViewController pdfViewController) {
                            setState(() {
                              _pdfReady = true;
                            });
                          },
                          onRender: (pages) {
                            setState(() {
                              _pdfReady = true;
                            });
                          },
                          onError: (error) {
                            setState(() {
                              _pdfFilePath = null;
                              _pdfReady = false;
                            });
                          },
                          onPageError: (page, error) {
                            setState(() {
                              _pdfReady = false;
                            });
                          },
                        ),
                      )
                    : Container(
                        key: const ValueKey(0),
                        height: 400,
                        width: 300,
                        color: Colors.grey[600],
                        // Set background color to grey
                        child: const Center(
                          child: Text(
                            'No PDF file imported',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: Colors.white, // Text color
                            ),
                          ),
                        ),
                      ),
              ),
              if (!_pdfReady && _pdfFilePath != null) const CircularProgressIndicator(),
              // Show loading indicator while rendering

              const SizedBox(height: 20),
              // Spacing between preview and buttons

              // Container to wrap all buttons with a background color
              Container(
                padding: const EdgeInsets.all(10), // Padding around buttons
                decoration: BoxDecoration(
                  color: Colors.blueGrey, // Background color for the container
                  borderRadius: BorderRadius.circular(10), // Rounded corners
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.1),
                      spreadRadius: 5,
                      blurRadius: 10,
                      offset: const Offset(0, 3), // Shadow position
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    // Import PDF button
                    Container(
                      width: 200,
                      child: ElevatedButton(
                        onPressed: _pickPDF, // Call the PDF picker function
                        child: const Text('Import PDF'),
                      ),
                    ),
                    const SizedBox(height: 5),

                    // Remove PDF button, always shown
                    Container(
                      width: 200,
                      child: ElevatedButton(
                        onPressed: _pdfFilePath != null
                            ? _removePDF
                            : () {
                                _showPDFNotImportedDialog(); // Show dialog if no PDF is imported
                              },
                        child: const Text('Remove PDF'),
                      ),
                    ),
                    const SizedBox(height: 5),
                    Container(
                      width: 200,
                      child: ElevatedButton(
                        onPressed: _pdfFilePath != null
                            ? _performCompleteSummarisation // Call the new combined function
                            : () {
                                _showPDFNotImportedDialog(); // Show dialog if no PDF is imported
                              },
                        child: const Text('Summarisation'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _exportHistoryItemToPDF(String pdfPath, String summarizedText, String translatedText) async {
    // Create the PDF document
    final pdfDocument = pw.Document();

    // Load the custom font that supports Chinese characters
    final customFontData = await rootBundle.load("lib/images/NotoSansSC-Regular.ttf");
    final customFont = pw.Font.ttf(customFontData);

    // Create the PDF with structured content and use the custom font
    pdfDocument.addPage(
      pw.Page(
        build: (pw.Context context) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              'History Detail Report',
              style: pw.TextStyle(fontSize: 24, fontWeight: pw.FontWeight.bold, font: customFont),
            ),
            pw.SizedBox(height: 20),
            pw.Text('PDF Path:', style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold, font: customFont)),
            pw.Text(pdfPath, style: pw.TextStyle(fontSize: 14, font: customFont)),
            pw.SizedBox(height: 10),
            pw.Text('Summarised Text:', style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold, font: customFont)),
            pw.Text(summarizedText, style: pw.TextStyle(fontSize: 14, font: customFont)),
            pw.SizedBox(height: 10),
            pw.Text('Translated Text (Chinese):',
                style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold, font: customFont)),
            pw.Text(translatedText, style: pw.TextStyle(fontSize: 14, font: customFont)),
          ],
        ),
      ),
    );

    // Save or display the PDF using `Printing.layoutPdf`
    await Printing.layoutPdf(
      onLayout: (PdfPageFormat format) async => pdfDocument.save(),
    );
  }

  Widget _buildHistoryPage() {
    return Scaffold(
      body: Container(
        color: Colors.grey[200], // Set the background color to light grey
        child: StreamBuilder<QuerySnapshot>(
          stream: _firestore
              .collection('users')
              .doc(user.uid)
              .collection('history')
              .orderBy('timestamp', descending: true)
              .snapshots(),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }

            if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
              return const Center(
                child: Text('No history available'),
              );
            }

            final historyData = snapshot.data!.docs;

            return ListView.builder(
              itemCount: historyData.length,
              itemBuilder: (context, index) {
                final data = historyData[index].data() as Map<String, dynamic>;
                final pdfPath = data['pdfPath'] ?? 'Unknown PDF';
                final summarizedText = data['summarizedText'] ?? 'No summary available';
                final translatedText = data['translatedText'] ?? 'No translation available';
                final docId = historyData[index].id; // Firestore document ID

                // Extract the PDF name using the basename function from 'path' package
                final pdfName = path.basename(pdfPath);

                return Column(
                  children: [
                    Dismissible(
                      key: Key(docId),
                      // Unique key for each list tile
                      direction: DismissDirection.endToStart,
                      // Swipe direction
                      background: Container(
                        color: Colors.red, // Background color for delete action
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: const Icon(Icons.delete, color: Colors.white),
                      ),
                      onDismissed: (direction) async {
                        // Remove the item from Firestore
                        await _firestore.collection('users').doc(user.uid).collection('history').doc(docId).delete();

                        // Show a custom top snackbar on deletion
                        _showTopSnackBar(context, '$pdfName deleted', Colors.red);
                      },
                      child: ListTile(
                        title: Text(
                          pdfName,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Colors.black,
                          ),
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Summary: $summarizedText',
                              style: const TextStyle(fontSize: 14, color: Colors.grey),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 5),
                          ],
                        ),
                        leading: const Icon(Icons.picture_as_pdf, color: Colors.teal),
                        trailing: const Icon(Icons.chevron_right, color: Colors.grey),
                        onTap: () {
                          _showHistoryDetailDialog(pdfPath, summarizedText, translatedText);
                        },
                      ),
                    ),
                    const Divider(
                      height: 1, // Set height of the divider
                      thickness: 1, // Set the thickness of the divider
                      color: Colors.grey, // Color of the divider
                    ), // Add Divider below each ListTile
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }

// Function to display a custom SnackBar at the top of the screen
  void _showTopSnackBar(BuildContext context, String message, Color bgColor) {
    final overlay = Overlay.of(context);
    final overlayEntry = OverlayEntry(
      builder: (context) => Positioned(
        top: 50.0, // Position the SnackBar 50px from the top
        left: MediaQuery.of(context).size.width * 0.1, // Center the SnackBar horizontally
        width: MediaQuery.of(context).size.width * 0.8, // Set the width to 80% of the screen
        child: Material(
          color: Colors.transparent,
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(8),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.3),
                  blurRadius: 10,
                  spreadRadius: 2,
                ),
              ],
            ),
            child: Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
              ),
            ),
          ),
        ),
      ),
    );

    // Insert the overlay entry to show the custom SnackBar
    overlay?.insert(overlayEntry);

    // Remove the SnackBar after 3 seconds
    Future.delayed(const Duration(seconds: 3), () {
      overlayEntry.remove();
    });
  }

  void _showHistoryDetailDialog(String pdfPath, String summarizedText, String translatedText) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text(
            'History Detail',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              decoration: TextDecoration.underline,
            ),
          ),
          content: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text('PDF Path: $pdfPath'),
                const SizedBox(height: 10),
                const Text(
                  'Summarized Text:',
                  style: TextStyle(
                    decoration: TextDecoration.underline,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(summarizedText),
                const SizedBox(height: 10),
                const Text(
                  'Translated Text (Chinese):',
                  style: TextStyle(
                    decoration: TextDecoration.underline,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(translatedText),
              ],
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
              },
              child: const Text('Close'),
            ),
            ElevatedButton(
              onPressed: () {
                _exportHistoryItemToPDF(pdfPath, summarizedText, translatedText);
              },
              child: const Text('Export as PDF'),
            ),
          ],
        );
      },
    );
  }
}

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  _ProfileScreenState createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final user = FirebaseAuth.instance.currentUser;

  bool _isEditing = false; // Flag to determine whether to enable edit mode

  // Controllers to manage the text fields
  final TextEditingController _fullNameController = TextEditingController();
  final TextEditingController _ageController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _getUserData(); // Fetch user data on initialization
  }

  // Method to fetch and set the user's profile data
  Future<void> _getUserData() async {
    if (user != null) {
      DocumentSnapshot userDoc = await _firestore.collection('users').doc(user!.uid).get();

      if (userDoc.exists) {
        final userData = userDoc.data() as Map<String, dynamic>;
        setState(() {
          // Populate controllers with user data
          _fullNameController.text = userData['full name'] ?? 'Unknown';
          _ageController.text = userData['age'] ?? 'Unknown';
          _emailController.text = user?.email ?? 'No Email'; // Set email field as read-only
        });
      }
    }
  }

  Future<void> _updateUserData() async {
    if (user != null && _formKey.currentState!.validate()) {
      try {
        await _firestore.collection('users').doc(user!.uid).update({
          'full name': _fullNameController.text,
          'age': _ageController.text,
        });

        // Show a custom snackbar at the top
        _showTopSnackBar(context, 'Profile updated successfully', Colors.green);

        setState(() {
          _isEditing = false; // Exit edit mode after saving
        });
      } catch (e) {
        print("Error updating profile: $e");

        // Show a custom snackbar at the top
        _showTopSnackBar(context, 'Failed to update profile: $e', Colors.red);
      }
    }
  }

// Function to display a custom SnackBar at the top of the screen
  void _showTopSnackBar(BuildContext context, String message, Color bgColor) {
    final overlay = Overlay.of(context);
    final overlayEntry = OverlayEntry(
      builder: (context) => Positioned(
        top: 50.0, // Position the SnackBar 50px from the top
        left: MediaQuery.of(context).size.width * 0.1, // Center the SnackBar horizontally
        width: MediaQuery.of(context).size.width * 0.8, // Set the width to 80% of the screen
        child: Material(
          color: Colors.transparent,
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(8),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.3),
                  blurRadius: 10,
                  spreadRadius: 2,
                ),
              ],
            ),
            child: Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
              ),
            ),
          ),
        ),
      ),
    );

    // Insert the overlay entry to show the custom SnackBar
    overlay?.insert(overlayEntry);

    // Remove the SnackBar after 3 seconds
    Future.delayed(const Duration(seconds: 3), () {
      overlayEntry.remove();
    });
  }

  @override
  void dispose() {
    _fullNameController.dispose(); // Dispose controllers when widget is destroyed
    _ageController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: DecoratedBox(
        decoration: const BoxDecoration(
          image: DecorationImage(
            image: AssetImage('lib/images/backgroundImage.jpg'),
            fit: BoxFit.cover,
          ),
        ),
        child: Center(
          child: SingleChildScrollView(
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Image.asset(
                    'lib/images/profileImage.png',
                    height: 300,
                  ),
                  const SizedBox(height: 10),
                  // Email Text Field (Read-only)
                  Container(
                    width: 300,
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: TextFormField(
                      controller: _emailController,
                      enabled: false, // Read-only text field
                      style: const TextStyle(color: Colors.white), // Text color
                      decoration: const InputDecoration(
                        labelStyle: const TextStyle(color: Colors.white),
                        // Label color
                        labelText: 'Email',
                        border: const OutlineInputBorder(),
                        enabledBorder: const OutlineInputBorder(
                          borderSide: BorderSide(color: Colors.white), // Always white border
                        ),
                        focusedBorder: const OutlineInputBorder(
                          borderSide: BorderSide(color: Colors.white, width: 2.0), // Border when focused
                        ),
                        disabledBorder: const OutlineInputBorder(
                          borderSide: BorderSide(color: Colors.redAccent), // Border when disabled
                        ),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  // Full Name Text Field
                  Container(
                    width: 300,
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: TextFormField(
                      controller: _fullNameController,
                      enabled: _isEditing,
                      // Enable or disable based on _isEditing flag
                      style: const TextStyle(color: Colors.white),
                      // Text color
                      decoration: const InputDecoration(
                        labelStyle: const TextStyle(color: Colors.white),
                        // Label color
                        labelText: 'Full Name',
                        border: const OutlineInputBorder(),
                        enabledBorder: const OutlineInputBorder(
                          borderSide: BorderSide(color: Colors.white), // Always white border
                        ),
                        focusedBorder: const OutlineInputBorder(
                          borderSide: BorderSide(color: Colors.white, width: 2.0), // Border when focused
                        ),
                        disabledBorder: const OutlineInputBorder(
                          borderSide: BorderSide(color: Colors.white), // Border when disabled
                        ),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'Please enter your full name';
                        }
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(height: 10),
                  // Age Text Field
                  Container(
                    width: 300,
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: TextFormField(
                      controller: _ageController,
                      enabled: _isEditing,
                      // Enable or disable based on _isEditing flag
                      style: const TextStyle(color: Colors.white),
                      // Text color
                      decoration: const InputDecoration(
                        labelStyle: const TextStyle(color: Colors.white),
                        // Label color
                        labelText: 'Age',
                        border: const OutlineInputBorder(),
                        enabledBorder: const OutlineInputBorder(
                          borderSide: BorderSide(color: Colors.white), // Always white border
                        ),
                        focusedBorder: const OutlineInputBorder(
                          borderSide: BorderSide(color: Colors.white, width: 2.0), // Border when focused
                        ),
                        disabledBorder: const OutlineInputBorder(
                          borderSide: BorderSide(color: Colors.white), // Border when disabled
                        ),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'Please enter your age';
                        }
                        if (int.tryParse(value) == null) {
                          return 'Please enter a valid number';
                        }
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(height: 20),
                  // Edit and Cancel Buttons
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      ElevatedButton(
                        onPressed: () {
                          setState(() {
                            _isEditing = !_isEditing; // Toggle edit mode
                          });
                          if (!_isEditing) {
                            _updateUserData(); // Save profile if exiting edit mode
                          }
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.blueGrey,
                        ),
                        child: Text(
                          _isEditing ? 'Save' : 'Edit',
                          style: const TextStyle(
                            color: Colors.white,
                          ),
                        ),
                      ),
                      const SizedBox(width: 20),
                      // Cancel Button (Only enabled during editing)
                      ElevatedButton(
                        onPressed: _isEditing
                            ? () {
                                setState(() {
                                  _isEditing = false;
                                  _getUserData(); // Re-fetch user data to revert changes
                                });
                              }
                            : null,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.blueGrey,
                        ),
                        child: const Text(
                          'Cancel',
                          style: TextStyle(
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
