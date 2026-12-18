import 'package:flutter/material.dart';

import 'supabase.dart';

class EcranEspace extends StatelessWidget {
  const EcranEspace({super.key, required this.titre, required this.corps});

  final String titre;
  final Widget corps;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(titre),
        actions: [
          IconButton(
            tooltip: 'Se déconnecter',
            icon: const Icon(Icons.logout),
            onPressed: () => supabase.auth.signOut(),
          ),
        ],
      ),
      body: corps,
    );
  }
}