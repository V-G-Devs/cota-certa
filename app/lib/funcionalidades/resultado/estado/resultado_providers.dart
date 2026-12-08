import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../nucleo/broadcast_bolao.dart';
import '../../../nucleo/supabase.dart';
import '../../auth/estado/sessao.dart';
import '../dados/resultado_repositorio.dart';

final resultadoRepositorioProvider = Provider<ResultadoRepositorio>((ref) {
  final cliente = ref.watch(supabaseProvider);
  return ResultadoRepositorio((nome, params) => cliente.rpc(nome, params: params));
});

/// Fonte de hora atual (sobrescrita em testes de widget da contagem regressiva).
final agoraResultadoProvider = Provider<DateTime Function()>((ref) => DateTime.now);

final resultadoBolaoProvider = FutureProvider.family<ResultadoBolao, String>((ref, bolaoId) {
  observarUsuario(ref);
  recarregarComBroadcast(ref, bolaoId, 'resultado');
  return ref.read(resultadoRepositorioProvider).ler(bolaoId);
});
