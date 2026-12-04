import 'package:cota_certa/funcionalidades/fechamento/dados/modelos.dart';
import 'package:flutter_test/flutter_test.dart';

Devolucao _ajuste(
  String id,
  String tipo, {
  String? titular,
  bool cancelado = false,
}) => Devolucao.fromJson({
  'ajuste_id': id,
  'titular_id': titular,
  'tipo': tipo,
  'valor_devido_ct': 1200,
  'valor_devolvido_ct': cancelado ? 0 : 100,
  'estado': cancelado ? 'cancelado' : 'parcial',
});

void main() {
  test(
    'agrupa os dois códigos de fora do jogo e retira cancelados dos totais',
    () {
      final resumo = ResumoDevolucoes([
        _ajuste('um', 'fora_do_jogo'),
        _ajuste('dois', 'devolucao_fora_do_jogo'),
        _ajuste('tres', 'devolucao_cancelamento', cancelado: true),
      ]);

      expect(resumo.grupos[OrigemDevolucao.fechamento], hasLength(2));
      expect(resumo.devidoCt, 2400);
      expect(resumo.devolvidoCt, 200);
    },
  );

  test(
    'parcelas de um titular combinam ID próprio e compatibilidade com a F08',
    () {
      final itens = [
        _ajuste('um', 'desistencia', titular: 'meu-id'),
        _ajuste('dois', 'verificacao', titular: 'terceiro'),
        _ajuste('tres', 'devolucao_cancelamento'),
      ];

      expect(parcelasDoTitular(itens, 'meu-id').map((d) => d.ajusteId), ['um']);
      expect(
        parcelasDoTitular(
          itens,
          'meu-id',
          somenteTitularNaRpc: true,
        ).map((d) => d.ajusteId),
        ['um', 'tres'],
      );
    },
  );
}
