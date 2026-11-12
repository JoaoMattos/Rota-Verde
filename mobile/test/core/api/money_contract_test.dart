import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rota_verde/core/api/money_codec.dart';

import '../../support/api_money_contract.dart';

Set<String> uncovered(String source) => {
  for (final field in apiMoneyFields(source))
    if (!MoneyCodec.fields.contains(field.name) &&
        !(field.inMemory && MoneyCodec.memoryFields.contains(field.name)))
      field.name,
};

void main() {
  test('todo campo numérico produzido por paraReais na API está no codec', () {
    final root = Directory('../api/src');
    expect(
      root.existsSync(),
      isTrue,
      reason: 'Rode flutter test a partir de mobile/ no monorepo.',
    );
    var calls = 0;
    for (final file in root.listSync(recursive: true).whereType<File>()) {
      if (!file.path.endsWith('.ts') || file.path.endsWith('.spec.ts')) {
        continue;
      }
      final source = file.readAsStringSync();
      calls += apiMoneyFields(source).length;
      expect(
        uncovered(source),
        isEmpty,
        reason: 'Atualize MoneyCodec para os campos em ${file.path}',
      );
    }
    expect(
      calls,
      greaterThan(0),
      reason: 'O scanner precisa encontrar os serializers reais.',
    );
  });

  test(
    'campo novo ou renomeado reprova, inclusive condicional e nome entre aspas',
    () {
      expect(uncovered('return { valorNovo: paraReais(1) };'), {'valorNovo'});
      expect(
        uncovered('return { "valorRenomeado": ativo ? paraReais(1) : null };'),
        {'valorRenomeado'},
      );
      expect(
        uncovered('return { valorTotal: ativo\n ? null\n : paraReais(1) };'),
        isEmpty,
      );
      expect(
        uncovered(
          'return { valorTotal: paraReais(somar(1, 2)), novo: paraReais(3) };',
        ),
        {'novo'},
      );
      expect(uncovered('return { novo: paraReais(1).toFixed(2) };'), {'novo'});

      // Mutação em memória de um serializer real, sem alterar api/ no disco.
      final source = File(
        '../api/src/comum/calculo-financeiro.ts',
      ).readAsStringSync();
      final changed = source.replaceFirst(
        'valorMaterial: paraReais',
        'campoNovo: paraReais',
      );
      expect(changed, isNot(source));
      expect(uncovered(changed), contains('campoNovo'));
    },
  );

  test('memoria é contextual e não libera nomes genéricos fora dela', () {
    expect(
      uncovered(
        'const memoria: MemoriaFrete = { itens: [{ valor: paraReais(1) }], bruto: paraReais(2) };',
      ),
      isEmpty,
    );
    expect(
      uncovered(
        'return { memoria: { itens: [{ valor: paraReais(1) }] }, valor: paraReais(2) };',
      ),
      {'valor'},
    );
    expect(uncovered('return { memoria: { novo: paraReais(1) } };'), {'novo'});
  });

  test(
    'serializer indireto desconhecido exige revisão em vez de passar silenciosamente',
    () {
      expect(
        () => apiMoneyFields('const novo = paraReais(1); return { novo };'),
        throwsFormatException,
      );
      expect(
        apiMoneyFields(
          'export function paraReais(x: number) { return x / 100; }',
        ),
        isEmpty,
      );
      expect(apiMoneyFields('return paraReais(centavos).toFixed(2);'), isEmpty);
      expect(
        apiMoneyFields('// paraReais(1)\n/* novo: paraReais(1) */ return {};'),
        isEmpty,
      );
    },
  );

  test(
    'memoria aninhada converte centavos e preserva pesos, fatores e valores externos',
    () {
      final reais = <String, dynamic>{
        'valor': 9.5,
        'resultado': {
          'valorSugerido': 70.0,
          'memoria': {
            'itens': [
              {'valor': 12.34, 'peso': 2.5},
              {'valor': null},
            ],
            'bruto': 68.25,
            'piso': 50,
            'multiplo': 5,
            'parametros': {
              'tarifaBase': 10.50,
              'custoPorKm': 1.20,
              'custoPorKg': 0.25,
              'raioKm': 8.5,
            },
            'fatorAplicado': 1.5,
            'nested': {
              'memoria': {
                'itens': [
                  {'valor': 0.29},
                ],
              },
            },
          },
        },
      };
      final decoded = MoneyCodec.decode(reais) as Map;
      final result = decoded['resultado'] as Map;
      final memory = result['memoria'] as Map;
      expect(decoded['valor'], 9.5);
      expect(result['valorSugerido'], 7000);
      expect(memory['itens'], [
        {'valor': 1234, 'peso': 2.5},
        {'valor': null},
      ]);
      expect(memory['bruto'], 6825);
      expect(memory['piso'], 5000);
      expect(memory['multiplo'], 500);
      expect(memory['parametros'], {
        'tarifaBase': 1050,
        'custoPorKm': 120,
        'custoPorKg': 25,
        'raioKm': 8.5,
      });
      expect(memory['fatorAplicado'], 1.5);
      expect(memory['nested']['memoria']['itens'][0]['valor'], 29);
      expect(MoneyCodec.encode(decoded), reais);
    },
  );

  test('todos os campos existentes preservam conversão e null', () {
    for (final field in MoneyCodec.fields) {
      expect(MoneyCodec.decode({field: 12.34}), {field: 1234});
      expect(MoneyCodec.encode({field: 1234}), {field: 12.34});
      expect(MoneyCodec.decode({field: null}), {field: null});
    }
  });
}
