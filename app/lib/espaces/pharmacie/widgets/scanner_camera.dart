import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

bool get cameraDisponible =>
    kIsWeb ||
    defaultTargetPlatform == TargetPlatform.android ||
    defaultTargetPlatform == TargetPlatform.iOS ||
    defaultTargetPlatform == TargetPlatform.macOS;

/// Ouvre la caméra et renvoie le code lu (null si on revient en arrière).
Future<String?> scannerAvecCamera(BuildContext context) =>
    Navigator.of(context).push<String>(
        MaterialPageRoute(builder: (_) => const _EcranScanner()));

class _EcranScanner extends StatefulWidget {
  const _EcranScanner();

  @override
  State<_EcranScanner> createState() => _EtatScanner();
}

class _EtatScanner extends State<_EcranScanner> {
  // Seuls les codes à barres des boîtes sont cherchés.
  final _ctrl = MobileScannerController(formats: const [
    BarcodeFormat.ean13,
    BarcodeFormat.ean8,
    BarcodeFormat.upcA,
    BarcodeFormat.code128,
  ]);
  bool _lu = false;

  void _lire(BarcodeCapture capture) {
    if (_lu || !mounted) return;
    for (final b in capture.barcodes) {
      final code = b.rawValue?.trim();
      if (code == null || code.isEmpty) continue;
      _lu = true; // une seule fermeture par scan
      Navigator.of(context).pop(code);
      return;
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Scanner le code-barres')),
      body: Column(children: [
        Expanded(child: MobileScanner(controller: _ctrl, onDetect: _lire)),
        const Padding(
          padding: EdgeInsets.all(16),
          child: Text(
              'Recherche du code… Gardez la boîte immobile, à environ 20 cm.'),
        ),
      ]),
    );
  }
}