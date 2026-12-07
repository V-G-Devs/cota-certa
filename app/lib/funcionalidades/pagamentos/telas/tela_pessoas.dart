import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../nucleo/erros.dart';
import '../../../nucleo/formatacao.dart';
import '../../../nucleo/idempotencia.dart';
import '../../../nucleo/tema.dart';
import '../estado/pagamentos_providers.dart';
import 'dialogo_registrar_devolucao.dart';
import 'dialogo_transferir_cota.dart';

/// Tela D03 — Pessoas no modo simples (`/bolao/:id/pessoas`).
/// Visão completa para o organizador (com conciliação em lote, transferência e devolução)
/// e visão restrita somente leitura para membros (LGPD D-14.3).
class TelaPessoas extends ConsumerWidget {
  const TelaPessoas({super.key, required this.bolaoId});

  final String bolaoId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _CorpoTelaPessoas(bolaoId: bolaoId);
  }
}

class _CorpoTelaPessoas extends ConsumerStatefulWidget {
  const _CorpoTelaPessoas({required this.bolaoId});

  final String bolaoId;

  @override
  ConsumerState<_CorpoTelaPessoas> createState() => _CorpoTelaPessoasState();
}

class _CorpoTelaPessoasState extends ConsumerState<_CorpoTelaPessoas> {
  static const _filtros = [
    ('todos', 'Todos'),
    ('informados', 'Informados'),
    ('reservados', 'Reservados'),
    ('pagos', 'Pagos'),
    ('divergentes', 'Divergentes'),
  ];

  String _filtro = 'todos';
  final Set<String> _selecionadas = {};
  bool _enviando = false;
  String? _mensagem;
  bool _mensagemErro = false;

  /// Uma chave por ação, reenviada se a pessoa repetir depois de falha de rede.
  final _chaves = ChavesDeAcao();

  void _invalidarTodosFiltros() {
    for (final f in _filtros) {
      ref.invalidate(pessoasProvider((bolaoId: widget.bolaoId, filtro: f.$1)));
    }
    ref.invalidate(resumoAbacatePayProvider(widget.bolaoId));
  }

  Future<void> _enviarConciliacao(List<Map<String, dynamic>> itens) async {
    setState(() {
      _enviando = true;
      _mensagem = null;
      _mensagemErro = false;
    });
    final acao = 'conciliar:${jsonEncode(itens)}';
    try {
      final res = await ref.read(pagamentosRepositorioProvider).conciliar(widget.bolaoId, itens, _chaves.para(acao));
      _chaves.concluir(acao);
      final resultados = List<Map<String, dynamic>>.from(
        (res['itens'] as List? ?? const []).map((e) => Map<String, dynamic>.from(e as Map)),
      );
      final erros = [
        for (final r in resultados)
          if (r['ok'] != true && r['erro'] is String) mensagemDoCodigo(r['erro'] as String),
      ];
      if (!mounted) return;
      setState(() {
        _selecionadas.clear();
        if (erros.isNotEmpty) {
          _mensagem = erros.join(' ');
          _mensagemErro = true;
        } else {
          _mensagem = 'Conciliação registrada.';
          _mensagemErro = false;
        }
      });
      _invalidarTodosFiltros();
    } on ErroApp catch (e) {
      if (!mounted) return;
      setState(() {
        _mensagem = e.mensagem;
        _mensagemErro = true;
      });
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  Future<void> _abrirDivergente(String reservaId) async {
    final valorCtrl = TextEditingController();
    final notaCtrl = TextEditingController();
    final resultado = await showDialog<({int valorCt, String nota})>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Marcar divergente'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: valorCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Valor recebido em centavos', hintText: '5000'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: notaCtrl,
              decoration: const InputDecoration(labelText: 'Nota'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancelar')),
          FilledButton(
            onPressed: () {
              final ct = int.tryParse(valorCtrl.text.trim());
              if (ct != null) {
                Navigator.of(ctx).pop((valorCt: ct, nota: notaCtrl.text.trim()));
              }
            },
            child: const Text('Confirmar'),
          ),
        ],
      ),
    );
    valorCtrl.dispose();
    notaCtrl.dispose();
    if (resultado == null || !mounted) return;
    await _enviarConciliacao([
      {
        'reserva_id': reservaId,
        'decisao': 'divergente',
        'valor_recebido_ct': resultado.valorCt,
        'nota': resultado.nota,
      },
    ]);
  }

  Future<void> _abrirTransferencia(Map<String, dynamic> pessoa, List<Map<String, dynamic>> todasPessoas) async {
    final numeros = List<int>.from((pessoa['cotas'] as List? ?? const []).map((e) => (e as num).toInt()));
    final ids = List<String>.from((pessoa['cota_ids'] as List? ?? const []).map((e) => e.toString()));
    final cotas = [
      for (var i = 0; i < numeros.length; i++)
        CotaOpcao(id: i < ids.length ? ids[i] : 'c_${numeros[i]}', numero: numeros[i]),
    ];
    final atualPartId = pessoa['participante_id'] as String?;
    final vistos = <String>{};
    final outros = <ParticipanteOpcao>[];
    for (final p in todasPessoas) {
      final pid = p['participante_id'] as String?;
      if (pid != null && pid != atualPartId && vistos.add(pid)) {
        outros.add(ParticipanteOpcao(id: pid, nomeCurto: (p['nome_curto'] as String?) ?? ''));
      }
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => DialogoTransferirCota(cotas: cotas, participantes: outros),
    );
    if (ok == true && mounted) {
      setState(() {
        _mensagem = 'Cota transferida.';
        _mensagemErro = false;
      });
      _invalidarTodosFiltros();
    }
  }

  Future<void> _abrirDevolucao(Map<String, dynamic> pessoa) async {
    final ajusteId = pessoa['ajuste_pendente_id'] as String?;
    if (ajusteId == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => DialogoRegistrarDevolucao(
        ajusteId: ajusteId,
        nomeCurto: (pessoa['nome_curto'] as String?) ?? '',
        valorSugeridoCt: (pessoa['valor_ct'] as num?)?.toInt() ?? 0,
      ),
    );
    if (ok == true && mounted) {
      setState(() {
        _mensagem = 'Devolução registrada.';
        _mensagemErro = false;
      });
      _invalidarTodosFiltros();
    }
  }

  (String, Color) _seloEstado(String estado) => switch (estado) {
    'pago' => ('Pago', CoresCotaCerta.esmeralda),
    'dinheiro' => ('Em dinheiro', CoresCotaCerta.esmeralda),
    'autodeclarada' => ('Autodeclarada', CoresCotaCerta.azul),
    'informado' => ('Informado', CoresCotaCerta.ouro),
    'divergente' => ('Divergente', CoresCotaCerta.vermelho),
    'verificacao_pendente' => ('Verificação pendente', CoresCotaCerta.vermelho),
    'nao_localizado' => ('Não localizado', CoresCotaCerta.vermelho),
    'desistente' => ('Desistente', CoresCotaCerta.textoSecundario),
    _ => ('Reservada', CoresCotaCerta.textoSecundario),
  };

  @override
  Widget build(BuildContext context) {
    final dados = ref.watch(pessoasProvider((bolaoId: widget.bolaoId, filtro: _filtro)));

    return Scaffold(
      appBar: AppBar(title: const Text('Pessoas')),
      body: SafeArea(
        child: dados.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) {
            final msg = err is ErroApp ? err.mensagem : mensagemDoCodigo('erro_inesperado');
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(msg, textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: () => ref.invalidate(pessoasProvider((bolaoId: widget.bolaoId, filtro: _filtro))),
                      child: const Text('Tentar de novo'),
                    ),
                  ],
                ),
              ),
            );
          },
          data: (mapa) {
            final visao = mapa['visao'] as String?;
            if (visao == 'organizador') {
              return _visaoOrganizador(context, mapa);
            }
            return _visaoMembro(context, mapa);
          },
        ),
      ),
    );
  }

  Widget _visaoMembro(BuildContext context, Map<String, dynamic> mapa) {
    final resumo = Map<String, dynamic>.from(mapa['resumo'] as Map);
    final pagas = (resumo['cotas_pagas'] as num).toInt();
    final total = (resumo['total_cotas'] as num).toInt();
    final pagos = List<Map<String, dynamic>>.from(
      (mapa['pagos'] as List? ?? const []).map((e) => Map<String, dynamic>.from(e as Map)),
    );

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text('$pagas de $total cotas pagas', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 16),
        Text('Quem já pagou', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        if (pagos.isEmpty)
          const Text('Nenhuma cota paga ainda.')
        else
          for (final p in pagos)
            Card(
              child: ListTile(
                title: Text(
                  '${p['nome_curto']} · ${p['cotas_pagas']} ${(p['cotas_pagas'] as num).toInt() == 1 ? 'cota' : 'cotas'}',
                ),
              ),
            ),
      ],
    );
  }

  /// F16.11: no modo automático, faixa, recebido menos taxas (soma dos confirmados, não o saldo real)
  /// e alerta de webhook sem resposta. No simples, nada.
  List<Widget> _blocoAbacatePay() {
    final r = ref.watch(resumoAbacatePayProvider(widget.bolaoId)).value;
    if (r == null || !r.automatico) return const [];
    return [
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: CoresCotaCerta.esmeralda.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Text(
          'Pagamentos confirmados automaticamente pelo seu AbacatePay',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      const SizedBox(height: 8),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Text(
            'Recebido pelo AbacatePay: ${formatarCentavos(r.recebidoCt)} − taxas ${formatarCentavos(r.taxasCt)}',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
      ),
      if (r.webhookSemRespostaMin != null) ...[
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: CoresCotaCerta.vermelho.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            'Webhook sem resposta há ${r.webhookSemRespostaMin} min',
            style: const TextStyle(color: CoresCotaCerta.vermelho, fontWeight: FontWeight.w600),
          ),
        ),
      ],
      const SizedBox(height: 8),
    ];
  }

  Widget _visaoOrganizador(BuildContext context, Map<String, dynamic> mapa) {
    final resumo = Map<String, dynamic>.from(mapa['resumo'] as Map);
    final pagas = (resumo['cotas_pagas'] as num).toInt();
    final total = (resumo['total_cotas'] as num).toInt();
    final valorPagoCt = (resumo['valor_pago_ct'] as num).toInt();
    final informados = (resumo['informados'] as num).toInt();
    final pct = total > 0 ? ((pagas * 100) / total).round() : 0;

    final pessoas = List<Map<String, dynamic>>.from(
      (mapa['pessoas'] as List? ?? const []).map((e) => Map<String, dynamic>.from(e as Map)),
    );

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                '$pagas de $total cotas pagas · ${formatarCentavos(valorPagoCt)} · $pct%',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              ..._blocoAbacatePay(),
              if (informados > 0)
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: CoresCotaCerta.ouro.withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    informados == 1 ? 'Confirme 1 pagamento informado' : 'Confirme $informados pagamentos informados',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              if (_mensagem != null) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: (_mensagemErro ? CoresCotaCerta.vermelho : CoresCotaCerta.esmeralda).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _mensagem!,
                    style: TextStyle(color: _mensagemErro ? CoresCotaCerta.vermelho : CoresCotaCerta.esmeralda),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final f in _filtros)
                    ChoiceChip(
                      label: Text(f.$2),
                      selected: _filtro == f.$1,
                      onSelected: (_) => setState(() {
                        _filtro = f.$1;
                        _selecionadas.clear();
                      }),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              if (_selecionadas.isNotEmpty) ...[
                FilledButton(
                  onPressed: _enviando
                      ? null
                      : () => _enviarConciliacao([
                          for (final rId in _selecionadas) {'reserva_id': rId, 'decisao': 'confirmar'},
                        ]),
                  child: const Text('Confirmar selecionados'),
                ),
                const SizedBox(height: 12),
              ],
              if (pessoas.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Text('Nenhuma pessoa neste filtro.', textAlign: TextAlign.center),
                )
              else
                for (final p in pessoas) _cardPessoa(context, p, pessoas),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => context.push('/bolao/${widget.bolaoId}/cobrar'),
                  child: const Text('Cobrar no grupo'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _cardPessoa(BuildContext context, Map<String, dynamic> p, List<Map<String, dynamic>> todasPessoas) {
    final reservaId = p['reserva_id'] as String;
    final nome = (p['nome_curto'] as String?) ?? '';
    final telefone = p['telefone'] as String?;
    final cotas = List<int>.from((p['cotas'] as List? ?? const []).map((e) => (e as num).toInt()));
    final txid = p['txid'] as String?;
    final estado = (p['estado_exibicao'] as String?) ?? 'reservada';
    final chaveAntiga = p['possivel_chave_antiga'] == true;
    final mascaraAntiga = p['mascara_chave_antiga'] as String?;
    final ajustePendenteId = p['ajuste_pendente_id'] as String?;
    final ehOrg = p['eh_organizador'] == true;
    final (rotuloEstado, corEstado) = _seloEstado(estado);

    final podeConfirmar = estado == 'informado' || estado == 'reservada' || estado == 'divergente';
    final ehPago = estado == 'pago' || estado == 'dinheiro' || estado == 'autodeclarada';

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (podeConfirmar)
                  Checkbox(
                    key: Key('selecionar_$reservaId'),
                    value: _selecionadas.contains(reservaId),
                    onChanged: (v) => setState(() {
                      if (v == true) {
                        _selecionadas.add(reservaId);
                      } else {
                        _selecionadas.remove(reservaId);
                      }
                    }),
                  ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(nome, style: Theme.of(context).textTheme.titleMedium),
                      if (telefone != null && telefone.isNotEmpty)
                        Text(telefone, style: const TextStyle(fontSize: 12, color: CoresCotaCerta.textoSecundario)),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: corEstado.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    rotuloEstado,
                    style: TextStyle(color: corEstado, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text('Cotas: ${cotas.join(', ')}${txid != null ? ' · $txid' : ''}'),
            if (chaveAntiga) ...[
              const SizedBox(height: 4),
              Text(
                'chave antiga (${mascaraAntiga ?? ''})',
                style: const TextStyle(color: CoresCotaCerta.vermelho, fontWeight: FontWeight.w500),
              ),
            ],
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (podeConfirmar)
                  FilledButton.tonal(
                    onPressed: _enviando
                        ? null
                        : () => _enviarConciliacao([
                            {'reserva_id': reservaId, 'decisao': 'confirmar'},
                          ]),
                    child: const Text('Confirmar'),
                  ),
                if (estado == 'informado' || estado == 'verificacao_pendente')
                  OutlinedButton(
                    onPressed: _enviando
                        ? null
                        : () => _enviarConciliacao([
                            {'reserva_id': reservaId, 'decisao': 'nao_encontrei'},
                          ]),
                    child: const Text('Não encontrei'),
                  ),
                if (estado == 'informado' || estado == 'reservada')
                  OutlinedButton(
                    onPressed: _enviando ? null : () => _abrirDivergente(reservaId),
                    child: const Text('Marcar divergente'),
                  ),
                if (podeConfirmar)
                  OutlinedButton(
                    onPressed: _enviando
                        ? null
                        : () => _enviarConciliacao([
                            {'reserva_id': reservaId, 'decisao': 'confirmar', 'meio': 'dinheiro'},
                          ]),
                    child: const Text('Marcar como pago em dinheiro'),
                  ),
                if (podeConfirmar && ehOrg)
                  OutlinedButton(
                    onPressed: _enviando
                        ? null
                        : () => _enviarConciliacao([
                            {'reserva_id': reservaId, 'decisao': 'confirmar', 'meio': 'autodeclarado'},
                          ]),
                    child: const Text('Marcar minhas cotas'),
                  ),
                if (ehPago) ...[
                  OutlinedButton(
                    onPressed: _enviando
                        ? null
                        : () => _enviarConciliacao([
                            {'reserva_id': reservaId, 'decisao': 'desfazer'},
                          ]),
                    child: const Text('Desfazer confirmação'),
                  ),
                  OutlinedButton(
                    onPressed: _enviando ? null : () => _abrirTransferencia(p, todasPessoas),
                    child: const Text('Transferir cota'),
                  ),
                ],
                if (ajustePendenteId != null)
                  OutlinedButton(
                    onPressed: _enviando ? null : () => _abrirDevolucao(p),
                    child: const Text('Registrar devolução'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
