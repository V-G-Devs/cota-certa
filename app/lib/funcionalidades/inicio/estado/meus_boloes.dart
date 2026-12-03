import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../nucleo/relogio.dart';
import '../../auth/estado/sessao.dart';
import '../dados/inicio_repositorio.dart';

export '../dados/inicio_repositorio.dart' show BolaoResumo;

/// "Seus bolões" de quem está logado; vazio sem sessão. Erro aparece na tela ("Tentar novamente").
final meusBoloesProvider = FutureProvider<List<BolaoResumo>>((ref) async {
  final usuario = ref.watch(sessaoProvider.select((s) => s?.user.id));
  if (usuario == null) return const [];
  return ref.watch(inicioRepositorioProvider).listarMeusBoloes();
}, retry: (_, _) => null);

/// "Fecha em 4 dias" contando dias do calendário de Brasília.
String textoFechamento(DateTime fechaEm, DateTime agora) {
  if (!fechaEm.isAfter(agora)) return 'Fechamento passou';
  final dias = diaEmBrasilia(fechaEm).difference(diaEmBrasilia(agora)).inDays;
  return switch (dias) {
    0 => 'Fecha hoje',
    1 => 'Fecha amanhã',
    _ => 'Fecha em $dias dias',
  };
}
