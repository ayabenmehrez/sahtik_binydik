import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/supabase.dart';

/// Appelle une fonction SQL du backend (supabase.rpc).
/// Retourne toujours une Map avec au moins la clé 'code'.
Future<Map<String, dynamic>> appelerFonction(
  String nom, [
  Map<String, dynamic>? params,
]) async {
  try {
    final res = await supabase.rpc(nom, params: params);
    if (res is Map<String, dynamic>) return res;
    return {'code': 'ok', 'data': res};
  } on PostgrestException catch (e) {
    return {'code': 'erreur', 'message': e.message};
  }
}