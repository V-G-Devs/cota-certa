import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../dominio/verificacao/refazer_sorteio.dart';
import '../../../nucleo/componentes.dart';
import '../../../nucleo/erros.dart';
import '../../../nucleo/formatacao.dart';
import '../../../nucleo/tema.dart';
import '../dados/verificacao_repositorio.dart';
import 'bloco_refaca_sorteio.dart';

class TelaF05Verificacao extends ConsumerStatefulWidget {
  const TelaF05Verificacao({super.key, this.codigo, this.seloInicial});
  final String? codigo;
  final String? seloInicial;

  @override
  ConsumerState<TelaF05Verificacao> createState() => _TelaF05VerificacaoState();
}

final _seloCurto = RegExp(r'^[a-f0-9]{4}-?[a-f0-9]{4}$', caseSensitive: false);
final _hashCompleto = RegExp(r'^[a-f0-9]{64}$', caseSensitive: false);

class _TelaF05VerificacaoState extends ConsumerState<TelaF05Verificacao> {
  final _entrada = TextEditingController();
  Future<RespostaSelo>? _consulta;
  String _buscado = '';

  @override
  void initState() {
    super.initState();
    if (widget.codigo case final String token) {
      _buscado = token;
      _consulta = _porCota(token);
    } else if (widget.seloInicial case final String selo) {
      _buscado = selo;
      _entrada.text = selo;
      _consulta = ref
          .read(verificacaoRepositorioProvider)
          .porSelo(selo, hashHex: _hashCompleto.hasMatch(selo) ? selo : null);
    }
  }

  @override
  void dispose() {
    _entrada.dispose();
    super.dispose();
  }

  VerificacaoRepositorio get _repo => ref.read(verificacaoRepositorioProvider);

  Future<RespostaSelo> _porCota(String codigo) async =>
      RespostaSelo(dados: await _repo.porCota(codigo));

  Future<RespostaSelo> _porQualquerCodigo(String codigo) async {
    if (_seloCurto.hasMatch(codigo)) return _repo.porSelo(codigo);
    try {
      return await _porCota(codigo);
    } on ErroApp catch (e) {
      if (e.codigo == 'codigo_nao_encontrado' &&
          _hashCompleto.hasMatch(codigo)) {
        return _repo.porSelo(codigo, hashHex: codigo);
      }
      rethrow;
    }
  }

  void _buscar() {
    final codigo = _entrada.text.trim();
    if (codigo.isEmpty) return;
    setState(() {
      _buscado = codigo;
      _consulta = _porQualquerCodigo(codigo);
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Verificação pública')),
    body: SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 14,
              children: [
                if (widget.codigo == null) ...[
                  TextField(
                    controller: _entrada,
                    decoration: const InputDecoration(
                      labelText: 'Código da cota ou da lista selada',
                    ),
                    textInputAction: TextInputAction.search,
                    autocorrect: false,
                    onSubmitted: (_) => _buscar(),
                  ),
                  FilledButton(
                    onPressed: _buscar,
                    child: const Text('Verificar'),
                  ),
                ] else
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () => context.go('/verificar'),
                      child: const Text('Verificar outro código'),
                    ),
                  ),
                if (_consulta != null)
                  FutureBuilder<RespostaSelo>(
                    future: _consulta,
                    builder: (context, snapshot) {
                      if (snapshot.connectionState != ConnectionState.done) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      if (snapshot.hasError) {
                        final erro = snapshot.error;
                        return FaixaAviso(
                          erro is ErroApp
                              ? erro.mensagem
                              : 'Não foi possível verificar o código.',
                          tipo: TipoFaixa.erro,
                        );
                      }
                      final resposta = snapshot.requireData;
                      if (resposta.dados case final DadosVerificacao dados) {
                        return _ResultadoPublico(dados, key: ObjectKey(dados));
                      }
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            'Mais de uma lista usa este código. Escolha pelo hash completo.',
                          ),
                          for (final opcao in resposta.opcoes)
                            ListTile(
                              title: Text(opcao.hashHex),
                              subtitle: Text(
                                [
                                  'Concurso ${opcao.concurso}',
                                  if (opcao.seladaEm
                                      case final DateTime instante)
                                    formatarDataHora(instante),
                                ].join(' · '),
                              ),
                              onTap: () {
                                final consulta = _repo.porSelo(
                                  _buscado,
                                  hashHex: opcao.hashHex,
                                );
                                setState(() {
                                  _consulta = consulta;
                                });
                              },
                            ),
                        ],
                      );
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _ResultadoPublico extends StatelessWidget {
  const _ResultadoPublico(this.dados, {super.key});
  final DadosVerificacao dados;

  @override
  Widget build(BuildContext context) {
    final cota = dados.cota;
    final situacao = cota['situacao'];
    if (situacao == 'inativa') {
      return const FaixaAviso(
        'Esta cota não está ativa',
        tipo: TipoFaixa.alerta,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        if (cota.isNotEmpty) ...[
          Text(
            'Esta cota é verdadeira',
            style: TextStyle(
              color: CoresCotaCerta.esmeraldaPressionada,
              fontWeight: FontWeight.bold,
            ),
          ),
          Text('Cota ${cota['numero']} de ${cota['total_cotas']}'),
          Text(switch (situacao) {
            'paga_incluida' => 'Paga e incluída nos jogos',
            'ficou_de_fora' => 'Ficou de fora no fim do prazo de confirmação',
            _ => 'Reservada — não válida até o pagamento',
          }),
        ],
        if (dados.bolao['cotas_pagas'] case final int cotas)
          Text(cotas == 1 ? '1 cota paga' : '$cotas cotas pagas'),
        if (dados.bolao['registro_nao_declarado'] == true)
          const FaixaAviso('Registro não declarado', tipo: TipoFaixa.erro),
        if (dados.lista['codigo_publico'] case final String codigo)
          Text('Lista $codigo'),
        Text('${plural(dados.fotosNoPrazo, 'foto recebida', 'fotos recebidas')} antes do sorteio'),
        const Text('Sem telefone, valores nem fotos dos bilhetes.'),
        BlocoRefacaSorteio(dados),
      ],
    );
  }
}
