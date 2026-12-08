import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../nucleo/componentes.dart';
import '../../../nucleo/erros.dart';
import '../../../nucleo/formatacao.dart';
import '../../../nucleo/tema.dart';
import '../dados/modelos.dart';
import '../estado/criar_bolao_provider.dart';
import '../estado/simulacao_local.dart';
import 'estrutura_passo.dart';

/// "1,50", "1.234,50", "25" → centavos. Nulo se não for um valor.
int? centavosDoTexto(String texto) {
  var t = texto.trim().replaceAll('R\$', '').replaceAll(' ', '');
  // Sem vírgula, um único ponto seguido de 1 ou 2 dígitos no fim é decimal (teclado com ponto:
  // "12.50"); nos demais casos o ponto separa milhares ("1.234").
  if (!t.contains(',') && RegExp(r'^\d+\.\d{1,2}$').hasMatch(t)) t = t.replaceFirst('.', ',');
  t = t.replaceAll('.', '');
  final m = RegExp(r'^(\d{1,7})(?:,(\d{1,2}))?$').firstMatch(t);
  if (m == null) return null;
  final centavos = (m.group(2) ?? '').padRight(2, '0');
  return int.parse(m.group(1)!) * 100 + int.parse(centavos);
}

String _semSimbolo(int ct) => formatarCentavos(ct).replaceFirst('R\$ ', '');

const _chips = [1000, 2000, 2500, 5000, 10000];

/// PGX-468: teto do valor da cota no app (o servidor só exige o mínimo). Evita arrecadações
/// absurdas por erro de digitação.
const cotaMaxCt = 100000;
final _avisoTetoCota = 'A cota pode ser de até ${formatarCentavos(cotaMaxCt)}.';

/// B02: valor da cota, quantidade de cotas e máximo por pessoa, com a simulação local (só jogos de
/// 6) na hora, inclusive sem conexão.
class B02CotasTela extends ConsumerStatefulWidget {
  const B02CotasTela({super.key, required this.rascunhoId});
  final String rascunhoId;

  @override
  ConsumerState<B02CotasTela> createState() => _B02CotasTelaState();
}

class _B02CotasTelaState extends ConsumerState<B02CotasTela> {
  final _valorLivre = TextEditingController();
  final _cotas = TextEditingController();
  final _jogosAlvo = TextEditingController();
  bool _preenchido = false;
  bool _pelosJogos = false;
  int _cotaCt = 0;
  int _totalCotas = 0;
  int _max = 0;
  bool _salvando = false;
  String? _erro;
  String? _avisoCotas;

  @override
  void dispose() {
    _valorLivre.dispose();
    _cotas.dispose();
    _jogosAlvo.dispose();
    super.dispose();
  }

  void _preencher(RascunhoBolao r) {
    if (_preenchido) return;
    _preenchido = true;
    _cotaCt = r.cotaCt;
    _totalCotas = r.totalCotas;
    _max = r.maxPorPessoa;
    _cotas.text = '$_totalCotas';
    _valorLivre.text = _chips.contains(_cotaCt) ? '' : _semSimbolo(_cotaCt);
    _jogosAlvo.text = '${simularSo6(cotaCt: _cotaCt, totalCotas: _totalCotas, precoBaseCt: r.regras.precoBaseCt).jogos}';
  }

  void _mudarCotas(int n, RegrasBolao regras) {
    setState(() {
      // PGX-468: o campo mostra o mesmo número que a simulação usa.
      if (n > regras.totalCotasMax) {
        _cotas.value = TextEditingValue(
          text: '${regras.totalCotasMax}',
          selection: TextSelection.collapsed(offset: '${regras.totalCotasMax}'.length),
        );
        _avisoCotas = 'O máximo é ${regras.totalCotasMax} cotas.';
      } else {
        _avisoCotas = null;
      }
      _totalCotas = n.clamp(0, regras.totalCotasMax);
      if (_max > _totalCotas) _max = _totalCotas < 1 ? 1 : _totalCotas;
      if (_pelosJogos) _recalcularPelosJogos(regras);
    });
  }

  void _recalcularPelosJogos(RegrasBolao regras) {
    final jogos = int.tryParse(_jogosAlvo.text.trim()) ?? 0;
    _cotaCt = cotaParaJogos(jogos: jogos, totalCotas: _totalCotas, precoBaseCt: regras.precoBaseCt);
  }

  Future<void> _continuar() async {
    setState(() {
      _salvando = true;
      _erro = null;
    });
    try {
      await ref.read(criarBolaoProvider(widget.rascunhoId).notifier).editar({
        'cota_ct': _cotaCt,
        'total_cotas': _totalCotas,
        'max_por_pessoa': _max,
      });
      if (mounted) context.go('/bolao/novo/pagamento?rascunho=${widget.rascunhoId}');
    } on ErroApp catch (e) {
      if (mounted) setState(() => _erro = e.mensagem);
    } finally {
      if (mounted) setState(() => _salvando = false);
    }
  }

  @override
  Widget build(BuildContext context) => ComRascunho(
        bolaoId: widget.rascunhoId,
        construir: (r) {
          _preencher(r);
          return _formulario(r.regras);
        },
      );

  Widget _formulario(RegrasBolao regras) {
    final sim = simularSo6(cotaCt: _cotaCt, totalCotas: _totalCotas, precoBaseCt: regras.precoBaseCt);
    final acimaDoTeto = _cotaCt > cotaMaxCt;
    final valido = _cotaCt >= regras.cotaMinCt &&
        !acimaDoTeto &&
        _totalCotas >= 1 &&
        _totalCotas <= regras.totalCotasMax &&
        _max >= 1 &&
        _max <= _totalCotas;
    final pode = valido && sim.suficiente;

    return EstruturaPasso(
      passo: 2,
      titulo: 'Cotas e jogos',
      voltarPara: '/bolao/novo/nome?rascunho=${widget.rascunhoId}',
      // PGX-470: o motivo do Continuar desativado fica junto do botão, não atrás dele.
      aviso: !sim.suficiente
          ? FaixaAviso(mensagemDoCodigo('arrecadacao_insuficiente'), tipo: TipoFaixa.alerta)
          : _cotaCt < regras.cotaMinCt
          ? FaixaAviso(mensagemDoCodigo('cota_invalida'), tipo: TipoFaixa.alerta)
          : null,
      botao: BotaoPasso(
        chave: const Key('b02-continuar'),
        rotulo: 'Continuar',
        salvando: _salvando,
        aoTocar: pode ? _continuar : null,
      ),
      filhos: [
        if (_erro != null) ...[FaixaAviso(_erro!, tipo: TipoFaixa.erro), const SizedBox(height: 12)],
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: false, label: Text('Pelo valor da cota')),
            ButtonSegment(value: true, label: Text('Pelos jogos')),
          ],
          selected: {_pelosJogos},
          showSelectedIcon: false,
          onSelectionChanged: (s) => setState(() {
            _pelosJogos = s.first;
            _jogosAlvo.text = '${sim.jogos}';
          }),
        ),
        const SizedBox(height: 12),
        if (!_pelosJogos) ...[
          const RotuloSecao('Valor da cota'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final v in _chips)
                ChoiceChip(
                  label: Text('R\$ ${v ~/ 100}'),
                  selected: _cotaCt == v && _valorLivre.text.isEmpty,
                  onSelected: (_) => setState(() {
                    _cotaCt = v;
                    _valorLivre.clear();
                  }),
                ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            key: const Key('b02-valor-livre'),
            controller: _valorLivre,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
            decoration: InputDecoration(
              labelText: 'Outro valor (R\$)',
              hintText: '15,00',
              errorText: acimaDoTeto ? _avisoTetoCota : null,
            ),
            onChanged: (t) => setState(() => _cotaCt = centavosDoTexto(t) ?? 0),
          ),
        ] else ...[
          const RotuloSecao('Quantos jogos de 6'),
          TextField(
            key: const Key('b02-jogos-alvo'),
            controller: _jogosAlvo,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(labelText: 'Jogos de 6 dezenas'),
            onChanged: (_) => setState(() => _recalcularPelosJogos(regras)),
          ),
          const SizedBox(height: 8),
          Text('A cota sai por ${formatarCentavos(_cotaCt)}', style: const TextStyle(fontWeight: FontWeight.w700)),
          if (acimaDoTeto) ...[
            const SizedBox(height: 8),
            FaixaAviso(_avisoTetoCota, tipo: TipoFaixa.erro),
          ],
        ],
        const RotuloSecao('Quantidade de cotas'),
        // PGX-470: com fonte grande, "R$ X cada" desce de linha em vez de quebrar letra a letra.
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 4,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
            IconButton.outlined(
              key: const Key('b02-cotas-menos'),
              tooltip: 'Menos cotas',
              onPressed: _totalCotas > 1
                  ? () {
                      _cotas.text = '${_totalCotas - 1}';
                      _mudarCotas(_totalCotas - 1, regras);
                    }
                  : null,
              icon: const Icon(Icons.remove),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 80,
              child: TextField(
                key: const Key('b02-cotas'),
                controller: _cotas,
                textAlign: TextAlign.center,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(isDense: true),
                onChanged: (t) => _mudarCotas(int.tryParse(t) ?? 0, regras),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.outlined(
              key: const Key('b02-cotas-mais'),
              tooltip: 'Mais cotas',
              onPressed: _totalCotas < regras.totalCotasMax
                  ? () {
                      _cotas.text = '${_totalCotas + 1}';
                      _mudarCotas(_totalCotas + 1, regras);
                    }
                  : null,
              icon: const Icon(Icons.add),
            ),
              ],
            ),
            Text(
              '${formatarCentavos(_cotaCt)} cada',
              style: const TextStyle(color: CoresCotaCerta.textoSecundario),
            ),
          ],
        ),
        if (_avisoCotas != null) ...[
          const SizedBox(height: 6),
          Text(_avisoCotas!, style: const TextStyle(color: CoresCotaCerta.vermelho)),
        ],
        const RotuloSecao('Máx. por pessoa'),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 4,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
            IconButton.outlined(
              key: const Key('b02-max-menos'),
              tooltip: 'Diminuir máximo por pessoa',
              onPressed: _max > 1 ? () => setState(() => _max--) : null,
              icon: const Icon(Icons.remove),
            ),
            SizedBox(
              width: 56,
              child: Text('$_max', textAlign: TextAlign.center, style: const TextStyle(fontSize: 18)),
            ),
            IconButton.outlined(
              key: const Key('b02-max-mais'),
              tooltip: 'Aumentar máximo por pessoa',
              onPressed: _max < _totalCotas ? () => setState(() => _max++) : null,
              icon: const Icon(Icons.add),
            ),
              ],
            ),
            const Text('Limite justo para todos', style: TextStyle(color: CoresCotaCerta.textoSecundario)),
          ],
        ),
        const SizedBox(height: 16),
        _CartaoSimulacao(sim: sim, totalCotas: _totalCotas, cotaCt: _cotaCt),
        const SizedBox(height: 12),
        const Text(
          'Jogos com mais dezenas não aumentam a chance por real',
          style: TextStyle(fontSize: 13, color: CoresCotaCerta.textoSecundario),
        ),
      ],
    );
  }
}

class _CartaoSimulacao extends StatelessWidget {
  const _CartaoSimulacao({required this.sim, required this.totalCotas, required this.cotaCt});
  final SimulacaoLocal sim;
  final int totalCotas;
  final int cotaCt;

  @override
  Widget build(BuildContext context) {
    Widget linha(String rotulo, String valor, {bool forte = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(
            children: [
              Expanded(child: Text(rotulo, style: const TextStyle(color: CoresCotaCerta.textoSecundario))),
              Text(valor, style: TextStyle(fontWeight: forte ? FontWeight.w700 : FontWeight.w500)),
            ],
          ),
        );
    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: CoresCotaCerta.papel,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: CoresCotaCerta.linha),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Simulação, se todas forem pagas', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            linha('Arrecadação · $totalCotas × ${formatarCentavos(cotaCt)}', formatarCentavos(sim.arrecadacaoCt)),
            linha('Jogos de 6', '${sim.jogos} jogos', forte: true),
            linha('Custo dos jogos', formatarCentavos(sim.custoCt)),
            linha('Sobra', formatarCentavos(sim.sobraCt)),
            const SizedBox(height: 8),
            const Text(
              'Se nem todas forem pagas, o app refaz a conta no fechamento (bolão elástico).',
              style: TextStyle(fontSize: 13, color: CoresCotaCerta.textoSecundario),
            ),
          ],
        ),
      ),
    );
  }
}
