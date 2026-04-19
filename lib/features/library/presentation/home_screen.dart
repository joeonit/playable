import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../library_controller.dart';
import '../models/library_models.dart';
import '../../player/presentation/player_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final TextEditingController _searchController;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<LibraryController>(
      builder: (context, controller, _) {
        if (_searchController.text != controller.query) {
          _searchController.value = TextEditingValue(
            text: controller.query,
            selection: TextSelection.collapsed(offset: controller.query.length),
          );
        }

        return Scaffold(
          appBar: AppBar(
            title: const Text('Playable'),
            actions: [
              IconButton(
                tooltip: 'Refresh playlists',
                onPressed: controller.busy
                    ? null
                    : () => _runTask(context, () async {
                        await controller.refreshAllSources();
                        return 'Refreshed all sources.';
                      }),
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: controller.busy
                ? null
                : () => _showAddSourceSheet(context),
            icon: const Icon(Icons.add_rounded),
            label: const Text('Add source'),
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: controller.navigationIndex,
            onDestinationSelected: controller.setNavigationIndex,
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.live_tv_outlined),
                selectedIcon: Icon(Icons.live_tv_rounded),
                label: 'Library',
              ),
              NavigationDestination(
                icon: Icon(Icons.favorite_outline_rounded),
                selectedIcon: Icon(Icons.favorite_rounded),
                label: 'Favorites',
              ),
              NavigationDestination(
                icon: Icon(Icons.history_rounded),
                selectedIcon: Icon(Icons.history_toggle_off_rounded),
                label: 'Recent',
              ),
              NavigationDestination(
                icon: Icon(Icons.tune_rounded),
                selectedIcon: Icon(Icons.settings_suggest_rounded),
                label: 'Sources',
              ),
            ],
          ),
          body: Stack(
            children: [
              IndexedStack(
                index: controller.navigationIndex,
                children: [
                  _buildLibraryTab(context, controller),
                  _buildEntryListTab(
                    context: context,
                    title: 'Favorites',
                    description:
                        'Pinned channels and VOD picks from every playlist.',
                    emptyTitle: 'No favorites yet',
                    emptyDescription:
                        'Tap the heart icon on any stream to keep it here.',
                    entries: controller.favoriteEntries,
                  ),
                  _buildRecentTab(context, controller),
                  _buildSourcesTab(context, controller),
                ],
              ),
              if (controller.initializing || controller.busy)
                const Align(
                  alignment: Alignment.topCenter,
                  child: LinearProgressIndicator(minHeight: 2),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildLibraryTab(BuildContext context, LibraryController controller) {
    final selectedSource = controller.selectedSourceId == null
        ? null
        : controller.sourceById(controller.selectedSourceId!);
    final entries = controller.visibleEntries;

    return RefreshIndicator(
      onRefresh: controller.refreshAllSources,
      child: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            sliver: SliverList(
              delegate: SliverChildListDelegate.fixed([
                _buildHeroCard(context, controller),
                const SizedBox(height: 16),
                _buildSourceSelector(context, controller),
                const SizedBox(height: 12),
                TextField(
                  controller: _searchController,
                  onChanged: controller.setQuery,
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search_rounded),
                    hintText: 'Search channels, movies, series, or groups',
                  ),
                ),
                const SizedBox(height: 12),
                _buildTypeChips(controller),
                if (controller.availableGroups.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  _buildGroupControl(context, controller),
                ],
                if (selectedSource?.lastError != null) ...[
                  const SizedBox(height: 12),
                  _buildErrorBanner(selectedSource!.lastError!),
                ],
                const SizedBox(height: 16),
                if (entries.isEmpty)
                  _buildEmptyState(
                    title: 'No streams match these filters',
                    description:
                        'Try another source, clear the search, or load the built-in demo playlist.',
                  ),
              ]),
            ),
          ),
          if (entries.isNotEmpty)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 120),
              sliver: SliverList.builder(
                itemCount: entries.length,
                itemBuilder: (context, index) => _buildEntryCard(
                  context: context,
                  entries: entries,
                  index: index,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildHeroCard(BuildContext context, LibraryController controller) {
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: const LinearGradient(
          colors: [Color(0xFF10203B), Color(0xFF193860), Color(0xFF118C85)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x220E1726),
            blurRadius: 30,
            offset: Offset(0, 14),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'M3U playlists, live TV, VOD, and subtitles.',
              style: theme.textTheme.headlineSmall?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Built for Android testing first, with a Flutter architecture ready for broader cross-platform work.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: const Color(0xFFE5EEF8),
              ),
            ),
            const SizedBox(height: 18),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _StatPill(
                  label: 'Sources',
                  value: controller.sources.length.toString(),
                ),
                _StatPill(
                  label: 'Streams',
                  value: controller.allEntries.length.toString(),
                ),
                _StatPill(
                  label: 'Live',
                  value: controller.liveCount.toString(),
                ),
                _StatPill(label: 'VOD', value: controller.vodCount.toString()),
                _StatPill(
                  label: 'Series',
                  value: controller.seriesCount.toString(),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSourceSelector(
    BuildContext context,
    LibraryController controller,
  ) {
    return Row(
      children: [
        Expanded(
          child: DropdownButtonFormField<String?>(
            initialValue: controller.selectedSourceId,
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.folder_open_rounded),
              hintText: 'Choose a playlist source',
            ),
            items: [
              const DropdownMenuItem<String?>(
                value: null,
                child: Text('All playlists'),
              ),
              ...controller.sources.map(
                (source) => DropdownMenuItem<String?>(
                  value: source.id,
                  child: Text(source.name),
                ),
              ),
            ],
            onChanged: controller.busy ? null : controller.selectSource,
          ),
        ),
        const SizedBox(width: 12),
        FilledButton.tonalIcon(
          onPressed: controller.busy
              ? null
              : () => _showAddSourceSheet(context),
          icon: const Icon(Icons.add_box_outlined),
          label: const Text('Import'),
        ),
      ],
    );
  }

  Widget _buildTypeChips(LibraryController controller) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          ChoiceChip(
            label: const Text('All'),
            selected: controller.activeType == null,
            onSelected: (_) => controller.setActiveType(null),
          ),
          const SizedBox(width: 8),
          ...StreamType.values.map(
            (type) => Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(type.label),
                selected: controller.activeType == type,
                onSelected: (_) => controller.setActiveType(type),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGroupControl(
    BuildContext context,
    LibraryController controller,
  ) {
    final groups = controller.availableGroups;
    // Rendering 1,500 chips is both ugly and slow — switch to a searchable
    // sheet once the list is too long to comfortably scroll as chips.
    if (groups.length > 24) {
      final active = controller.activeGroup;
      return Align(
        alignment: Alignment.centerLeft,
        child: InputChip(
          avatar: const Icon(Icons.filter_alt_outlined, size: 18),
          label: Text(active ?? 'Browse ${groups.length} groups'),
          onPressed: () => _showGroupPickerSheet(context, controller),
          onDeleted: active == null
              ? null
              : () => controller.setActiveGroup(null),
          deleteIcon: active == null ? null : const Icon(Icons.close, size: 18),
        ),
      );
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          ChoiceChip(
            label: const Text('All groups'),
            selected: controller.activeGroup == null,
            onSelected: (_) => controller.setActiveGroup(null),
          ),
          const SizedBox(width: 8),
          ...groups.map(
            (group) => Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(group),
                selected: controller.activeGroup == group,
                onSelected: (_) => controller.setActiveGroup(group),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showGroupPickerSheet(
    BuildContext context,
    LibraryController controller,
  ) {
    final groups = controller.availableGroups;
    final filterController = TextEditingController();
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (sheetContext, setSheetState) {
            final needle = filterController.text.trim().toLowerCase();
            final filtered = needle.isEmpty
                ? groups
                : groups
                      .where((g) => g.toLowerCase().contains(needle))
                      .toList(growable: false);
            return DraggableScrollableSheet(
              expand: false,
              initialChildSize: 0.75,
              maxChildSize: 0.95,
              minChildSize: 0.4,
              builder: (_, scrollController) {
                return Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                  child: Column(
                    children: [
                      Container(
                        width: 48,
                        height: 5,
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.outline,
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: filterController,
                        autofocus: false,
                        onChanged: (_) => setSheetState(() {}),
                        decoration: const InputDecoration(
                          prefixIcon: Icon(Icons.search_rounded),
                          hintText: 'Filter groups',
                        ),
                      ),
                      const SizedBox(height: 12),
                      Expanded(
                        child: ListView.builder(
                          controller: scrollController,
                          itemCount: filtered.length + 1,
                          itemBuilder: (_, index) {
                            if (index == 0) {
                              return ListTile(
                                leading: const Icon(Icons.all_inclusive),
                                title: const Text('All groups'),
                                selected: controller.activeGroup == null,
                                onTap: () {
                                  controller.setActiveGroup(null);
                                  Navigator.of(sheetContext).pop();
                                },
                              );
                            }
                            final group = filtered[index - 1];
                            return ListTile(
                              title: Text(group),
                              selected: controller.activeGroup == group,
                              trailing: controller.activeGroup == group
                                  ? const Icon(Icons.check_rounded)
                                  : null,
                              onTap: () {
                                controller.setActiveGroup(group);
                                Navigator.of(sheetContext).pop();
                              },
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _buildErrorBanner(String message) {
    return Builder(
      builder: (context) {
        final scheme = Theme.of(context).colorScheme;
        return Card(
          color: scheme.errorContainer,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Icon(Icons.warning_amber_rounded, color: scheme.error),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    message,
                    style: TextStyle(color: scheme.onErrorContainer),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildEntryListTab({
    required BuildContext context,
    required String title,
    required String description,
    required String emptyTitle,
    required String emptyDescription,
    required List<PlaylistEntry> entries,
  }) {
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          sliver: SliverList(
            delegate: SliverChildListDelegate.fixed([
              _buildSectionIntro(title: title, description: description),
              const SizedBox(height: 16),
              if (entries.isEmpty)
                _buildEmptyState(
                  title: emptyTitle,
                  description: emptyDescription,
                ),
            ]),
          ),
        ),
        if (entries.isNotEmpty)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 120),
            sliver: SliverList.builder(
              itemCount: entries.length,
              itemBuilder: (context, index) => _buildEntryCard(
                context: context,
                entries: entries,
                index: index,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildRecentTab(BuildContext context, LibraryController controller) {
    final recents = controller.recents;
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          sliver: SliverList(
            delegate: SliverChildListDelegate.fixed([
              _buildSectionIntro(
                title: 'Recent playback',
                description:
                    'Jump back into the channels and VOD items you opened most recently.',
              ),
              const SizedBox(height: 16),
              if (recents.isEmpty)
                _buildEmptyState(
                  title: 'Nothing watched yet',
                  description:
                      'Open any stream and Playable will keep it here for quick return.',
                ),
            ]),
          ),
        ),
        if (recents.isNotEmpty)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 120),
            sliver: SliverList.builder(
              itemCount: recents.length,
              itemBuilder: (_, index) {
                final item = recents[index];
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Card(
                    child: ListTile(
                      contentPadding: const EdgeInsets.all(16),
                      leading: _StreamAvatar(
                        title: item.name,
                        logoUrl: item.logoUrl,
                      ),
                      title: Text(item.name),
                      subtitle: Text(
                        '${item.sourceName} • ${item.groupTitle} • ${DateFormat.MMMd().add_jm().format(item.playedAt.toLocal())}',
                      ),
                      trailing: const Icon(Icons.play_circle_fill_rounded),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => PlayerScreen(
                            queue: controller.recentPlayableEntries,
                            initialIndex: index,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  Widget _buildSourcesTab(BuildContext context, LibraryController controller) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 120),
      children: [
        _buildSectionIntro(
          title: 'Source manager',
          description:
              'Import M3U playlists from URLs or files, refresh them, and remove anything you no longer need.',
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                Text(
                  'What is in this first build',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                SizedBox(height: 8),
                Text('• M3U import from URL, file, or built-in demo playlist'),
                Text('• Live, VOD, and series heuristics for browsing'),
                Text(
                  '• Subtitle-aware playback with external subtitle loading',
                ),
                Text('• Favorites and recent playback'),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        if (controller.sources.isEmpty)
          _buildEmptyState(
            title: 'No sources configured',
            description:
                'Use the import button to add your first IPTV playlist.',
          )
        else
          ...controller.sources.map((source) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              source.name,
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                          ),
                          Chip(label: Text(source.type.label)),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        source.location,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      if (source.lastSyncedAt != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          'Last synced ${DateFormat.MMMd().add_jm().format(source.lastSyncedAt!.toLocal())}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                      if (source.lastError != null) ...[
                        const SizedBox(height: 10),
                        Text(
                          source.lastError!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          FilledButton.tonalIcon(
                            onPressed: controller.busy
                                ? null
                                : () => _runTask(
                                    context,
                                    () => controller.refreshSource(source.id),
                                  ),
                            icon: const Icon(Icons.refresh_rounded),
                            label: const Text('Refresh'),
                          ),
                          FilledButton.tonalIcon(
                            onPressed: controller.busy
                                ? null
                                : () => _runTask(
                                    context,
                                    () => controller.removeSource(source.id),
                                  ),
                            icon: const Icon(Icons.delete_outline_rounded),
                            label: const Text('Remove'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
      ],
    );
  }

  Widget _buildSectionIntro({
    required String title,
    required String description,
  }) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(description),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState({
    required String title,
    required String description,
  }) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            const Icon(Icons.movie_filter_outlined, size: 42),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(description, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }

  Widget _buildEntryCard({
    required BuildContext context,
    required List<PlaylistEntry> entries,
    required int index,
  }) {
    final controller = context.read<LibraryController>();
    final item = entries[index];
    final isFavorite = controller.isFavorite(item.id);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        child: ListTile(
          contentPadding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
          leading: _StreamAvatar(title: item.name, logoUrl: item.logoUrl),
          title: Text(item.name),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _MetaTag(label: item.streamType.label),
                _MetaTag(label: item.groupTitle),
                _MetaTag(label: item.sourceName),
                if (item.subtitleUrls.isNotEmpty)
                  const _MetaTag(label: 'Subtitles'),
                if (item.hasCatchup) const _MetaTag(label: 'Catch-up'),
              ],
            ),
          ),
          trailing: IconButton(
            onPressed: () => controller.toggleFavorite(item),
            icon: Icon(
              isFavorite
                  ? Icons.favorite_rounded
                  : Icons.favorite_outline_rounded,
              color: isFavorite ? Colors.redAccent : null,
            ),
          ),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) =>
                  PlayerScreen(queue: entries, initialIndex: index),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showAddSourceSheet(BuildContext context) {
    final urlController = TextEditingController();
    final nameController = TextEditingController();
    final userAgentController = TextEditingController();
    final refererController = TextEditingController();
    final originController = TextEditingController();
    final controller = context.read<LibraryController>();

    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) {
        return Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            8,
            20,
            MediaQuery.of(sheetContext).viewInsets.bottom + 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 48,
                  height: 5,
                  decoration: BoxDecoration(
                    color: Theme.of(sheetContext).colorScheme.outline,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              const Text(
                'Import playlist',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              const Text(
                'Add an M3U or M3U8 source by URL, from local storage, or load the built-in demo playlist.',
              ),
              const SizedBox(height: 16),
              TextField(
                controller: urlController,
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.link_rounded),
                  labelText: 'Playlist URL',
                  hintText: 'https://example.com/playlist.m3u',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: nameController,
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.edit_note_rounded),
                  labelText: 'Display name (optional)',
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Optional request headers',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              const Text(
                'Use these when a provider only works with a specific user agent, referer, or origin.',
              ),
              const SizedBox(height: 12),
              TextField(
                controller: userAgentController,
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.devices_rounded),
                  labelText: 'User-Agent (optional)',
                  hintText: 'Mozilla/5.0 ...',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: refererController,
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.link_rounded),
                  labelText: 'Referer (optional)',
                  hintText: 'https://provider.example',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: originController,
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.public_rounded),
                  labelText: 'Origin (optional)',
                  hintText: 'https://provider.example',
                ),
              ),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: () async {
                  Navigator.of(sheetContext).pop();
                  await _runTask(
                    context,
                    () => controller.addSourceFromUrl(
                      urlController.text,
                      name: nameController.text,
                      userAgent: userAgentController.text,
                      referer: refererController.text,
                      origin: originController.text,
                    ),
                  );
                },
                icon: const Icon(Icons.cloud_download_rounded),
                label: const Text('Import from URL'),
              ),
              const SizedBox(height: 10),
              FilledButton.tonalIcon(
                onPressed: () async {
                  Navigator.of(sheetContext).pop();
                  await _runTask(context, controller.addSourceFromFile);
                },
                icon: const Icon(Icons.upload_file_rounded),
                label: const Text('Import from file'),
              ),
              const SizedBox(height: 10),
              FilledButton.tonalIcon(
                onPressed: () async {
                  Navigator.of(sheetContext).pop();
                  await _runTask(context, controller.addDemoSource);
                },
                icon: const Icon(Icons.smart_display_rounded),
                label: const Text('Load demo playlist'),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _runTask(
    BuildContext context,
    Future<String> Function() operation,
  ) async {
    try {
      final message = await operation();
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    } catch (error) {
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceFirst('Bad state: ', '')),
        ),
      );
    }
  }
}

class _StatPill extends StatelessWidget {
  const _StatPill({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              value,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(width: 6),
            Text(label, style: const TextStyle(color: Colors.white70)),
          ],
        ),
      ),
    );
  }
}

class _MetaTag extends StatelessWidget {
  const _MetaTag({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: isDark
            ? theme.colorScheme.surfaceContainerHighest
            : const Color(0xFFEFF4F9),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        child: Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

class _StreamAvatar extends StatelessWidget {
  const _StreamAvatar({required this.title, this.logoUrl});

  final String title;
  final String? logoUrl;

  @override
  Widget build(BuildContext context) {
    final initial = title.isNotEmpty
        ? title.characters.first.toUpperCase()
        : 'P';
    final placeholder = DecoratedBox(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF132A47), Color(0xFF1BA59C)],
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Center(
        child: Text(
          initial,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );

    return SizedBox(
      width: 56,
      height: 56,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: logoUrl == null || logoUrl!.isEmpty
            ? placeholder
            : Image.network(
                logoUrl!,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => placeholder,
              ),
      ),
    );
  }
}
