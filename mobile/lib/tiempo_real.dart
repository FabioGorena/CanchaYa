import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:signalr_netcore/signalr_client.dart';

import 'api.dart';

/// Aviso de la API: algo cambió (reservas, pagos, catálogo, cuenta, cobros, notificaciones).
class Cambio {
  Cambio(this.tipo, this.complejoId);
  final String tipo;
  final int? complejoId;
}

/// Conexión en tiempo real con la API (SignalR). Una sola para toda la app.
class TiempoReal {
  TiempoReal._();
  static final TiempoReal i = TiempoReal._();

  HubConnection? _c;
  Future<void>? _arrancando;
  final _cambios = StreamController<Cambio>.broadcast();
  final Map<int, int> _seguidos = {};

  Stream<Cambio> get cambios => _cambios.stream;

  Future<void> _conectar() {
    if (_c != null) return _arrancando ?? Future.value();
    final c = HubConnectionBuilder()
        .withUrl('$baseApi/hub', options: HttpConnectionOptions(accessTokenFactory: () async => Api.i.token ?? ''))
        .withAutomaticReconnect(retryDelays: [0, 2000, 5000, 10000, 20000])
        .build();
    c.on('cambio', (args) {
      final m = (args != null && args.isNotEmpty ? args.first : null) as Map<String, dynamic>?;
      if (m == null) return;
      _cambios.add(Cambio(m['tipo'] as String, (m['complejoId'] as num?)?.toInt()));
    });
    // Al volver la conexión se vuelve a seguir cada complejo y se pide recargar lo que se perdió
    c.onreconnected(({connectionId}) async {
      for (final id in _seguidos.keys) {
        try { await c.invoke('Seguir', args: <Object>[id]); } catch (_) {}
      }
      _cambios.add(Cambio('reconexion', null));
    });
    _c = c;
    _arrancando = c.start()?.catchError((_) { _c = null; });
    return _arrancando!;
  }

  Future<void> seguir(int complejoId) async {
    _seguidos[complejoId] = (_seguidos[complejoId] ?? 0) + 1;
    await _conectar();
    if (_c?.state == HubConnectionState.Connected) {
      try { await _c!.invoke('Seguir', args: <Object>[complejoId]); } catch (_) {}
    }
  }

  void dejar(int complejoId) {
    final n = (_seguidos[complejoId] ?? 1) - 1;
    if (n > 0) { _seguidos[complejoId] = n; return; }
    _seguidos.remove(complejoId);
    if (_c?.state == HubConnectionState.Connected) _c!.invoke('Dejar', args: <Object>[complejoId]).catchError((_) => null);
  }

  Future<void> cerrar() async {
    _seguidos.clear();
    final c = _c;
    _c = null;
    _arrancando = null;
    try { await c?.stop(); } catch (_) {}
  }

  /// Para pantallas: llama a [alCambiar] (agrupando ráfagas) cuando llega un cambio de los [tipos] indicados.
  StreamSubscription<Cambio> escuchar({int? complejoId, required Set<String> tipos, required VoidCallback alCambiar}) {
    Timer? espera;
    if (complejoId != null) {
      seguir(complejoId);
    } else {
      _conectar();
    }
    final sub = cambios.listen((c) {
      final aplica = c.tipo == 'reconexion' || (tipos.contains(c.tipo) && (c.complejoId == null || complejoId == null || c.complejoId == complejoId));
      if (!aplica) return;
      espera?.cancel();
      espera = Timer(const Duration(milliseconds: 250), alCambiar);
    });
    return _Suscripcion(sub, () { espera?.cancel(); if (complejoId != null) dejar(complejoId); });
  }
}

class _Suscripcion implements StreamSubscription<Cambio> {
  _Suscripcion(this._s, this._alCancelar);
  final StreamSubscription<Cambio> _s;
  final VoidCallback _alCancelar;
  @override
  Future<void> cancel() { _alCancelar(); return _s.cancel(); }
  @override
  void onData(void Function(Cambio)? f) => _s.onData(f);
  @override
  void onError(Function? f) => _s.onError(f);
  @override
  void onDone(void Function()? f) => _s.onDone(f);
  @override
  void pause([Future<void>? r]) => _s.pause(r);
  @override
  void resume() => _s.resume();
  @override
  bool get isPaused => _s.isPaused;
  @override
  Future<E> asFuture<E>([E? v]) => _s.asFuture(v);
}
