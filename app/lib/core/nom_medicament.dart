/// Nom affiché d'un médicament : le dosage n'est ajouté que s'il n'est pas déjà dans le nom.
String nomMedicament(Object? nom, [Object? dosage]) {
  final n = '${nom ?? ''}'.trim(), d = '${dosage ?? ''}'.trim();
  String nu(String s) => s.toLowerCase().replaceAll(RegExp(r'\s+'), '');
  if (n.isEmpty) return d;
  return d.isEmpty || nu(n).contains(nu(d)) ? n : '$n $d';
}
