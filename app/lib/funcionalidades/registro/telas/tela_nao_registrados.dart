import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../nucleo/componentes.dart';
import '../../../nucleo/erros.dart';
import '../../../nucleo/formatacao.dart';
import '../../../nucleo/idempotencia.dart';
import '../../fechamento/estado/fechamento_providers.dart';
import '../dados/modelos.dart';
import '../dominio/devolucao_previa.dart';
import '../estado/registro_providers.dart';
import 'abas_folha.dart';

class TelaNaoRegistrados extends ConsumerWidget {
  const TelaNaoRegistrados({super.key, required this.bolaoId});
  final String bolaoId;

  @override
  Widget build(BuildContext context, WidgetRef ref) => PaginaFolha(
    bolaoId: bolaoId,
    aba: AbaFolha.volante,
    conteudo: (folha) {
      if (!folha.podeEditar) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (context.mounted) context.go('/bolao/$bolaoId/registro/volante');
        });
        return const [];
      }
      return [_Declaracao(folha: folha)];
    },
  );
}

class _Declaracao extends ConsumerStatefulWidget {
  const _Declaracao({required this.folha});
  final FolhaRegistro folha;

  @override
  ConsumerState<_Declaracao> createState() => _DeclaracaoState();
}

class _DeclaracaoState extends ConsumerState<_Declaracao> {
  final _naoRegistrados = <String>{};
  final _motivo = TextEditingController();
  final _pago = TextEditingController();
  final _chaves = ChavesDeAcao();
  ErroApp? _erro;
  bool _enviando = false;

  @override
  void dispose() {
    _motivo.dispose();
    _pago.dispose();
    super.dispose();
  }

  Future<void> _confirmar(int esperado) async {
    final valor = _pago.text.trim().isEmpty
        ? esperado
        : lerCentavos(_pago.text);
    if (valor == null) {
      setState(
        () => _erro = ErroApp(
          'valor_pago_invalido',
          mensagemDoCodigo('valor_pago_invalido'),
        ),
      );
      return;
    }
    final motivo = _motivo.text.trim();
    final jogos = widget.folha.jogos
        .where(
          (jogo) => !jogo.registrado && _naoRegistrados.contains(jogo.jogoId),
        )
        .map((jogo) => jogo.jogoId)
        .toList();
    final acao = '$valor:${jogos.join(',')}:$motivo';
    setState(() {
      _enviando = true;
      _erro = null;
    });
    final bolaoId = widget.folha.bolaoId;
    try {
      await ref
          .read(registroRepositorioProvider)
          .concluir(bolaoId, valor, jogos, motivo, _chaves.para(acao));
      if (!mounted) return;
      _chaves.concluir(acao);
      ref.invalidate(folhaProvider(bolaoId));
      ref.invalidate(devolucoesProvider(bolaoId));
      context.pushReplacement('/bolao/$bolaoId/devolucoes');
    } on ErroApp catch (erro) {
      if (mounted) setState(() => _erro = erro);
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final folha = widget.folha;
    final estilo = Theme.of(context).textTheme;
    final possiveis = folha.jogos
        .where((jogo) => !jogo.registrado && jogo.status != 'nao_registrado')
        .toList();
    final selecionados = possiveis
        .where((jogo) => _naoRegistrados.contains(jogo.jogoId))
        .toList();
    final total = selecionados.fold(0, (valor, jogo) => valor + jogo.custoCt);
    final esperado = folha.jogos
        .where((jogo) => jogo.registrado)
        .fold(0, (valor, jogo) => valor + (jogo.custoRealCt ?? jogo.custoCt));
    final cotas = folha.cotasElegiveis;
    final parcelas = previaDevolucao(total, cotas);
    final editavel =
        folha.estado == 'montado' &&
        !folha.offline &&
        folha.pendentes == 0 &&
        !_enviando;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Jogos não registrados', style: estilo.headlineSmall),
        const Text('Marque os jogos da folha que ficaram de fora.'),
        const SizedBox(height: 10),
        for (final jogo in possiveis)
          CheckboxListTile(
            value: _naoRegistrados.contains(jogo.jogoId),
            onChanged: editavel
                ? (marcado) {
                    setState(() {
                      if (marcado == true) {
                        _naoRegistrados.add(jogo.jogoId);
                      } else {
                        _naoRegistrados.remove(jogo.jogoId);
                      }
                    });
                  }
                : null,
            title: Text('Jogo ${numeroNaFolha(jogo.ordem)}'),
            subtitle: Text(
              '${jogo.status == 'desfeito' ? 'Registro desfeito' : 'Pendente'} · ${formatarCentavos(jogo.custoCt)}',
            ),
          ),
        ExpansionTile(
          title: Text('${folha.registrados} jogos registrados'),
          children: [
            for (final jogo in folha.jogos.where(
              (jogo) => jogo.registrado || jogo.status == 'nao_registrado',
            ))
              ListTile(
                title: Text('Jogo ${numeroNaFolha(jogo.ordem)}'),
                subtitle: Text(switch (jogo.status) {
                  'corrigido' => 'Corrigido',
                  'nao_registrado' => 'Não registrado',
                  _ => 'Registrado',
                }),
              ),
          ],
        ),
        const SizedBox(height: 10),
        const Text('Total a devolver'),
        Text(formatarCentavos(total), style: estilo.headlineSmall),
        if (selecionados.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text('Prévia por cota', style: estilo.titleMedium),
          if (cotas.isEmpty)
            const Text(
              'Reabra a folha com internet para carregar as cotas elegíveis.',
            )
          else
            Wrap(
              spacing: 14,
              runSpacing: 6,
              children: [
                for (var i = 0; i < cotas.length; i++)
                  Text(
                    'Cota ${numeroNaFolha(cotas[i])} — ${formatarCentavos(parcelas[i])}',
                  ),
              ],
            ),
        ],
        const SizedBox(height: 12),
        const FaixaAviso(
          'Depois de confirmar, todos veem quais jogos valem; a devolução você faz pelo seu banco.',
          tipo: TipoFaixa.info,
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _pago,
          enabled: editavel,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: 'Valor pago em reais',
            hintText: formatarCentavos(esperado),
          ),
        ),
        TextField(
          controller: _motivo,
          enabled: editavel,
          maxLength: 500,
          decoration: const InputDecoration(labelText: 'Motivo'),
          onChanged: (_) => setState(() {}),
        ),
        if (_erro case final erro?) ...[
          FaixaAviso(erro.mensagem, tipo: TipoFaixa.erro),
          if (erro.codigo == 'nenhuma_aposta_registrada')
            TextButton(
              onPressed: () => context.go('/bolao/${folha.bolaoId}/cancelar'),
              child: const Text('Cancelar bolão'),
            ),
        ],
        FilledButton(
          onPressed:
              editavel &&
                  selecionados.isNotEmpty &&
                  cotas.isNotEmpty &&
                  _motivo.text.trim().isNotEmpty
              ? () => _confirmar(esperado)
              : null,
          child: Text(_enviando ? 'Confirmando…' : 'Confirmar declaração'),
        ),
      ],
    );
  }
}
