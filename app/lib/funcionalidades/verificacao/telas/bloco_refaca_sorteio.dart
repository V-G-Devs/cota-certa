import 'package:material_ui/material_ui.dart';

import '../../../dominio/verificacao/conferencia.dart';
import '../../../dominio/verificacao/refazer_sorteio.dart';
import '../../../nucleo/componentes.dart';
import '../../../nucleo/formatacao.dart';

class BlocoRefacaSorteio extends StatefulWidget {
  const BlocoRefacaSorteio(this.dados, {super.key});
  final DadosVerificacao dados;

  @override
  State<BlocoRefacaSorteio> createState() => _BlocoRefacaSorteioState();
}

class _BlocoRefacaSorteioState extends State<BlocoRefacaSorteio> {
  ResultadoRefazer? _resultado;
  bool _verificando = false;

  Future<void> _refazer() async {
    setState(() => _verificando = true);
    final resultado = await refazerSorteio(widget.dados);
    if (!mounted) return;
    setState(() {
      _resultado = resultado;
      _verificando = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final dados = widget.dados;
    final publicadaEm = DateTime.tryParse(
      dados.semente['compromisso_em'] as String? ?? '',
    );
    final data = publicadaEm == null
        ? null
        : formatarData(publicadaEm).substring(0, 5);
    final compromisso = dados.semente['compromisso_hex'] as String?;
    final revelada = dados.semente['revelada_hex'] as String?;
    final resultado = _resultado;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            Text(
              'Refaça o sorteio você mesmo',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            if (compromisso != null)
              SelectableText(
                'Compromisso${data == null ? '' : ' publicado em $data'}\n$compromisso',
              ),
            if (revelada != null)
              SelectableText('Semente revelada\n$revelada')
            else if (dados.lista.isEmpty)
              const Text('A semente será revelada quando a lista for selada.'),
            if (dados.lista.isNotEmpty) ...[
              if (dados.lista['hash_hex'] case final String hash)
                SelectableText('Hash publicado\n$hash'),
              OutlinedButton(
                onPressed: _verificando ? null : _refazer,
                child: Text(_verificando ? 'Verificando…' : 'Refazer sorteio'),
              ),
            ],
            if (resultado != null) ...[
              if (revelada != null)
                _Resultado(
                  resultado.compromissoConfere,
                  data == null
                      ? 'A semente é a mesma prometida'
                      : 'A semente é a mesma prometida em $data',
                  'Não confere: compromisso da semente',
                ),
              for (final jogo in resultado.jogos)
                _Resultado(
                  jogo.igual,
                  'Igual ao jogo ${jogo.ordem.toString().padLeft(2, '0')} da lista selada',
                  'Não confere: jogo ${jogo.ordem} da lista selada',
                ),
              _Resultado(
                resultado.seloConfere,
                'O selo confere: ${resultado.codigoCalculado}',
                'Não confere: selo da lista',
              ),
              if (resultado.conferenciaConfere case final bool confere)
                _Resultado(
                  confere,
                  'A conferência confere: ${_totais(resultado.totaisCalculados)}',
                  'Não confere: conferência do resultado',
                ),
              if (resultado.rateioConfere case final bool confere)
                _Resultado(
                  confere,
                  'O arredondamento do rateio confere',
                  'Não confere: arredondamento do rateio',
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Resultado extends StatelessWidget {
  const _Resultado(this.confere, this.valido, this.invalido);
  final bool confere;
  final String valido;
  final String invalido;

  @override
  Widget build(BuildContext context) =>
      confere ? Text(valido) : FaixaAviso(invalido, tipo: TipoFaixa.erro);
}

String _totais(Contagens? c) {
  if (c == null) return '';
  String n(int v, String um, String varios) => '$v ${v == 1 ? um : varios}';
  return '${n(c.sena, 'sena', 'senas')}, ${n(c.quina, 'quina', 'quinas')} '
      'e ${n(c.quadra, 'quadra', 'quadras')}';
}
