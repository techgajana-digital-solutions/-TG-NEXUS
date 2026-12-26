import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tg_nexus/core/theme/app_theme.dart';
import 'package:tg_nexus/core/utils/formatters.dart';
import 'package:tg_nexus/models/app_user.dart';
import 'package:tg_nexus/providers/notification_providers.dart';
import 'package:tg_nexus/services/notification_service.dart';

/// Safely reads notification summary inside shells that may be pumped without
/// a ProviderScope in isolated widget tests.
AppNotificationsSummary readNotificationsSafely(BuildContext context) {
  try {
    ProviderScope.containerOf(context, listen: false);
    return ProviderScope.containerOf(context).read(appNotificationsProvider);
  } catch (_) {
    return AppNotificationsSummary.empty;
  }
}

void markSectionSeenSafely(
  BuildContext context,
  String uid,
  String sectionKey,
) {
  try {
    final container = ProviderScope.containerOf(context, listen: false);
    container.read(notificationServiceProvider).markSectionSeen(uid, sectionKey);
  } catch (_) {}
}

class NotificationBellButton extends StatelessWidget {
  const NotificationBellButton({
    super.key,
    required this.currentUser,
    this.onNavigateSection,
  });

  final AppUser currentUser;
  final ValueChanged<String>? onNavigateSection;

  @override
  Widget build(BuildContext context) {
    bool hasScope = false;
    try {
      ProviderScope.containerOf(context, listen: false);
      hasScope = true;
    } catch (_) {}

    if (!hasScope) {
      return IconButton(
        tooltip: 'Notifications',
        onPressed: () => _openDialog(
          context,
          AppNotificationsSummary.empty,
        ),
        icon: const Icon(
          Icons.notifications_none_rounded,
          color: AppTheme.textSecondary,
        ),
      );
    }

    return Consumer(
      builder: (context, ref, _) {
        final summary = ref.watch(appNotificationsProvider);
        return Stack(
          clipBehavior: Clip.none,
          children: [
            IconButton(
              tooltip: 'Notifications',
              onPressed: () => _openDialog(context, summary),
              icon: Icon(
                summary.totalUnread > 0
                    ? Icons.notifications_active_rounded
                    : Icons.notifications_none_rounded,
                color: summary.totalUnread > 0
                    ? AppTheme.primary
                    : AppTheme.textSecondary,
              ),
            ),
            if (summary.totalUnread > 0)
              Positioned(
                right: 4,
                top: 4,
                child: IgnorePointer(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1.5,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.danger,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.white, width: 1.5),
                    ),
                    constraints: const BoxConstraints(minWidth: 18),
                    child: Text(
                      summary.totalUnread > 99
                          ? '99+'
                          : '${summary.totalUnread}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Future<void> _openDialog(
    BuildContext context,
    AppNotificationsSummary initialSummary,
  ) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => _NotificationsDialog(
        currentUser: currentUser,
        fallbackSummary: initialSummary,
        onNavigateSection: onNavigateSection,
      ),
    );
  }
}

class _NotificationsDialog extends StatelessWidget {
  const _NotificationsDialog({
    required this.currentUser,
    required this.fallbackSummary,
    this.onNavigateSection,
  });

  final AppUser currentUser;
  final AppNotificationsSummary fallbackSummary;
  final ValueChanged<String>? onNavigateSection;

  @override
  Widget build(BuildContext context) {
    bool hasScope = false;
    try {
      ProviderScope.containerOf(context, listen: false);
      hasScope = true;
    } catch (_) {}

    Widget buildBody(
      AppNotificationsSummary summary,
      VoidCallback? onMarkAllRead,
      ValueChanged<String>? onMarkSection,
    ) {
      return Dialog(
        backgroundColor: AppTheme.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        child: SizedBox(
          width: 520,
          height: 540,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 16, 12),
                child: Row(
                  children: [
                    const Icon(
                      Icons.notifications_rounded,
                      color: AppTheme.primary,
                      size: 22,
                    ),
                    const SizedBox(width: 10),
                    const Text(
                      'Notifications',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    if (summary.totalUnread > 0) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.danger.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '${summary.totalUnread} unread',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.danger,
                          ),
                        ),
                      ),
                    ],
                    const Spacer(),
                    if (summary.totalUnread > 0 && onMarkAllRead != null)
                      TextButton(
                        onPressed: onMarkAllRead,
                        child: const Text('Mark all as read'),
                      ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded, size: 20),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: summary.notifications.isEmpty
                    ? const Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.notifications_off_outlined,
                              size: 40,
                              color: AppTheme.textMuted,
                            ),
                            SizedBox(height: 10),
                            Text(
                              'No notifications yet',
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        itemCount: summary.notifications.length,
                        separatorBuilder: (_, _) =>
                            const Divider(height: 1, indent: 60),
                        itemBuilder: (ctx, i) {
                          final item = summary.notifications[i];
                          return ListTile(
                            tileColor: item.isUnread
                                ? AppTheme.primaryLight.withValues(alpha: 0.45)
                                : null,
                            leading: CircleAvatar(
                              radius: 18,
                              backgroundColor:
                                  item.color.withValues(alpha: 0.12),
                              child: Icon(
                                item.icon,
                                size: 18,
                                color: item.color,
                              ),
                            ),
                            title: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    item.title,
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: item.isUnread
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (item.isUnread)
                                  Container(
                                    width: 8,
                                    height: 8,
                                    margin: const EdgeInsets.only(left: 6),
                                    decoration: const BoxDecoration(
                                      color: AppTheme.danger,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                              ],
                            ),
                            subtitle: Text(
                              '${item.subtitle} • ${AppFormatters.dateTime(item.timestamp)}',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppTheme.textSecondary,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                            onTap: () {
                              onMarkSection?.call(item.sectionKey);
                              Navigator.of(context).pop();
                              onNavigateSection?.call(item.sectionKey);
                            },
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      );
    }

    if (!hasScope) {
      return buildBody(fallbackSummary, null, null);
    }

    return Consumer(
      builder: (context, ref, _) {
        final summary = ref.watch(appNotificationsProvider);
        return buildBody(
          summary,
          () => ref.read(notificationServiceProvider).markAllSeen(
                currentUser.uid,
                summary.badgeCounts.keys,
              ),
          (key) => ref
              .read(notificationServiceProvider)
              .markSectionSeen(currentUser.uid, key),
        );
      },
    );
  }
}

class SafeNotificationsBuilder extends StatelessWidget {
  const SafeNotificationsBuilder({super.key, required this.builder});

  final Widget Function(BuildContext context, AppNotificationsSummary summary)
      builder;

  @override
  Widget build(BuildContext context) {
    bool hasScope = false;
    try {
      ProviderScope.containerOf(context, listen: false);
      hasScope = true;
    } catch (_) {}
    if (!hasScope) {
      return builder(context, AppNotificationsSummary.empty);
    }
    return Consumer(
      builder: (context, ref, _) {
        final summary = ref.watch(appNotificationsProvider);
        return builder(context, summary);
      },
    );
  }
}

class SidebarUnreadBadge extends StatelessWidget {
  const SidebarUnreadBadge({super.key, required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    if (count <= 0) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(left: 6),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: AppTheme.danger,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        count > 99 ? '99+' : '$count',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
