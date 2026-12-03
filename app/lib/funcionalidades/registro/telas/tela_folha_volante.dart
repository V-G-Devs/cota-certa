import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../nucleo/componentes.dart';
import '../../../nucleo/erros.dart';
import '../../../nucleo/formatacao.dart';
import '../../../nucleo/tema.dart';
import '../dados/modelos.dart';
import '../estado/registro_providers.dart';
import 'abas_folha.dart';
import 'dialogo_corrigir_jogo.dart';
import 'dialogo_valor_pago.dart';

class TelaFolhaVolante extends ConsumerStatefulWidget {
  const TelaFolhaVolante({super.key, required this.bolaoId, this.ordemInicial});
  final String bolaoId;
  final int? ordemInicial;

  @override
  ConsumerState<TelaFolhaVolante> createState() => _TelaFolhaVolanteState();
}

class _TelaFolhaVolanteState extends ConsumerState<TelaFolhaVolante> {
  int? _indice;
  bool _marcando = false;

  Future<void> _marcar(JogoFolha jogo, int indice, int total) async {
    setState(() => _marcando = true);
    try {
      await ref
          .read(folhaProvider(widget.bolaoId).notifier)
          .marcar(jogo.jogoId, jogo.volante);
      if (mounted) {
        setState(() => _indice = indice < total - 1 ? indice + 1 : indice);
      }
    } catch (erro) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              erro is ErroApp
                  ? erro.mensagem
                  : 'Não foi possível guardar a marcação.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _marcando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final prov = folhaProvider(widget.bolaoId);
    int? ordem = widget.ordemInicial;
    final folha = ref.watch(prov).value;
    if (folha != null && folha.jogos.isNotEmpty) {
      ordem = folha.jogos[_indice ?? indiceJogoNaFolha(folha, ordem)].ordem;
    }
    return PaginaFolha(
      bolaoId: widget.bolaoId,
      aba: AbaFolha.volante,
      ordem: ordem,
      conteudo: (folha) => _conteudo(context, folha),
    );
  }

  List<Widget> _conteudo(BuildContext context, FolhaRegistro folha) {
    if (folha.jogos.isEmpty) return const [Text('A folha não tem jogos.')];
    final indice = _indice ?? indiceJogoNaFolha(folha, widget.ordemInicial);
    final jogo = folha.jogos[indice];
    final registrando = folha.podeEditar && folha.estado == 'montado';
    final emSincronia = !folha.offline && folha.pendentes == 0;
    final podeCorrigir =
        folha.podeEditar &&
        emSincronia &&
        (folha.estado == 'montado' || folha.estado == 'registrado');
    final registro = '/bolao/${folha.bolaoId}/registro';
    final tema = Theme.of(context).textTheme;
    final diaLimite = folha.limiteRegistro.toUtc().subtract(
      const Duration(hours: 3),
    );
    final hoje = DateTime.now().toUtc().subtract(const Duration(hours: 3));
    final dia = DateTime.utc(diaLimite.year, diaLimite.month, diaLimite.day);
    final dica =
        !hoje.isBefore(dia.subtract(const Duration(days: 3))) &&
        hoje.isBefore(dia);
    final diaSugerido = formatarData(
      folha.limiteRegistro.subtract(const Duration(days: 1)),
    ).substring(0, 5);
    return [
      const FaixaAviso(
        'Abra a folha antes de sair de casa',
        tipo: TipoFaixa.info,
      ),
      const SizedBox(height: 12),
      if (dica) Text('Registre até $diaSugerido'),
      Text(
        'Limite na lotérica: ${formatarDataHora(folha.limiteRegistro)}',
        style: tema.bodySmall,
      ),
      const SizedBox(height: 12),
      Text(
        'Registrados ${folha.registrados} de ${folha.totalJogos}',
        style: tema.titleMedium,
      ),
      const SizedBox(height: 6),
      LinearProgressIndicator(value: folha.registrados / folha.totalJogos),
      const SizedBox(height: 16),
      Row(
        children: [
          Expanded(
            child: Text('Volante ${jogo.volante}', style: tema.titleLarge),
          ),
          if (folha.podeEditar)
            PopupMenuButton<String>(
              tooltip: 'Opções de registro',
              onSelected: (acao) async {
                if (acao == 'corrigir') {
                  await showDialog<void>(
                    context: context,
                    builder: (_) =>
                        DialogoCorrigirJogo(folha: folha, jogo: jogo),
                  );
                } else {
                  final resultado = await showDialog<ResultadoConclusao>(
                    context: context,
                    builder: (_) => DialogoValorPago(folha: folha),
                  );
                  if (context.mounted && resultado != null) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Registro concluído.')),
                    );
                  }
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'corrigir',
                  enabled: podeCorrigir,
                  child: const Text('Jogo registrado errado'),
                ),
                PopupMenuItem(
                  value: 'valor',
                  enabled: registrando && emSincronia,
                  child: const Text('Informar valor pago na lotérica'),
                ),
              ],
            ),
        ],
      ),
      const SizedBox(height: 6),
      Text('JOGO ${numeroNaFolha(jogo.ordem)}', style: tema.headlineSmall),
      if (jogo.registrado)
        const Text('Registrado')
      else if (jogo.status == 'nao_registrado')
        const Text('Não registrado'),
      const SizedBox(height: 10),
      if (registrando)
        FilledButton(
          onPressed: _marcando || jogo.registrado
              ? null
              : () => _marcar(jogo, indice, folha.jogos.length),
          child: const Text('Marquei no volante'),
        ),
      if (!folha.podeEditar)
        OutlinedButton(
          onPressed: () => context.go('/bolao/${folha.bolaoId}/fotos/capturar'),
          child: const Text('Ir para fotos dos bilhetes'),
        ),
      NavegarJogoFolha(
        anterior: indice > 0
            ? () => setState(() => _indice = indice - 1)
            : null,
        proximo: indice < folha.jogos.length - 1
            ? () => setState(() => _indice = indice + 1)
            : null,
      ),
      const SizedBox(height: 8),
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: CoresCotaCerta.papel,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (var numero = 1; numero <= 60; numero++)
              BolaFolha(numero, destacada: jogo.dezenas.contains(numero)),
          ],
        ),
      ),
      const SizedBox(height: 12),
      Wrap(
        spacing: 10,
        children: [
          OutlinedButton(
            onPressed: () => context.go('$registro/pdf'),
            child: const Text('Baixar PDF'),
          ),
          if (registrando)
            TextButton(
              onPressed: emSincronia
                  ? () => context.go('$registro/nao-registrados')
                  : null,
              child: const Text('Alguns jogos não foram registrados'),
            ),
        ],
      ),
    ];
  }
}
