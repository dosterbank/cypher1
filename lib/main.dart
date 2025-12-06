import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:pointycastle/api.dart';
import 'package:flutter/material.dart';
import 'package:encrypt/encrypt.dart' as encrypt;
import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';
import 'package:pointycastle/asymmetric/api.dart';
import 'package:pointycastle/asymmetric/rsa.dart';
import 'package:pointycastle/key_generators/api.dart';
import 'package:pointycastle/key_generators/rsa_key_generator.dart';
import 'package:pointycastle/random/fortuna_random.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Crypto App',
      theme: ThemeData(
        primarySwatch: Colors.blue,
        useMaterial3: true,
        brightness: Brightness.dark,
      ),
      home: const AuthScreen(),
    );
  }
}

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final LocalAuthentication _localAuth = LocalAuthentication();
  bool _isUnlocked = false;

  @override
  void initState() {
    super.initState();
    _authenticate();
  }

  Future<void> _authenticate() async {
    bool authenticated = false;
    try {
      authenticated = await _localAuth.authenticate(
        localizedReason: 'Unlock to access the Crypto App',
        options: const AuthenticationOptions(
          stickyAuth: true,
          biometricOnly: true,
        ),
      );
    } catch (e) {
      print(e);
    }

    if (!mounted) return;

    setState(() {
      _isUnlocked = authenticated;
    });
  }

  @override
  Widget build(BuildContext context) {
    return _isUnlocked
        ? const MyHomePage()
        : Scaffold(
            appBar: AppBar(
              title: const Text('App Locked'),
            ),
            body: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text('Please authenticate to continue'),
                  const SizedBox(height: 20),
                  ElevatedButton(
                    onPressed: _authenticate,
                    child: const Text('Unlock'),
                  ),
                ],
              ),
            ),
          );
  }
}

class MyHomePage extends StatefulWidget {
  const MyHomePage({super.key});

  @override
  State<MyHomePage> createState() => _MyHomePageState();
}

class _MyHomePageState extends State<MyHomePage> {
  final _textController = TextEditingController();
  final _storage = const FlutterSecureStorage();
  final _localAuth = LocalAuthentication();

  late encrypt.Encrypter _symmetricEncrypter;
  late encrypt.IV _iv;
  late encrypt.Key _symmetricKey;

  late encrypt.Encrypter _asymmetricEncrypter;
  late RSAPublicKey _publicKey;
  late RSAPrivateKey _privateKey;

  String _encryptedText = '';
  String _decryptedText = '';
  String _hashedText = '';

  @override
  void initState() {
    super.initState();
    _regenerateSymmetricKeys();
    final keyPair = generateRsaKeyPair(getSecureRandom());
    _publicKey = keyPair.publicKey;
    _privateKey = keyPair.privateKey;
    _asymmetricEncrypter = encrypt.Encrypter(
      encrypt.RSA(publicKey: _publicKey, privateKey: _privateKey, encoding: encrypt.RSAEncoding.OAEP),
    );
    _textController.addListener(_onTextChanged);
  }

  @override
  void dispose() {
    _textController.removeListener(_onTextChanged);
    _textController.dispose();
    super.dispose();
  }

  void _onTextChanged() {
    if (_encryptedText.isNotEmpty || _decryptedText.isNotEmpty || _hashedText.isNotEmpty) {
      setState(() {
        _encryptedText = '';
        _decryptedText = '';
        _hashedText = '';
      });
    }
  }

  void _regenerateSymmetricKeys() {
    _symmetricKey = encrypt.Key.fromLength(32);
    _iv = encrypt.IV.fromLength(16);
    _symmetricEncrypter = encrypt.Encrypter(encrypt.AES(_symmetricKey, mode: encrypt.AESMode.cbc));
  }

  void _encryptSymmetric() {
    _regenerateSymmetricKeys();
    if (_textController.text.isEmpty) return;
    final encrypted = _symmetricEncrypter.encrypt(_textController.text, iv: _iv);
    setState(() {
      _encryptedText = encrypted.base64;
    });
  }

  void _decryptSymmetric() {
    if (_encryptedText.isEmpty) return;
    try {
      final decrypted = _symmetricEncrypter.decrypt(encrypt.Encrypted.fromBase64(_encryptedText), iv: _iv);
      setState(() {
        _decryptedText = decrypted;
      });
    } catch (e) {
      setState(() {
        _decryptedText = "Error: Cannot decrypt text. Was it encrypted in this session?";
      });
    }
  }

  void _encryptAsymmetric() {
    if (_textController.text.isEmpty) return;
    final encrypted = _asymmetricEncrypter.encrypt(_textController.text);
    setState(() {
      _encryptedText = encrypted.base64;
    });
  }

  void _decryptAsymmetric() {
    if (_encryptedText.isEmpty) return;
    final decrypted = _asymmetricEncrypter.decrypt(encrypt.Encrypted.fromBase64(_encryptedText));
    setState(() {
      _decryptedText = decrypted;
    });
  }

  void _hash() {
    if (_textController.text.isEmpty) return;
    final bytes = utf8.encode(_textController.text);
    final digest = sha256.convert(bytes);
    setState(() {
      _hashedText = digest.toString();
    });
  }

  Future<void> _savePassword() async {
    if (_encryptedText.isEmpty) return;

    try {
      String? currentData = await _storage.read(key: 'passwords');
      List<dynamic> passwords = currentData != null ? json.decode(currentData) : [];
      
      final newPackage = {
        'text': _encryptedText,
        'key': _symmetricKey.base64,
        'iv': _iv.base64,
      };

      passwords.add(newPackage);
      await _storage.write(key: 'passwords', value: json.encode(passwords));
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Encrypted text saved!')),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error saving text: $e')),
      );
    }
  }

  Future<void> _readPassword() async {
    try {
      String? data = await _storage.read(key: 'passwords');
      if (data == null) {
        setState(() => _encryptedText = 'No passwords saved yet.');
        return;
      }
      List<dynamic> passwords = json.decode(data);
      if (passwords.isEmpty) {
        setState(() => _encryptedText = 'No passwords saved yet.');
        return;
      }
      
      final lastItem = passwords.last;
      if (lastItem is Map) {
         setState(() => _encryptedText = lastItem['text']);
      } else if (lastItem is String) {
         setState(() => _encryptedText = lastItem);
      }

    } catch (e) {
      setState(() => _encryptedText = 'Error reading password: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Crypto App'),
        actions: [
          IconButton(
            icon: const Icon(Icons.list_alt),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const SavedTextsScreen()),
              );
            },
            tooltip: 'View All Saved Texts',
          )
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _textController,
              decoration: const InputDecoration(
                labelText: 'Enter text',
                border: OutlineInputBorder(),
              ),
              maxLines: 3,
            ),
            const SizedBox(height: 16),
            const Text('Symmetric (AES)'),
            Wrap(
              spacing: 8.0,
              alignment: WrapAlignment.center,
              children: [
                ElevatedButton(onPressed: _encryptSymmetric, child: const Text('Encrypt')),
                ElevatedButton(onPressed: _decryptSymmetric, child: const Text('Decrypt')),
              ],
            ),
            const SizedBox(height: 16),
            const Text('Asymmetric (RSA)'),
            Wrap(
              spacing: 8.0,
              alignment: WrapAlignment.center,
              children: [
                ElevatedButton(onPressed: _encryptAsymmetric, child: const Text('Encrypt')),
                ElevatedButton(onPressed: _decryptAsymmetric, child: const Text('Decrypt')),
              ],
            ),
            const SizedBox(height: 16),
            const Text('Hashing (SHA-256)'),
            ElevatedButton(onPressed: _hash, child: const Text('Hash')),
            const SizedBox(height: 24),
            Text('Encrypted: $_encryptedText', style: const TextStyle(fontFamily: 'monospace')),
            const SizedBox(height: 12),
            Text('Decrypted: $_decryptedText', style: const TextStyle(fontFamily: 'monospace')),
            const SizedBox(height: 12),
            Text('Hashed: $_hashedText', style: const TextStyle(fontFamily: 'monospace')),
            const SizedBox(height: 24),
            const Divider(),
            ElevatedButton(onPressed: _savePassword, child: const Text('Save Encrypted Text')),
            ElevatedButton(onPressed: _readPassword, child: const Text('Read Last Saved Text')),
          ],
        ),
      ),
    );
  }
}

class SavedTextsScreen extends StatefulWidget {
  const SavedTextsScreen({super.key});

  @override
  State<SavedTextsScreen> createState() => _SavedTextsScreenState();
}

class _SavedTextsScreenState extends State<SavedTextsScreen> {
  final _storage = const FlutterSecureStorage();
  List<dynamic> _savedPasswords = [];

  @override
  void initState() {
    super.initState();
    _loadSavedPasswords();
  }

  Future<void> _loadSavedPasswords() async {
    try {
      final String? data = await _storage.read(key: 'passwords');
      if (data != null) {
        setState(() {
          _savedPasswords = json.decode(data);
        });
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error loading saved texts: $e')),
      );
    }
  }

  void _decryptAndShow(dynamic package) {
     if (package is! Map) return;

    final key = encrypt.Key.fromBase64(package['key']);
    final iv = encrypt.IV.fromBase64(package['iv']);
    final decrypter = encrypt.Encrypter(encrypt.AES(key, mode: encrypt.AESMode.cbc));

    try {
      final decrypted = decrypter.decrypt(encrypt.Encrypted.fromBase64(package['text']), iv: iv);
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Decrypted Text'),
          content: SelectableText(decrypted),
          actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))],
        ),
      );
    } catch(e) {
       showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Error'),
          content: const Text('Could not decrypt this text. The key or data may be corrupt.'),
          actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))],
        ),
      );
    }
  }

  void _showKey(dynamic package) {
    if (package is! Map) return;

    final key = package['key'];
    final iv = package['iv'];

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Encryption Key'),
        content: SingleChildScrollView(
          child: ListBody(
            children: [
              const Text('Key (Base64):'),
              SelectableText(key, style: const TextStyle(fontFamily: 'monospace')),
              const SizedBox(height: 16),
              const Text('IV (Base64):'),
              SelectableText(iv, style: const TextStyle(fontFamily: 'monospace')),
            ],
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Saved Texts')),
      body: _savedPasswords.isEmpty
          ? const Center(child: Text('No saved texts yet.'))
          : ListView.builder(
              itemCount: _savedPasswords.length,
              itemBuilder: (context, index) {
                final item = _savedPasswords[index];
                bool isNewFormat = item is Map;
                String textToShow = isNewFormat ? item['text'] : item as String;

                return ListTile(
                  title: Text(
                    textToShow,
                    overflow: TextOverflow.ellipsis,
                    maxLines: 2,
                    style: const TextStyle(fontFamily: 'monospace'),
                  ),
                  subtitle: !isNewFormat ? const Text('(Legacy format - Cannot decrypt)') : null,
                  trailing: Wrap(
                    spacing: 4,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.vpn_key_off_outlined),
                        onPressed: isNewFormat ? () => _decryptAndShow(item) : null,
                        tooltip: 'Decrypt',
                      ),
                      IconButton(
                        icon: const Icon(Icons.key),
                        onPressed: isNewFormat ? () => _showKey(item) : null,
                        tooltip: 'Show Key',
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}


// Helper functions for RSA key generation
SecureRandom getSecureRandom() {
  final secureRandom = FortunaRandom();
  final seedSource = Random.secure();
  final seeds = <int>[];
  for (int i = 0; i < 32; i++) {
    seeds.add(seedSource.nextInt(255));
  }
  secureRandom.seed(KeyParameter(Uint8List.fromList(seeds)));
  return secureRandom;
}

AsymmetricKeyPair<RSAPublicKey, RSAPrivateKey> generateRsaKeyPair(SecureRandom secureRandom, {int bitLength = 2048}) {
  final keyGen = RSAKeyGenerator()
    ..init(ParametersWithRandom(RSAKeyGeneratorParameters(BigInt.parse('65537'), bitLength, 64), secureRandom));
  final pair = keyGen.generateKeyPair();
  final myPublic = pair.publicKey as RSAPublicKey;
  final myPrivate = pair.privateKey as RSAPrivateKey;
  return AsymmetricKeyPair<RSAPublicKey, RSAPrivateKey>(myPublic, myPrivate);
}
