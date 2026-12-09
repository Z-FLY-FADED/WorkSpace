import 'package:flutter/material.dart';
import '../../shared/widgets/atlas_widgets.dart';
import '../workspace/workspace_controller.dart';
import '../explore/source_inbox.dart';
import 'engineering_digest_page.dart';

class IndustryPage extends StatelessWidget {
  const IndustryPage({super.key, required this.controller});
  final WorkspaceController controller;
  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 2,
    child: Column(
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(24, 24, 24, 17),
          child: AtlasPageHeader(title: '行业速览', subtitle: '追踪开源版本、工程实践与行业资讯。'),
        ),
        const TabBar(
          tabs: [
            Tab(text: '开源与工程'),
            Tab(text: '资讯与订阅'),
          ],
        ),
        Expanded(
          child: TabBarView(
            children: [
              EngineeringDigestPage(controller: controller),
              SourceInbox(controller: controller, purpose: 'industry'),
            ],
          ),
        ),
      ],
    ),
  );
}
