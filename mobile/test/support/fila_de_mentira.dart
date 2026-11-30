import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:rota_verde/core/api/api_client.dart';
import 'package:rota_verde/core/app_scope.dart';
import 'package:rota_verde/core/conexao/conexao_controller.dart';
import 'package:rota_verde/core/fila/armazenamento_da_fila.dart';
import 'package:rota_verde/core/fila/fila_de_acoes.dart';

import 'servidor_de_mentira.dart';

/// A fila guardada em memória, para os testes: um "arquivo" por conta, com
/// como fazer a gravação falhar (disco cheio).
class ArmazenamentoEmMemoria implements ArmazenamentoDaFila {
  final Map<int, String> arquivos = {};

  /// Faz a próxima gravação (e as seguintes) lançar, como um disco cheio.
  bool falharAoGravar = false;
  int gravacoes = 0;
  final List<int> apagados = [];

  @override
  Future<String?> ler(int usuarioId) async => arquivos[usuarioId];

  @override
  Future<void> gravar(int usuarioId, String conteudo) async {
    if (falharAoGravar) throw const FileSystemException('Sem espaço');
    gravacoes++;
    arquivos[usuarioId] = conteudo;
  }

  @override
  Future<void> apagar(int usuarioId) async {
    apagados.add(usuarioId);
    arquivos.remove(usuarioId);
  }
}

/// O que um teste da fila precisa: o cliente, a conexão e a fila, ligados como
/// no aplicativo (o cliente avisa a conexão, e a conexão que volta manda a fila
/// enviar).
class MontagemDaFila {
  MontagemDaFila._(this.cliente, this.conexao, this.fila, this.armazenamento);

  final ApiClient cliente;
  final ConexaoController conexao;
  final FilaDeAcoes fila;
  final ArmazenamentoEmMemoria armazenamento;

  static int _contador = 0;

  /// Um código único previsível, no formato que o servidor aceita.
  static String idDeTeste() {
    _contador++;
    return '00000000-0000-4000-8000-${_contador.toString().padLeft(12, '0')}';
  }

  static MontagemDaFila criar(
    ServidorDeMentira servidor, {
    ArmazenamentoEmMemoria? armazenamento,
    Duration intervalo = const Duration(days: 1),
    Duration intervaloDaSonda = const Duration(days: 1),
    int tentativasComErroDoServidor = 5,
  }) {
    final cliente = servidor.cliente();
    final arm = armazenamento ?? ArmazenamentoEmMemoria();
    final conexao = ConexaoController(
      client: cliente,
      intervaloDaSonda: intervaloDaSonda,
    );
    final fila = FilaDeAcoes(
      client: cliente,
      armazenamento: arm,
      conexao: conexao,
      intervalo: intervalo,
      tentativasComErroDoServidor: tentativasComErroDoServidor,
      gerarId: idDeTeste,
    );
    cliente.aoFalharRede = conexao.registrarFalhaDeRede;
    cliente.aoResponder = conexao.registrarContato;
    conexao.aoVoltar = () => unawaited(fila.enviarAgora());
    return MontagemDaFila._(cliente, conexao, fila, arm);
  }

  void encerrar() {
    fila.dispose();
    conexao.dispose();
    cliente.close();
  }
}

/// Um servidor que **lembra das chaves**, como o de verdade: a primeira
/// requisição com uma `Idempotency-Key` executa, e uma repetição recebe a mesma
/// resposta sem executar de novo. [execucoes] conta quantas vezes a operação
/// foi de fato executada.
class ServidorIdempotenteDeMentira {
  ServidorIdempotenteDeMentira(this.servidor, this.metodoECaminho);

  final ServidorDeMentira servidor;
  final String metodoECaminho;
  final Map<String, http.Response> _guardadas = {};
  int execucoes = 0;

  /// A conexão cai **depois** de o servidor executar e **antes** de a resposta
  /// chegar, nas próximas [perdasDeResposta] requisições.
  int perdasDeResposta = 0;

  void ligar() {
    servidor.rota(metodoECaminho, (req) {
      final chave = req.headers['Idempotency-Key'];
      final guardada = chave == null ? null : _guardadas[chave];
      if (guardada != null) return guardada;
      execucoes++;
      final resposta = jsonResposta({'id': execucoes, 'ok': true}, status: 201);
      if (chave != null) _guardadas[chave] = resposta;
      if (perdasDeResposta > 0) {
        perdasDeResposta--;
        throw http.ClientException('a conexão caiu antes da resposta');
      }
      return resposta;
    });
  }
}

/// Os serviços que a tela [T] está usando (a fila e a conexão estão neles).
AppServices servicosDa<T extends Widget>(WidgetTester tester) =>
    AppScope.of(tester.element(find.byType(T)));

/// Termina o que a fila e a conexão deixam ligado (os relógios): o teste que
/// abriu a fila chama isto antes de acabar, como a casca faz ao sair.
void encerrarFilaDe(AppServices s) {
  s.fila.fechar();
  s.conexao.parar();
}
