import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:scheldule/providers/employee/empoyee_provider.dart';
import 'package:scheldule/providers/ui_preferences/ui_preferences_provider.dart';
import 'package:scheldule/repositories/api_client.dart';
import 'package:scheldule/repositories/appointment_repository.dart';
import 'package:scheldule/repositories/employee_repository.dart';
import 'package:scheldule/repositories/ui_preferences_repository.dart';
import 'package:scheldule/screens/calendar/syncfusion_calendar.dart';
import 'package:scheldule/styling/themes/app_theme.dart';
import 'package:syncfusion_flutter_calendar/calendar.dart';
import 'package:scheldule/screens/calendar/widgets/calendar_layout_picker.dart';
import 'package:scheldule/screens/responsive_ui/appointments/appointment_editor.dart';

void main() {
  for (final width in [390.0, 768.0, 1280.0]) {
    for (final brightness in Brightness.values) {
      testWidgets(
        'calendar header navigates to older months at $width in $brightness',
        (tester) async {
          tester.view.physicalSize = Size(width, 900);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final api = ApiClient(
            baseUrl: 'http://localhost/api/v1',
            client: MockClient((request) async {
              final Object data = request.url.path.contains('/store') ? {} : [];
              return http.Response(jsonEncode({'data': data}), 200);
            }),
          );
          final preferences = UiPreferencesProvider(
            repository: UiPreferencesRepository(apiClient: api),
          );
          await preferences.setValue('calendar_layout', 'workWeek');
          final employees = EmployeeProvider(
            employeeRepository: EmployeeRepository(apiClient: api),
          );
          await tester.pumpWidget(
            MultiProvider(
              providers: [
                Provider.value(value: api),
                Provider(create: (_) => AppointmentRepository(apiClient: api)),
                ChangeNotifierProvider.value(value: employees),
                ChangeNotifierProvider.value(value: preferences),
              ],
              child: MaterialApp(
                theme: buildAppTheme(brightness),
                home: const Scaffold(body: SyncFusionCalendar()),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final calendar = find.byType(SfCalendar);
          final now = DateTime(2026, 12, 7);
          final older = DateTime(now.year, now.month - 5, 1);
          final picker = find.byWidgetPredicate(
            (w) => w.runtimeType.toString() == 'SfDateRangePicker',
          );
          for (final layout in CalendarLayout.values) {
            await preferences.setValue('calendar_layout', layout.key);
            await tester.pumpAndSettle();
            final controller = tester.widget<SfCalendar>(calendar).controller!;
            controller.displayDate = now;
            await tester.pumpAndSettle();
            final header = find
                .descendant(
                  of: find.descendant(
                    of: calendar,
                    matching: find.byWidgetPredicate(
                      (w) => w.runtimeType.toString() == '_CalendarHeaderView',
                    ),
                  ),
                  matching: find.byWidgetPredicate(
                    (w) => w.runtimeType.toString() == 'Text',
                  ),
                )
                .first;
            expect(header, findsOneWidget);
            await tester.tap(header);
            // The parent also handles double taps for appointment creation.
            await tester.pump(const Duration(milliseconds: 400));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            expect(picker, findsOneWidget);
            if (layout.view != CalendarView.month &&
                layout.view != CalendarView.timelineMonth) {
              final rect = tester.getRect(picker);
              await tester.tapAt(rect.topLeft + Offset(rect.width * .3, 20));
              await tester.pump(const Duration(milliseconds: 400));
              await tester.pumpAndSettle();
            }
            // Year view provides the 12 months in three columns and four rows.
            final months = find
                .descendant(
                  of: picker,
                  matching: find.byWidgetPredicate(
                    (w) => w.runtimeType.toString() == 'YearView',
                  ),
                )
                .at(1);
            expect(months, findsOneWidget);
            final rect = tester.getRect(months);
            final index = older.month - 1;
            await tester.tapAt(
              rect.topLeft +
                  Offset(
                    (index % 3 + .5) * rect.width / 3,
                    (index ~/ 3 + .5) * rect.height / 4,
                  ),
            );
            await tester.pump(const Duration(milliseconds: 400));
            await tester.pumpAndSettle();
            if (picker.evaluate().isNotEmpty) {
              final days = find
                  .descendant(
                    of: picker,
                    matching: find.byWidgetPredicate(
                      (w) => w.runtimeType.toString() == 'MonthView',
                    ),
                  )
                  .at(1);
              final rect = tester.getRect(days);
              // A Wednesday in the middle of the month is a valid working day.
              await tester.tapAt(
                rect.topLeft + Offset(rect.width * 2.5 / 7, rect.height * .45),
              );
              await tester.pump(const Duration(milliseconds: 400));
              await tester.pumpAndSettle();
            }
            expect(picker, findsNothing);
            expect(
              controller.displayDate!.year,
              older.year,
              reason: layout.key,
            );
            expect(
              controller.displayDate!.month,
              older.month,
              reason: layout.key,
            );
            expect(controller.view, layout.view);
            expect(
              preferences.value('calendar_layout', fallback: 'day'),
              layout.key,
            );
            expect(find.byType(AppointmentEditor), findsNothing);
            expect(tester.takeException(), isNull);
          }
          await tester.pumpWidget(const SizedBox.shrink());
          employees.dispose();
          preferences.dispose();
        },
      );
    }
  }
}
