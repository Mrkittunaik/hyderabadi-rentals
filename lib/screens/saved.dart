import 'package:material_ui/material_ui.dart';

import '../store.dart';
import '../ui.dart';
import 'explore.dart';
import 'shell.dart';

class SavedTab extends StatelessWidget {
  const SavedTab({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.store, list = s.savedLive;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(children: [
          const TopBar(),
          Expanded(
            child: CustomScrollView(slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
                sliver: SliverList.list(children: [
                  const T.h1('Saved', align: TextAlign.center),
                  if (list.isNotEmpty) ...[gap4, const Sub('Homes leave this list when their 7 days end.', align: TextAlign.center)],
                  if (list.isEmpty) Empty('heart', 'Nothing saved yet', 'Tap the heart on a home to keep it here.', action: 'Explore homes', onTap: () => s.explore(cat: 'all')),
                ]),
              ),
              if (list.isNotEmpty) ListingGrid(list),
            ]),
          ),
        ]),
      ),
    );
  }
}
