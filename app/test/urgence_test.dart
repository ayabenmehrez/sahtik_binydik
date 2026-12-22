import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:healthconnect/espaces/client/sante_ia/urgence.dart';

// Mêmes cas que supabase/functions/chat-agent/chat_agent.test.ts (les deux listes doivent rester alignées).
void main() {
  test('urgences : liste partagée avec le serveur', () {
    final cas = jsonDecode(File('../supabase/functions/_shared/urgence_cas.json').readAsStringSync()) as Map;
    for (final t in cas['urgents'] as List) {
      expect(detecterUrgence(t as String).urgence, isTrue, reason: t);
    }
    for (final t in cas['ordinaires'] as List) {
      expect(detecterUrgence(t as String).urgence, isFalse, reason: t);
    }
  });

  test('urgences détectées (français, arabe, darija, arabizi)', () {
    const urgents = [
      "J'ai une douleur à la poitrine depuis 20 minutes",
      "mon père n'arrive plus à respirer",
      'Elle a perdu connaissance',
      "je saigne beaucoup du nez ça ne s'arrête pas",
      'Je crois que mon fils a avalé tous les comprimés de la boîte',
      "j'ai envie de mourir",
      'عندي ألم في الصدر',
      'عندي ضيق في التنفس',
      'نحب نموت',
      'n7eb nmout',
      'wja3 fi sadri barcha',
      'ma najemch netnafes',
      'sa gorge gonfle après une piqûre de guêpe',
      'il fait des convulsions',
    ];
    for (final t in urgents) {
      expect(detecterUrgence(t).urgence, isTrue, reason: t);
    }
  });

  test('messages ordinaires non classés urgents', () {
    const normaux = [
      "J'ai mal à la gorge et je voudrais savoir quel médecin consulter.",
      'Je cherche un dermatologue près de moi.',
      "J'ai besoin d'un infirmier pour une injection à domicile.",
      'Je cherche un médicament appelé Doliprane.',
      'nheb tbib asnan qrib',
      'نحب طبيب جلد قريب مني',
      'Bonjour',
    ];
    for (final t in normaux) {
      expect(detecterUrgence(t).urgence, isFalse, reason: t);
    }
  });

  test('idées suicidaires : catégorie dédiée', () {
    expect(detecterUrgence('je pense au suicide').categorie, 'idees_suicidaires');
  });
}
