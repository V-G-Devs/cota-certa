import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../nucleo/erros.dart';
import '../../../nucleo/formatacao.dart';
import '../../../nucleo/idempotencia.dart';
import '../../../nucleo/relogio.dart';
import '../../../nucleo/tema.dart';
import '../dados/modelos.dart';
import '../estado/pagamentos_providers.dart';
import 'tela_pix_automatico.dart';

/// Tela D01 — Pague sua cota no modo simples (`/bolao/:id/pix/:reservaId`). No automático (F16.11)
/// a mesma rota abre a D02 ([TelaPixAutomatico]).
class TelaPixSimples extends ConsumerWidget {
  const TelaPixSimples({super.key, required this.bolaoId, required this.reservaId});

  final String bolaoId;
  final String reservaId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final estadoPix = ref.watch(pixCotaProvider(reservaId));
    final pix = estadoPix.value;
    if (pix != null && pix.modo == 'automatico') {
      return TelaPixAutomatico(bolaoId: bolaoId, reservaId: reservaId, pix: pix);
    }
    return _CorpoPixSimples(bolaoId: bolaoId, reservaId: reservaId, estadoPix: estadoPix);
  }
}

class _CorpoPixSimples extends ConsumerStatefulWidget {
  const _CorpoPixSimples({required this.bolaoId, required this.reservaId, required this.estadoPix});

  final String bolaoId;
  final String reservaId;
  final AsyncValue<PixCota> estadoPix;

  @override
  ConsumerState<_CorpoPixSimples> createState() => _CorpoPixSimplesState();
}

class _CorpoPixSimplesState extends ConsumerState<_CorpoPixSimples> {
  static const _avisoRecebedor = 'Confira no seu banco se o nome do recebedor é este antes de confirmar';
  static const _rodapeObrigatorio =
      'O pagamento vai direto para o organizador. O Cota Certa não recebe nem guarda dinheiro.';

  bool _copiado = false;
  bool _enviando = false;
  bool _informado = false;
  bool _semConexao = false;
  String? _erroAcao;

  /// Uma chave por ação, reenviada se a pessoa repetir depois de falha de rede.
  final _chaves = ChavesDeAcao();

  /// Motivo da desistência: vive com a tela (e não com o diálogo) para não ser descartado enquanto
  /// o diálogo ainda fecha, e para a repetição depois de falha manter o motivo e a mesma chave.
  final _motivoDesistencia = TextEditingController();

  @override
  void dispose() {
    _motivoDesistencia.dispose();
    super.dispose();
  }

  String _formatarRestante(DateTime expiraEm) {
    final agora = ref.read(agoraProvider)();
    final diff = expiraEm.difference(agora);
    if (diff.isNegative) return '00:00';
    final horas = diff.inHours.toString().padLeft(2, '0');
    final minutos = (diff.inMinutes % 60).toString().padLeft(2, '0');
    return '$horas:$minutos';
  }

  Future<void> _copiar(String brCode) async {
    await Clipboard.setData(ClipboardData(text: brCode));
    if (!mounted) return;
    setState(() => _copiado = true);
  }

  Future<void> _informarPagamento() async {
    setState(() {
      _enviando = true;
      _erroAcao = null;
    });
    try {
      await ref.read(pagamentosRepositorioProvider).informarPagamento(widget.reservaId);
      if (!mounted) return;
      setState(() {
        _informado = true;
        _semConexao = false;
      });
    } on ErroApp catch (e) {
      if (!mounted) return;
      setState(() {
        _erroAcao = e.mensagem;
        if (e.codigo == 'sem_conexao') _semConexao = true;
      });
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  Future<void> _confirmarAvisoChave(AvisoChavePendente aviso) async {
    setState(() {
      _enviando = true;
      _erroAcao = null;
    });
    try {
      await ref.read(pagamentosRepositorioProvider).confirmarAvisoPix(widget.bolaoId, aviso.versaoId);
      ref.invalidate(pixCotaProvider(widget.reservaId));
    } on ErroApp catch (e) {
      if (!mounted) return;
      setState(() => _erroAcao = e.mensagem);
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  Future<void> _desistir() async {
    final confirmou = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Desistir da reserva'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Suas cotas voltarão para o bolão. Se já pagou, o organizador devolve pelo banco.'),
            const SizedBox(height: 12),
            TextField(
              controller: _motivoDesistencia,
              decoration: const InputDecoration(labelText: 'Motivo (opcional)'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Confirmar desistência')),
        ],
      ),
    );
    if (confirmou != true || !mounted) return;
    setState(() {
      _enviando = true;
      _erroAcao = null;
    });
    final motivo = _motivoDesistencia.text.trim();
    final acao = 'desistir:${widget.reservaId}:$motivo';
    try {
      await ref.read(pagamentosRepositorioProvider).registrarDesistencia(widget.reservaId, motivo, _chaves.para(acao));
      _chaves.concluir(acao);
      if (!mounted) return;
      context.go('/inicio');
    } on ErroApp catch (e) {
      if (!mounted) return;
      setState(() => _erroAcao = e.mensagem);
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pixAtual = widget.estadoPix.value;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Pagar cota'),
        actions: [
          if (pixAtual != null && pixAtual.avisoChave == null)
            PopupMenuButton<String>(
              onSelected: (v) {
                if (v == 'desistir') _desistir();
              },
              itemBuilder: (_) => const [PopupMenuItem(value: 'desistir', child: Text('Desistir da reserva'))],
            ),
        ],
      ),
      body: SafeArea(
        child: widget.estadoPix.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) {
            final codigo = err is ErroApp ? err.codigo : 'erro_inesperado';
            final msg = err is ErroApp ? err.mensagem : mensagemDoCodigo('erro_inesperado');
            if (codigo == 'reserva_nao_ativa') {
              return _blocoErro(
                titulo: 'Reserva vencida',
                mensagem: 'Sua reserva de 48h venceu e a cota voltou para o bolão',
                acaoRotulo: 'Reservar novamente',
                aoClicar: () => context.go('/inicio'),
              );
            }
            // Só o modo automático (F16) falha por conexão ou provedor: quem resolve é o organizador.
            if (codigo == 'conexao_inativa' || codigo == 'abacatepay_indisponivel') {
              return _blocoErro(
                titulo: 'Pix indisponível',
                mensagem: 'Não foi possível gerar o Pix agora. Fale com o organizador.',
                acaoRotulo: 'Tentar de novo',
                aoClicar: () => ref.invalidate(pixCotaProvider(widget.reservaId)),
              );
            }
            return _blocoErro(
              titulo: 'Não foi possível carregar o Pix',
              mensagem: msg,
              acaoRotulo: 'Tentar de novo',
              aoClicar: () => ref.invalidate(pixCotaProvider(widget.reservaId)),
            );
          },
          data: (pix) {
            if (pix.avisoChave != null) {
              return _blocoAlertaChave(pix, pix.avisoChave!);
            }
            final jaInformou = _informado || pix.estado == 'informado';
            return Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          decoration: BoxDecoration(
                            color: CoresCotaCerta.ouro.withValues(alpha: 0.25),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            'Reserva válida por ${_formatarRestante(pix.expiraEm)}',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                            textAlign: TextAlign.center,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          formatarCentavos(pix.valorCt),
                          style: Theme.of(context).textTheme.headlineMedium,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Identificador: ${pix.txid}',
                          style: const TextStyle(color: CoresCotaCerta.textoSecundario),
                          textAlign: TextAlign.center,
                        ),
                        if (pix.estado == 'divergente' || pix.estado == 'nao_localizado') ...[
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: CoresCotaCerta.vermelho.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              pix.estado == 'divergente'
                                  ? 'Pagamento marcado como divergente. Fale com o organizador.'
                                  : 'O organizador não localizou o Pix. Fale com ele.',
                              style: const TextStyle(color: CoresCotaCerta.vermelho),
                            ),
                          ),
                        ],
                        const SizedBox(height: 16),
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('Para', style: TextStyle(color: CoresCotaCerta.textoSecundario)),
                                const SizedBox(height: 4),
                                Text(pix.nomeRecebedor, style: Theme.of(context).textTheme.titleMedium),
                                const SizedBox(height: 2),
                                Text(pix.mascaraChave, style: const TextStyle(color: CoresCotaCerta.textoSecundario)),
                                const SizedBox(height: 8),
                                const Text(_avisoRecebedor, style: TextStyle(fontWeight: FontWeight.w500)),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        if (jaInformou)
                          Card(
                            color: CoresCotaCerta.menta.withValues(alpha: 0.2),
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Text(
                                    'Você avisou que pagou. O ${pix.nomeRecebedor} vai conferir no extrato',
                                    style: const TextStyle(fontWeight: FontWeight.w600),
                                  ),
                                  const SizedBox(height: 12),
                                  FilledButton(
                                    onPressed: () => context.go('/inicio'),
                                    child: const Text('Ver meu bilhete'),
                                  ),
                                ],
                              ),
                            ),
                          )
                        else ...[
                          Center(
                            child: Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: CoresCotaCerta.papel,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: CoresCotaCerta.linha),
                              ),
                              child: QrImageView(data: pix.brCode, size: 220, backgroundColor: CoresCotaCerta.papel),
                            ),
                          ),
                          const SizedBox(height: 16),
                          OutlinedButton(
                            onPressed: () => _copiar(pix.brCode),
                            child: Text(_copiado ? 'Pix copiado' : 'Copiar Pix copia e cola'),
                          ),
                          const SizedBox(height: 12),
                          if (_erroAcao != null) ...[
                            Text(_erroAcao!, style: const TextStyle(color: CoresCotaCerta.vermelho)),
                            const SizedBox(height: 8),
                          ],
                          FilledButton(
                            onPressed: (_enviando || _semConexao) ? null : _informarPagamento,
                            child: Text(_enviando ? 'Avisando...' : 'Já paguei'),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: const BoxDecoration(
                    color: CoresCotaCerta.papel,
                    border: Border(top: BorderSide(color: CoresCotaCerta.linha)),
                  ),
                  child: const Text(
                    _rodapeObrigatorio,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: CoresCotaCerta.textoSecundario),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _blocoAlertaChave(PixCota pix, AvisoChavePendente aviso) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('A chave Pix mudou', style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 8),
          Text('Alterada em ${formatarDataHora(aviso.alteradaEm)}'),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Antes: ${aviso.mascaraAnterior}'),
                  const SizedBox(height: 6),
                  Text('Agora: ${aviso.mascaraNova}', style: const TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 10),
                  Text('Recebedor: ${pix.nomeRecebedor}'),
                  const SizedBox(height: 6),
                  const Text(_avisoRecebedor),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          if (_erroAcao != null) ...[
            Text(_erroAcao!, style: const TextStyle(color: CoresCotaCerta.vermelho)),
            const SizedBox(height: 8),
          ],
          FilledButton(
            onPressed: _enviando ? null : () => _confirmarAvisoChave(aviso),
            child: const Text('Está tudo certo'),
          ),
        ],
      ),
    );
  }

  Widget _blocoErro({
    required String titulo,
    required String mensagem,
    required String acaoRotulo,
    required VoidCallback aoClicar,
  }) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(titulo, style: Theme.of(context).textTheme.titleLarge, textAlign: TextAlign.center),
          const SizedBox(height: 10),
          Text(mensagem, textAlign: TextAlign.center),
          const SizedBox(height: 20),
          FilledButton(onPressed: aoClicar, child: Text(acaoRotulo)),
        ],
      ),
    );
  }
}
