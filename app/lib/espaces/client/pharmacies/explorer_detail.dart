import 'package:material_ui/material_ui.dart';

import 'explorer_modeles.dart';
import 'page_detail_pharmacie.dart';
import 'page_detail_professionnel.dart';

/// Ouvre la fiche adaptée au type (pharmacie, médecin ou infirmier).
void ouvrirDetail(BuildContext context, Etablissement e) {
  final page = e.type == TypeEtab.pharmacie ? PageDetailPharmacie(etab: e) : PageDetailProfessionnel(etab: e);
  Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
}
