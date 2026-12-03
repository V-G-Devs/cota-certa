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
    final r = await ref.read(criarBolaoRepositorioProvider).editar(bolaoId!, campos);
    final antes = state.value;
    // `editar_rascunho` não devolve os combinados; mantém os que já vieram de `ler_rascunho`.
    state = AsyncData(
      antes == null || r.combinados.isNotEmpty
          ? r
          : RascunhoBolao(
              id: r.id,
              nome: r.nome,
              cor: r.cor,
              estado: r.estado,
              concursoId: r.concursoId,
              codigo: r.codigo,
              cotaCt: r.cotaCt,
              totalCotas: r.totalCotas,
              maxPorPessoa: r.maxPorPessoa,
              fechaEm: r.fechaEm,
              conciliacaoAte: r.conciliacaoAte,
              seloLimiteEm: r.seloLimiteEm,
              modoNumeros: r.modoNumeros,
              formato: r.formato,
              modoPix: r.modoPix,
              exigeAprovacao: r.exigeAprovacao,
              chavePix: r.chavePix,
              passoRascunho: r.passoRascunho,
              regras: r.regras,
              combinados: antes.combinados,
            ),
    );
    return r;
  }
}

final criarBolaoProvider = AsyncNotifierProvider.autoDispose.family<CriarBolaoNotifier, RascunhoBolao?, String?>(
  CriarBolaoNotifier.new,
  retry: (_, _) => null,
);
