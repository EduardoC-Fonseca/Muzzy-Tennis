import 'dart:ui' show PlatformDispatcher;

import 'package:material_ui/material_ui.dart';
import 'package:muzzi_tennis/core/app_theme.dart';
import 'package:muzzi_tennis/pages/cadastro_login_page.dart';
import 'package:muzzi_tennis/pages/cadastro_quadras_page.dart';
import 'package:muzzi_tennis/pages/avaliar_reserva_page.dart';
import 'package:muzzi_tennis/pages/cancelamento_reserva_page.dart';
import 'package:muzzi_tennis/pages/detalhes_quadra_page.dart';
import 'package:muzzi_tennis/pages/horarios_quadra_page.dart';
import 'package:muzzi_tennis/pages/inicio_page.dart';
import 'package:muzzi_tennis/pages/login_page.dart';
import 'package:muzzi_tennis/pages/muzzi_open_page.dart';
import 'package:muzzi_tennis/pages/quadras_page.dart';
import 'package:muzzi_tennis/pages/reservar_page.dart';
import 'package:muzzi_tennis/pages/reservas_dono_page.dart';
import 'package:muzzi_tennis/services/auth_session.dart';
import 'package:muzzi_tennis/widgets/admin_route_guard.dart';
  import 'package:muzzi_tennis/widgets/minhas_quadras_guard.dart';

/// Rotas com parâmetros na URL: a página da quadra (`/#/quadra?id=`) e o
/// cancelamento de reserva, aberto pelo link do e-mail (`/#/cancelar-reserva?codigo=`).
Route<dynamic>? gerarRota(RouteSettings settings) {
  final uri = Uri.parse(settings.name ?? '/');

  if (uri.path == '/quadra') {
    final quadraId = int.tryParse(uri.queryParameters['id'] ?? '');
    if (quadraId != null) {
      return MaterialPageRoute(
        settings: settings,
        builder: (_) => DetalhesQuadraPage(quadraId: quadraId),
      );
    }
    return MaterialPageRoute(
      settings: const RouteSettings(name: '/quadras'),
      builder: (_) => const QuadrasPage(),
    );
  }

  if (uri.path == '/horarios-quadra') {
    final quadraId = int.tryParse(uri.queryParameters['id'] ?? '');
    if (quadraId != null) {
      return MaterialPageRoute(
        settings: settings,
        builder: (_) => HorariosQuadraPage(quadraId: quadraId),
      );
    }
  }

  if (uri.path == '/reservas-do-dono') {
    return MaterialPageRoute(settings: settings, builder: (_) => const ReservasDonoPage());
  }

  if (uri.path == '/reservar') {
    final argumentos = settings.arguments;
    return MaterialPageRoute(
      settings: settings,
      builder: (_) => ReservarPage(
        argumentos: argumentos is ArgumentosReserva ? argumentos : null,
      ),
    );
  }

  if (uri.path == '/avaliar-reserva') {
    return MaterialPageRoute(
      settings: settings,
      builder: (_) => AvaliarReservaPage(codigo: uri.queryParameters['codigo']),
    );
  }

  if (uri.path == '/muzzi-open') {
    return MaterialPageRoute(
      settings: settings,
      builder: (_) => const MuzziOpenPage(),
    );
  }

  if (uri.path == '/cancelar-reserva') {
    final codigo = (uri.queryParameters['codigo'] ?? '').trim();
    if (codigo.isNotEmpty) {
      return MaterialPageRoute(
        settings: settings,
        builder: (_) => CancelamentoReservaPage(codigo: codigo),
      );
    }
  }
  return MaterialPageRoute(
    settings: settings,
    builder: (_) => const InicioPage(),
  );
}

/// Rota inicial. Com a estratégia de hash, só o que vem depois do `#` vira rota; uma URL
/// como `/cancelar-reserva?codigo=...` (sem `#`) cairia na página inicial, então o caminho
/// é aproveitado quando o hash está vazio.
String rotaInicial({Uri? base, String? padrao}) {
  final url = base ?? Uri.base;
  final rota = padrao ?? PlatformDispatcher.instance.defaultRouteName;
  final semHash = rota.isEmpty || rota == '/';
  if (semHash && url.path != '/' && url.path.isNotEmpty) {
    return url.hasQuery ? '${url.path}?${url.query}' : url.path;
  }
  return rota;
}

void main() {
  runApp(const MuzziTennisApp());
}

class MuzziTennisApp extends StatefulWidget {
  const MuzziTennisApp({super.key});
  @override
  State<MuzziTennisApp> createState() => _MuzziTennisAppState();
}

class _MuzziTennisAppState extends State<MuzziTennisApp> {
  bool _restaurandoSessao = true;

  @override
  void initState() {
    super.initState();
    _restaurarSessao();
  }

  Future<void> _restaurarSessao() async {
    try {
      await AuthSession.instance.restaurarSessao();
    } 
    catch (_) {
    } 
    finally {
      if (mounted) {
        setState(() {
          _restaurandoSessao = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Muzzi Tennis',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.muzziTennisTheme,
      builder: (context, child) {
        return Stack(
          fit: StackFit.expand,
          children: [
            ?child,
            if (_restaurandoSessao)
              const ColoredBox(
                color: AppTheme.fundoPreto,
                child: Center(
                  child: CircularProgressIndicator(
                    color: AppTheme.verdeMuzziTennis,
                  ),
                ),
              ),
          ],
        );
      },

      home: const InicioPage(),
      initialRoute: rotaInicial(),
      onGenerateRoute: gerarRota,
      routes: {
        '/quadras': (context) => const QuadrasPage(),
        '/cadastro-quadras': (context) => const CadastroQuadrasPage(),
        '/minhas-quadras': (context) => const MinhasQuadrasRouteGuard(),
        '/login': (context) => const LoginPage(),
        '/cadastro-login': (context) => const CadastroLoginPage(),
        '/admin': (context) => const AdminRouteGuard()
      },
    );
  }
}
