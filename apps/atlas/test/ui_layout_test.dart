import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:atlas_workspace/core/theme/atlas_theme.dart';
import 'package:atlas_workspace/core/asset_catalog.dart';
import 'package:atlas_workspace/features/knowledge/knowledge_page.dart';
import 'package:atlas_workspace/features/industry/industry_page.dart';
import 'package:atlas_workspace/features/career/career_page.dart';
import 'package:atlas_workspace/features/career/live_jobs.dart';
import 'package:atlas_workspace/features/planning/planning.dart' show dayKey;
import 'package:atlas_workspace/features/learning/daily_lesson_page.dart';
import 'package:atlas_workspace/features/learning/language_hub_page.dart';
import 'package:atlas_workspace/features/knowledge/knowhow_view.dart';
import 'package:atlas_workspace/features/auth/login_page.dart';
import 'package:atlas_workspace/features/workspace/dashboard_page.dart';
import 'package:atlas_workspace/features/workspace/entity.dart';
import 'package:atlas_workspace/features/workspace/workspace_controller.dart';
import 'package:atlas_workspace/features/workspace/workspace_frame.dart';
import 'package:atlas_workspace/shared/widgets/collection_page.dart';
import 'auth_test.dart' show TestAuthService;
import 'controller_test.dart' show FakeRepository;
import 'package:http/testing.dart';
import 'package:atlas_workspace/core/app_version.dart';
import 'package:atlas_workspace/features/updates/update_page.dart';
import 'package:atlas_workspace/features/updates/update_manifest.dart';
import 'package:atlas_workspace/features/updates/update_service.dart';
import 'helpers/update_fixture.dart';

// Fixtures stay in the test runner; they are never uploaded or shipped in the app.
FakeRepository previewRepository() => FakeRepository()
  ..rows.addAll([
    const WorkspaceEntity(
      id: 'profile',
      kind: 'profiles',
      payload: {'display_name': '体验账号', 'motto': '保持好奇，专注每一次小小的进步。'},
    ),
    const WorkspaceEntity(
      id: 'task1',
      kind: 'tasks',
      payload: {
        'title': '整理项目技术文档',
        'detail': '梳理关键问题，记录下一步的实施思路。',
        'priority': '优先',
        'horizon': '今日',
        'project_id': 'project1',
      },
    ),
    const WorkspaceEntity(
      id: 'task2',
      kind: 'tasks',
      payload: {'title': '阅读一篇专业资料并记录心得', 'priority': '一般', 'horizon': '本周'},
    ),
    const WorkspaceEntity(
      id: 'task3',
      kind: 'tasks',
      payload: {'title': '准备本周的进展回顾', 'priority': '一般', 'horizon': '本周'},
    ),
    const WorkspaceEntity(
      id: 'task4',
      kind: 'tasks',
      payload: {'title': '归档已完成的工作', 'done': true, 'horizon': '今日'},
    ),
    const WorkspaceEntity(
      id: 'project1',
      kind: 'projects',
      payload: {
        'title': '个人知识体系整理',
        'status': '进行中',
        'stage': '资料整理',
        'next_milestone': '完成第一阶段的分类',
        'progress': 35,
      },
    ),
    const WorkspaceEntity(
      id: 'project2',
      kind: 'projects',
      payload: {
        'title': '新工具探索与实践',
        'status': '进行中',
        'stage': '方案设计',
        'progress': 60,
      },
    ),
    const WorkspaceEntity(
      id: 'knowledge1',
      kind: 'knowledge',
      payload: {'title': '从问题出发，建立知识之间的联系', 'primary_category': '学习方法'},
    ),
    const WorkspaceEntity(
      id: 'knowledge2',
      kind: 'knowledge',
      payload: {'title': '项目复盘中的三个关键问题', 'primary_category': '项目管理'},
    ),
    const WorkspaceEntity(
      id: 'note1',
      kind: 'quick_notes',
      payload: {'content': '把零散的想法整理成可执行的下一步。', 'status': '待整理'},
    ),
  ]);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final evidence = Platform.environment['ATLAS_UI_EVIDENCE'];
  setUpAll(() async {
    await AssetCatalog.load();
    if (evidence == null) return;
    final bytes = await File('C:/Windows/Fonts/msyh.ttc').readAsBytes();
    for (final family in ['Roboto', 'Microsoft YaHei UI']) {
      await (FontLoader(
        family,
      )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
    }
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
    final codeFont = await File('C:/Windows/Fonts/consola.ttf').readAsBytes();
    await (FontLoader(
      'Consolas',
    )..addFont(Future.value(ByteData.sublistView(codeFont)))).load();
  });

  Future<void> capture(WidgetTester tester, GlobalKey key, String name) async {
    if (evidence == null) return;
    // Asset decoding runs outside the fake test clock. Wait for visible images
    // before capturing so the first screenshot includes the brand artwork.
    await tester.runAsync(() async {
      for (final element in find.byType(Image).evaluate()) {
        await precacheImage((element.widget as Image).image, element);
      }
    });
    await tester.pump();
    await tester.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 1.5);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      await Directory(evidence).create(recursive: true);
      await File(
        '$evidence/$name.png',
      ).writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
  }

  Widget application(
    GlobalKey key,
    Widget home, {
    double scale = 1,
    TargetPlatform? platform,
  }) => RepaintBoundary(
    key: key,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: evidence == null
          ? buildAtlasTheme().copyWith(platform: platform)
          : buildAtlasTheme().copyWith(
              platform: platform,
              textTheme: buildAtlasTheme().textTheme.apply(
                fontFamily: 'Microsoft YaHei UI',
              ),
              primaryTextTheme: buildAtlasTheme().primaryTextTheme.apply(
                fontFamily: 'Microsoft YaHei UI',
              ),
              appBarTheme: buildAtlasTheme().appBarTheme.copyWith(
                titleTextStyle: buildAtlasTheme().appBarTheme.titleTextStyle
                    ?.copyWith(fontFamily: 'Microsoft YaHei UI'),
              ),
              chipTheme: buildAtlasTheme().chipTheme.copyWith(
                labelStyle: const TextStyle(
                  fontFamily: 'Microsoft YaHei UI',
                  fontSize: 12,
                  color: AtlasColors.text,
                ),
              ),
            ),
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [Locale('zh', 'CN')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: home,
    ),
  );

  for (final (size, scale, name) in [
    (const Size(1440, 1000), 1.0, 'updates-desktop'),
    (const Size(390, 844), 1.0, 'updates-phone'),
    (const Size(360, 800), 1.4, 'updates-large-text'),
  ]) {
    testWidgets('Update details and downloads fit $name', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final key = GlobalKey();
      final service = AppUpdateService(
        client: MockClient((_) async => updateResponse(updateFixture())),
      );
      await tester.pumpWidget(
        application(
          key,
          Scaffold(
            body: AppUpdatePage(
              service: service,
              versionLoader: () async =>
                  InstalledAppVersion(AppVersion.parse('0.5.2'), 9),
              platform: size.width > 800
                  ? UpdatePlatform.windows
                  : UpdatePlatform.android,
              openUrl: (_) async => true,
              beforeDownload: () async => '已完成更新前加密备份，共 31 条记录。',
              exportBackup: () async => true,
            ),
          ),
          scale: scale,
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('检查更新'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('检查更新'));
      await tester.pumpAndSettle();
      expect(find.text('有新版本可以更新'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await capture(tester, key, name);
      if (size.width < 800) {
        await tester.ensureVisible(find.text('下载更新'));
        await tester.pumpAndSettle();
        await capture(tester, key, '$name-download');
      }
    });
  }

  for (final (size, scale, name) in [
    (const Size(1440, 1000), 1.0, 'dashboard-desktop'),
    (const Size(1024, 768), 1.0, 'dashboard-compact-desktop'),
    (const Size(390, 844), 1.0, 'dashboard-phone'),
    (const Size(768, 1024), 1.0, 'dashboard-tablet'),
    (const Size(320, 720), 1.0, 'dashboard-small-phone'),
    (const Size(360, 800), 1.4, 'dashboard-large-text'),
  ]) {
    testWidgets('Workspace navigation and dashboard fit $name', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final controller = WorkspaceController(previewRepository());
      await controller.start();
      var page = 'home';
      final key = GlobalKey();
      await tester.pumpWidget(
        application(
          key,
          StatefulBuilder(
            builder: (context, setState) => WorkspaceFrame(
              controller: controller,
              page: page,
              userName: '体验账号',
              onNavigate: (value) => setState(() => page = value),
              onLogout: () {},
              child: page == 'home'
                  ? DashboardPage(
                      controller: controller,
                      onNavigate: (value) => setState(() => page = value),
                    )
                  : CollectionPage(controller: controller, kind: page),
            ),
          ),
          scale: scale,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('待推进任务'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await capture(tester, key, name);
      if (size.width < 1080) {
        await tester.tap(find.byIcon(Icons.grid_view_rounded));
        await tester.pumpAndSettle();
        expect(find.byType(Drawer), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('数据与恢复'),
          200,
          scrollable: find.descendant(
            of: find.byType(Drawer),
            matching: find.byType(Scrollable),
          ),
        );
        await tester.tap(find.text('数据与恢复'));
        await tester.pumpAndSettle();
        expect(page, 'data');
        expect(find.byType(Drawer), findsNothing);
        expect(tester.takeException(), isNull);
      }
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
    });
  }

  for (final (size, name) in [
    (const Size(1365, 900), 'login-desktop'),
    (const Size(390, 844), 'login-phone'),
  ]) {
    testWidgets('Username form remains usable on $name', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final key = GlobalKey();
      await tester.pumpWidget(
        application(key, LoginPage(auth: TestAuthService())),
      );
      await tester.pumpAndSettle();
      expect(find.byType(TextFormField), findsNWidgets(2));
      expect(tester.takeException(), isNull);
      await capture(tester, key, name);
      if (size.width < 600) {
        tester.view.viewInsets = const FakeViewPadding(bottom: 300);
        await tester.tap(find.byType(TextFormField).last);
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.widgetWithText(FilledButton, '登录'));
        expect(tester.takeException(), isNull);
        tester.view.resetViewInsets();
      }
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('Task search can be cleared without hiding records', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = WorkspaceController(previewRepository());
    await controller.start();
    final key = GlobalKey();
    Widget tasks() => WorkspaceFrame(
      controller: controller,
      page: 'tasks',
      onNavigate: (_) {},
      onLogout: () {},
      child: CollectionPage(controller: controller, kind: 'tasks'),
    );
    await tester.pumpWidget(application(key, tasks()));
    await tester.pumpAndSettle();
    await capture(tester, key, 'tasks-phone');
    tester.view.physicalSize = const Size(360, 800);
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpWidget(application(key, tasks(), scale: 1.4));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '不存在的记录');
    await tester.pumpAndSettle();
    expect(find.text('没有匹配的记录'), findsOneWidget);
    await tester.tap(find.byTooltip('清空搜索'));
    await tester.pumpAndSettle();
    expect(find.text('整理项目技术文档'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });

  for (final (page, size, name) in [
    ('projects', const Size(1440, 1000), 'projects-desktop'),
    ('projects', const Size(390, 844), 'projects-phone'),
    ('quick_notes', const Size(1440, 1000), 'notes-desktop'),
    ('quick_notes', const Size(390, 844), 'notes-phone'),
    ('knowledge', const Size(1440, 1000), 'knowledge-desktop'),
    ('knowledge', const Size(390, 844), 'knowledge-phone'),
    ('en', const Size(1440, 1000), 'lesson-desktop'),
    ('home', const Size(1440, 1000), 'dashboard-empty-desktop'),
  ]) {
    testWidgets('Content-specific warm layout fits $name', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final controller = WorkspaceController(
        page == 'home' ? FakeRepository() : previewRepository(),
      );
      await controller.start();
      final key = GlobalKey();
      final body = switch (page) {
        'knowledge' => KnowledgePage(controller: controller),
        'en' => DailyLessonPage(language: 'en', controller: controller),
        'home' => DashboardPage(controller: controller, onNavigate: (_) {}),
        _ => CollectionPage(controller: controller, kind: page),
      };
      await tester.pumpWidget(
        application(
          key,
          WorkspaceFrame(
            controller: controller,
            page: page,
            onNavigate: (_) {},
            onLogout: () {},
            child: body,
          ),
          platform: page == 'knowledge' && size.width > 800
              ? TargetPlatform.windows
              : null,
        ),
      );
      if (page == 'en') {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 300)),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();
      if (page == 'projects') expect(find.text('35%'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await capture(tester, key, name);
      if (page == 'knowledge') {
        final tabs = tester.widget<TabBar>(find.byType(TabBar));
        expect(tabs.tabs.cast<Tab>().map((tab) => tab.text), ['知识库', '我的收藏']);
        final library = find.byKey(const PageStorageKey('knowledge-library'));
        final map = find.byType(InteractiveViewer);
        final search = find.widgetWithText(TextField, '搜索问题、操作或关键词');
        expect(
          tester.getBottomLeft(map).dy,
          lessThan(tester.getTopLeft(search).dy),
        );
        final scrollable = find
            .descendant(of: library, matching: find.byType(Scrollable))
            .first;
        final scroll = tester.state<ScrollableState>(scrollable).position;
        final transform = tester
            .widget<InteractiveViewer>(map)
            .transformationController!;
        final canvas = find.descendant(
          of: map,
          matching: find.byType(CustomPaint),
        );
        List<CustomPainterSemantics> nodes() => tester
            .widget<CustomPaint>(canvas)
            .painter!
            .semanticsBuilder!(tester.getSize(canvas));
        final box = tester.renderObject<RenderBox>(canvas);
        final mapCenter = tester.getCenter(map);
        final desktop = size.width > 800;
        final pointerKind = desktop
            ? PointerDeviceKind.mouse
            : PointerDeviceKind.touch;

        expect(
          tester.getSize(map).height,
          greaterThanOrEqualTo(desktop ? 380 : 300),
        );
        final initialNodes = nodes();
        final nodeBounds = initialNodes
            .map((node) => node.rect)
            .reduce((bounds, rect) => bounds.expandToInclude(rect));
        expect(nodeBounds.width / nodeBounds.height, closeTo(1, .18));

        final initialNode = initialNodes.first.rect.center;
        final orbit = await tester.startGesture(
          box.localToGlobal(initialNode),
          kind: pointerKind,
        );
        await orbit.moveBy(const Offset(42, 0));
        await tester.pump();
        final turnedNode = nodes().first.rect.center;
        expect(turnedNode.dx, isNot(closeTo(initialNode.dx, 1)));
        await orbit.moveBy(const Offset(0, 32));
        await orbit.up();
        await tester.pumpAndSettle();
        final rotatedNode = nodes().first.rect.center;
        expect(rotatedNode.dy, isNot(closeTo(turnedNode.dy, 1)));
        expect(transform.value.getMaxScaleOnAxis(), 1);
        expect(transform.value.getTranslation().length, 0);
        expect(scroll.pixels, 0);
        expect(tabs.controller!.index, 0);
        expect(find.byType(KnowledgeReaderPage), findsNothing);

        if (desktop) {
          await tester.sendEventToBinding(
            PointerScrollEvent(
              position: mapCenter,
              scrollDelta: const Offset(0, -120),
            ),
          );
          await tester.pump();
          final scale = transform.value.getMaxScaleOnAxis();
          expect(scale, greaterThan(1));
          await tester.sendEventToBinding(
            PointerScrollEvent(
              position: mapCenter,
              scrollDelta: const Offset(0, 40),
            ),
          );
          await tester.pump();
          expect(transform.value.getMaxScaleOnAxis(), lessThan(scale));
          expect(scroll.pixels, 0);
        } else {
          final left = await tester.startGesture(
            mapCenter - const Offset(35, 0),
          );
          final right = await tester.startGesture(
            mapCenter + const Offset(35, 0),
          );
          await left.moveBy(const Offset(-35, 0));
          await right.moveBy(const Offset(35, 0));
          await tester.pump();
          expect(transform.value.getMaxScaleOnAxis(), greaterThan(1));
          await left.up();
          await right.up();
          await tester.pumpAndSettle();
        }
        expect(nodes().first.rect.center, rotatedNode);

        await tester.tap(find.byTooltip('切换为拖动平移'));
        await tester.pump();
        final translation = transform.value.getTranslation();
        final drag = await tester.startGesture(mapCenter, kind: pointerKind);
        await drag.moveBy(const Offset(0, 14));
        await drag.moveBy(const Offset(28, 38));
        await drag.up();
        await tester.pumpAndSettle();
        expect(transform.value.getTranslation().y, greaterThan(translation.y));
        expect(scroll.pixels, 0);
        expect(nodes().first.rect.center, rotatedNode);

        await tester.tap(find.byTooltip('切换为拖动旋转'));
        await tester.pump();
        final node = nodes().firstWhere(
          (node) => tester
              .getRect(map)
              .deflate(10)
              .contains(box.localToGlobal(node.rect.center)),
        );
        await tester.tapAt(box.localToGlobal(node.rect.center));
        await tester.pumpAndSettle();
        final reader = find.byType(KnowledgeReaderPage);
        expect(
          tester.widget<KnowledgeReaderPage>(reader).payload['title'],
          node.properties.label,
        );
        Navigator.of(tester.element(reader)).pop();
        await tester.pumpAndSettle();

        await tester.tap(find.byTooltip('重置知识地图'));
        await tester.pump();
        expect(transform.value.getMaxScaleOnAxis(), 1);
        expect(transform.value.getTranslation().length, 0);
        expect(nodes().first.rect.center, initialNode);
        await tester.tap(find.byTooltip('放大知识地图'));
        await tester.pump();
        expect(transform.value.getMaxScaleOnAxis(), greaterThan(1));
        await tester.tap(find.byTooltip('缩小知识地图'));
        await tester.pump();
        expect(transform.value.getMaxScaleOnAxis(), closeTo(1, .001));

        final libraryBounds = tester.getRect(library);
        await tester.dragFrom(
          Offset(libraryBounds.right - 10, libraryBounds.bottom - 40),
          const Offset(0, -480),
        );
        await tester.pumpAndSettle();
        expect(scroll.pixels, greaterThan(0));
        expect(
          find.widgetWithText(InkWell, '打开阅读').hitTestable(),
          findsWidgets,
        );
        await tester.tap(find.text('我的收藏'));
        await tester.pumpAndSettle();
        expect(find.text('从问题出发，建立知识之间的联系'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
    });
  }

  testWidgets('Finds a new guide and opens its related guide', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = WorkspaceController(FakeRepository());
    await controller.start();
    await tester.pumpWidget(
      application(
        GlobalKey(),
        Scaffold(body: KnowledgePage(controller: controller)),
      ),
    );
    await tester.pumpAndSettle();

    final search = find.widgetWithText(TextField, '搜索问题、操作或关键词');
    await tester.ensureVisible(search);
    await tester.enterText(search, '  DLC   双速率 ');
    await tester.pumpAndSettle();
    final book = find.text('STM32 CAN FD：双速率、DLC 与台架联调');
    final library = find.byKey(const PageStorageKey('knowledge-library'));
    final scrollable = find
        .descendant(of: library, matching: find.byType(Scrollable))
        .first;
    await tester.scrollUntilVisible(book, 180, scrollable: scrollable);
    await tester.tap(book);
    await tester.pumpAndSettle();
    expect(find.text('从经典 CAN 逐步调通 CAN FD'), findsOneWidget);
    expect(find.text('80 MHz 内核时钟如何得到 500 kbit/s 和 2 Mbit/s？'), findsOneWidget);

    final linkedGuide = find.widgetWithText(
      ListTile,
      'STM32 CAN 通信：物理层到协议层的故障诊断',
    );
    await tester.ensureVisible(linkedGuide);
    await tester.pumpAndSettle();
    await tester.tap(linkedGuide);
    await tester.pumpAndSettle();
    expect(find.text('按物理层到协议层排查 CAN 不通信'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });

  for (final (size, scale, name) in [
    (const Size(1440, 1000), 1.0, 'knowhow-reader-desktop'),
    (const Size(390, 844), 1.0, 'knowhow-reader-phone'),
    (const Size(360, 800), 1.4, 'knowhow-reader-large-text'),
  ]) {
    testWidgets('Know-how reader diagrams and steps fit $name', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final controller = WorkspaceController(FakeRepository());
      await controller.start();
      final catalog = await tester.runAsync(AssetCatalog.load);
      final book = Map<String, dynamic>.from(
        (catalog!['knowledge'] as List).first as Map,
      );
      final key = GlobalKey();
      await tester.pumpWidget(
        application(
          key,
          KnowledgeReaderPage(controller: controller, payload: book),
          scale: scale,
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await tester.pumpAndSettle();
      expect(find.byType(KnowhowView), findsOneWidget);
      expect(find.text('原理详解'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await capture(tester, key, name);
      await tester.ensureVisible(find.text('看图理解'));
      await tester.pumpAndSettle();
      await capture(tester, key, '$name-diagram');
      if (size.width > 800) {
        final zoom = find.text('放大原理图');
        await tester.ensureVisible(zoom);
        await tester.tap(zoom);
        await tester.pumpAndSettle();
        expect(find.byType(InteractiveViewer), findsOneWidget);
        await capture(tester, key, '$name-zoom');
        Navigator.of(tester.element(find.byType(InteractiveViewer))).pop();
        await tester.pumpAndSettle();
      }
      await tester.ensureVisible(find.byKey(const ValueKey('knowhow-step-1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('knowhow-step-1')));
      await tester.pumpAndSettle();
      expect(find.text('2 / 4 · 生成初始轨迹'), findsOneWidget);
      await tester.ensureVisible(find.text('按步骤动手'));
      await tester.pumpAndSettle();
      await capture(tester, key, '$name-steps');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
    });
  }

  for (final (size, scale, name) in [
    (const Size(1440, 1000), 1.0, 'languages-desktop'),
    (const Size(390, 844), 1.0, 'languages-phone'),
    (const Size(360, 800), 1.4, 'languages-large-text'),
  ]) {
    testWidgets('Language hub fits $name', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final controller = WorkspaceController(previewRepository());
      await controller.start();
      final key = GlobalKey();
      await tester.pumpWidget(
        application(
          key,
          WorkspaceFrame(
            controller: controller,
            page: 'languages',
            onNavigate: (_) {},
            onLogout: () {},
            child: LanguageHubPage(controller: controller, onNavigate: (_) {}),
          ),
          scale: scale,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await capture(tester, key, name);
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
    });
  }
  testWidgets('Workspace search opens the matching saved record', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = WorkspaceController(previewRepository());
    await controller.start();
    await tester.pumpWidget(
      application(
        GlobalKey(),
        WorkspaceFrame(
          controller: controller,
          page: 'home',
          onNavigate: (_) {},
          onLogout: () {},
          child: DashboardPage(controller: controller, onNavigate: (_) {}),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.byType(TextField),
      ),
      '技术文档 关键问题',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, '笔记与知识'));
    await tester.pumpAndSettle();
    expect(find.text('没有匹配结果'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, '任务与项目'));
    await tester.pumpAndSettle();
    final result = find.descendant(
      of: find.byType(Dialog),
      matching: find.text('整理项目技术文档'),
    );
    expect(result, findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.byType(TextField),
      ),
    );
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(find.byType(EntityDetailPage), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });

  testWidgets('Phone quick capture saves a note from another module', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = FakeRepository();
    final controller = WorkspaceController(repository);
    await controller.start();
    await tester.pumpWidget(
      application(
        GlobalKey(),
        WorkspaceFrame(
          controller: controller,
          page: 'tasks',
          onNavigate: (_) {},
          onLogout: () {},
          child: CollectionPage(controller: controller, kind: 'tasks'),
        ),
      ),
    );
    await tester.tap(find.byTooltip('快速新建'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: find.byType(SimpleDialog), matching: find.text('笔记')),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, '随手记录验证');
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(repository.rows.single.kind, 'quick_notes');
    expect(repository.rows.single.text('content'), '随手记录验证');
    expect(find.text('个人任务'), findsWidgets);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });

  for (final (size, name) in [
    (const Size(1440, 1000), 'engineering-digest-desktop'),
    (const Size(390, 844), 'engineering-digest-phone'),
  ]) {
    testWidgets('Engineering digest shows seeded releases and searches $name', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final controller = WorkspaceController(FakeRepository());
      await controller.refresh();
      final key = GlobalKey();
      await tester.runAsync(() async {
        await Future.wait([
          rootBundle.loadString('assets/engineering_sources.json'),
          rootBundle.loadString('assets/engineering_snapshot.json'),
        ]);
      });
      await tester.pumpWidget(
        application(key, Scaffold(body: IndustryPage(controller: controller))),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 250)),
      );
      await tester.pumpAndSettle();
      expect(find.text('工程晨报'), findsOneWidget);
      expect(find.text('查看 12 个来源'), findsOneWidget);
      await capture(tester, key, name);
      await tester.enterText(find.byType(TextField), 'OpenFAST');
      await tester.pumpAndSettle();
      expect(find.text('显示 6 条 · 按来源时间排序'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
    });
  }

  for (final (size, name) in [
    (const Size(1440, 1000), 'career-desktop'),
    (const Size(390, 844), 'career-phone'),
  ]) {
    testWidgets(
      'Career flow finds, bookmarks and marks a public job on $name',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final repo = FakeRepository();
        final controller = WorkspaceController(repo);
        await controller.refresh();
        final seed = await tester.runAsync(
          () => rootBundle.loadString('assets/career_live_snapshot.json'),
        );
        final job = LiveJobsSnapshot.parse(
          seed!,
        ).postings.firstWhere((row) => row.region == '中国大陆');
        final key = GlobalKey();
        await tester.pumpWidget(
          application(key, Scaffold(body: CareerPage(controller: controller))),
        );
        await tester.pumpAndSettle();
        expect(find.text('新增投递'), findsOneWidget);
        expect(find.text('还没有投递记录'), findsOneWidget);
        await tester.tap(find.text('查看在招岗位'));
        // Mount the jobs tab before waiting for the asset on the real clock.
        await tester.pumpAndSettle();
        await tester.runAsync(() async {
          await rootBundle.loadString('assets/career_live_snapshot.json');
        });
        await tester.pumpAndSettle();
        final search = find.byKey(const ValueKey('live-job-search'));
        expect(search, findsOneWidget);
        await capture(tester, key, '$name-jobs');
        await tester.enterText(search, job.title);
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
        final bookmark = find.text('收藏岗位').first;
        await tester.ensureVisible(bookmark);
        await tester.tap(bookmark);
        await tester.pumpAndSettle();
        expect(repo.rows, hasLength(1));
        expect(repo.rows.single.text('status'), '待投递');
        expect(repo.rows.single.text('posting_url'), job.url);
        final open = find.text('查看投递记录').first;
        await tester.ensureVisible(open);
        await tester.tap(open);
        await tester.pumpAndSettle();
        await tester.tap(find.text('标记已投递'));
        await tester.pumpAndSettle();
        expect(repo.rows.single.text('status'), '已投递');
        expect(repo.rows.single.text('applied_at'), isNotEmpty);
        expect(find.text('待投递 → 已投递'), findsOneWidget);
        await capture(tester, key, '$name-record');
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        controller.dispose();
      },
    );
  }

  testWidgets(
    'Career overview prioritizes due records and opens progress editing',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final today = DateTime.now();
      final repo = FakeRepository()
        ..rows.addAll([
          for (final (
                id,
                company,
                role,
                status,
                dueInDays,
                updatedDaysAgo,
                step,
              )
              in [
                ('late', '示例智造', '结构设计工程师', '面试', -2, 4, '准备技术复试'),
                ('today', '示例机器人', '控制算法工程师', '已投递', 0, 3, '确认笔试安排'),
                ('legacy', '示例实验室', '机器人测试工程师', null, 3, 2, '核对岗位所需材料'),
                ('closed', '示例技术中心', '仿真工程师', '结束', -5, 1, ''),
              ])
            WorkspaceEntity(
              id: id,
              kind: 'applications',
              version: 1,
              updatedAt: today.subtract(Duration(days: updatedDaysAgo)),
              payload: {
                'company': company,
                'role': role,
                'status': ?status,
                if (status != null)
                  'applied_at': dayKey(today.subtract(const Duration(days: 7))),
                'follow_up_on': dayKey(today.add(Duration(days: dueInDays))),
                'next_action': step,
              },
            ),
        ]);
      final controller = WorkspaceController(repo);
      await controller.refresh();
      final key = GlobalKey();
      await tester.pumpWidget(
        application(
          key,
          WorkspaceFrame(
            controller: controller,
            page: 'applications',
            onNavigate: (_) {},
            onLogout: () {},
            child: CareerPage(controller: controller),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final late = find.byKey(const ValueKey('late'));
      final dueToday = find.byKey(const ValueKey('today'));
      final closed = find.byKey(const ValueKey('closed'));
      expect(tester.getTopLeft(late).dy, tester.getTopLeft(dueToday).dy);
      expect(
        tester.getTopLeft(late).dx,
        lessThan(tester.getTopLeft(dueToday).dx),
      );
      expect(find.text('今日跟进'), findsOneWidget);
      await capture(tester, key, 'career-overview-desktop');

      await tester.tap(find.text('需跟进'));
      await tester.pumpAndSettle();
      expect(find.text('共 2 条记录'), findsOneWidget);
      expect(closed, findsNothing);
      await tester.tap(find.descendant(of: late, matching: find.text('更新进展')));
      await tester.pumpAndSettle();
      expect(find.text('编辑 · 简历投递'), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('待投递'));
      await tester.pumpAndSettle();
      expect(find.text('共 1 条记录'), findsOneWidget);
      expect(find.byKey(const ValueKey('legacy')), findsOneWidget);
      await tester.tap(find.text('全部记录'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('投递记录排序'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('最近更新'));
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(closed).dy,
        lessThan(tester.getTopLeft(late).dy),
      );
      await tester.tap(find.byTooltip('投递记录排序'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('跟进优先'));
      await tester.pumpAndSettle();

      tester.view.physicalSize = const Size(390, 970);
      await tester.pumpAndSettle();
      await tester.tap(find.text('需跟进'));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(late).dx, tester.getTopLeft(dueToday).dx);
      expect(
        tester.getTopLeft(late).dy,
        lessThan(tester.getTopLeft(dueToday).dy),
      );
      await capture(tester, key, 'career-overview-phone');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
    },
  );
}
