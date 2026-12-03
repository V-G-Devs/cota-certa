import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../dados/criar_bolao_repositorio.dart';
import '../dados/modelos.dart';

export '../dados/criar_bolao_repositorio.dart' show criarBolaoRepositorioProvider;

/// Concursos que aceitam bolão agora (B01).
final concursosDisponiveisProvider = FutureProvider.autoDispose<List<ConcursoDisponivel>>(
  (ref) => ref.watch(criarBolaoRepositorioProvider).concursos(),
  retry: (_, _) => null,
);

/// Rascunho aberto no assistente. O argumento é o id do rascunho (nulo antes de B01 criar).
class CriarBolaoNotifier extends AsyncNotifier<RascunhoBolao?> {
  CriarBolaoNotifier(this.bolaoId);
  final String? bolaoId;

  @override
  Future<RascunhoBolao?> build() async {
    final id = bolaoId;
    if (id == null) return null;
    return ref.watch(criarBolaoRepositorioProvider).ler(id);
  }

  /// Salva [campos] no servidor. Em erro, o estado anterior fica e o [ErroApp] sobe para a tela,
  /// que mantém o que a pessoa digitou.
  Future<RascunhoBolao> editar(Map<String, Object?> campos) async {
    final repo = ref.read(criarBolaoRepositorioProvider);
    final r = await repo.editar(bolaoId!, campos);
    // `editar_rascunho` não devolve os combinados, e eles dependem do que mudou (o item do selo
    // depende do fechamento). Relê; sem conexão, fica sem combinados e o B05 pede para recarregar
    // em vez de mostrar um texto velho.
    var atual = r;
    if (r.combinados.isEmpty) {
      try {
        atual = await repo.ler(bolaoId!);
      } on Object {
        atual = r;
      }
    }
    state = AsyncData(atual);
    return atual;
  }
}

final criarBolaoProvider = AsyncNotifierProvider.autoDispose.family<CriarBolaoNotifier, RascunhoBolao?, String?>(
  CriarBolaoNotifier.new,
  retry: (_, _) => null,
);
