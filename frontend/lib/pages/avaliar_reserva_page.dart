import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:muzzi_tennis/core/app_theme.dart';
import 'package:muzzi_tennis/models/quadra.dart';
import 'package:muzzi_tennis/models/reserva.dart';
import 'package:muzzi_tennis/services/reservas_service.dart';
import 'package:muzzi_tennis/widgets/app_navbar.dart';
import 'package:muzzi_tennis/widgets/reserva_detalhes_card.dart';
import 'package:muzzi_tennis/widgets/seletor_estrelas.dart';

/// Avaliação da quadra pelo cliente (tarefas 38 e 39; contrato 6.20 e fluxo 7.17).
/// Aberta pelo link do e-mail (`/#/avaliar-reserva?codigo=`) ou pelo botão
/// "Avaliar quadra" da consulta de reserva. Sem código, pede o código.
class AvaliarReservaPage extends StatefulWidget {
  final String? codigo;
  final ReservasService? service;

  const AvaliarReservaPage({super.key, this.codigo, this.service});

  @override
  State<AvaliarReservaPage> createState() => _AvaliarReservaPageState();
}

class _AvaliarReservaPageState extends State<AvaliarReservaPage> {
  static const _limiteComentario = 300;

  late final ReservasService _service = widget.service ?? ReservasService();
  final _codigoController = TextEditingController();
  final _comentarioController = TextEditingController();

  String? _codigo;
  Reserva? _reserva;
  bool _carregando = false;
  String? _erroCarga;

  int _nota = 0;
  bool _enviando = false;
  String? _erroEnvio;
  ResultadoAvaliacao? _resultado;

  @override
  void initState() {
    super.initState();
    final codigo = widget.codigo?.trim() ?? '';
    if (codigo.isNotEmpty) {
      _codigo = codigo;
      _carregando = true;
      _carregar();
    }
  }

  @override
  void dispose() {
    _codigoController.dispose();
    _comentarioController.dispose();
    super.dispose();
  }

  Future<void> _carregar() async {
    final codigo = _codigo;
    if (codigo == null) return;
    try {
      final reserva = await _service.consultar(codigo);
      if (!mounted) return;
      setState(() {
        _reserva = reserva;
        _erroCarga = null;
      });
    } on ReservaApiException catch (erro) {
      if (!mounted) return;
      setState(() {
        _erroCarga = erro.statusCode == 404
            ? 'Reserva não encontrada. Confira o código recebido por e-mail.'
            : erro.mensagem;
      });
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
  }

  void _buscarCodigo() {
    final codigo = _codigoController.text.trim();
    if (codigo.isEmpty) {
      setState(() => _erroCarga = 'Informe o código da reserva.');
      return;
    }
    setState(() {
      _codigo = codigo;
      _carregando = true;
      _erroCarga = null;
      _reserva = null;
    });
    _carregar();
  }

  Future<void> _enviar() async {
    final reserva = _reserva;
    if (reserva == null || _enviando) return;
    if (_nota < 1) {
      setState(() => _erroEnvio = 'Escolha de 1 a 5 estrelas.');
      return;
    }
    setState(() {
      _enviando = true;
      _erroEnvio = null;
    });
    try {
      final resultado = await _service.avaliar(
        reserva.codigo,
        nota: _nota,
        comentario: _comentarioController.text,
      );
      if (!mounted) return;
      setState(() => _resultado = resultado);
    } on ReservaApiException catch (erro) {
      if (!mounted) return;
      setState(() => _erroEnvio = erro.mensagem);
      // Já avaliada ou não permitida: recarrega para mostrar o estado atual.
      if (erro.code == 'AVALIACAO_JA_REALIZADA' || erro.code == 'AVALIACAO_NAO_PERMITIDA') {
        _carregar();
      }
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  void _irParaInicio() {
    Navigator.of(context).pushNamedAndRemoveUntil('/', (_) => false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.fundoPreto,
      body: Column(
        children: [
          const AppNavebar(),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'SUA OPINIÃO',
                        style: GoogleFonts.barlowCondensed(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 2,
                          color: AppTheme.verdeMuzziTennis,
                        ),
                      ),
                      Text(
                        'AVALIAR QUADRA',
                        style: GoogleFonts.barlowCondensed(
                          fontSize: 36,
                          fontWeight: FontWeight.w900,
                          color: AppTheme.textoBranco,
                        ),
                      ),
                      const SizedBox(height: 16),
                      _conteudo(),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _conteudo() {
    if (_carregando) {
      return const Padding(
        padding: EdgeInsets.only(top: 60),
        child: Center(child: CircularProgressIndicator(color: AppTheme.verdeMuzziTennis)),
      );
    }

    final reserva = _reserva;
    if (reserva == null) return _pedirCodigo();

    final resultado = _resultado;
    final List<Widget> abaixo;
    if (resultado != null) {
      abaixo = [_agradecimento(resultado)];
    } else if (reserva.avaliacao != null) {
      abaixo = [_avaliacaoFeita(reserva.avaliacao!)];
    } else if (reserva.avaliacaoPermitida) {
      abaixo = [_formulario()];
    } else {
      abaixo = [
        _aviso(Icons.schedule, mensagemAvaliacaoIndisponivel(reserva)),
        const SizedBox(height: 20),
        _botaoInicio(),
      ];
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ReservaDetalhesCard(reserva: reserva),
        const SizedBox(height: 20),
        ...abaixo,
      ],
    );
  }

  Widget _pedirCodigo() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Digite o código da reserva que você recebeu por e-mail para avaliar a quadra '
          'em que jogou.',
          style: _textoCorpo,
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 280,
              child: TextField(
                controller: _codigoController,
                textCapitalization: TextCapitalization.characters,
                onSubmitted: (_) => _buscarCodigo(),
                decoration: InputDecoration(
                  labelText: 'Código da reserva',
                  hintText: 'MZ-XXXXXXXX',
                  errorText: _erroCarga,
                  border: const OutlineInputBorder(),
                ),
              ),
            ),
            ElevatedButton(
              onPressed: _buscarCodigo,
              style: _estiloBotaoPrincipal,
              child: const Text('BUSCAR RESERVA'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _formulario() {
    final quantidade = _comentarioController.text.length;
    return _Painel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Como foi jogar nesta quadra?', style: _textoTitulo),
          const SizedBox(height: 12),
          SeletorEstrelas(
            nota: _nota,
            onChanged: _enviando
                ? null
                : (nota) => setState(() {
                      _nota = nota;
                      _erroEnvio = null;
                    }),
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _comentarioController,
            enabled: !_enviando,
            maxLength: _limiteComentario,
            maxLines: 4,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: 'Comentário (opcional)',
              hintText: 'Conte como estava o piso, a rede, o vestiário...',
              alignLabelWithHint: true,
              counterText: '$quantidade/$_limiteComentario',
              border: const OutlineInputBorder(),
            ),
          ),
          if (_erroEnvio != null) ...[
            const SizedBox(height: 8),
            Text(_erroEnvio!, style: GoogleFonts.barlow(fontSize: 14, color: AppTheme.vermelhoErro)),
          ],
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerRight,
            child: ElevatedButton.icon(
              onPressed: _enviando || _nota < 1 ? null : _enviar,
              style: _estiloBotaoPrincipal,
              icon: _enviando
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.fundoPreto),
                    )
                  : const Icon(Icons.send_rounded, size: 18),
              label: const Text('ENVIAR AVALIAÇÃO'),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'A avaliação é publicada com seu primeiro nome e a inicial do sobrenome, e não '
            'pode ser editada depois.',
            style: GoogleFonts.barlow(fontSize: 13, color: AppTheme.textoCinza),
          ),
        ],
      ),
    );
  }

  Widget _agradecimento(ResultadoAvaliacao resultado) {
    final media = resultado.notaMedia;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Painel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.check_circle_rounded, color: AppTheme.verdeMuzziTennis, size: 28),
                  const SizedBox(width: 10),
                  Text('Obrigado pela avaliação!', style: _textoTitulo),
                ],
              ),
              const SizedBox(height: 14),
              _resumoAvaliacao(resultado.avaliacao),
              if (media != null) ...[
                const SizedBox(height: 16),
                Text(
                  '${resultado.quadraNome} agora tem nota '
                  '${media.toStringAsFixed(1).replaceAll('.', ',')} '
                  '(${resultado.totalAvaliacoes} '
                  '${resultado.totalAvaliacoes == 1 ? 'avaliação' : 'avaliações'}).',
                  style: _textoCorpo,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 20),
        _botaoInicio(),
      ],
    );
  }

  Widget _avaliacaoFeita(Avaliacao avaliacao) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Painel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Você já avaliou esta quadra', style: _textoTitulo),
              const SizedBox(height: 14),
              _resumoAvaliacao(avaliacao),
              const SizedBox(height: 12),
              Text(
                'Cada reserva pode ser avaliada uma vez.',
                style: GoogleFonts.barlow(fontSize: 13, color: AppTheme.textoCinza),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        _botaoInicio(),
      ],
    );
  }

  Widget _resumoAvaliacao(Avaliacao avaliacao) {
    final comentario = avaliacao.comentario;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SeletorEstrelas(nota: avaliacao.nota, tamanho: 28),
        if (comentario != null && comentario.trim().isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            '"$comentario"',
            style: GoogleFonts.barlow(
              fontSize: 15,
              fontStyle: FontStyle.italic,
              color: AppTheme.textoBranco,
              height: 1.4,
            ),
          ),
        ],
        const SizedBox(height: 6),
        Text('— ${avaliacao.autor}', style: GoogleFonts.barlow(fontSize: 14, color: AppTheme.textoCinza)),
      ],
    );
  }

  Widget _aviso(IconData icone, String texto) {
    return _Painel(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icone, color: AppTheme.amareloAviso),
          const SizedBox(width: 12),
          Expanded(child: Text(texto, style: _textoCorpo)),
        ],
      ),
    );
  }

  Widget _botaoInicio() => ElevatedButton(
        onPressed: _irParaInicio,
        style: _estiloBotaoPrincipal,
        child: const Text('IR PARA O INÍCIO'),
      );

  ButtonStyle get _estiloBotaoPrincipal => ElevatedButton.styleFrom(
        backgroundColor: AppTheme.verdeMuzziTennis,
        foregroundColor: AppTheme.fundoPreto,
        disabledBackgroundColor: AppTheme.bordaPreta,
        disabledForegroundColor: AppTheme.textoCinza,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        textStyle: GoogleFonts.barlowCondensed(fontSize: 17, fontWeight: FontWeight.w700, letterSpacing: 1),
      );

  TextStyle get _textoCorpo => GoogleFonts.barlow(fontSize: 15, color: AppTheme.textoCinza, height: 1.4);

  TextStyle get _textoTitulo => GoogleFonts.barlowCondensed(
        fontSize: 24,
        fontWeight: FontWeight.w700,
        color: AppTheme.textoBranco,
      );
}

class _Painel extends StatelessWidget {
  final Widget child;

  const _Painel({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.superficiePreta,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.bordaPreta),
      ),
      child: child,
    );
  }
}
