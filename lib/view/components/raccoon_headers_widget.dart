import 'package:expandable/expandable.dart';
import 'package:flutter/material.dart';
import 'package:raccoon/model/raccoon_http_call.dart';
import 'package:raccoon/view/components/raccoon_row_widget.dart';
import 'package:raccoon/view/components/raccoon_summary_header.dart';

class RaccoonHeadersWidget extends StatefulWidget {
  const RaccoonHeadersWidget({
    super.key,
    required this.call,
    this.onReplay,
    this.isReplaying = false,
  });

  final RaccoonHttpCall call;
  final VoidCallback? onReplay;
  final bool isReplaying;

  @override
  State<RaccoonHeadersWidget> createState() => _RaccoonHeadersWidgetState();
}

class _RaccoonHeadersWidgetState extends State<RaccoonHeadersWidget> {
  late final ExpandableController _generalController;

  @override
  void initState() {
    super.initState();
    _generalController = ExpandableController(initialExpanded: true);
  }

  @override
  void dispose() {
    _generalController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final call = widget.call;
    final requestHeader = (call.request?.headers ?? const <String, String>{})
        .entries
        .map((entry) => {entry.key: entry.value})
        .toList();

    final responseHeader = (call.response?.headers ?? const <String, String>{})
        .entries
        .map((entry) => {entry.key: entry.value})
        .toList();

    final formDataFields = call.request?.formDataFields ?? const [];
    final formDataFiles = call.request?.formDataFiles ?? const [];

    return SingleChildScrollView(
      child: Column(
        children: [
          // Summary Header
          RaccoonSummaryHeader(
            call: call,
            onReplay: widget.onReplay,
            isReplaying: widget.isReplaying,
          ),
          // Rest of the content
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              children: [
                ExpandablePanel(
                  controller: _generalController,
                  theme: const ExpandableThemeData(
                    headerAlignment: ExpandablePanelHeaderAlignment.center,
                  ),
                  header: const Text(
                    "General",
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 16,
                    ),
                  ),
                  collapsed: const SizedBox.shrink(),
                  expanded: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      RaccoonRowWidget(
                        title: "Request URL",
                        body: call.uri,
                      ),
                      const SizedBox(height: 8),
                      RaccoonRowWidget(
                        title: "Request Method",
                        body: call.method,
                      ),
                      const SizedBox(height: 8),
                      RaccoonRowWidget(
                        title: "Status Code",
                        body: call.response?.status?.toString() ?? '-',
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                ExpandablePanel(
                  theme: const ExpandableThemeData(
                    headerAlignment: ExpandablePanelHeaderAlignment.center,
                  ),
                  header: const Text(
                    "Request Headers",
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 16,
                    ),
                  ),
                  collapsed: const SizedBox.shrink(),
                  expanded: ListView.separated(
                    primary: false,
                    padding: EdgeInsets.zero,
                    shrinkWrap: true,
                    itemCount: requestHeader.length,
                    itemBuilder: (context, index) {
                      var map = requestHeader[index];
                      return RaccoonRowWidget(
                        title: map.keys.first,
                        body: map.values.first,
                      );
                    },
                    separatorBuilder: (BuildContext context, int index) {
                      return const SizedBox(height: 4);
                    },
                  ),
                ),
                const SizedBox(height: 8),
                ExpandablePanel(
                  theme: const ExpandableThemeData(
                    headerAlignment: ExpandablePanelHeaderAlignment.center,
                  ),
                  header: const Text(
                    "Response Headers",
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 16,
                    ),
                  ),
                  collapsed: const SizedBox.shrink(),
                  expanded: ListView.separated(
                    primary: false,
                    padding: EdgeInsets.zero,
                    shrinkWrap: true,
                    itemCount: responseHeader.length,
                    itemBuilder: (context, index) {
                      var map = responseHeader[index];
                      return RaccoonRowWidget(
                        title: map.keys.first,
                        body: map.values.first,
                      );
                    },
                    separatorBuilder: (BuildContext context, int index) {
                      return const SizedBox(height: 4);
                    },
                  ),
                ),
                if (formDataFields.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  ExpandablePanel(
                    theme: const ExpandableThemeData(
                      headerAlignment: ExpandablePanelHeaderAlignment.center,
                    ),
                    header: const Text(
                      "Form Data Field",
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 16,
                      ),
                    ),
                    collapsed: const SizedBox.shrink(),
                    expanded: ListView.separated(
                      primary: false,
                      padding: EdgeInsets.zero,
                      shrinkWrap: true,
                      itemCount: formDataFields.length,
                      itemBuilder: (context, index) {
                        var map = formDataFields[index];
                        return RaccoonRowWidget(
                          title: map.name,
                          body: map.value,
                        );
                      },
                      separatorBuilder: (BuildContext context, int index) {
                        return const SizedBox(height: 4);
                      },
                    ),
                  ),
                ],
                if (formDataFiles.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  ExpandablePanel(
                    theme: const ExpandableThemeData(
                      headerAlignment: ExpandablePanelHeaderAlignment.center,
                    ),
                    header: const Text(
                      "Form Data Files",
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 16,
                      ),
                    ),
                    collapsed: const SizedBox.shrink(),
                    expanded: ListView.separated(
                      primary: false,
                      padding: EdgeInsets.zero,
                      shrinkWrap: true,
                      itemCount: formDataFiles.length,
                      itemBuilder: (context, index) {
                        var map = formDataFiles[index];
                        return RaccoonRowWidget(
                          title: map.fileName ?? "",
                          body: map.contentType,
                        );
                      },
                      separatorBuilder: (BuildContext context, int index) {
                        return const SizedBox(height: 4);
                      },
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
