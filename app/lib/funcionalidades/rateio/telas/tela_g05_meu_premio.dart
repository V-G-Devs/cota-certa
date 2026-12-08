import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../nucleo/componentes.dart';
import '../../../nucleo/erros.dart';
import '../../../nucleo/formatacao.dart';
import '../../../nucleo/tema.dart';
import '../../../nucleo/whatsapp.dart';
import '../dados/rateio_repositorio.dart';
import '../estado/rateio_providers.dart';

/// Tela G05 — Meu prêmio (`/bolao/:id/meu-premio`), visão do participante.
class TelaG05MeuPremio extends ConsumerStatefulWidget {
  const TelaG05MeuPremio({super.key, required this.bolaoId});

  final String bolaoId;

  @override
  ConsumerState<TelaG05MeuPremio> createState() => _TelaG05MeuPremioState();
}

class _TelaG05MeuPremioState extends ConsumerState<TelaG05MeuPremio> {
  final _chaveCtrl = TextEditingController();
  final _motivoCtrl = TextEditingController();
  String _tipoChave = 'cpf';
  bool _confirmando = false;
  bool _salvandoChave = false;
  bool _contestando = false;
  bool _mostrarContestacao = false;
  String? _erro;
  String? _erroChave;
  String? _chaveSalvaMascara;
  bool _trocandoChave = false;

  @override
  void dispose() {
    _chaveCtrl.dispose();
    _motivoCtrl.dispose();
    super.dispose();
  }

  Future<void> _salvarChave() async {
    if (_salvandoChave) return;
    setState(() {
      _erroChave = null;
      _salvandoChave = true;
    });
    try {
      final mascara = await ref
          .read(repassesRepositorioProvider)
          .salvarChave(widget.bolaoId, _tipoChave, _chaveCtrl.text.trim());
      if (!mounted) return;
      setState(() {
        _chaveSalvaMascara = mascara;
        _trocandoChave = false;
        _chaveCtrl.clear();
      });
      ref.invalidate(rateioProvider(widget.bolaoId));
    } on ErroApp catch (e) {
      // PGX-419: nesta RPC, chave_invalida é a chave Pix recusada pelo formato.
      final msg = e.codigo == 'chave_invalida'
          ? mensagemDoCodigo('chave_pix_invalida')
          : e.mensagem;
      if (mounted) setState(() => _erroChave = msg);
    } catch (_) {
      if (mounted) setState(() => _erroChave = mensagemDoCodigo('erro_inesperado'));
    } finally {
      if (mounted) setState(() => _salvandoChave = false);
    }
  }

  Future<void> _confirmarRecebimento(String premioId) async {
    if (_confirmando || _contestando) return;
    setState(() {
      _erro = null;
      _confirmando = true;
    });
    try {
      await ref
          .read(repassesRepositorioProvider)
          .confirmarRecebimento(premioId);
      ref.invalidate(rateioProvider(widget.bolaoId));
    } on ErroApp catch (e) {
      if (mounted) setState(() => _erro = e.mensagem);
    } catch (_) {
      if (mounted) setState(() => _erro = mensagemDoCodigo('erro_inesperado'));
    } finally {
      if (mounted) setState(() => _confirmando = false);
    }
  }

  Future<void> _enviarContestacao(String premioId) async {
    if (_contestando || _confirmando) return;
    final motivo = _motivoCtrl.text.trim();
    if (motivo.length < 5 || motivo.length > 500) {
      setState(() => _erro = 'Escreva um motivo entre 5 e 500 caracteres.');
      return;
    }
    setState(() {
      _erro = null;
      _contestando = true;
    });
    try {
      await ref.read(repassesRepositorioProvider).contestar(premioId, motivo);
      if (!mounted) return;
      setState(() => _mostrarContestacao = false);
      ref.invalidate(rateioProvider(widget.bolaoId));
    } on ErroApp catch (e) {
      if (mounted) setState(() => _erro = e.mensagem);
    } catch (_) {
      if (mounted) setState(() => _erro = mensagemDoCodigo('erro_inesperado'));
    } finally {
      if (mounted) setState(() => _contestando = false);
    }
  }

  Future<void> _cobrarNoWhatsApp(String texto) async {
    final uri = linkWhatsApp(texto);
    try {
      final abriu = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!abriu) {
        await Clipboard.setData(ClipboardData(text: texto));
      }
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: texto));
    }
  }

  Future<void> _verComprovante(String id) async {
    try {
      await ref.read(abrirComprovanteProvider)(id);
    } catch (_) {
      if (mounted) {
        setState(() => _erro = 'Não foi possível abrir o comprovante.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final asyncDados = ref.watch(rateioProvider(widget.bolaoId));

    return Scaffold(
      appBar: AppBar(
        leading: VoltarOuIr('/bolao/${widget.bolaoId}'),
        title: const Text('Meu prêmio'),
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
                        ref.invalidate(rateioProvider(widget.bolaoId)),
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

  Widget _buildConteudo(BuildContext context, RateioBolao dados) {
    final meu = dados.meuPremio;
    if (meu == null) {
      return const Padding(
        padding: EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FaixaAviso(
              'Só cotas pagas participam do rateio.',
              tipo: TipoFaixa.info,
            ),
            SizedBox(height: 16),
            Text(
              'O Cota Certa registra tudo, mas não decide disputas entre participantes.',
              style: TextStyle(
                color: CoresCotaCerta.textoSecundario,
                fontSize: 13,
              ),
            ),
          ],
        ),
      );
    }

    final chaveMascara = _chaveSalvaMascara ?? meu.chaveMascara;
    // PGX-421: a RPC aceita trocar a chave até o organizador enviar o repasse.
    final podeTrocarChave = dados.estadoBolao != 'encerrado' &&
        !const ['enviado', 'recebido', 'contestado'].contains(meu.estado);
    final textoCotas =
        '${meu.cotas} ${meu.cotas == 1 ? 'cota' : 'cotas'} de ${dados.cotasElegiveis}';

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Card(
            color: CoresCotaCerta.tinta,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  Text(
                    dados.confirmado
                        ? 'Sua parte do prêmio'
                        : 'Sua parte — estimativa',
                    style: const TextStyle(color: CoresCotaCerta.nuvem),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    formatarCentavos(meu.valorCt),
                    style: const TextStyle(
                      color: CoresCotaCerta.ouro,
                      fontSize: 32,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    textoCotas,
                    style: const TextStyle(color: CoresCotaCerta.papel),
                  ),
                ],
              ),
            ),
          ),
          if (meu.atrasado) ...[
            const SizedBox(height: 16),
            FaixaAviso(
              'Prêmio pendente há mais de ${dados.diasParaAtraso} dias',
              tipo: TipoFaixa.erro,
              acao: Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton(
                      onPressed: () => _cobrarNoWhatsApp(
                        'Olá! O rateio do bolão já passou de ${dados.diasParaAtraso} dias e aguardo o repasse da minha parte (${formatarCentavos(meu.valorCt)}).',
                      ),
                      child: const Text('Cobrar organizador'),
                    ),
                    if (dados.coorganizadorNome != null &&
                        dados.coorganizadorNome!.isNotEmpty)
                      OutlinedButton(
                        onPressed: () => _cobrarNoWhatsApp(
                          'Olá ${dados.coorganizadorNome}! Preciso de ajuda para falar com o organizador sobre o repasse do prêmio.',
                        ),
                        child: Text('Falar com ${dados.coorganizadorNome}'),
                      ),
                    OutlinedButton(
                      onPressed: () =>
                          context.push('/bolao/${widget.bolaoId}/denuncia'),
                      child: const Text('Denunciar'),
                    ),
                  ],
                ),
              ),
            ),
          ],
          if ((chaveMascara == null || _trocandoChave) &&
              dados.estadoBolao != 'encerrado') ...[
            const SizedBox(height: 16),
            _buildFormularioChave(context, trocando: chaveMascara != null),
          ] else if (chaveMascara != null) ...[
            const SizedBox(height: 12),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              children: [
                Text(
                  'Sua chave Pix cadastrada: $chaveMascara',
                  style: const TextStyle(color: CoresCotaCerta.textoSecundario),
                ),
                if (podeTrocarChave)
                  TextButton(
                    onPressed: () => setState(() {
                      _trocandoChave = true;
                      _erroChave = null;
                    }),
                    child: const Text('Trocar chave'),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          _buildLinhaDoTempo(dados, meu),
          if (dados.comprovanteId != null)
            TextButton(
              onPressed: () => _verComprovante(dados.comprovanteId!),
              child: const Text('Ver comprovante de resgate'),
            ),
          if (meu.comprovanteId != null)
            TextButton(
              onPressed: () => _verComprovante(meu.comprovanteId!),
              child: const Text('Ver comprovante de repasse'),
            ),
          if (meu.naoConfirmadoPeloParticipante)
            const Text('Encerrado sem confirmação do participante.'),
          if (_erro != null) ...[
            const SizedBox(height: 12),
            FaixaAviso(_erro!, tipo: TipoFaixa.erro),
          ],
          if (meu.estado == 'contestado') ...[
            // PGX-420: deixa claro que a contestação ficou registrada.
            const SizedBox(height: 12),
            const FaixaAviso(
              'Contestado, aguardando o organizador',
              tipo: TipoFaixa.info,
            ),
          ],
          if (meu.premioParticipanteId != null &&
              (meu.estado == 'enviado' || meu.estado == 'contestado')) ...[
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _confirmando || _contestando
                  ? null
                  : () => _confirmarRecebimento(meu.premioParticipanteId!),
              child: const Text('Recebi'),
            ),
            if (meu.estado == 'enviado') ...[
              const SizedBox(height: 10),
              OutlinedButton(
                onPressed: _contestando || _confirmando
                    ? null
                    : () => setState(
                        () => _mostrarContestacao = !_mostrarContestacao,
                      ),
                child: const Text('Não recebi'),
              ),
            ],
            if (_mostrarContestacao) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _motivoCtrl,
                maxLines: 3,
                maxLength: 500,
                decoration: const InputDecoration(
                  labelText: 'Conte o que aconteceu',
                  hintText: 'Ex.: o valor não entrou na conta informada',
                ),
              ),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: _contestando
                    ? null
                    : () => _enviarContestacao(meu.premioParticipanteId!),
                child: const Text('Enviar contestação'),
              ),
            ],
          ],
          const SizedBox(height: 20),
          const Text(
            'O Cota Certa registra tudo, mas não decide disputas entre participantes.',
            style: TextStyle(
              color: CoresCotaCerta.textoSecundario,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFormularioChave(BuildContext context, {required bool trocando}) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              trocando ? 'Informe a nova chave Pix' : 'Informe sua chave Pix para receber',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 10),
            // PGX-416: chips quebram de linha inteiros em vez de quebrar as palavras em 360 px.
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (valor, rotulo) in const [
                  ('cpf', 'CPF'),
                  ('telefone', 'Telefone'),
                  ('email', 'E-mail'),
                  ('aleatoria', 'Aleatória'),
                ])
                  ChoiceChip(
                    label: Text(rotulo),
                    selected: _tipoChave == valor,
                    onSelected: (_) => setState(() => _tipoChave = valor),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _chaveCtrl,
              decoration: const InputDecoration(labelText: 'Chave Pix'),
            ),
            if (_erroChave != null) ...[
              const SizedBox(height: 10),
              FaixaAviso(_erroChave!, tipo: TipoFaixa.erro),
            ],
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _salvandoChave ? null : _salvarChave,
              child: const Text('Salvar chave Pix'),
            ),
            if (trocando)
              TextButton(
                onPressed: _salvandoChave
                    ? null
                    : () => setState(() {
                          _trocandoChave = false;
                          _erroChave = null;
                          _chaveCtrl.clear();
                        }),
                child: const Text('Cancelar'),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildLinhaDoTempo(RateioBolao dados, MeuPremio meu) {
    Widget passo(String titulo, bool feito, {String? detalhe}) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              feito ? Icons.check_circle : Icons.radio_button_unchecked,
              size: 18,
              color: feito
                  ? CoresCotaCerta.esmeralda
                  : CoresCotaCerta.textoSecundario,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    titulo,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  if (detalhe != null)
                    Text(
                      detalhe,
                      style: const TextStyle(
                        color: CoresCotaCerta.textoSecundario,
                        fontSize: 13,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    final enviado =
        meu.estado == 'enviado' ||
        meu.estado == 'recebido' ||
        meu.estado == 'contestado';
    final recebido = meu.estado == 'recebido';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            passo('Premiado', true),
            passo('Rateio divulgado', dados.confirmado),
            passo(
              'Organizador recebeu',
              dados.confirmado,
              detalhe: dados.comprovanteId != null
                  ? 'Comprovante de resgate disponível'
                  : null,
            ),
            passo(
              'Organizador enviou',
              enviado,
              detalhe: meu.comprovanteId != null
                  ? 'Comprovante de repasse anexado'
                  : null,
            ),
            passo(
              'Confirme que recebeu',
              recebido,
              detalhe: meu.recebidoEm != null
                  ? 'Confirmado em ${formatarDataHora(meu.recebidoEm!)}'
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}
