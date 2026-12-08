import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../nucleo/componentes.dart';
import '../../../nucleo/erros.dart';
import '../../../nucleo/formatacao.dart';
import '../../../nucleo/idempotencia.dart';
import '../../../nucleo/tema.dart';
import '../dados/rateio_repositorio.dart';
import '../estado/rateio_providers.dart';
import 'guia_premio_alto.dart';
import '../../../nucleo/rotulos.dart';

/// Tela G03 — Divisão do prêmio (`/bolao/:id/rateio`), com guia T47 para prêmio alto.
class TelaG03Rateio extends ConsumerStatefulWidget {
  const TelaG03Rateio({super.key, required this.bolaoId});

  final String bolaoId;

  @override
  ConsumerState<TelaG03Rateio> createState() => _TelaG03RateioState();
}

class _TelaG03RateioState extends ConsumerState<TelaG03Rateio> {
  final _valorCtrl = TextEditingController();
  final _justificativaCtrl = TextEditingController();
  final _chaves = ChavesDeAcao();

  String? _comprovanteId;
  String? _rateioCalculadoId;
  int? _valorCalculadoCt;
  List<ParticipanteRateio> _divisaoCalculada = const [];
  bool _ocupado = false;
  String? _erro;

  @override
  void dispose() {
    _valorCtrl.dispose();
    _justificativaCtrl.dispose();
    super.dispose();
  }

  int? get _recebidoDigitadoCt => lerCentavos(_valorCtrl.text);

  bool _precisaJustificativa(RateioBolao dados) {
    final digitado = _recebidoDigitadoCt;
    if (digitado == null || dados.liquidoEstCt == null) return false;
    return digitado != dados.liquidoEstCt;
  }

  bool _podeCalcular(RateioBolao dados) {
    if (_ocupado) return false;
    final digitado = _recebidoDigitadoCt;
    if (digitado == null || digitado < 0) return false;
    if (_comprovanteId == null) return false;
    if (_precisaJustificativa(dados) &&
        _justificativaCtrl.text.trim().isEmpty) {
      return false;
    }
    return true;
  }

  Future<void> _anexarComprovante() async {
    if (_ocupado) return;
    setState(() {
      _erro = null;
      _ocupado = true;
    });
    try {
      final id = await ref.read(anexarComprovanteProvider)(
        widget.bolaoId,
        'comprovante_resgate',
      );
      if (!mounted) return;
      if (id != null) {
        setState(() {
          _comprovanteId = id;
          _rateioCalculadoId = null;
        });
      }
    } on ErroApp catch (e) {
      if (mounted) setState(() => _erro = e.mensagem);
    } catch (_) {
      if (mounted) setState(() => _erro = mensagemDoCodigo('erro_inesperado'));
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _calcularFinal() async {
    final recebidoCt = _recebidoDigitadoCt;
    final compId = _comprovanteId;
    if (_ocupado || recebidoCt == null || compId == null) return;
    final just = _justificativaCtrl.text.trim();
    setState(() {
      _erro = null;
      _ocupado = true;
    });
    try {
      final rateioId = await ref
          .read(rateioRepositorioProvider)
          .calcularFinal(
            widget.bolaoId,
            recebidoCt,
            compId,
            just.isEmpty ? null : just,
          );
      if (!mounted) return;
      final previa = await ref
          .read(rateioRepositorioProvider)
          .ler(widget.bolaoId);
      if (!mounted) return;
      if (previa.rateioPreviaId != rateioId) {
        throw ErroApp(
          'rateio_nao_calculado',
          mensagemDoCodigo('rateio_nao_calculado'),
        );
      }
      setState(() {
        _divisaoCalculada = previa.divisaoPrevia;
        _rateioCalculadoId = rateioId;
        _valorCalculadoCt = recebidoCt;
      });
    } on ErroApp catch (e) {
      if (mounted) setState(() => _erro = e.mensagem);
    } catch (_) {
      if (mounted) setState(() => _erro = mensagemDoCodigo('erro_inesperado'));
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _confirmarRateio() async {
    final rateioId = _rateioCalculadoId;
    if (rateioId == null || _ocupado) return;
    final acao = 'confirmar_rateio:$rateioId';
    final chave = _chaves.para(acao);
    setState(() {
      _erro = null;
      _ocupado = true;
    });
    try {
      await ref
          .read(rateioRepositorioProvider)
          .confirmar(widget.bolaoId, rateioId, chave);
      _chaves.concluir(acao);
      if (!mounted) return;
      setState(() {
        _rateioCalculadoId = null;
        _valorCalculadoCt = null;
      });
      ref.invalidate(rateioProvider(widget.bolaoId));
    } on ErroApp catch (e) {
      if (mounted) setState(() => _erro = e.mensagem);
    } catch (_) {
      if (mounted) setState(() => _erro = mensagemDoCodigo('erro_inesperado'));
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _verComprovante(String id) async {
    try {
      await ref.read(abrirComprovanteProvider)(id);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Não foi possível abrir o comprovante.'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final asyncDados = ref.watch(rateioProvider(widget.bolaoId));

    return Scaffold(
      appBar: AppBar(
        leading: VoltarOuIr('/bolao/${widget.bolaoId}'),
        title: const Text('Divisão do prêmio'),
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
    if (dados.bloqueado) {
      return Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: const [
            FaixaAviso('Registro não declarado', tipo: TipoFaixa.erro),
            SizedBox(height: 12),
            Text(
              'O registro das apostas não foi declarado antes do sorteio. O rateio fica bloqueado.',
            ),
          ],
        ),
      );
    }

    final aliquotaPct = (dados.aliquotaIrBp / 100)
        .toStringAsFixed(dados.aliquotaIrBp % 100 == 0 ? 0 : 2)
        .replaceAll('.', ',');

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildChipsEstagio(dados.estagio),
          const SizedBox(height: 16),
          if (dados.guiaPremioAlto) ...[
            GuiaPremioAlto(resgateAte: dados.resgateAte),
            const SizedBox(height: 16),
          ],
          _buildCardOrigem(context, dados, aliquotaPct),
          const SizedBox(height: 16),
          _buildCardParticipantes(context, dados),
          const SizedBox(height: 12),
          Text(
            dados.regra,
            style: const TextStyle(
              color: CoresCotaCerta.textoSecundario,
              fontSize: 13,
            ),
          ),
          if (dados.atrasoRateio)
            const FaixaAviso(
              'Aguardando a confirmação do rateio pelo organizador.',
              tipo: TipoFaixa.alerta,
            ),
          if (dados.ehOrganizador && !dados.confirmado && dados.premiado) ...[
            const SizedBox(height: 20),
            _buildFormularioOrganizador(context, dados),
          ],
          if (dados.confirmado) ...[
            const SizedBox(height: 20),
            if (dados.ehOrganizador && dados.estadoBolao != 'encerrado')
              FilledButton(
                onPressed: () =>
                    context.push('/bolao/${widget.bolaoId}/pagar-premios'),
                child: const Text('Pagar prêmios'),
              ),
            if (dados.estadoBolao == 'encerrado')
              FilledButton(
                onPressed: () =>
                    context.push('/bolao/${widget.bolaoId}/encerrado'),
                child: const Text('Ver resumo final'),
              ),
            if (dados.meuPremio != null) ...[
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: () =>
                    context.push('/bolao/${widget.bolaoId}/meu-premio'),
                child: const Text('Ver meu prêmio'),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildChipsEstagio(String estagio) {
    Widget chip(String label, String valor) {
      final ativo = estagio == valor;
      return Chip(
        label: Text(
          label,
          style: TextStyle(
            fontWeight: ativo ? FontWeight.w700 : FontWeight.w400,
            color: ativo ? CoresCotaCerta.papel : CoresCotaCerta.tinta,
          ),
        ),
        backgroundColor: ativo
            ? CoresCotaCerta.esmeralda
            : CoresCotaCerta.papel,
      );
    }

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        chip('Estimado', 'estimado'),
        chip('Oficial', 'oficial'),
        chip('Recebido', 'recebido'),
      ],
    );
  }

  Widget _buildCardOrigem(
    BuildContext context,
    RateioBolao dados,
    String aliquotaPct,
  ) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'De onde vem o dinheiro',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            for (final f in dados.faixasPremiadas)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('${f.quantidade} × ${rotuloFaixa(f.faixa)}'),
                    Text(
                      f.valorUnitarioCt != null
                          ? formatarCentavos(f.valorUnitarioCt!)
                          : 'Aguardando valor',
                    ),
                  ],
                ),
              ),
            if (dados.brutoCt != null && !dados.fonteLiquida) ...[
              const Divider(height: 20),
              _linhaValor('Bruto', formatarCentavos(dados.brutoCt!)),
            ],
            if (!dados.confirmado) ...[
              if (dados.irCt != null && !dados.fonteLiquida)
                _linhaValor(
                  'IR retido ($aliquotaPct%) — estimativa',
                  formatarCentavos(dados.irCt!),
                ),
              if (dados.liquidoEstCt != null)
                _linhaValor(
                  'Líquido — estimativa',
                  formatarCentavos(dados.liquidoEstCt!),
                  destaque: true,
                ),
              if (dados.estimativaIncompleta)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text(
                    'Aguardando publicação completa dos valores das faixas.',
                  ),
                ),
            ] else ...[
              if (dados.recebidoCt != null)
                _linhaValor(
                  'Líquido recebido (informado pelo organizador)',
                  formatarCentavos(dados.recebidoCt!),
                  destaque: true,
                ),
              if (dados.comprovanteId != null)
                TextButton(
                  onPressed: () => _verComprovante(dados.comprovanteId!),
                  child: const Text('Ver comprovante de resgate'),
                ),
              if (dados.diferencaCt != null && dados.diferencaCt != 0) ...[
                const SizedBox(height: 6),
                _linhaValor(
                  'Diferença em relação à estimativa',
                  formatarCentavos(dados.diferencaCt!),
                ),
                if (dados.justificativa != null &&
                    dados.justificativa!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text('Justificativa: ${dados.justificativa}'),
                  ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _linhaValor(String rotulo, String valor, {bool destaque = false}) {
    final estilo = TextStyle(
      fontWeight: destaque ? FontWeight.w700 : FontWeight.w500,
      fontSize: destaque ? 16 : 14,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(child: Text(rotulo, style: estilo)),
          const SizedBox(width: 12),
          Text(valor, style: estilo),
        ],
      ),
    );
  }

  Widget _buildCardParticipantes(BuildContext context, RateioBolao dados) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              dados.confirmado
                  ? 'Quem recebe quanto'
                  : 'Quem recebe quanto (estimativa)',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 10),
            for (final p in dados.porParticipante)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '${p.nomeCurto} · ${p.cotas} ${p.cotas == 1 ? 'cota' : 'cotas'}',
                    ),
                    Text(
                      formatarCentavos(p.valorCt),
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildFormularioOrganizador(BuildContext context, RateioBolao dados) {
    final precisaJust = _precisaJustificativa(dados);
    final faltaJust = precisaJust && _justificativaCtrl.text.trim().isEmpty;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Informar valor recebido',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _valorCtrl,
              enabled: !_ocupado,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Valor recebido da Caixa',
                hintText: '0,00',
                prefixText: 'R\$ ',
              ),
              onChanged: (_) => setState(() {
                _rateioCalculadoId = null;
              }),
            ),
            const SizedBox(height: 12),
            const FaixaAviso(
              'Cubra os dados bancários antes de enviar. O grupo vê este comprovante.',
              tipo: TipoFaixa.alerta,
            ),
            const SizedBox(height: 10),
            OutlinedButton(
              onPressed: _ocupado ? null : _anexarComprovante,
              child: Text(
                _comprovanteId == null
                    ? 'Anexar comprovante de resgate'
                    : 'Comprovante anexado · trocar',
              ),
            ),
            if (precisaJust || dados.liquidoEstCt == null) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _justificativaCtrl,
                enabled: !_ocupado,
                maxLength: 500,
                decoration: const InputDecoration(
                  labelText: 'Justificativa da diferença',
                  hintText: 'Ex.: tarifa bancária ou ajuste na retenção',
                ),
                onChanged: (_) => setState(() {
                  _rateioCalculadoId = null;
                }),
              ),
              if (faltaJust)
                const Text(
                  'Explique a diferença para o grupo.',
                  style: TextStyle(
                    color: CoresCotaCerta.vermelho,
                    fontSize: 13,
                  ),
                ),
            ],
            if (_erro != null) ...[
              const SizedBox(height: 12),
              FaixaAviso(_erro!, tipo: TipoFaixa.erro),
            ],
            const SizedBox(height: 16),
            if (_rateioCalculadoId == null)
              FilledButton(
                onPressed: _podeCalcular(dados) ? _calcularFinal : null,
                child: const Text('Confirmar rateio'),
              )
            else ...[
              FaixaAviso(
                'Divisão calculada para ${formatarCentavos(_valorCalculadoCt ?? 0)} em ${plural(dados.cotasElegiveis, 'cota', 'cotas')}. Confira e publique para o grupo.',
                tipo: TipoFaixa.info,
              ),
              const SizedBox(height: 12),
              for (final p in _divisaoCalculada)
                _linhaValor(
                  '${p.nomeCurto} · ${plural(p.cotas, 'cota', 'cotas')}',
                  formatarCentavos(p.valorCt),
                ),
              FilledButton(
                onPressed: _ocupado ? null : _confirmarRateio,
                child: const Text('Publicar rateio'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
