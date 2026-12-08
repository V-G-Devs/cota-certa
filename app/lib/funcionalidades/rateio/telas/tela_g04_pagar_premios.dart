import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../nucleo/componentes.dart';
import '../../../nucleo/erros.dart';
import '../../../nucleo/formatacao.dart';
import '../../../nucleo/idempotencia.dart';
import '../../../nucleo/tema.dart';
import '../../../nucleo/whatsapp.dart';
import '../dados/repasses_repositorio.dart';
import '../estado/rateio_providers.dart';
import '../../../nucleo/rotulos.dart';

/// Tela G04 — Pagar prêmios (`/bolao/:id/pagar-premios`), exclusiva do organizador.
class TelaG04PagarPremios extends ConsumerStatefulWidget {
  const TelaG04PagarPremios({super.key, required this.bolaoId});

  final String bolaoId;

  @override
  ConsumerState<TelaG04PagarPremios> createState() =>
      _TelaG04PagarPremiosState();
}

class _TelaG04PagarPremiosState extends ConsumerState<TelaG04PagarPremios> {
  final _chaves = ChavesDeAcao();
  final _comprovantesPendentes = <String, String>{};
  int _aba = 0; // 0 = A pagar (+ contestados), 1 = Enviados, 2 = Confirmados
  bool _ocupado = false;
  String? _erro;

  /// [aviso] completo, com o gênero certo ("Chave Pix copiada.", "Valor copiado.").
  Future<void> _copiar(String texto, String aviso) async {
    await Clipboard.setData(ClipboardData(text: texto));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(aviso)));
  }

  Future<void> _pedirChaveWhatsApp(ItemRepasse item) async {
    final texto =
        'Olá ${item.nomeCurto}! Informe sua chave Pix no Cota Certa para receber sua parte do prêmio (${formatarCentavos(item.valorCt)}).';
    final uri = linkWhatsApp(texto, telefone: item.telefone);
    try {
      final abriu = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!abriu) {
        await Clipboard.setData(ClipboardData(text: texto));
      }
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: texto));
    }
  }

  Future<void> _marcarComoPago(ItemRepasse item) async {
    if (_ocupado) return;
    setState(() {
      _erro = null;
      _ocupado = true;
    });
    try {
      final id = item.premioParticipanteId;
      final comprovanteId =
          _comprovantesPendentes[id] ??
          await ref.read(anexarComprovanteProvider)(
            widget.bolaoId,
            'comprovante_repasse',
          );
      if (!mounted || comprovanteId == null || comprovanteId.isEmpty) {
        return;
      }
      _comprovantesPendentes[id] = comprovanteId;
      final acao = 'declarar_repasse:$id';
      final chave = _chaves.para(acao);
      await ref
          .read(repassesRepositorioProvider)
          .declarar(item.premioParticipanteId, comprovanteId, chave);
      _chaves.concluir(acao);
      _comprovantesPendentes.remove(id);
      if (!mounted) return;
      ref.invalidate(repassesProvider(widget.bolaoId));
    } on ErroApp catch (e) {
      if (mounted) setState(() => _erro = e.mensagem);
    } catch (_) {
      if (mounted) setState(() => _erro = mensagemDoCodigo('erro_inesperado'));
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final asyncDados = ref.watch(repassesProvider(widget.bolaoId));

    return Scaffold(
      appBar: AppBar(
        leading: VoltarOuIr('/bolao/${widget.bolaoId}'),
        title: const Text('Pagar prêmios'),
      ),
      body: CorpoLimitado(
        child: asyncDados.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (erro, _) {
            final msg = erro is ErroApp
                ? erro.mensagem
                : mensagemDoCodigo('erro_inesperado');
            return Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  FaixaAviso(msg, tipo: TipoFaixa.erro),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: () =>
                        ref.invalidate(repassesProvider(widget.bolaoId)),
                    child: const Text('Tentar de novo'),
                  ),
                ],
              ),
            );
          },
          data: (dados) => _buildConteudo(context, dados),
        ),
      ),
    );
  }

  Widget _buildConteudo(BuildContext context, Repasses dados) {
    final p = dados.progresso;
    final filtrados = dados.itens
        .where((item) {
          return switch (_aba) {
            0 => item.estado == 'a_pagar' || item.estado == 'contestado',
            1 => item.estado == 'enviado',
            _ => item.estado == 'recebido',
          };
        })
        .toList(growable: false);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const FaixaAviso(
            'Você paga pelo seu banco. O Cota Certa não movimenta dinheiro.',
            tipo: TipoFaixa.info,
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${p.pagos} de ${p.total} cotas pagas · ${formatarCentavos(p.valorPagoCt)} de ${formatarCentavos(p.valorTotalCt)} · ${p.percentual}%',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 10),
                  // PGX-425: trilho neutro; com o menta do tema, 0% parecia barra cheia.
                  LinearProgressIndicator(
                    backgroundColor: CoresCotaCerta.linha,
                    color: CoresCotaCerta.esmeralda,
                    value: p.total <= 0
                        ? 0
                        : (p.pagos / p.total).clamp(0.0, 1.0),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          // PGX-431: sem o ícone de marcado e com menos padding, "Confirmados" cabe em 360 px.
          SegmentedButton<int>(
            showSelectedIcon: false,
            style: const ButtonStyle(
              padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 6)),
              visualDensity: VisualDensity.compact,
            ),
            segments: [
              for (final (valor, rotulo) in const [(0, 'A pagar'), (1, 'Enviados'), (2, 'Confirmados')])
                ButtonSegment(
                  value: valor,
                  // Fonte grande ou tela estreita: encolhe a palavra inteira em vez de quebrá-la.
                  label: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(rotulo, maxLines: 1, softWrap: false),
                  ),
                ),
            ],
            selected: {_aba},
            onSelectionChanged: (sel) => setState(() => _aba = sel.first),
          ),
          if (_erro != null) ...[
            const SizedBox(height: 12),
            FaixaAviso(_erro!, tipo: TipoFaixa.erro),
          ],
          const SizedBox(height: 16),
          if (filtrados.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Text(
                'Nenhum repasse nesta aba.',
                textAlign: TextAlign.center,
                style: TextStyle(color: CoresCotaCerta.textoSecundario),
              ),
            )
          else
            for (final item in filtrados)
              _buildCardItem(item, dados.diasParaAtraso),
        ],
      ),
    );
  }

  Widget _buildCardItem(ItemRepasse item, int dias) {
    final contestado = item.estado == 'contestado';
    final podePagar = item.estado == 'a_pagar' || contestado;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: contestado ? const Color(0xFFFBE4E1) : null,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    '${item.nomeCurto} · ${item.cotas} ${item.cotas == 1 ? 'cota' : 'cotas'}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                Text(
                  formatarCentavos(item.valorCt),
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
              ],
            ),
            if (item.atrasado) ...[
              const SizedBox(height: 6),
              Text(
                'Há mais de $dias dias',
                style: const TextStyle(
                  color: CoresCotaCerta.vermelho,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            if (contestado) ...[
              const SizedBox(height: 6),
              const Text(
                'Contestado pelo participante',
                style: TextStyle(
                  color: CoresCotaCerta.vermelho,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (item.contestacaoMotivo != null &&
                  item.contestacaoMotivo!.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    item.contestacaoMotivo!,
                    style: const TextStyle(color: CoresCotaCerta.vermelho),
                  ),
                ),
            ],
            const SizedBox(height: 10),
            if (!item.semChave && item.chave != null) ...[
              Text('Chave Pix (${rotuloTipoChave(item.chave!.tipo)}): ${item.chave!.valor}'),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton(
                    onPressed: () => _copiar(item.chave!.valor, 'Chave Pix copiada.'),
                    child: const Text('Copiar chave'),
                  ),
                  OutlinedButton(
                    onPressed: () =>
                        _copiar(formatarCentavos(item.valorCt), 'Valor copiado.'),
                    child: const Text('Copiar valor'),
                  ),
                ],
              ),
            ] else ...[
              const Text('Participante ainda não informou a chave Pix.'),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: () => _pedirChaveWhatsApp(item),
                child: const Text('Pedir chave no WhatsApp'),
              ),
            ],
            if (podePagar) ...[
              const SizedBox(height: 10),
              FilledButton(
                onPressed: _ocupado ? null : () => _marcarComoPago(item),
                child: const Text('Marcar como pago · anexar comprovante'),
              ),
            ],
            if (item.estado == 'enviado' && item.enviadoEm != null) ...[
              const SizedBox(height: 8),
              Text(
                'Enviado em ${formatarDataHora(item.enviadoEm!)} · aguardando confirmação',
                style: const TextStyle(color: CoresCotaCerta.textoSecundario),
              ),
            ],
            if (item.estado == 'recebido' && item.recebidoEm != null) ...[
              const SizedBox(height: 8),
              Text(
                'Confirmado em ${formatarDataHora(item.recebidoEm!)}',
                style: const TextStyle(color: CoresCotaCerta.esmeralda),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
