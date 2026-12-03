import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../nucleo/componentes.dart';
import '../../../nucleo/erros.dart';
import '../../../nucleo/formatacao.dart';
import '../../../nucleo/tema.dart';
import '../../inicio/estado/meus_boloes.dart';
import '../dados/modelos.dart';
import '../estado/criar_bolao_provider.dart';
import 'estrutura_passo.dart';

const modosNumeros = <(String, String)>[
  ('sugestoes', 'Sugestões do grupo'),
  ('surpresinha', 'Surpresinha'),
  ('manual', 'Eu escolho'),
];

const formatos = <(String, String)>[('so6', 'Só de 6'), ('equilibrado', 'Equilibrado'), ('concentrado', 'Concentrado')];

/// B05: combinados do servidor (`combinados-v1`), números, formato com a simulação da Edge e
/// "Publicar bolão".
class B05CombinadosTela extends ConsumerStatefulWidget {
  const B05CombinadosTela({super.key, required this.rascunhoId});
  final String rascunhoId;

  @override
  ConsumerState<B05CombinadosTela> createState() => _B05CombinadosTelaState();
}

class _B05CombinadosTelaState extends ConsumerState<B05CombinadosTela> {
  // Uma chave por tela: tentar de novo depois de cair a rede não publica duas vezes.
  final _chave = const Uuid().v4();
  bool _preenchido = false;
  String _modoNumeros = 'sugestoes';
  String _formato = 'so6';
  bool _publicando = false;
  String? _erro;
  Future<ResumoSimulacao>? _simulacao;

  void _preencher(RascunhoBolao r) {
    if (_preenchido) return;
    _preenchido = true;
    _modoNumeros = r.modoNumeros;
    _formato = r.formato;
    _simular();
  }

  void _simular() {
    _simulacao = ref.read(criarBolaoRepositorioProvider).simular(widget.rascunhoId, formato: _formato);
  }

  Future<void> _publicar() async {
    setState(() {
      _publicando = true;
      _erro = null;
    });
    try {
      try {
        await ref.read(criarBolaoProvider(widget.rascunhoId).notifier).editar({
          'modo_numeros': _modoNumeros,
          'formato': _formato,
        });
      } on ErroApp catch (e) {
        // Rede caiu depois de o servidor publicar: o rascunho já está aberto e a edição é recusada.
        // A mesma chave de publicação devolve o resultado guardado (idempotente).
        if (e.codigo != 'estado_invalido') rethrow;
      }
      await ref.read(criarBolaoRepositorioProvider).publicar(widget.rascunhoId, chave: _chave);
      // A A05 guarda a lista em cache; o bolão mudou de rascunho para aberto.
      ref.invalidate(meusBoloesProvider);
      if (mounted) context.go('/bolao/${widget.rascunhoId}/publicado');
    } on ErroApp catch (e) {
      if (mounted) {
        setState(
          () => _erro = e.codigo == 'sem_conexao' ? 'Conecte-se à internet para publicar seu bolão' : e.mensagem,
        );
      }
    } finally {
      if (mounted) setState(() => _publicando = false);
    }
  }

  @override
  Widget build(BuildContext context) => ComRascunho(
    bolaoId: widget.rascunhoId,
    construir: (r) {
      _preencher(r);
      return _tela(r);
    },
  );

  Widget _tela(RascunhoBolao r) => EstruturaPasso(
    passo: 4,
    titulo: 'Combinados do bolão',
    subtitulo: 'Todo mundo aceita antes de pagar.',
    voltarPara: '/bolao/novo/pagamento?rascunho=${widget.rascunhoId}',
    botao: BotaoPasso(
      chave: const Key('b05-publicar'),
      rotulo: 'Publicar bolão',
      salvando: _publicando,
      // Sem os combinados na tela, não há o que aceitar: recarrega antes de publicar.
      aoTocar: r.combinados.isEmpty ? null : _publicar,
    ),
    filhos: [
      if (_publicando) ...[const Text('Publicando bolão...', textAlign: TextAlign.center), const SizedBox(height: 8)],
      if (_erro != null) ...[FaixaAviso(_erro!, tipo: TipoFaixa.erro), const SizedBox(height: 12)],
      if (r.combinados.isEmpty)
        FaixaAviso(
          mensagemDoCodigo('sem_conexao'),
          tipo: TipoFaixa.erro,
          acao: TextButton(
            onPressed: () => ref.invalidate(criarBolaoProvider(widget.rascunhoId)),
            child: const Text('Tentar novamente'),
          ),
        )
      else
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: CoresCotaCerta.papel,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: CoresCotaCerta.linha),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (i, item) in r.combinados.indexed)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 24,
                        child: Text('${i + 1}.', style: const TextStyle(fontWeight: FontWeight.w700)),
                      ),
                      Expanded(child: Text(item)),
                    ],
                  ),
                ),
            ],
          ),
        ),
      const RotuloSecao('Seleção de números'),
      SegmentedButton<String>(
        key: const Key('b05-numeros'),
        showSelectedIcon: false,
        segments: [for (final (v, rotulo) in modosNumeros) ButtonSegment(value: v, label: Text(rotulo))],
        selected: {_modoNumeros},
        onSelectionChanged: (s) => setState(() => _modoNumeros = s.first),
      ),
      const RotuloSecao('Formato dos jogos'),
      SegmentedButton<String>(
        key: const Key('b05-formato'),
        showSelectedIcon: false,
        segments: [for (final (v, rotulo) in formatos) ButtonSegment(value: v, label: Text(rotulo))],
        selected: {_formato},
        onSelectionChanged: (s) => setState(() {
          _formato = s.first;
          _simular();
        }),
      ),
      const SizedBox(height: 8),
      FutureBuilder<ResumoSimulacao>(
        future: _simulacao,
        builder: (context, snap) {
          if (snap.hasError) {
            final e = snap.error;
            return Text(
              e is ErroApp ? e.mensagem : mensagemDoCodigo('erro_inesperado'),
              style: const TextStyle(color: CoresCotaCerta.vermelho),
            );
          }
          final s = snap.data;
          if (s == null) return const LinearProgressIndicator();
          final tamanhos = (s.porTamanho.keys.toList()..sort()).map((k) => '${s.porTamanho[k]} de $k').join(' + ');
          return Semantics(
            liveRegion: true,
            child: Text(
              '${s.jogos} jogos ($tamanhos) · custo ${formatarCentavos(s.custoCt)} · '
              'sobra ${formatarCentavos(s.sobraCt)}',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          );
        },
      ),
      const SizedBox(height: 8),
      const Text(
        'O formato escolhido aqui não muda depois.',
        style: TextStyle(fontSize: 13, color: CoresCotaCerta.textoSecundario),
      ),
    ],
  );
}
