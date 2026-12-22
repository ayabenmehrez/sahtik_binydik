import 'package:flutter_test/flutter_test.dart';
import 'package:healthconnect/espaces/client/sante_ia/langue.dart';
import 'package:healthconnect/espaces/client/sante_ia/urgence.dart';
import 'package:healthconnect/espaces/client/sante_ia/widgets_resultats_agent.dart';

// Mêmes cas que supabase/functions/chat-agent/chat_agent.test.ts (les deux copies doivent rester alignées).
void main() {
  test('langue et écriture du client', () {
    const cas = {
      Parler.az: ['rasi youja3 fia', 'nheb tbib 9rib', '3andi skhana men elbera7', 'n7eb dwe lel ka77a', 'aslema', 'ey'],
      Parler.tn: ['راسي يوجع فيّ', 'نحب طبيب قريب', 'شنوة نعمل عندي سخانة', 'طبيب قلب'],
      Parler.ar: ['أريد طبيبًا قريبًا مني', 'أعاني من صداع منذ يومين', 'هل يوجد ممرض قريب؟'],
      Parler.fr: ['Trouve-moi un généraliste disponible demain', "J'ai mal à la tête", 'Je prends 5mg de B12 depuis 2jours'],
    };
    cas.forEach((p, l) {
      for (final t in l) {
        expect(detecterParler(t), p, reason: t);
      }
    });
    for (final t in ['ok', '2', 'Doliprane 500mg', '2 jours', 'oui']) {
      expect(detecterParler(t), isNull, reason: t);
    }
    expect(parlerConversation(['Bonjour', 'rasi youja3 fia', '2 jours']), Parler.az);
  });

  test("message d'urgence et synthèse des pharmacies dans la langue du client", () {
    expect(messageUrgence(Parler.az, null), contains('Kallem tawa 190'));
    expect(messageUrgence(Parler.tn, 'idees_suicidaires'), contains('190'));
    const d = {
      'pharmacies': [{'id': 'a', 'nom': 'P', 'distance_km': 1.2}],
      'completes': ['a'], 'combinaison': [], 'introuvables': [], 'medicaments': [], 'rayon_km': 10,
    };
    expect(resumePharmacies(d, Parler.az), startsWith('Fama pharmacie wa7da'));
    expect(resumePharmacies(d), startsWith('Une pharmacie a tous tes médicaments.'));
  });
}
