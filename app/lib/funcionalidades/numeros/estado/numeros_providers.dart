import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../nucleo/supabase.dart';
import '../dados/numeros_repositorio.dart';

final numerosRepositorioProvider = Provider<NumerosRepositorio>((ref) {
  final cliente = ref.watch(supabaseProvider);
  return NumerosRepositorio((nome, params) => cliente.rpc(nome, params: params));
});

final resumoSugestoesProvider = FutureProvider.family<ResumoSugestoes, String>((ref, bolaoId) {
  return ref.read(numerosRepositorioProvider).lerResumo(bolaoId);
});
