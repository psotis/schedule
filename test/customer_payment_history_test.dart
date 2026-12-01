import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:scheldule/models/appointment_model.dart';
import 'package:scheldule/repositories/api_client.dart';
import 'package:scheldule/repositories/appointment_repository.dart';
import 'package:scheldule/screens/responsive_ui/customer/customer_payment_history.dart';
import 'package:scheldule/styling/themes/app_theme.dart';

http.Response _response(Object data) => http.Response(
  jsonEncode({'data': data}),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);
AppointMent _customer(String id) => AppointMent.fromJson({
  'uuid': id,
  'first_name': 'ΙΔΙΟ',
  'last_name': 'ΟΝΟΜΑ',
});
List<Map<String, dynamic>> _appointments(
  int count, {
  String clientId = 'customer',
  double paid = 75,
}) => [
  for (var index = 0; index < count; index++)
    {
      'uuid': 'appointment-$index',
      'client_id': clientId,
      'client_record': {
        'uuid': clientId,
        'first_name': 'ΙΔΙΟ',
        'last_name': 'ΟΝΟΜΑ',
      },
      'start_time': [
        '2026-08-11T17:00:00Z',
        '2026-08-05T10:00:00Z',
        '2026-08-03T10:00:00Z',
        '2026-07-30T09:00:00Z',
        '2026-07-27T12:00:00Z',
        '2026-07-23T11:00:00Z',
      ][index],
      'paid': index == 1 || count == 1 ? paid : 0,
      'status': 'scheduled',
    },
];

class _EventsApi extends ApiClient {
  _EventsApi({required super.client})
    : super(baseUrl: 'http://localhost/api/v1');
  final events = StreamController<void>.broadcast();
  final sessions = StreamController<int>.broadcast();
  int revision = 0;
  @override
  Stream<void> watch(String resource) => events.stream;
  @override
  Stream<int> get sessionChanges => sessions.stream;
  @override
  int get sessionRevision => revision;
}

void main() {
  for (final width in [360.0, 768.0, 1280.0]) {
    for (final brightness in Brightness.values) {
      for (final count in [0, 1, 6]) {
        testWidgets(
          'customer payment history shows every row ($count) at $width in $brightness',
          (tester) async {
            tester.view.physicalSize = Size(width, 640);
            tester.view.devicePixelRatio = 1;
            addTearDown(tester.view.resetPhysicalSize);
            addTearDown(tester.view.resetDevicePixelRatio);
            final requests = <String>[];
            final api = ApiClient(
              baseUrl: 'http://localhost/api/v1',
              client: MockClient((request) async {
                requests.add(request.url.path);
                return _response(_appointments(count));
              }),
            );
            await tester.pumpWidget(
              MaterialApp(
                theme: buildAppTheme(brightness),
                home: Scaffold(
                  body: CustomerPaymentHistorySummary(
                    customer: _customer('customer'),
                    repository: AppointmentRepository(apiClient: api),
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();
            expect(find.text('Συνολικά ραντεβού: $count'), findsOneWidget);
            await tester.tap(find.text('Πληρωμές ανά ραντεβού'));
            await tester.pumpAndSettle();
            expect(find.byType(CustomerPaymentHistoryDialog), findsOneWidget);
            expect(find.text('$count ραντεβού'), findsOneWidget);
            if (count == 0) {
              expect(
                find.text('Δεν υπάρχουν ραντεβού για αυτόν τον πελάτη.'),
                findsOneWidget,
              );
            } else {
              // In particular, the sixth/oldest record was previously omitted.
              for (var index = 0; index < count; index++) {
                final row = find.byKey(
                  ValueKey('customer-appointment-payment-appointment-$index'),
                );
                await tester.scrollUntilVisible(
                  row,
                  200,
                  scrollable: find.byType(Scrollable).last,
                );
                expect(row, findsOneWidget);
              }
              expect(find.text('75.00 €'), findsAtLeastNWidgets(1));
            }
            expect(requests, [
              '/api/v1/appointments/client/customer',
              '/api/v1/appointments/client/customer',
            ]);
            expect(tester.takeException(), isNull);
            await tester.tap(find.byTooltip('Κλείσιμο'));
            await tester.pumpAndSettle();
            expect(find.byType(CustomerPaymentHistoryDialog), findsNothing);
            await tester.pumpWidget(const SizedBox());
          },
        );
      }
    }
  }

  testWidgets('the payment panel can open before its data finishes loading', (
    tester,
  ) async {
    final pending = Completer<http.Response>();
    final api = ApiClient(
      baseUrl: 'http://localhost/api/v1',
      client: MockClient((_) => pending.future),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CustomerPaymentHistorySummary(
            customer: _customer('customer'),
            repository: AppointmentRepository(apiClient: api),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('Πληρωμές ανά ραντεβού'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(tester.takeException(), isNull);
    pending.complete(_response(_appointments(6)));
    await tester.pumpAndSettle();
    expect(find.text('6 ραντεβού'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'switching same-name customers ignores the previous delayed request and uses IDs',
    (tester) async {
      final first = Completer<http.Response>();
      final requests = <String>[];
      final api = ApiClient(
        baseUrl: 'http://localhost/api/v1',
        client: MockClient((request) async {
          requests.add(request.url.path);
          if (request.url.path.endsWith('/first')) return first.future;
          return _response(_appointments(1, clientId: 'second', paid: 12.5));
        }),
      );
      final repository = AppointmentRepository(apiClient: api);
      Widget page(String id) => MaterialApp(
        home: Scaffold(
          body: CustomerPaymentHistorySummary(
            customer: _customer(id),
            repository: repository,
          ),
        ),
      );
      await tester.pumpWidget(page('first'));
      await tester.pump();
      await tester.pumpWidget(page('second'));
      await tester.pumpAndSettle();
      expect(find.text('Συνολικά ραντεβού: 1'), findsOneWidget);
      expect(find.text('Συνολική πληρωμή: 12.50 €'), findsOneWidget);
      first.complete(_response(_appointments(6, clientId: 'first')));
      await tester.pumpAndSettle();
      expect(find.text('Συνολικά ραντεβού: 1'), findsOneWidget);
      expect(find.text('Συνολική πληρωμή: 12.50 €'), findsOneWidget);
      await tester.tap(find.text('Πληρωμές ανά ραντεβού'));
      await tester.pumpAndSettle();
      expect(find.text('1 ραντεβού'), findsOneWidget);
      expect(
        requests.every(
          (path) => path.startsWith('/api/v1/appointments/client/'),
        ),
        isTrue,
      );
      expect(requests.last, '/api/v1/appointments/client/second');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'request errors show a retry action and never turn into an empty grey panel',
    (tester) async {
      var failed = true;
      final api = ApiClient(
        baseUrl: 'http://localhost/api/v1',
        client: MockClient(
          (_) async => failed
              ? http.Response('{"message":"Unavailable"}', 503)
              : _response(_appointments(1)),
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CustomerPaymentHistorySummary(
              customer: _customer('customer'),
              repository: AppointmentRepository(apiClient: api),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Πληρωμές ανά ραντεβού'));
      await tester.pumpAndSettle();
      expect(
        find.text('Δεν ήταν δυνατή η φόρτωση του ιστορικού πληρωμών.'),
        findsOneWidget,
      );
      failed = false;
      await tester.tap(find.widgetWithText(FilledButton, 'Δοκίμασε ξανά'));
      await tester.pumpAndSettle();
      expect(find.text('1 ραντεβού'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'live updates keep exact decimal totals without accumulating previous payments',
    (tester) async {
      var data = _appointments(1, paid: 10);
      final api = _EventsApi(client: MockClient((_) async => _response(data)));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CustomerPaymentHistorySummary(
              customer: _customer('customer'),
              repository: AppointmentRepository(apiClient: api),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Πληρωμές ανά ραντεβού'));
      await tester.pumpAndSettle();
      data = _appointments(2, paid: 12.5)..[0]['paid'] = 2.25;
      for (var i = 0; i < 3; i++) {
        api.events.add(null);
        await tester.pumpAndSettle();
      }
      expect(find.text('Συνολική πληρωμή: 14.75 €'), findsOneWidget);
      expect(find.text('14.75 €'), findsOneWidget);
      expect(find.text('2 ραντεβού'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await api.events.close();
      await api.sessions.close();
    },
  );

  testWidgets('a missing appointment date is displayed safely', (tester) async {
    final api = ApiClient(
      baseUrl: 'http://localhost/api/v1',
      client: MockClient(
        (_) async => _response([
          {
            'uuid': 'undated',
            'client_record': {'uuid': 'customer'},
            'paid': 0,
          },
        ]),
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CustomerPaymentHistoryDialog(
            customer: _customer('customer'),
            repository: AppointmentRepository(apiClient: api),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Χωρίς ημερομηνία'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets(
    'explicit payment entries retain cents instead of the legacy integer paid value',
    (tester) async {
      final data = _appointments(1, paid: 99);
      data[0]['payments'] = [
        {
          'id': 'cash',
          'amount': '3.25',
          'method': 'cash',
          'paid_at': '2026-08-11T17:00:00Z',
        },
        {
          'id': 'card',
          'amount': '4.50',
          'method': 'card',
          'paid_at': '2026-08-11T17:05:00Z',
        },
      ];
      final api = ApiClient(
        baseUrl: 'http://localhost/api/v1',
        client: MockClient((_) async => _response(data)),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CustomerPaymentHistorySummary(
              customer: _customer('customer'),
              repository: AppointmentRepository(apiClient: api),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Συνολική πληρωμή: 7.75 €'), findsOneWidget);
      await tester.tap(find.text('Πληρωμές ανά ραντεβού'));
      await tester.pumpAndSettle();
      expect(find.text('7.75 €'), findsNWidgets(2));
      expect(find.textContaining('99.00'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'changing session closes the panel and discards a late previous-session response',
    (tester) async {
      final pending = Completer<http.Response>();
      var calls = 0;
      final api = _EventsApi(
        client: MockClient((_) async {
          calls++;
          if (calls == 2) return pending.future;
          return _response(calls == 1 ? _appointments(1) : []);
        }),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CustomerPaymentHistorySummary(
              customer: _customer('customer'),
              repository: AppointmentRepository(apiClient: api),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Πληρωμές ανά ραντεβού'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      api.revision++;
      api.sessions.add(api.revision);
      await tester.pumpAndSettle();
      expect(find.byType(CustomerPaymentHistoryDialog), findsNothing);
      pending.complete(_response(_appointments(6)));
      await tester.pumpAndSettle();
      expect(find.text('Συνολικά ραντεβού: 0'), findsOneWidget);
      expect(find.textContaining('75.00'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await api.events.close();
      await api.sessions.close();
    },
  );
}
