import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:leva_ai/mvp/api.dart';
import 'package:leva_ai/mvp/app.dart';
import 'package:leva_ai/mvp/request_page.dart';
import 'package:leva_ai/mvp/ui.dart';

void main() {
  test('formata duração de rota em horas e minutos', () {
    expect(durationLabel(45), '45 min');
    expect(durationLabel(120), '2 h');
    expect(durationLabel(279), '4 h 39 min');
  });

  testWidgets(
    'visitante vê apresentação, pesquisa e volta do login sem perder dados',
    (tester) async {
      final api = Api(
        client: MockClient(
          (r) async => http.Response(jsonEncode({'demo': false}), 200),
        ),
      );
      await tester.pumpWidget(LevaAiMvp(api: api));
      await tester.pumpAndSettle();
      expect(find.text('Seu próximo destino começa aqui.'), findsOneWidget);
      await tester.tap(find.text('Pular'));
      await tester.pumpAndSettle();
      expect(find.text('De onde para onde?'), findsOneWidget);
      expect(find.widgetWithText(TextFormField, 'Senha'), findsNothing);
      await tester.tap(find.text('Entrar'));
      await tester.pumpAndSettle();
      expect(find.text('Sua busca está salva.'), findsNothing);
      expect(
        find.text('Entre para continuar. Sua busca está salva.'),
        findsOneWidget,
      );
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('De onde para onde?'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('login responde a falha da API sem perder o formulário', (
    tester,
  ) async {
    final api = Api(
      client: MockClient((request) async {
        if (request.url.path.endsWith('/config')) {
          return http.Response(jsonEncode({'demo': true}), 200);
        }
        return http.Response(
          jsonEncode({'error': 'E-mail ou senha incorretos.'}),
          401,
        );
      }),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: AuthPage(api: api, onAuthenticated: (_) {}),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'E-mail'),
      'teste@example.com',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Senha'),
      'errada',
    );
    await tester.tap(find.text('Entrar na minha conta'));
    await tester.pumpAndSettle();
    expect(find.text('E-mail ou senha incorretos.'), findsOneWidget);
    expect(find.text('Entrar na minha conta'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('aceita senha forte com número ao criar uma conta', (tester) async {
    var registrationRequested = false;
    final api = Api(
      client: MockClient((request) async {
        if (request.url.path.endsWith('/auth/register')) {
          registrationRequested = true;
          return http.Response(jsonEncode({'pendingVerification': true}), 200);
        }
        return http.Response(jsonEncode({'demo': false}), 200);
      }),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: AuthPage(api: api, onAuthenticated: (_) {}),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Ainda não tem conta? Cadastre-se'));
    await tester.tap(find.text('Ainda não tem conta? Cadastre-se'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nome completo'),
      'Pessoa de Teste',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Telefone com DDD'),
      '14999999999',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'E-mail'),
      'teste@example.com',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Senha'),
      'SenhaForte123',
    );
    await tester.ensureVisible(find.text('Criar minha conta'));
    await tester.tap(find.text('Criar minha conta'));
    await tester.pumpAndSettle();
    expect(registrationRequested, isTrue);
    expect(find.text('Confirme seu e-mail'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('informa quando o serviço está sendo ativado', (tester) async {
    final api = Api(
      client: MockClient(
        (_) async => http.Response(
          jsonEncode({'error': 'Configuração do banco pendente.'}),
          503,
          headers: {'content-type': 'application/json; charset=utf-8'},
        ),
      ),
    );
    await tester.pumpWidget(LevaAiMvp(api: api));
    await tester.pumpAndSettle();
    expect(
      find.text('Estamos preparando sua conexão segura.'),
      findsOneWidget,
      reason: tester
          .widgetList<Text>(find.byType(Text))
          .map((t) => t.data)
          .join(' | '),
    );
    expect(find.text('Verificar novamente'), findsOneWidget);
    api.dispose();
  });

  testWidgets('seleciona a cidade antes de liberar o endereço', (tester) async {
    final api = Api(
      client: MockClient((request) async {
        if (request.url.path.endsWith('/maps/search')) {
          return http.Response(
            jsonEncode([
              {
                'label': 'Piraju, São Paulo, Brasil',
                'lat': -23.2,
                'lon': -49.3,
              },
            ]),
            200,
          );
        }
        return http.Response('{}', 200);
      }),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: RequestPage(
              api: api,
              config: const {'demo': false},
              onBooked: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Cidade de origem'), findsOneWidget);
    expect(find.text('Cidade de destino'), findsOneWidget);
    expect(find.text('Selecione a cidade primeiro'), findsNWidgets(2));

    expect(
      tester.widget<TextField>(find.byType(TextField).at(1)).enabled,
      isFalse,
    );
    expect(tester.takeException(), isNull);
    api.dispose();
  });

  for (final size in [const Size(390, 844), const Size(1440, 1000)]) {
    testWidgets('solicitação e login sem overflow em ${size.width}px', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final api = Api(
        client: MockClient((_) async => http.Response('{}', 200)),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(),
          home: AuthPage(api: api, onAuthenticated: (_) {}),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(),
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(18),
              child: RequestPage(
                api: api,
                config: const {'demo': false},
                onBooked: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('Encontrar prestadores'));
      await tester.tap(find.text('Encontrar prestadores'));
      await tester.pumpAndSettle();
      expect(
        find.text('Descreva os itens e suas quantidades.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      api.dispose();
    });
  }
}
